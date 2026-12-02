///|
#derive(Eq)
pub(all) enum Value {
  Number(Double)
  Text(String)
  Flag(Bool)
  Missing
}

///|
pub extend Value with Eq::{equal, not_equal}

///|
#derive(Eq)
pub(all) enum Quality {
  Good
  Invalid
  Stale
  Uncertain
}

///|
pub extend Quality with Eq::{equal, not_equal}

///|
#derive(Eq)
pub(all) enum Source {
  Mqtt
  ModbusTcp
  ModbusRtu
  Coap
  Mock
  Custom(String)
}

///|
pub extend Source with Eq::{equal, not_equal}

///|
/// Unix epoch milliseconds; observed_ms is device time when supplied,
/// received_ms is gateway time. Missing device time stays None.
pub(all) struct Event {
  device_id : String
  source : Source
  observed_ms : Int64?
  received_ms : Int64
  values : Map[String, Value]
  units : Map[String, String]
  quality : Quality
  sequence : Int64
}

///|
pub(all) suberror EdgeError {
  InvalidInput(String)
  Protocol(String)
  Configuration(String)
  Output(String)
  Closed
}

///|
pub fn finite(value : Double) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
pub fn Event::new(
  device_id : String,
  source : Source,
  received_ms : Int64,
  values : Map[String, Value],
  observed_ms? : Int64,
  sequence~ : Int64 = 0L,
) -> Event raise {
  if device_id.is_empty() ||
    device_id.length() > 128 ||
    received_ms < 0L ||
    sequence < 0L {
    raise InvalidInput("invalid event identity or timestamp")
  }
  if observed_ms is Some(t) && t < 0L {
    raise InvalidInput("negative observation time")
  }
  for key, value in values {
    if key.is_empty() || key.length() > 128 {
      raise InvalidInput("invalid field name")
    }
    if value is Number(n) && !finite(n) {
      raise InvalidInput("non-finite number")
    }
  }
  {
    device_id,
    source,
    received_ms,
    observed_ms,
    values: values.copy(),
    units: {},
    quality: Good,
    sequence,
  }
}

///|
pub fn Event::snapshot(self : Event) -> Event {
  { ..self, values: self.values.copy(), units: self.units.copy(), }
}
