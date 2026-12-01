///|
test "truncation mutation and float boundaries cannot panic" {
  let request : @modbus.Request = {
    transaction: 1,
    unit: 1,
    function: 4,
    address: 65535,
    count: 1,
  }
  let valid = b"\x00\x01\x00\x00\x00\x05\x01\x04\x02\xff\xff"
  assert_eq(request.decode(valid), [65535])
  for length in 0..<valid.length() {
    try request.decode(valid[:length].to_owned()) catch {
      _ => ()
    } noraise {
      _ => fail("truncated response accepted")
    }
  }
  for index in 0..<9 {
    let bytes = valid.to_array()
    bytes[index] = (bytes[index].to_int() ^ 127).to_byte()
    try request.decode(Bytes::from_array(bytes)) catch {
      _ => ()
    } noraise {
      _ => fail("corrupt header accepted")
    }
  }
  let field : @modbus.Field = {
    name: "f",
    offset: 0,
    kind: @modbus.F32,
    low_word_first: false,
  }
  for registers in [[0x7f80, 0], [0x7fc0, 0], [0xff80, 0]] {
    try @modbus.decode_field(field, registers) catch {
      _ => ()
    } noraise {
      _ => fail("non-finite register float accepted")
    }
  }
  assert_eq(
    @modbus.decode_field({ ..field, low_word_first: true, }, [0, 0x3f80]),
    1.0,
  )
}
