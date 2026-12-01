///|
pub(all) struct Request {
  transaction : Int32
  unit : Int32
  function : Int32
  address : Int32
  count : Int32
}

///|
pub fn Request::validate(self : Request) -> Unit raise {
  if self.transaction < 0 ||
    self.transaction > 65535 ||
    self.unit < 0 ||
    self.unit > 255 ||
    (self.function != 3 && self.function != 4) ||
    self.address < 0 ||
    self.count < 1 ||
    self.count > 125 ||
    self.address > 65536 - self.count {
    raise @model.Configuration("invalid read-only Modbus request")
  }
}

///|
fn hi(n : Int32) -> Byte {
  ((n >> 8) & 255).to_byte()
}

///|
fn lo(n : Int32) -> Byte {
  (n & 255).to_byte()
}

///|
fn u16(data : Bytes, at : Int32) -> Int32 {
  data[at].to_int() * 256 + data[at + 1].to_int()
}

///|
pub fn Request::encode(self : Request) -> Bytes raise {
  self.validate()
  Bytes::from_array([
    hi(self.transaction),
    lo(self.transaction),
    0,
    0,
    0,
    6,
    lo(self.unit),
    lo(self.function),
    hi(self.address),
    lo(self.address),
    hi(self.count),
    lo(self.count),
  ])
}

///|
pub(all) suberror ModbusException {
  ModbusException(Int32)
}

///|
pub fn Request::decode(self : Request, frame : Bytes) -> Array[Int32] raise {
  self.validate()
  if frame.length() < 9 || frame.length() > 260 {
    raise @model.Protocol("Modbus response size")
  }
  if u16(frame, 0) != self.transaction ||
    u16(frame, 2) != 0 ||
    frame[6].to_int() != self.unit ||
    u16(frame, 4) != frame.length() - 6 {
    raise @model.Protocol("Modbus MBAP mismatch")
  }
  if frame[7].to_int() == (self.function | 128) {
    if frame.length() != 9 || frame[8] == 0 {
      raise @model.Protocol("invalid Modbus exception")
    }
    raise ModbusException(frame[8].to_int())
  }
  if frame[7].to_int() != self.function ||
    frame[8].to_int() != self.count * 2 ||
    frame.length() != 9 + self.count * 2 {
    raise @model.Protocol("Modbus function or byte count mismatch")
  }
  Array::makei(self.count, i => u16(frame, 9 + i * 2))
}
