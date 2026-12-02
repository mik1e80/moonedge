///|
test "RTU reads require unicast FC03 or FC04 and validate CRC" {
  let request : @modbus.Request = {
    transaction: 0,
    unit: 1,
    function: 3,
    address: 0,
    count: 1,
  }
  assert_eq(@rtu.encode(request), b"\x01\x03\x00\x00\x00\x01\x84\x0a")
  assert_eq(@rtu.decode(request, b"\x01\x03\x02\x00\x2a\x39\x9b"), [42])
  assert_eq(
    @rtu.encode({ ..request, function: 4, }),
    b"\x01\x04\x00\x00\x00\x01\x31\xca",
  )
  assert_eq(
    @rtu.decode(
      { ..request, unit: 17, function: 4, },
      b"\x11\x04\x02\x00\x64\x79\x18",
    ),
    [100],
  )
  try @rtu.decode(request, b"\x01\x83\x02\xc0\xf1") catch {
    @modbus.ModbusException(code) => assert_eq(code, 2)
    error => raise error
  } noraise {
    _ => fail("RTU exception response accepted as readings")
  }
  for frame in [b"\x01\x03\x02\x00", b"\x01\x03\x02\x00\x2b\x39\x9b"] {
    try @rtu.decode(request, frame) catch {
      @model.Protocol(_) => ()
      error => raise error
    } noraise {
      _ => fail("damaged RTU frame accepted")
    }
  }
  for
    invalid in [
      { ..request, unit: 0, },
      { ..request, unit: 248, },
      { ..request, function: 6, },
      { ..request, function: 16, },
    ] {
    try @rtu.encode(invalid) catch {
      @model.Configuration(_) => ()
      error => raise error
    } noraise {
      _ => fail("non-read or broadcast request accepted")
    }
  }
}

///|
async test "serial open fails safely on a non-serial path" {
  let input = @rtu.Rtu::new(
    "unit",
    "/dev/null",
    { transaction: 1, unit: 1, function: 3, address: 0, count: 1, },
    [{ name: "r", offset: 0, kind: @modbus.U16, low_word_first: false, }],
  )
  defer input.close()
  try input.connect() catch {
    @model.Protocol(_) => ()
    error => raise error
  } noraise {
    _ => fail("non-serial path opened as a serial port")
  }
  try input.next() catch {
    @model.Closed => ()
    error => raise error
  } noraise {
    _ => fail("failed open retained an active serial handle")
  }
}
