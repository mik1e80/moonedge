///|
pub struct Coap {
  device_id : String
  host : String
  port : Int32
  timeout_ms : Int32
  interval_ms : Int32
  segments : Array[Bytes]
  mut socket : @socket.UdpClient?
  mut sequence : Int64
  mut next_id : Int32
  mut polled : Bool
}

///|
/// Read one configured CoAP resource using GET over unicast UDP.
pub fn Coap::new(
  id : String,
  host : String,
  port : Int32,
  path : String,
  timeout_ms~ : Int32 = 3000,
  interval_ms~ : Int32 = 1000,
) -> Coap raise {
  if id.is_empty() ||
    id.length() > 128 ||
    host.is_empty() ||
    port < 1 ||
    port > 65535 ||
    timeout_ms < 1 ||
    timeout_ms > 60000 ||
    interval_ms < 5 ||
    interval_ms > 60000 ||
    !path.has_prefix("/") ||
    path.length() > 256 ||
    path.contains("?") ||
    path.contains("#") ||
    path.contains("%") ||
    path.contains("\u0000") {
    raise @model.Configuration("invalid CoAP endpoint or resource path")
  }
  let segments = path[1:]
    .split("/")
    .map(segment => @utf8.encode(segment))
    .collect()
  if segments.length() > 16 ||
    segments.any(segment => {
      segment.is_empty() ||
      segment.length() > 64 ||
      segment == b"." ||
      segment == b".."
    }) {
    raise @model.Configuration("invalid CoAP resource path segment")
  }
  {
    device_id: id,
    host,
    port,
    timeout_ms,
    interval_ms,
    segments,
    socket: None,
    sequence: 0L,
    next_id: 0,
    polled: false,
  }
}

///|
pub extend Coap with @adapter.Adapter::{id, connect, next, close}

///|
pub impl @adapter.Adapter for Coap with fn id(self) {
  self.device_id
}

///|
pub impl @adapter.Adapter for Coap with fn close(self) {
  if self.socket is Some(socket) {
    socket.close()
  }
  self.socket = None
}

///|
pub impl @adapter.Adapter for Coap with fn connect(self) {
  self.close()
  @async.with_timeout(self.timeout_ms, () => {
    let peer = @socket.Addr::resolve(self.host, port=self.port, protocol=OnlyV4)
    if peer.is_multicast() || peer.ip() == 0U || peer.ip() == 0xffffffffU {
      raise @model.Configuration("CoAP requires a unicast IPv4 peer")
    }
    guard @env.rand(2) is Some(seed) else {
      raise @model.Protocol("CoAP random source unavailable")
    }
    self.next_id = seed[0].to_int() * 256 + seed[1].to_int()
    self.socket = Some(@socket.UdpClient(peer))
  })
}

///|
async fn Coap::get(self : Coap) -> Bytes {
  guard self.socket is Some(socket) else { raise @model.Closed }
  errdefer self.close()
  if self.polled {
    @async.sleep(self.interval_ms)
  }
  self.polled = true
  guard @env.rand(8) is Some(token) else {
    raise @model.Protocol("CoAP random source unavailable")
  }
  let id = self.next_id
  self.next_id = (id + 1) & 65535
  @async.with_timeout(self.timeout_ms, () => {
    socket.send(request(id, token, self.segments))
    let buffer = FixedArray::make(1153, b'\x00')
    for ;; {
      let size = socket.recv(buffer)
      if size > 1152 {
        raise @model.Protocol("oversized CoAP response")
      }
      if size < 4 {
        continue
      }
      let flags = buffer[0].to_int()
      let kind = (flags >> 4) & 3
      let token_size = flags & 15
      let code = buffer[1].to_int()
      let response_id = buffer[2].to_int() * 256 + buffer[3].to_int()
      if flags >> 6 != 1 || token_size > 8 || size < 4 + token_size {
        continue
      }
      if kind == 3 && code == 0 && size == 4 && response_id == id {
        raise @model.Protocol("CoAP request reset by peer")
      }
      if token_size != token.length() ||
        (kind == 2 && response_id != id) ||
        kind == 3 {
        continue
      }
      let mut matches = true
      for i in 0..<token_size {
        if buffer[i + 4] != token[i] {
          matches = false
          break
        }
      }
      if !matches {
        continue
      }
      if kind == 0 {
        socket.send(header(2, 0, response_id, b""))
      }
      if code != 69 {
        raise @model.Protocol("expected CoAP 2.05 Content")
      }
      let packet = Bytes::from_array(Array::makei(size, i => buffer[i]))
      return payload(packet, 4 + token_size)
    }
  })
}

///|
pub impl @adapter.Adapter for Coap with fn next(self) {
  let packet = self.get()
  let values = @model.decode_values(@utf8.decode(packet[:])) catch {
    _ => raise @adapter.RejectedReading
  }
  let event = @model.Event::new(
    self.device_id,
    @model.Coap,
    @async.now(),
    values,
    sequence=self.sequence + 1L,
  ) catch {
    @model.InvalidInput(_) => raise @adapter.RejectedReading
    error => raise error
  }
  self.sequence += 1L
  Some(event)
}
