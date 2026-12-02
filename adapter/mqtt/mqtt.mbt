///|
pub struct Mqtt {
  device_id : String
  host : String
  port : Int32
  topic : String
  timeout_ms : Int32
  max_frame : Int32
  heartbeat_ms : Int32
  mut heartbeat_deadline : Int64
  opts : @mqttproto.ConnectPacket
  mut tcp : @socket.Tcp?
  mut core : @mqttcore.ClientCore?
  mut sequence : Int64
  pending : @buffer.Queue[Result[@model.Event, Unit]]
}

///|
pub fn Mqtt::new(
  id : String,
  host : String,
  port : Int32,
  topic : String,
  timeout_ms~ : Int32 = 3000,
  max_frame~ : Int32 = 65536,
  keep_alive_s~ : Int32 = 30,
  username? : String,
  password? : String,
) -> Mqtt raise {
  if id.is_empty() ||
    id.length() > 100 ||
    host.is_empty() ||
    port < 1 ||
    port > 65535 ||
    timeout_ms <= 0 ||
    max_frame < 32 ||
    max_frame > 65536 ||
    keep_alive_s < 1 ||
    keep_alive_s > 65535 ||
    !@mqttproto.is_valid_topic_filter(topic) {
    raise @model.Configuration("invalid MQTT settings")
  }
  if password is Some(_) && username is None {
    raise @model.Configuration("MQTT password needs username")
  }
  let mut opts = @mqttproto.ConnectPacket::new("moonedge-" + id)
    .with_keep_alive(keep_alive_s)
    .with_clean_session(true)
  if username is Some(user) {
    opts = opts.with_auth(user, @mqttproto.utf8_encode(password.unwrap_or("")))
  }
  {
    device_id: id,
    host,
    port,
    topic,
    timeout_ms,
    max_frame,
    heartbeat_ms: keep_alive_s * 1000 / 3,
    heartbeat_deadline: 0L,
    opts,
    tcp: None,
    core: None,
    sequence: 0L,
    pending: @buffer.Queue::new(64),
  }
}

///|
/// Read one bounded MQTT packet. Length is checked before allocating its body.
/// Timeout after any partial read requires connection close.
async fn packet(
  tcp : @socket.Tcp,
  timeout_ms : Int32,
  max_frame : Int32,
) -> Array[Int32] {
  @async.with_timeout(timeout_ms, () => {
    let header = tcp.read_exactly(1)
    read_after_header(tcp, header[0].to_int(), timeout_ms, max_frame)
  })
}

///|
async fn send(
  tcp : @socket.Tcp,
  bytes : Array[Int32],
  timeout_ms : Int32,
) -> Unit {
  if !bytes.is_empty() {
    @transport.write(
      tcp,
      Bytes::from_array(bytes.map(x => x.to_byte())),
      timeout_ms,
    )
  }
}

///|
fn check_events(events : Array[@mqttcore.CoreEvent]) -> Unit raise {
  for event in events {
    match event {
      @mqttcore.CoreEvent::MalformedFrame(_, _)
      | @mqttcore.CoreEvent::FramerError(_)
      | @mqttcore.CoreEvent::UnknownPacketType(_) =>
        raise @model.Protocol("invalid MQTT broker packet")
      _ => ()
    }
  }
}

///|
pub impl @adapter.Adapter for Mqtt with fn id(self) {
  self.device_id
}

///|
pub extend Mqtt with @adapter.Adapter::{id, connect, next, close}

///|
pub impl @adapter.Adapter for Mqtt with fn close(self) {
  if self.tcp is Some(tcp) {
    tcp.close()
  }
  self.tcp = None
  self.core = None
  while self.pending.pop() is Some(_) {
    ()
  }
}

///|
pub impl @adapter.Adapter for Mqtt with fn connect(self) {
  self.close()
  let tcp = @transport.connect(self.host, self.port, self.timeout_ms)
  self.tcp = Some(tcp)
  errdefer self.close()
  let core = @mqttcore.ClientCore::new_with_frame_limit(
    self.opts,
    self.max_frame,
  )
  send(tcp, core.start(), self.timeout_ms)
  let (events, _) = core.feed(packet(tcp, self.timeout_ms, self.max_frame))
  check_events(events)
  if !(core.state() is @mqttcore.CoreState::Connected) {
    raise @model.Protocol("MQTT connection rejected")
  }
  let subs = [@mqttproto.Subscription::new(self.topic, @mqttproto.qos0())]
  core.record_outbound_subscribe(1, subs)
  send(
    tcp,
    @mqttproto.encode_subscribe(@mqttproto.SubscribePacket::new(1, subs)),
    self.timeout_ms,
  )
  @async.with_timeout(self.timeout_ms, () => {
    for ;; {
      let (acks, outgoing) = core.feed(
        packet(tcp, self.timeout_ms, self.max_frame),
      )
      check_events(acks)
      send(tcp, outgoing, self.timeout_ms)
      for ack_event in acks {
        match ack_event {
          @mqttcore.CoreEvent::SubackReceived(ack) => {
            if ack.packet_id != 1 ||
              ack.codes().length() != 1 ||
              !(ack.codes()[0] is @mqttproto.SubAckCode::Success0) {
              raise @model.Protocol("MQTT subscription rejected or wrong QoS")
            }
            return
          }
          @mqttcore.CoreEvent::PublishReceived(p) =>
            if self.pending.offer(self.decode(p)) is @buffer.Rejected {
              raise @model.Protocol("MQTT pre-SUBACK buffer full")
            }
          _ => raise @model.Protocol("MQTT expected SUBACK")
        }
      }
    }
  })
  self.core = Some(core)
  self.heartbeat_deadline = @async.now() + self.heartbeat_ms.to_int64()
}

///|
pub impl @adapter.Adapter for Mqtt with fn next(self) {
  match self.read_next() {
    Ok(event) => Some(event)
    Err(_) => raise @adapter.RejectedReading
  }
}

///|
async fn Mqtt::read_next(self : Mqtt) -> Result[@model.Event, Unit] {
  guard self.tcp is Some(tcp) && self.core is Some(core) else {
    raise @model.Closed
  }
  errdefer self.close()
  if self.pending.pop() is Some(event) {
    return event
  }
  for ;; {
    // Inbound traffic does not reset an outbound keepalive deadline.
    let remaining = self.heartbeat_deadline - @async.now()
    let first = if remaining <= 0L {
      None
    } else {
      let wait_ms = remaining.min(self.heartbeat_ms.to_int64()).to_int()
      @async.with_timeout_opt(wait_ms, () => tcp.read_exactly(1))
    }
    guard first is Some(head) else {
      if core.pending_pings() > 0 {
        raise @model.Protocol("MQTT heartbeat timeout")
      }
      send(tcp, core.pingreq(), self.timeout_ms.min(self.heartbeat_ms))
      self.heartbeat_deadline = @async.now() +
        self.timeout_ms.min(self.heartbeat_ms).to_int64()
      continue
    }
    // Once a header arrives, an interrupted packet is fatal to the stream.
    let raw = read_after_header(
      tcp,
      head[0].to_int(),
      self.timeout_ms.min(self.heartbeat_ms),
      self.max_frame,
    )
    let awaiting_ping = core.pending_pings() > 0
    let (events, outgoing) = core.feed(raw)
    check_events(events)
    if awaiting_ping && core.pending_pings() == 0 {
      self.heartbeat_deadline = @async.now() + self.heartbeat_ms.to_int64()
    }
    for event in events {
      if event is @mqttcore.CoreEvent::PublishReceived(p) {
        let event = self.decode(p)
        send(tcp, outgoing, self.timeout_ms)
        return event
      }
    }
    send(tcp, outgoing, self.timeout_ms)
    // A heartbeat is progress but no data. next can be called again by runtime.
  }
}

///|
fn Mqtt::decode(
  self : Mqtt,
  p : @mqttproto.PublishPacket,
) -> Result[@model.Event, Unit] raise {
  if !(p.qos is @mqttproto.QoS::AtMostOnce) ||
    !@mqttproto.topic_matches(self.topic, p.topic) {
    raise @model.Protocol("unexpected MQTT topic or QoS")
  }
  let text = match @mqttproto.utf8_decode(p.payload, 0, p.payload.length()) {
    Ok(s) => s
    Err(_) => return Err(())
  }
  try {
    let event = @model.Event::new(
      self.device_id,
      @model.Mqtt,
      @async.now(),
      @model.decode_values(text),
      sequence=self.sequence + 1L,
    )
    self.sequence += 1L
    Ok(event)
  } catch {
    @model.InvalidInput(_) => Err(())
    error => raise error
  }
}

///|
async fn read_after_header(
  tcp : @socket.Tcp,
  head : Int32,
  timeout_ms : Int32,
  max_frame : Int32,
) -> Array[Int32] {
  @async.with_timeout(timeout_ms, () => {
    let bytes = [head]
    let mut length = 0
    let mut multiplier = 1
    for index in 0..<4 {
      let b = tcp.read_exactly(1)[0].to_int()
      bytes.push(b)
      length += (b & 127) * multiplier
      if length + bytes.length() > max_frame {
        raise @model.Protocol("MQTT frame limit")
      }
      if b < 128 {
        for byte in tcp.read_exactly(length) {
          bytes.push(byte.to_int())
        }
        return bytes
      }
      if index == 3 {
        raise @model.Protocol("MQTT malformed length")
      }
      multiplier *= 128
    }
    raise @model.Protocol("MQTT malformed packet")
  })
}
