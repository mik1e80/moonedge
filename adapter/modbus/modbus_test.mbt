///|
test "strict MBAP correlation lengths and read-only boundaries" {
  let request : @modbus.Request = {
    transaction: 1,
    unit: 1,
    function: 3,
    address: 0,
    count: 1,
  }
  assert_eq(
    request.encode(),
    b"\x00\x01\x00\x00\x00\x06\x01\x03\x00\x00\x00\x01",
  )
  assert_eq(request.decode(b"\x00\x01\x00\x00\x00\x05\x01\x03\x02\x01\x00"), [
    256,
  ])
  for
    frame in [
      b"", b"\x00\x02\x00\x00\x00\x05\x01\x03\x02\x01\x00", b"\x00\x01\x00\x01\x00\x05\x01\x03\x02\x01\x00",
      b"\x00\x01\x00\x00\x00\x05\x02\x03\x02\x01\x00",
    ] {
    try request.decode(frame) catch {
      _ => ()
    } noraise {
      _ => fail("bad MBAP accepted")
    }
  }
  try request.decode(b"\x00\x01\x00\x00\x00\x03\x01\x83\x02") catch {
    @modbus.ModbusException(code) => assert_eq(code, 2)
    e => raise e
  } noraise {
    _ => fail("exception ignored")
  }
  for count in [0, 126, 65536] {
    try { ..request, count, }.encode() catch {
      _ => ()
    } noraise {
      _ => fail("invalid quantity")
    }
  }
  let field : @modbus.Field = {
    name: "t",
    offset: 0,
    kind: @modbus.I16,
    low_word_first: false,
  }
  assert_eq(@modbus.decode_field(field, [65535]), -1.0)
  assert_eq(
    @modbus.decode_field({ ..field, kind: @modbus.F32, }, [0x3f80, 0]),
    1.0,
  )
}

///|
async test "Modbus adapter reads a real loopback device" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        ignore(peer.read_exactly(12))
        peer.write(b"\x00\x01\x00\x00\x00\x05\x01\x03\x02\x01\x00")
      })
      let input = @modbus.Modbus::new(
        "mb",
        "127.0.0.1",
        server.addr.port(),
        { transaction: 1, unit: 1, function: 3, address: 0, count: 1, },
        [
          {
            name: "temperature",
            offset: 0,
            kind: @modbus.U16,
            low_word_first: false,
          },
        ],
      )
      defer input.close()
      input.connect()
      assert_true(
        input.next().unwrap().values["temperature"] == @model.Number(256.0),
      )
    })
  })
}

///|
async test "interrupted Modbus responses close the connection" {
  for disconnect in [false, true] {
    @async.with_timeout(5000, () => {
      let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
      defer server.close()
      @async.with_task_group(group => {
        let peer_task = group.spawn(() => {
          let (peer, _) = server.accept()
          defer peer.close()
          ignore(peer.read_exactly(12))
          peer.write(b"\x00\x01\x00\x00\x00\x05\x01")
          if !disconnect {
            assert_eq(peer.read_some(max_len=1), None)
          }
        })
        let input = @modbus.Modbus::new(
          "interrupted",
          "127.0.0.1",
          server.addr.port(),
          { transaction: 1, unit: 1, function: 3, address: 0, count: 1, },
          [
            {
              name: "temperature",
              offset: 0,
              kind: @modbus.U16,
              low_word_first: false,
            },
          ],
          timeout_ms=300,
        )
        defer input.close()
        input.connect()
        try input.next() catch {
          @async.TimeoutError => assert_false(disconnect)
          _ => assert_true(disconnect)
        } noraise {
          _ => fail("truncated response produced an event")
        }
        try input.next() catch {
          @model.Closed => ()
          e => raise e
        } noraise {
          _ => fail("partial response left the connection usable")
        }
        peer_task.wait()
      })
    })
  }
}
