///|
async test "MQTT rejects bad payloads before and after SUBACK without reconnecting" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        let connect = peer.read_exactly(2)
        ignore(peer.read_exactly(connect[1].to_int()))
        peer.write(b"\x20\x02\x00\x00")
        let subscribe = peer.read_exactly(2)
        ignore(peer.read_exactly(subscribe[1].to_int()))
        let invalid = b"\x30\x04\x00\x01t["
        let reading = b"\x30\x0a\x00\x01t{\"v\":0}"
        peer.write(invalid + b"\x90\x03\x00\x01\x00" + invalid + reading)
        assert_eq(peer.read_some(max_len=1), None)
      })
      let input = @mqtt.Mqtt::new(
        "reading",
        "127.0.0.1",
        server.addr.port(),
        "t",
      )
      let memory = @sink.Memory::new()
      let report = @runtime.run(
        [{ input, source: @model.Mqtt, processor: @runtime.Pipeline::new(), }],
        [@router.Route::new("out", memory)],
        duration_ms=1500,
        max_events_per_device=1,
        retry={ max_retries: 0, initial_ms: 1, maximum_ms: 1, },
      )
      assert_eq(report.devices[0].rejected, 2L)
      assert_eq(report.devices[0].errors, 0L)
      assert_eq(report.devices[0].received, 1L)
      assert_eq(memory.snapshot()[0].sequence, 1L)
    })
  })
}

///|
async test "nonfinite Modbus reading keeps the session available for the next poll" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        let first = peer.read_exactly(12)
        assert_eq(first[1], b'\x01')
        peer.write(b"\x00\x01\x00\x00\x00\x07\x01\x03\x04\x7f\xc0\x00\x00")
        let second = peer.read_exactly(12)
        assert_eq(second[1], b'\x02')
        peer.write(b"\x00\x02\x00\x00\x00\x07\x01\x03\x04\x3f\x80\x00\x00")
      })
      let input = @modbus.Modbus::new(
        "reading",
        "127.0.0.1",
        server.addr.port(),
        { transaction: 1, unit: 1, function: 3, address: 0, count: 2, },
        [
          {
            name: "temperature",
            kind: @modbus.F32,
            offset: 0,
            low_word_first: false,
          },
        ],
        interval_ms=10,
      )
      let memory = @sink.Memory::new()
      let report = @runtime.run(
        [
          {
            input,
            source: @model.ModbusTcp,
            processor: @runtime.Pipeline::new(),
          },
        ],
        [@router.Route::new("out", memory)],
        duration_ms=1500,
        max_events_per_device=1,
        retry={ max_retries: 0, initial_ms: 1, maximum_ms: 1, },
      )
      assert_eq(report.devices[0].rejected, 1L)
      assert_eq(report.devices[0].errors, 0L)
      assert_true(
        memory.snapshot()[0].values["temperature"] == @model.Number(1.0),
      )
    })
  })
}
