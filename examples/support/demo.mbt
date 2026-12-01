///|
/// Run a fully local native network demo with ephemeral ports and no services.
pub async fn run(
  mode : String,
  print_events~ : Bool = true,
  output_path? : String,
) -> (@runtime.Report, Array[@model.Event]) {
  if mode != "mqtt" && mode != "modbus" && mode != "multi" {
    raise @model.Configuration("invalid demo mode")
  }
  @async.with_timeout(5000, () => {
    let mqtt_server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer mqtt_server.close()
    let modbus_server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer modbus_server.close()
    let memory = @sink.Memory::new()
    let routes = [@router.Route::new("memory", memory)]
    if print_events {
      routes.push(@router.Route::new("console", @sink.Console::new()))
    }
    if output_path is Some(path) {
      routes.push(@router.Route::new("jsonl", @sink.JsonLines::new(path)))
    }
    let constraint : @validation.Constraint = {
      field: "temperature",
      required: true,
      expected: @validation.Numeric,
      minimum: Some(0.0),
      maximum: Some(100.0),
    }
    let filter = @rules.Compare(
      "temperature",
      @rules.Greater,
      @model.Number(20.0),
    )
    let jobs : Array[@runtime.Job] = []
    @async.with_task_group(group => {
      if mode != "modbus" {
        group.spawn_bg(() => mqtt_peer(mqtt_server))
        jobs.push({
          input: @mqtt.Mqtt::new(
            "mqtt-sensor",
            "127.0.0.1",
            mqtt_server.addr.port(),
            "t",
          ),
          source: @model.Mqtt,
          processor: @runtime.Pipeline::new(constraints=[constraint], filter~),
        })
      }
      if mode != "mqtt" {
        group.spawn_bg(() => modbus_peer(modbus_server))
        let mapping : @transform.Mapping = {
          from: "raw",
          to: "temperature",
          conversion: @transform.Numeric,
          scale: 0.1,
          offset: 0.0,
          unit: Some("C"),
        }
        jobs.push({
          input: @modbus.Modbus::new(
            "modbus-sensor",
            "127.0.0.1",
            modbus_server.addr.port(),
            { transaction: 1, unit: 1, function: 3, address: 0, count: 1, },
            [
              {
                name: "raw",
                offset: 0,
                kind: @modbus.U16,
                low_word_first: false,
              },
            ],
            interval_ms=5,
          ),
          source: @model.ModbusTcp,
          processor: @runtime.Pipeline::new(
            mappings=[mapping],
            constraints=[constraint],
            filter~,
            fields=["temperature"],
          ),
        })
      }
      let report = @runtime.run(
        jobs,
        routes,
        duration_ms=3000,
        max_events_per_device=3,
      )
      let expected = if mode == "multi" { 6L } else { 3L }
      if report.processed != expected ||
        report.routes["memory"].delivered != expected {
        raise @model.Protocol("demo did not deliver all events")
      }
      (report, memory.snapshot())
    })
  })
}
