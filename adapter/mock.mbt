///|
pub struct Mock {
  device_id : String
  count : Int32
  interval_ms : Int32
  mut position : Int32
  mut connected : Bool
}

///|
pub fn Mock::new(
  id : String,
  count~ : Int32 = 10,
  interval_ms~ : Int32 = 10,
) -> Mock raise {
  if id.is_empty() || count < 0 || interval_ms < 0 {
    raise @model.Configuration("invalid mock settings")
  }
  { device_id: id, count, interval_ms, position: 0, connected: false, }
}

///|
pub impl Adapter for Mock with fn id(self) {
  self.device_id
}

///|
pub impl Adapter for Mock with fn connect(self) {
  self.connected = true
}

///|
pub impl Adapter for Mock with fn next(self) {
  if !self.connected {
    raise @model.Closed
  }
  if self.position >= self.count {
    return None
  }
  @async.sleep(self.interval_ms)
  self.position += 1
  Some(
    @model.Event::new(
      self.device_id,
      @model.Mock,
      @async.now(),
      { "temperature": @model.Number(20.0 + self.position.to_double()) },
      sequence=self.position.to_int64(),
    ),
  )
}

///|
pub impl Adapter for Mock with fn close(self) {
  self.connected = false
}
