///|
async test "continuous MQTT deliveries do not postpone keepalive" {
  @async.with_timeout(4000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      let broker = group.spawn(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        let header = peer.read_exactly(2)
        let connect = peer.read_exactly(header[1].to_int())
        assert_eq(connect[8:10].to_owned(), b"\x00\x01")
        peer.write(b"\x20\x02\x00\x00")
        let subscribe = peer.read_exactly(2)
        ignore(peer.read_exactly(subscribe[1].to_int()))
        peer.write(b"\x90\x03\x00\x01\x00")
        let mut pings = 0
        for ;; {
          match @async.with_timeout_opt(20, () => peer.read_some(max_len=1)) {
            Some(None) => break
            Some(Some(first)) => {
              assert_eq(first + peer.read_exactly(1), b"\xc0\x00")
              pings += 1
              // The first response keeps collection alive; the second is omitted.
              if pings == 1 {
                peer.write(b"\xd0\x00")
              }
            }
            None =>
              peer.write(b"\x30\x0a\x00\x01t{\"v\":0}") catch {
                _ => break
              }
          }
        }
        pings
      })
      let input = @mqtt.Mqtt::new(
        "heartbeat",
        "127.0.0.1",
        server.addr.port(),
        "t",
        keep_alive_s=1,
        timeout_ms=1500,
      )
      defer input.close()
      input.connect()
      let mut count = 0
      try {
        for ;; {
          assert_true(input.next() is Some(_))
          count += 1
        }
      } catch {
        @model.Protocol(message) => assert_eq(message, "MQTT heartbeat timeout")
        error => raise error
      }
      assert_true(count > 5)
      assert_eq(broker.wait(), 2)
    })
  })
}
