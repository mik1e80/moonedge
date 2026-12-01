///|
pub(open) trait Processor {
  fn process(Self, @model.Event) -> @model.Event? raise
}

///|
pub struct Pipeline {
  mappings : Array[@transform.Mapping]
  constraints : Array[@validation.Constraint]
  filter : @rules.Predicate
  fields : Array[String]?
  reject_invalid : Bool
  max_age_ms : Int64?
}

///|
pub fn Pipeline::new(
  mappings~ : Array[@transform.Mapping] = [],
  constraints~ : Array[@validation.Constraint] = [],
  filter~ : @rules.Predicate = @rules.Always,
  fields? : Array[String],
  reject_invalid~ : Bool = true,
  max_age_ms? : Int64,
) -> Pipeline {
  {
    mappings: mappings.copy(),
    constraints: constraints.copy(),
    filter,
    fields: fields.map(f => f.copy()),
    reject_invalid,
    max_age_ms,
  }
}

///|
pub impl Processor for Pipeline with fn process(self, event) {
  let transformed = @transform.apply(event, self.mappings)
  let (validated, _) = match self.max_age_ms {
    None => @validation.validate(transformed, self.constraints)
    Some(age) =>
      @validation.validate(
        transformed,
        self.constraints,
        now_ms=@async.now(),
        max_age_ms=age,
      )
  }
  if self.reject_invalid &&
    (validated.quality is @model.Invalid || validated.quality is @model.Stale) {
    return None
  }
  if !self.filter.matches(validated) {
    return None
  }
  Some(
    match self.fields {
      None => validated
      Some(fields) => @rules.select(validated, fields)
    },
  )
}
