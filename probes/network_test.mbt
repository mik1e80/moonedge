///|
async test "MQTT core exchanges CONNECT SUBSCRIBE and PUBLISH over native TCP" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      let core = @mqttcore.ClientCore::new_with_frame_limit(
        @mqttproto.ConnectPacket::new("moonedge-probe"),
        1024,
      )
      let hello = core.start()
      let sub = @mqttproto.encode_subscribe(
        @mqttproto.SubscribePacket::new(1, [
          @mqttproto.Subscription::new("sensor/temperature", @mqttproto.qos0()),
        ]),
      )
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        let bytes = peer.read_exactly(hello.length())
        assert_eq(bytes[0], b'\x10')
        peer.write(b"\x20\x02\x00\x00")
        assert_eq(peer.read_exactly(sub.length())[0], b'\x82')
        peer.write(b"\x90\x03\x00\x01\x00")
        // Original wire fixture: QoS0 topic t, payload 0.
        peer.write(b"\x30\x04\x00\x01t0")
      })
      let tcp = @transport.connect("127.0.0.1", server.addr.port(), 1000)
      defer tcp.close()
      tcp.write(Bytes::from_array(hello.map(x => x.to_byte())))
      let (events, _) = core.feed(
        @transport.read_exactly(tcp, 4, 1000).to_array().map(x => x.to_int()),
      )
      assert_eq(events.length(), 1)
      assert_true(core.state() is @mqttcore.CoreState::Connected)
      tcp.write(Bytes::from_array(sub.map(x => x.to_byte())))
      let (incoming, _) = core.feed(
        @transport.read_exactly(tcp, 11, 1000).to_array().map(x => x.to_int()),
      )
      assert_eq(incoming.length(), 2)
      match incoming[1] {
        @mqttcore.CoreEvent::PublishReceived(p) => assert_eq(p.payload, [48])
        _ => fail("missing publish")
      }
    })
  })
}

///|
async test "Modbus native peer exchanges holding register request" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        assert_eq(
          peer.read_exactly(12),
          b"\x00\x01\x00\x00\x00\x06\x01\x03\x00\x00\x00\x01",
        )
        peer.write(b"\x00\x01\x00\x00\x00\x05\x01\x03\x02\x01\x00")
      })
      let tcp = @transport.connect("127.0.0.1", server.addr.port(), 1000)
      defer tcp.close()
      tcp.write(b"\x00\x01\x00\x00\x00\x06\x01\x03\x00\x00\x00\x01")
      let response = @transport.read_exactly(tcp, 11, 1000)
      assert_eq(response[9].to_int() * 256 + response[10].to_int(), 256)
    })
  })
}
