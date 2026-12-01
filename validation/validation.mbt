///|
pub(all) enum Expected {
  Any
  Numeric
  Textual
  Boolean
}

///|
pub(all) struct Constraint {
  field : String
  required : Bool
  expected : Expected
  minimum : Double?
  maximum : Double?
}

///|
pub(all) struct Issue {
  field : String
  reason : String
}

///|
pub fn validate(
  event : @model.Event,
  constraints : Array[Constraint],
  now_ms? : Int64,
  max_age_ms? : Int64,
) -> (@model.Event, Array[Issue]) raise {
  let issues : Array[Issue] = []
  for constraint in constraints {
    if constraint.field.is_empty() {
      raise @model.Configuration("empty validation field")
    }
    if constraint.minimum is Some(min) && !@model.finite(min) {
      raise @model.Configuration("invalid range")
    }
    if constraint.maximum is Some(max) && !@model.finite(max) {
      raise @model.Configuration("invalid range")
    }
    if constraint.minimum is Some(min) &&
      constraint.maximum is Some(max) &&
      min > max {
      raise @model.Configuration("reversed range")
    }
    let value = event.values.get(constraint.field).unwrap_or(@model.Missing)
    let reason = match value {
      @model.Missing => if constraint.required { Some("missing") } else { None }
      @model.Number(n) =>
        if !@model.finite(n) {
          Some("non-finite")
        } else if !(constraint.expected is Any || constraint.expected is Numeric) {
          Some("type")
        } else if (constraint.minimum is Some(min) && n < min) ||
          (constraint.maximum is Some(max) && n > max) {
          Some("range")
        } else {
          None
        }
      @model.Text(_) =>
        if constraint.expected is Any || constraint.expected is Textual {
          None
        } else {
          Some("type")
        }
      @model.Flag(_) =>
        if constraint.expected is Any || constraint.expected is Boolean {
          None
        } else {
          Some("type")
        }
    }
    if reason is Some(reason) {
      issues.push({ field: constraint.field, reason, })
    }
  }
  // Defend against externally constructed public events, even without constraints.
  for field, value in event.values {
    if value is @model.Number(n) && !@model.finite(n) {
      issues.push({ field, reason: "non-finite", })
    }
  }
  let mut quality = event.quality
  if !issues.is_empty() {
    quality = @model.Invalid
  }
  if max_age_ms is Some(age) {
    guard now_ms is Some(now) else {
      raise @model.Configuration("freshness requires clock")
    }
    if age < 0L {
      raise @model.Configuration("negative freshness limit")
    }
    let time = event.observed_ms.unwrap_or(event.received_ms)
    if time > now || (now >= time && now - time > age) {
      issues.push({ field: "timestamp", reason: "stale or future", })
      if !(quality is @model.Invalid) {
        quality = @model.Stale
      }
    }
  }
  (
    {
      ..event,
      quality,
      values: event.values.copy(),
      units: event.units.copy(),
    },
    issues,
  )
}
