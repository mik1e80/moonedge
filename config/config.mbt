///|
pub struct Config {
  jobs : Array[@runtime.Job]
  routes : Array[@router.Route]
  spools : Array[@sink.Spool]
  duration_ms : Int32
  drain_timeout_ms : Int32
  max_events_per_device : Int32
  retry : @buffer.Retry
}

///|
/// Secret values are read only through the supplied environment lookup.
/// Diagnostics never echo input JSON, endpoints, credentials or payloads.
pub fn parse(
  source : String,
  lookup~ : (String) -> String? = _ => None,
) -> Config raise {
  if source.length() > 1048576 {
    raise @model.Configuration("configuration exceeds 1 MiB")
  }
  let value = @json.parse(source[:], reject_duplicate_keys=true) catch {
    _ => raise @model.Configuration("invalid JSON configuration")
  }
  let root = object(value, [
    "devices", "sinks", "duration_ms", "drain_timeout_ms", "max_events_per_device",
    "retry",
  ])
  let device_values = items(root, "devices", 256)
  let sink_values = items(root, "sinks", 64)
  if device_values.is_empty() || sink_values.is_empty() {
    raise @model.Configuration("devices and sinks cannot be empty")
  }
  let names : Map[String, Bool] = Map([])
  let serial_ports : Map[String, Bool] = Map([])
  let jobs = device_values.map(value => {
    let d = object(value, [
      "id", "protocol", "host", "port", "topic", "timeout_ms", "max_frame", "username_env",
      "password_env", "unit", "function", "address", "count", "interval_ms", "fields",
      "pipeline", "keep_alive_s", "path", "serial_port", "baud", "parity", "stop_bits",
    ])
    let id = text(d, "id")
    identifier(id)
    if names.contains(id) {
      raise @model.Configuration("duplicate device id")
    }
    names[id] = true
    let protocol = text(d, "protocol")
    let default_timeout = if protocol == "modbus_rtu" { 1000 } else { 3000 }
    let timeout_ms = integer(d, "timeout_ms", default_timeout, 1, 60000)
    let processor : &@runtime.Processor = pipeline(d.get("pipeline"))
    let (input, source) : (&@adapter.Adapter, @model.Source) = match protocol {
      "mock" => {
        let input : &@adapter.Adapter = @adapter.Mock::new(
          id,
          count=integer(d, "count", 10, 0, 1000000),
          interval_ms=integer(d, "interval_ms", 10, 0, 60000),
        )
        (input, @model.Mock)
      }
      "mqtt" => {
        let username = credential(d, "username_env", lookup)
        let password = credential(d, "password_env", lookup)
        let input : &@adapter.Adapter = @mqtt.Mqtt::new(
          id,
          text(d, "host"),
          integer(d, "port", 1883, 1, 65535),
          text(d, "topic"),
          timeout_ms~,
          max_frame=integer(d, "max_frame", 65536, 32, 65536),
          keep_alive_s=integer(d, "keep_alive_s", 30, 1, 65535),
          username?,
          password?,
        )
        (input, @model.Mqtt)
      }
      "modbus_tcp" | "modbus_rtu" => {
        let request : @modbus.Request = {
          transaction: 1,
          unit: integer(d, "unit", 1, 0, 255),
          function: integer(d, "function", 3, 3, 4),
          address: integer(d, "address", 0, 0, 65535),
          count: integer(d, "count", 1, 1, 125),
        }
        let fields = items(d, "fields", 125).map(value => {
          let f = object(value, ["name", "offset", "type", "low_word_first"])
          let kind = match text(f, "type", default="u16") {
            "u16" => @modbus.U16
            "i16" => @modbus.I16
            "u32" => @modbus.U32
            "i32" => @modbus.I32
            "f32" => @modbus.F32
            _ => raise @model.Configuration("unknown register type")
          }
          let field : @modbus.Field = {
            name: text(f, "name"),
            offset: integer(f, "offset", 0, 0, 124),
            kind,
            low_word_first: boolean(f, "low_word_first", false),
          }
          field
        })
        let interval_ms = integer(d, "interval_ms", 1000, 1, 60000)
        if protocol == "modbus_rtu" {
          let serial_port = text(d, "serial_port")
          if serial_ports.contains(serial_port) {
            raise @model.Configuration("one Modbus RTU job per serial port")
          }
          serial_ports[serial_port] = true
          let parity = match text(d, "parity", default="even") {
            "none" => @rtu.NoneParity
            "even" => @rtu.Even
            "odd" => @rtu.Odd
            _ => raise @model.Configuration("unknown Modbus RTU parity")
          }
          let input : &@adapter.Adapter = @rtu.Rtu::new(
            id,
            serial_port,
            request,
            fields,
            baud=integer(d, "baud", 19200, 1200, 115200),
            parity~,
            stop_bits=integer(
              d,
              "stop_bits",
              if parity is @rtu.NoneParity {
                2
              } else {
                1
              },
              1,
              2,
            ),
            timeout_ms~,
            interval_ms~,
          )
          (input, @model.ModbusRtu)
        } else {
          let input : &@adapter.Adapter = @modbus.Modbus::new(
            id,
            text(d, "host"),
            integer(d, "port", 502, 1, 65535),
            request,
            fields,
            timeout_ms~,
            interval_ms~,
          )
          (input, @model.ModbusTcp)
        }
      }
      "coap" => {
        let input : &@adapter.Adapter = @coap.Coap::new(
          id,
          text(d, "host"),
          integer(d, "port", 5683, 1, 65535),
          text(d, "path"),
          timeout_ms~,
          interval_ms=integer(d, "interval_ms", 1000, 5, 60000),
        )
        (input, @model.Coap)
      }
      _ => raise @model.Configuration("unknown device protocol")
    }
    let job : @runtime.Job = { input, source, processor, }
    job
  })
  let sink_names : Map[String, Bool] = Map([])
  let paths : Map[String, Bool] = Map([])
  let spool_dirs : Map[String, Bool] = Map([])
  let spools : Array[@sink.Spool] = []
  let routes = sink_values.map(value => {
    let s = object(value, [
      "name", "type", "path", "capacity", "overflow", "retry", "timeout_ms", "filter",
      "spool",
    ])
    let name = text(s, "name")
    identifier(name)
    if sink_names.contains(name) {
      raise @model.Configuration("duplicate sink name")
    }
    sink_names[name] = true
    let kind = text(s, "type")
    if kind != "jsonl" && s.contains("spool") {
      raise @model.Configuration("only JSONL outputs support a spool")
    }
    let destination : &@sink.Sink = match kind {
      "console" => (@sink.Console::new() : &@sink.Sink)
      "jsonl" => {
        let path = text(s, "path")
        if paths.contains(path) {
          raise @model.Configuration("duplicate JSONL destination")
        }
        paths[path] = true
        match s.get("spool") {
          None => (@sink.JsonLines::new(path) : &@sink.Sink)
          Some(value) => {
            let options = object(value, [
              "directory", "max_records", "record_bytes",
            ])
            let directory = text(options, "directory")
            if spool_dirs.contains(directory) {
              raise @model.Configuration("duplicate spool directory")
            }
            spool_dirs[directory] = true
            let spool = @sink.Spool::new(
              directory,
              path,
              max_records=integer(options, "max_records", 128, 1, 4096),
              record_bytes=integer(options, "record_bytes", 262144, 1, 1048576),
            )
            spools.push(spool)
            (spool : &@sink.Sink)
          }
        }
      }
      _ => raise @model.Configuration("unknown sink type")
    }
    let overflow = match text(s, "overflow", default="reject_newest") {
      "reject_newest" => @buffer.RejectNewest
      "drop_oldest" => @buffer.DropOldest
      _ => raise @model.Configuration("invalid overflow policy")
    }
    @router.Route::new(
      name,
      destination,
      capacity=integer(s, "capacity", 256, 1, 65536),
      overflow~,
      retry=retry(s.get("retry")),
      timeout_ms=integer(s, "timeout_ms", 3000, 1, 60000),
      predicate=predicate(s.get("filter").unwrap_or(Json::empty_object())),
    )
  })
  {
    jobs,
    routes,
    spools,
    duration_ms: integer(root, "duration_ms", 30000, 1, 86400000),
    drain_timeout_ms: integer(root, "drain_timeout_ms", 5000, 1, 60000),
    max_events_per_device: integer(root, "max_events_per_device", 0, 0, 1000000),
    retry: retry(root.get("retry")),
  }
}

///|
/// Replay configured JSON Lines journals without starting collectors.
pub async fn Config::replay(self : Config) -> Int32 {
  let mut delivered = 0
  for spool in self.spools {
    delivered += spool.replay()
  }
  delivered
}

///|
fn credential(
  fields : Map[String, Json],
  key : String,
  lookup : (String) -> String?,
) -> String? raise {
  if !fields.contains(key) {
    return None
  }
  let variable = text(fields, key)
  identifier(variable)
  match lookup(variable) {
    Some(secret) => {
      if secret.length() > 1024 {
        raise @model.Configuration("credential length limit")
      }
      Some(secret)
    }
    None =>
      raise @model.Configuration(
        "required credential environment variable is unset",
      )
  }
}
