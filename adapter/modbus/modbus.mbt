///|
pub(all) enum RegisterType {
  U16
  I16
  U32
  I32
  F32
}

///|
pub(all) struct Field {
  name : String
  offset : Int32
  kind : RegisterType
  low_word_first : Bool
}

///|
pub struct Modbus {
  device_id : String
  host : String
  port : Int32
  request : Request
  fields : Array[Field]
  timeout_ms : Int32
  interval_ms : Int32
  mut transaction : Int32
  mut sequence : Int64
  mut polled : Bool
  mut tcp : @socket.Tcp?
}

///|
pub fn Modbus::new(
  id : String,
  host : String,
  port : Int32,
  request : Request,
  fields : Array[Field],
  timeout_ms~ : Int32 = 3000,
  interval_ms~ : Int32 = 1000,
) -> Modbus raise {
  request.validate()
  if id.is_empty() ||
    host.is_empty() ||
    port < 1 ||
    port > 65535 ||
    timeout_ms < 1 ||
    interval_ms < 1 {
    raise @model.Configuration("invalid Modbus settings")
  }
  request.validate_fields(fields)
  {
    device_id: id,
    host,
    port,
    request,
    fields: fields.copy(),
    timeout_ms,
    interval_ms,
    transaction: request.transaction,
    sequence: 0L,
    polled: false,
    tcp: None,
  }
}

///|
/// Check register mappings shared by TCP and RTU.
pub fn Request::validate_fields(
  self : Request,
  fields : Array[Field],
) -> Unit raise {
  self.validate()
  if fields.is_empty() || fields.length() > 125 {
    raise @model.Configuration("invalid Modbus field count")
  }
  let names : Map[String, Bool] = Map([])
  for field in fields {
    let width = match field.kind {
      U16 | I16 => 1
      _ => 2
    }
    if field.name.is_empty() ||
      names.contains(field.name) ||
      field.offset < 0 ||
      field.offset > self.count - width {
      raise @model.Configuration("invalid Modbus field mapping")
    }
    names[field.name] = true
  }
}

///|
pub fn decode_field(field : Field, registers : Array[Int32]) -> Double raise {
  let width = match field.kind {
    U16 | I16 => 1
    _ => 2
  }
  if field.offset < 0 || field.offset > registers.length() - width {
    raise @model.InvalidInput("register field outside response")
  }
  let high = registers[field.offset]
  if high < 0 || high > 65535 {
    raise @model.InvalidInput("invalid register value")
  }
  match field.kind {
    U16 => high.to_double()
    I16 => (if high >= 32768 { high - 65536 } else { high }).to_double()
    _ => {
      let low = registers[field.offset + 1]
      if low < 0 || low > 65535 {
        raise @model.InvalidInput("invalid register value")
      }
      let bits = if field.low_word_first {
        (low.reinterpret_as_uint() << 16) | high.reinterpret_as_uint()
      } else {
        (high.reinterpret_as_uint() << 16) | low.reinterpret_as_uint()
      }
      match field.kind {
        U32 => bits.to_double()
        I32 => bits.reinterpret_as_int().to_double()
        F32 => {
          let value = Float::reinterpret_from_uint(bits).to_double()
          if !@model.finite(value) {
            raise @model.InvalidInput("non-finite Modbus float")
          }
          value
        }
        _ => abort("unreachable register type")
      }
    }
  }
}

///|
pub extend Modbus with @adapter.Adapter::{id, connect, next, close}

///|
pub impl @adapter.Adapter for Modbus with fn id(self) {
  self.device_id
}

///|
pub impl @adapter.Adapter for Modbus with fn close(self) {
  if self.tcp is Some(tcp) {
    tcp.close()
  }
  self.tcp = None
}

///|
pub impl @adapter.Adapter for Modbus with fn connect(self) {
  self.close()
  self.tcp = Some(@transport.connect(self.host, self.port, self.timeout_ms))
}

///|
pub impl @adapter.Adapter for Modbus with fn next(self) {
  guard self.read_next() is Some(event) else { raise @adapter.RejectedReading }
  Some(event)
}

///|
async fn Modbus::read_next(self : Modbus) -> @model.Event? {
  guard self.tcp is Some(tcp) else { raise @model.Closed }
  errdefer self.close()
  if self.polled {
    @async.sleep(self.interval_ms)
  }
  let request = { ..self.request, transaction: self.transaction, }
  self.polled = true
  self.transaction = (self.transaction + 1) & 65535
  let registers = @async.with_timeout(self.timeout_ms, () => {
    tcp.write(request.encode())
    let head = tcp.read_exactly(7)
    let length = u16(head, 4)
    if length < 2 || length > 254 {
      raise @model.Protocol("Modbus declared length outside limit")
    }
    let frame = head + tcp.read_exactly(length - 1)
    request.decode(frame)
  })
  try {
    let values : Map[String, @model.Value] = Map([])
    for field in self.fields {
      values[field.name] = @model.Number(decode_field(field, registers))
    }
    let event = @model.Event::new(
      self.device_id,
      @model.ModbusTcp,
      @async.now(),
      values,
      sequence=self.sequence + 1L,
    )
    self.sequence += 1L
    Some(event)
  } catch {
    @model.InvalidInput(_) => None
    error => raise error
  }
}
