///|
/// One adapter owns one device connection. next yields one event or None when
/// exhausted. Raise RejectedReading for an unusable reading on a usable session.
/// Other read errors trigger close and reconnect.
pub(open) trait Adapter {
  fn id(Self) -> String
  async fn connect(Self) -> Unit
  async fn next(Self) -> @model.Event?
  fn close(Self) -> Unit
}

///|
pub(all) suberror ReadingError {
  RejectedReading
}

///|
#derive(Eq)
pub(all) enum Status {
  Registered
  Connecting
  Online
  Backoff
  Exhausted
  Stopped
}

///|
pub extend Status with Eq::{equal, not_equal}

///|
pub(all) struct Device {
  id : String
  protocol : @model.Source
  mut status : Status
  mut received : Int64
  mut errors : Int64
  mut rejected : Int64
}

///|
pub struct Registry {
  devices : Map[String, Device]
}

///|
pub fn Registry::new() -> Registry {
  { devices: Map([]), }
}

///|
pub fn Registry::register(
  self : Registry,
  id : String,
  protocol : @model.Source,
) -> Unit raise {
  if id.is_empty() || id.length() > 128 || self.devices.contains(id) {
    raise @model.Configuration("invalid or duplicate device id")
  }
  self.devices[id] = {
    id,
    protocol,
    status: Registered,
    received: 0L,
    errors: 0L,
    rejected: 0L,
  }
}

///|
pub fn Registry::get(self : Registry, id : String) -> Device? {
  self.devices.get(id).map(d => { ..d, })
}

///|
pub fn Registry::update(
  self : Registry,
  id : String,
  status : Status,
  received~ : Bool = false,
  failed~ : Bool = false,
  rejected~ : Bool = false,
) -> Unit raise {
  guard self.devices.get(id) is Some(device) else {
    raise @model.Configuration("unknown device")
  }
  device.status = status
  if received {
    device.received += 1L
  }
  if failed {
    device.errors += 1L
  }
  if rejected {
    device.rejected += 1L
  }
}
