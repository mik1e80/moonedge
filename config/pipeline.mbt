///|
fn scalar(value : Json) -> @model.Value raise {
  match value {
    String(s) => @model.Text(s)
    Number(n, ..) =>
      if @model.finite(n) {
        @model.Number(n)
      } else {
        raise @model.Configuration("invalid rule number")
      }
    True => @model.Flag(true)
    False => @model.Flag(false)
    Null => @model.Missing
    _ => raise @model.Configuration("rule literal must be scalar")
  }
}

///|
fn predicate(value : Json, depth~ : Int32 = 0) -> @rules.Predicate raise {
  if depth > 8 {
    raise @model.Configuration("rule nesting limit")
  }
  let fields = object(value, ["op", "field", "value", "rules"])
  let op = text(fields, "op", default="always")
  match op {
    "always" => @rules.Always
    "all" | "any" => {
      let rules = items(fields, "rules", 32).map(x => {
        predicate(x, depth=depth + 1)
      })
      if op == "all" {
        @rules.All(rules)
      } else {
        @rules.Any(rules)
      }
    }
    "not" => {
      let rules = items(fields, "rules", 1)
      if rules.length() != 1 {
        raise @model.Configuration("not requires one rule")
      }
      @rules.Not(predicate(rules[0], depth=depth + 1))
    }
    "exists" => @rules.Exists(text(fields, "field"))
    "device" => @rules.DeviceIs(text(fields, "value"))
    "quality" =>
      @rules.QualityIs(
        match text(fields, "value") {
          "good" => @model.Good
          "invalid" => @model.Invalid
          "stale" => @model.Stale
          "uncertain" => @model.Uncertain
          _ => raise @model.Configuration("invalid quality")
        },
      )
    "gt" | "ge" | "lt" | "le" | "eq" | "ne" => {
      let comparison = match op {
        "gt" => @rules.Greater
        "ge" => @rules.GreaterEqual
        "lt" => @rules.Less
        "le" => @rules.LessEqual
        "eq" => @rules.Equal
        _ => @rules.NotEqual
      }
      let value = fields.get("value").unwrap_or(Json::null())
      @rules.Compare(text(fields, "field"), comparison, scalar(value))
    }
    _ => raise @model.Configuration("unknown rule operation")
  }
}

///|
fn pipeline(value : Json?) -> @runtime.Pipeline raise {
  let fields = object(value.unwrap_or(Json::empty_object()), [
    "mappings", "constraints", "filter", "select", "reject_invalid", "max_age_ms",
  ])
  let mappings = items(fields, "mappings", 256).map(value => {
    let m = object(value, [
      "from", "to", "conversion", "scale", "offset", "unit",
    ])
    let conversion = match text(m, "conversion", default="numeric") {
      "numeric" => @transform.Numeric
      "integer" => @transform.Integer
      "string" => @transform.Stringify
      "boolean" => @transform.Boolean
      "identity" => @transform.Identity
      _ => raise @model.Configuration("invalid conversion")
    }
    let mapping : @transform.Mapping = {
      from: text(m, "from"),
      to: text(m, "to"),
      conversion,
      scale: real(m, "scale", 1.0),
      offset: real(m, "offset", 0.0),
      unit: if m.contains("unit") {
        Some(text(m, "unit"))
      } else {
        None
      },
    }
    mapping
  })
  let constraints = items(fields, "constraints", 256).map(value => {
    let c = object(value, ["field", "required", "type", "min", "max"])
    let expected = match text(c, "type", default="any") {
      "any" => @validation.Any
      "numeric" => @validation.Numeric
      "text" => @validation.Textual
      "boolean" => @validation.Boolean
      _ => raise @model.Configuration("invalid validation type")
    }
    let constraint : @validation.Constraint = {
      field: text(c, "field"),
      required: boolean(c, "required", false),
      expected,
      minimum: if c.contains("min") {
        Some(real(c, "min", 0.0))
      } else {
        None
      },
      maximum: if c.contains("max") {
        Some(real(c, "max", 0.0))
      } else {
        None
      },
    }
    constraint
  })
  // Exercise configuration-only validation at startup without network I/O.
  let sample = @model.Event::new("config", @model.Mock, 0L, Map([]))
  ignore(@transform.apply(sample, mappings))
  ignore(@validation.validate(sample, constraints))
  let filter = predicate(fields.get("filter").unwrap_or(Json::empty_object()))
  let selected = if fields.contains("select") {
    Some(
      items(fields, "select", 256).map(value => {
        match value {
          String(s) => s
          _ => raise @model.Configuration("select entries must be strings")
        }
      }),
    )
  } else {
    None
  }
  let max_age = if fields.contains("max_age_ms") {
    Some(integer(fields, "max_age_ms", 0, 0, 86400000).to_int64())
  } else {
    None
  }
  @runtime.Pipeline::new(
    mappings~,
    constraints~,
    filter~,
    fields?=selected,
    reject_invalid=boolean(fields, "reject_invalid", true),
    max_age_ms?=max_age,
  )
}
