///|
async test "CoAP GET filters wrong tokens receives separate JSON and keeps the socket after bad data" {
  @async.with_timeout(4000, () => {
    let peer = @socket.UdpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer peer.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let buffer = FixedArray::make(1152, b'\x00')
        let mut earlier = None
        for body in [b"[", b"{\"temperature\":21.5}"] {
          let (len, source) = peer.recvfrom(buffer)
          if earlier is Some(previous) {
            assert_eq(source.port(), previous)
          }
          earlier = Some(source.port())
          assert_eq(buffer[0], b'\x48')
          assert_eq(buffer[1], b'\x01')
          assert_eq(
            Bytes::from_array(Array::makei(len - 12, i => buffer[12 + i])),
            b"\xb7sensors\x01t\x61\x32",
          )
          let token = Bytes::from_array(Array::makei(8, i => buffer[4 + i]))
          let wrong = Bytes::from_array(
            Array::makei(8, i => (token[i].to_int() ^ 255).to_byte()),
          )
          ignore(
            peer.sendto(b"\x58\x45\x00\x00" + wrong + b"\xc1\x32\xff{}", source),
          )
          ignore(
            peer.sendto(
              Bytes::from_array([0x60, 0, buffer[2], buffer[3]]),
              source,
            ),
          )
          ignore(
            peer.sendto(
              b"\x48\x45\x00\x09" + token + b"\xc1\x32\xff" + body,
              source,
            ),
          )
          let (ack, _) = peer.recvfrom(buffer)
          assert_eq(ack, 4)
          assert_eq(
            Bytes::from_array(Array::makei(ack, i => buffer[i])),
            b"\x60\x00\x00\x09",
          )
        }
      })
      let client = @coap.Coap::new(
        "meter",
        "127.0.0.1",
        peer.addr.port(),
        "/sensors/t",
        interval_ms=5,
      )
      defer client.close()
      client.connect()
      try client.next() catch {
        @adapter.RejectedReading => ()
        error => raise error
      } noraise {
        _ => fail("invalid CoAP JSON accepted")
      }
      let event = client.next().unwrap()
      assert_eq(event.sequence, 1L)
      assert_true(event.source == @model.Coap)
      assert_true(event.values["temperature"] == @model.Number(21.5))
    })
  })
}

///|
async test "CoAP read deadline discards a silent session" {
  let peer = @socket.UdpServer(@socket.Addr::parse("127.0.0.1:0"))
  defer peer.close()
  let client = @coap.Coap::new(
    "silent",
    "127.0.0.1",
    peer.addr.port(),
    "/t",
    timeout_ms=100,
  )
  defer client.close()
  client.connect()
  try client.next() catch {
    @async.TimeoutError => ()
    error => raise error
  } noraise {
    _ => fail("silent endpoint produced a reading")
  }
  try client.next() catch {
    @model.Closed => ()
    error => raise error
  } noraise {
    _ => fail("expired session was not closed")
  }
}
