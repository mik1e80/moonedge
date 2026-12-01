///|
pub(all) enum Conversion {
  Numeric
  Integer
  Stringify
  Boolean
  Identity
}

///|
pub(all) struct Mapping {
  from : String
  to : String
  conversion : Conversion
  scale : Double
  offset : Double
  unit : String?
}

///|
pub fn numeric(value : @model.Value) -> Double raise {
  let n = match value {
    @model.Number(n) => n
    @model.Text(s) =>
      @string.parse_double(s) catch {
        _ => raise @model.InvalidInput("not numeric")
      }
    _ => raise @model.InvalidInput("not numeric")
  }
  if !@model.finite(n) {
    raise @model.InvalidInput("non-finite conversion")
  }
  n
}

///|
pub fn apply(
  event : @model.Event,
  mappings : Array[Mapping],
  keep_unmapped~ : Bool = true,
) -> @model.Event raise {
  let values = if keep_unmapped { event.values.copy() } else { Map([]) }
  let units = if keep_unmapped { event.units.copy() } else { Map([]) }
  let destinations : Map[String, Bool] = Map([])
  for mapping in mappings {
    if mapping.from.is_empty() ||
      mapping.to.is_empty() ||
      destinations.contains(mapping.to) ||
      !@model.finite(mapping.scale) ||
      !@model.finite(mapping.offset) {
      raise @model.Configuration("invalid or duplicate transform mapping")
    }
    destinations[mapping.to] = true
    let value = event.values.get(mapping.from).unwrap_or(@model.Missing)
    values[mapping.to] = if value is @model.Missing {
      @model.Missing
    } else {
      match mapping.conversion {
        Numeric | Integer => {
          let n = numeric(value) * mapping.scale + mapping.offset
          if !@model.finite(n) {
            raise @model.InvalidInput("conversion overflow")
          }
          @model.Number(
            if mapping.conversion is Integer {
              n.trunc()
            } else {
              n
            },
          )
        }
        Stringify =>
          @model.Text(
            match value {
              @model.Number(n) => n.to_string()
              @model.Text(s) => s
              @model.Flag(b) => b.to_string()
              @model.Missing => ""
            },
          )
        Boolean =>
          @model.Flag(
            match value {
              @model.Flag(b) => b
              @model.Text("true") => true
              @model.Text("false") => false
              @model.Number(0.0) => false
              @model.Number(1.0) => true
              _ => raise @model.InvalidInput("not a boolean")
            },
          )
        Identity => value
      }
    }
    if mapping.unit is Some(unit) {
      units[mapping.to] = unit
    }
  }
  { ..event, values, units, }
}
