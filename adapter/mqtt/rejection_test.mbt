///|
test "invalid subscription filters reject before connecting" {
  for filter in ["", "a/#/b", "a/x+", "a\u0000b"] {
    try @mqtt.Mqtt::new("invalid", "127.0.0.1", 1883, filter) catch {
      _ => ()
    } noraise {
      _ => fail("invalid topic filter accepted")
    }
  }
}

///|
async test "broker rejection malformed length and invalid payload are isolated errors" {
  let cases : Array[(String, Bytes)] = [
    ("connack", b"\x20\x02\x00\x05"),
    ("suback", b"\x90\x03\x00\x01\x80"),
    ("suback", b"\x90\x03\x00\x02\x00"),
    ("payload", b"\x30\x04\x00\x01t["),
    ("payload", b"\x30\xff\xff\xff\xff"),
    ("payload", b"\x30\x0a\x00\x01x{\"v\":0}"),
  ]
  for (scenario, frame) in cases {
    @async.with_timeout(3000, () => {
      let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
      defer server.close()
      @async.with_task_group(group => {
        group.spawn_bg(() => {
          let (peer, _) = server.accept()
          defer peer.close()
          let header = peer.read_exactly(2)
          ignore(peer.read_exactly(header[1].to_int()))
          if scenario == "connack" {
            peer.write(frame)
            return
          }
          peer.write(b"\x20\x02\x00\x00")
          let sub = peer.read_exactly(2)
          ignore(peer.read_exactly(sub[1].to_int()))
          if scenario == "suback" {
            peer.write(frame)
            return
          }
          peer.write(b"\x90\x03\x00\x01\x00")
          peer.write(frame)
        })
        let input = @mqtt.Mqtt::new(
          "reject",
          "127.0.0.1",
          server.addr.port(),
          "t",
        )
        defer input.close()
        try {
          input.connect()
          if scenario == "payload" {
            ignore(input.next())
          }
        } catch {
          _ => ()
        } noraise {
          _ => fail("invalid broker traffic accepted")
        }
      })
    })
  }
}
