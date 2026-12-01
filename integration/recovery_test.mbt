///|
async test "MQTT disconnect reconnect and resubscribe preserves collection" {
  @async.with_timeout(5000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (first, _) = server.accept()
        let header = first.read_exactly(2)
        ignore(first.read_exactly(header[1].to_int()))
        first.close()
        @demo.mqtt_peer(server)
      })
      let memory = @sink.Memory::new()
      let report = @runtime.run(
        [
          {
            input: @mqtt.Mqtt::new(
              "reconnect",
              "127.0.0.1",
              server.addr.port(),
              "t",
            ),
            source: @model.Mqtt,
            processor: @runtime.Pipeline::new(),
          },
        ],
        [@router.Route::new("out", memory)],
        duration_ms=3000,
        max_events_per_device=3,
        retry={ max_retries: 1, initial_ms: 1, maximum_ms: 1, },
      )
      assert_eq(report.devices[0].errors, 1L)
      assert_eq(memory.snapshot().length(), 3)
    })
  })
}

///|
async test "100 device states remain isolated under concurrent collection" {
  let memory = @sink.Memory::new(capacity=256)
  let jobs : Array[@runtime.Job] = Array::makei(100, i => {
    input: @adapter.Mock::new("sensor-\{i}", count=2, interval_ms=1),
    source: @model.Mock,
    processor: @runtime.Pipeline::new(),
  })
  let report = @runtime.run(
    jobs,
    [@router.Route::new("out", memory, capacity=256)],
    duration_ms=5000,
  )
  assert_eq(report.processed, 200L)
  assert_eq(report.routes["out"].delivered, 200L)
  assert_true(report.devices.all(d => d.received == 2L && d.errors == 0L))
}

///|
async test "deadline closes blocked MQTT connection then drains accepted events" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      let closed = group.spawn(() => {
        let (tcp, _) = server.accept()
        defer tcp.close()
        let header = tcp.read_exactly(2)
        ignore(tcp.read_exactly(header[1].to_int()))
        tcp.write(b"\x20\x02\x00\x00")
        let sub = tcp.read_exactly(2)
        ignore(tcp.read_exactly(sub[1].to_int()))
        tcp.write(b"\x90\x03\x00\x01\x00\x30\x0a\x00\x01t{\"v\":0}")
        assert_eq(tcp.read_some(max_len=1), None)
      })
      let memory = @sink.Memory::new()
      let report = @runtime.run(
        [
          {
            input: @mqtt.Mqtt::new("idle", "127.0.0.1", server.addr.port(), "t"),
            source: @model.Mqtt,
            processor: @runtime.Pipeline::new(),
          },
        ],
        [@router.Route::new("out", memory)],
        duration_ms=200,
      )
      closed.wait()
      assert_eq(report.processed, 1L)
      assert_eq(report.routes["out"].delivered, 1L)
      assert_true(report.devices[0].status == @adapter.Stopped)
    })
  })
}
