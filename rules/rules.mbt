///|
pub(all) enum Comparison {
  Greater
  GreaterEqual
  Less
  LessEqual
  Equal
  NotEqual
}

///|
pub(all) enum Predicate {
  Always
  Exists(String)
  Compare(String, Comparison, @model.Value)
  QualityIs(@model.Quality)
  DeviceIs(String)
  SourceIs(@model.Source)
  All(Array[Predicate])
  Any(Array[Predicate])
  Not(Predicate)
}

///|
/// Missing operands do not satisfy comparisons, including NotEqual.
pub fn Predicate::matches(self : Predicate, event : @model.Event) -> Bool {
  match self {
    Always => true
    Exists(key) =>
      match event.values.get(key) {
        Some(@model.Missing) | None => false
        _ => true
      }
    Compare(key, op, expected) => {
      guard event.values.get(key) is Some(actual) else { return false }
      if actual is @model.Missing || expected is @model.Missing {
        return false
      }
      match (actual, expected) {
        (@model.Number(a), @model.Number(b)) => {
          if !@model.finite(a) || !@model.finite(b) {
            return false
          }
          match op {
            Greater => a > b
            GreaterEqual => a >= b
            Less => a < b
            LessEqual => a <= b
            Equal => a == b
            NotEqual => a != b
          }
        }
        (@model.Text(_), @model.Text(_)) | (@model.Flag(_), @model.Flag(_)) =>
          match op {
            Equal => actual == expected
            NotEqual => actual != expected
            _ => false
          }
        _ => false
      }
    }
    QualityIs(q) => event.quality == q
    DeviceIs(id) => event.device_id == id
    SourceIs(source) => event.source == source
    All(predicates) => predicates.all(p => p.matches(event))
    Any(predicates) => predicates.any(p => p.matches(event))
    Not(p) => !p.matches(event)
  }
}

///|
pub fn select(event : @model.Event, fields : Array[String]) -> @model.Event {
  let values : Map[String, @model.Value] = Map([])
  let units : Map[String, String] = Map([])
  for field in fields {
    if event.values.get(field) is Some(value) {
      values[field] = value
    }
    if event.units.get(field) is Some(unit) {
      units[field] = unit
    }
  }
  { ..event, values, units, }
}
