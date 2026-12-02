///|
fn byte(value : Int32) -> Byte {
  value.to_byte()
}

///|
fn header(kind : Int32, code : Int32, id : Int32, token : Bytes) -> Bytes {
  Bytes::from_array([
    byte(64 | (kind << 4) | token.length()),
    byte(code),
    byte(id >> 8),
    byte(id & 255),
  ]) +
  token
}

///|
fn request(id : Int32, token : Bytes, segments : Array[Bytes]) -> Bytes {
  let options : Array[Byte] = []
  for i, segment in segments {
    let delta = if i == 0 { 11 } else { 0 }
    let size = segment.length()
    options.push(byte((delta << 4) | size.min(13)))
    if size >= 13 {
      options.push(byte(size - 13))
    }
    for value in segment {
      options.push(value)
    }
  }
  // Accept (17) after Uri-Path (11): application/json (50).
  options.push(byte(0x61))
  options.push(byte(50))
  header(0, 1, id, token) + Bytes::from_array(options)
}

///|
fn extended(packet : Bytes, at : Int32, nibble : Int32) -> (Int32, Int32) raise {
  match nibble {
    13 if at < packet.length() => (13 + packet[at].to_int(), at + 1)
    14 if at + 1 < packet.length() =>
      (269 + packet[at].to_int() * 256 + packet[at + 1].to_int(), at + 2)
    n if n <= 12 => (n, at)
    _ => raise @model.Protocol("invalid CoAP option extension")
  }
}

///|
fn payload(packet : Bytes, start : Int32) -> Bytes raise {
  let mut at = start
  let mut option = 0
  let mut format = None
  while at < packet.length() {
    let marker = packet[at].to_int()
    at += 1
    if marker == 255 {
      if at == packet.length() || format != Some(50) {
        raise @model.Protocol("CoAP response must contain a JSON payload")
      }
      return packet[at:].to_owned()
    }
    let (delta, after_delta) = extended(packet, at, marker >> 4)
    let (size, position) = extended(packet, after_delta, marker & 15)
    option += delta
    if option > 65535 || size > packet.length() - position {
      raise @model.Protocol("truncated or invalid CoAP option")
    }
    if option == 12 {
      if format is Some(_) || size > 2 {
        raise @model.Protocol("invalid CoAP Content-Format")
      }
      let mut value = 0
      for i in position..<(position + size) {
        value = value * 256 + packet[i].to_int()
      }
      format = Some(value)
    } else if (option & 1) != 0 {
      raise @model.Protocol("unsupported critical CoAP response option")
    }
    at = position + size
  }
  raise @model.Protocol("missing CoAP payload")
}
