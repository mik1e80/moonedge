///|
async test "MQTT preserves repeated readings and enforces frame limit" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        // Parse only packet boundaries, independently of the production core.
        for expected in [16, 130] {
          let head = peer.read_exactly(2)
          assert_eq(head[0].to_int(), expected)
          ignore(peer.read_exactly(head[1].to_int()))
          peer.write(
            if expected == 16 {
              b"\x20\x02\x00\x00"
            } else {
              b"\x90\x03\x00\x01\x00"
            },
          )
        }
        // Two independent QoS0 readings have identical payloads.
        let reading = b"\x30\x0a\x00\x01t{\"v\":0}"
        peer.write(reading + reading + b"\x30\x7f")
      })
      let input = @mqtt.Mqtt::new(
        "m",
        "127.0.0.1",
        server.addr.port(),
        "t",
        max_frame=64,
      )
      defer input.close()
      input.connect()
      let event = input.next().unwrap()
      assert_true(event.values["v"] == @model.Number(0.0))
      assert_true(event.source == @model.Mqtt)
      let repeated = input.next().unwrap()
      assert_true(repeated.values["v"] == @model.Number(0.0))
      assert_eq(repeated.sequence, event.sequence + 1L)
      try input.next() catch {
        @model.Protocol(_) => ()
        e => raise e
      } noraise {
        _ => fail("oversized MQTT frame accepted")
      }
    })
  })
}

///|
async test "MQTT accepts retained publish before SUBACK" {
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
        let sub = peer.read_exactly(2)
        ignore(peer.read_exactly(sub[1].to_int()))
        peer.write(b"\x31\x0a\x00\x01t{\"v\":1}\x90\x03\x00\x01\x00")
      })
      let input = @mqtt.Mqtt::new(
        "retained",
        "127.0.0.1",
        server.addr.port(),
        "t",
      )
      defer input.close()
      input.connect()
      assert_true(input.next().unwrap().values["v"] == @model.Number(1.0))
    })
  })
}
