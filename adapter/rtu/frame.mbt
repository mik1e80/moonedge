///|
fn crc16(data : BytesView) -> Int32 {
  let mut crc = 65535
  for value in data {
    crc = crc ^ value.to_int()
    for _ in 0..<8 {
      let shifted = crc >> 1
      crc = if (crc & 1) == 1 { shifted ^ 0xa001 } else { shifted }
    }
  }
  crc
}

///|
fn validate(request : @modbus.Request) -> Unit raise {
  request.validate()
  if request.unit < 1 || request.unit > 247 {
    raise @model.Configuration("Modbus RTU requires unit address 1..247")
  }
}

///|
/// Encode only unicast FC03/04 reads. The TCP transaction field is unused.
///
/// ```mbt check
/// test {
///   let request : @modbus.Request = {
///     transaction: 0,
///     unit: 1,
///     function: 3,
///     address: 0,
///     count: 1,
///   }
///   assert_eq(@rtu.encode(request), b"\x01\x03\x00\x00\x00\x01\x84\x0a")
/// }
/// ```
pub fn encode(request : @modbus.Request) -> Bytes raise {
  validate(request)
  // The unit and read PDU have the same encoding as Modbus TCP.
  let pdu = request.encode()[6:].to_owned()
  let crc = crc16(pdu[:])
  pdu + Bytes::from_array([(crc & 255).to_byte(), (crc >> 8).to_byte()])
}

///|
/// Validate the RTU CRC before interpreting the register or exception response.
pub fn decode(request : @modbus.Request, frame : Bytes) -> Array[Int32] raise {
  validate(request)
  if frame.length() < 5 || frame.length() > 255 {
    raise @model.Protocol("invalid Modbus RTU frame size")
  }
  let size = frame.length() - 2
  let wire_crc = frame[size].to_int() | (frame[size + 1].to_int() << 8)
  if wire_crc != crc16(frame[:size]) {
    raise @model.Protocol("Modbus RTU CRC mismatch")
  }
  // Reuse MBAP-independent validation through the existing read codec.
  let mbap = request.encode()[:4].to_owned() +
    Bytes::from_array([0, size.to_byte()])
  request.decode(mbap + frame[:size].to_owned())
}
