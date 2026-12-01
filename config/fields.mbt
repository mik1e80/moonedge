///|
fn object(value : Json, allowed : Array[String]) -> Map[String, Json] raise {
  guard value is Object(fields) else {
    raise @model.Configuration("expected object")
  }
  for key, _ in fields {
    if !allowed.contains(key) {
      raise @model.Configuration("unknown configuration key")
    }
  }
  fields
}

///|
fn text(
  fields : Map[String, Json],
  key : String,
  default? : String,
) -> String raise {
  match fields.get(key) {
    Some(String(value)) => value
    None =>
      match default {
        Some(value) => value
        None => raise @model.Configuration("missing string field")
      }
    _ => raise @model.Configuration("expected string field")
  }
}

///|
fn integer(
  fields : Map[String, Json],
  key : String,
  default : Int32,
  minimum : Int32,
  maximum : Int32,
) -> Int32 raise {
  match fields.get(key) {
    None => default
    Some(Number(n, ..)) => {
      if !@model.finite(n) ||
        n.trunc() != n ||
        n < minimum.to_double() ||
        n > maximum.to_double() {
        raise @model.Configuration("integer outside configured limit")
      }
      n.to_int()
    }
    _ => raise @model.Configuration("expected integer field")
  }
}

///|
fn real(
  fields : Map[String, Json],
  key : String,
  default : Double,
) -> Double raise {
  match fields.get(key) {
    None => default
    Some(Number(n, ..)) =>
      if @model.finite(n) {
        n
      } else {
        raise @model.Configuration("non-finite configuration number")
      }
    _ => raise @model.Configuration("expected numeric field")
  }
}

///|
fn boolean(
  fields : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise {
  match fields.get(key) {
    None => default
    Some(True) => true
    Some(False) => false
    _ => raise @model.Configuration("expected boolean field")
  }
}

///|
fn items(
  fields : Map[String, Json],
  key : String,
  limit : Int32,
) -> Array[Json] raise {
  match fields.get(key) {
    None => []
    Some(Array(xs)) =>
      if xs.length() <= limit {
        xs
      } else {
        raise @model.Configuration("configuration array too large")
      }
    _ => raise @model.Configuration("expected array field")
  }
}

///|
fn identifier(value : String) -> Unit raise {
  if value.is_empty() ||
    value.length() > 100 ||
    !value
    .iter()
    .all(c => {
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_' ||
      c == '-' ||
      c == '.'
    }) {
    raise @model.Configuration("invalid identifier")
  }
}

///|
fn retry(value : Json?) -> @buffer.Retry raise {
  let fields = object(value.unwrap_or(Json::empty_object()), [
    "max_retries", "initial_ms", "maximum_ms",
  ])
  let policy : @buffer.Retry = {
    max_retries: integer(fields, "max_retries", 3, 0, 20),
    initial_ms: integer(fields, "initial_ms", 100, 1, 60000),
    maximum_ms: integer(fields, "maximum_ms", 2000, 1, 60000),
  }
  policy.validate()
  policy
}
