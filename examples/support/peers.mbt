///|
/// Original tiny deterministic protocol peers for examples. They intentionally
/// implement only this scenario, not a broker/server suitable for production.
pub async fn mqtt_peer(
  server : @socket.TcpServer,
  messages~ : Int32 = 3,
) -> Unit {
  let (tcp, _) = server.accept()
  defer tcp.close()
  let connect = tcp.read_exactly(2)
  if connect[0] != 0x10 || connect[1].to_int() > 127 {
    raise @model.Protocol("demo CONNECT")
  }
  ignore(tcp.read_exactly(connect[1].to_int()))
  tcp.write(b"\x20\x02\x00\x00")
  let subscribe = tcp.read_exactly(2)
  if subscribe[0] != 0x82 || subscribe[1].to_int() > 127 {
    raise @model.Protocol("demo SUBSCRIBE")
  }
  let body = tcp.read_exactly(subscribe[1].to_int())
  if body.length() < 6 {
    raise @model.Protocol("demo subscription size")
  }
  let ack = Bytes::from_array([0x90, 3, body[0], body[1], 0])
  tcp.write(ack)
  // QoS0 topic t, flat JSON payload. Header is independent of production codec.
  for index in 0..<messages {
    let value = 25.0 + index.to_double()
    let payload = "{\"temperature\":\{value}}"
    let bytes = @utf8.encode(payload)
    let frame = Bytes::from_array([
        0x30,
        (bytes.length() + 3).to_byte(),
        0,
        1,
        b't',
      ]) +
      bytes
    // Deliberately fragment each packet to exercise stream assembly.
    tcp.write(frame[:2])
    @async.sleep(2)
    tcp.write(frame[2:])
  }
}

///|
pub async fn modbus_peer(
  server : @socket.TcpServer,
  messages~ : Int32 = 3,
) -> Unit {
  let (tcp, _) = server.accept()
  defer tcp.close()
  for index in 0..<messages {
    let request = tcp.read_exactly(12)
    if request[2] != 0 || request[3] != 0 || request[7] != 3 || request[11] != 1 {
      raise @model.Protocol("demo Modbus request")
    }
    let value = 250 + index * 10
    let frame = Bytes::from_array([
      request[0],
      request[1],
      0,
      0,
      0,
      5,
      request[6],
      3,
      2,
      (value >> 8).to_byte(),
      (value & 255).to_byte(),
    ])
    tcp.write(frame[:7])
    @async.sleep(2)
    tcp.write(frame[7:])
  }
}
