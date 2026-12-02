///|
pub fn Value::json(self : Value) -> Json {
  match self {
    Number(n) => if finite(n) { Json::number(n) } else { Json::null() }
    Text(s) => Json::string(s)
    Flag(b) => Json::boolean(b)
    Missing => Json::null()
  }
}

///|
pub fn Quality::name(self : Quality) -> String {
  match self {
    Good => "good"
    Invalid => "invalid"
    Stale => "stale"
    Uncertain => "uncertain"
  }
}

///|
pub fn Source::name(self : Source) -> String {
  match self {
    Mqtt => "mqtt"
    ModbusTcp => "modbus_tcp"
    ModbusRtu => "modbus_rtu"
    Coap => "coap"
    Mock => "mock"
    Custom(s) => s
  }
}

///|
/// Int64 values use decimal JSON strings to preserve precision across backends.
pub fn Event::json(self : Event) -> Json {
  let values : Map[String, Json] = Map([])
  for key, value in self.values {
    values[key] = value.json()
  }
  Json::object({
    "device_id": Json(self.device_id),
    "source": Json(self.source.name()),
    "observed_ms": Json(self.observed_ms),
    "received_ms": Json(self.received_ms),
    "values": Json::object(values),
    "units": Json(self.units),
    "quality": Json(self.quality.name()),
    "sequence": Json(self.sequence),
  })
}

///|
/// Flat JSON object payload. Nested/array values are rejected, null is Missing.
pub fn decode_values(
  payload : String,
  max_fields~ : Int32 = 256,
) -> Map[String, Value] raise {
  let parsed = @json.parse(payload[:], reject_duplicate_keys=true) catch {
    _ => raise InvalidInput("invalid JSON payload")
  }
  guard parsed is Object(fields) else {
    raise InvalidInput("payload must be an object")
  }
  if max_fields < 1 || fields.length() > max_fields {
    raise InvalidInput("too many fields")
  }
  let values : Map[String, Value] = Map([])
  for key, value in fields {
    values[key] = match value {
      Number(n, ..) =>
        if finite(n) {
          Number(n)
        } else {
          raise InvalidInput("non-finite number")
        }
      String(s) => Text(s)
      True => Flag(true)
      False => Flag(false)
      Null => Missing
      _ => raise InvalidInput("payload values must be scalar")
    }
  }
  values
}
