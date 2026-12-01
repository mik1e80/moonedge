///|
pub(all) struct Retry {
  max_retries : Int32
  initial_ms : Int32
  maximum_ms : Int32
}

///|
pub fn Retry::validate(self : Retry) -> Unit raise {
  if self.max_retries < 0 ||
    self.max_retries > 20 ||
    self.initial_ms < 1 ||
    self.maximum_ms < self.initial_ms ||
    self.maximum_ms > 60000 {
    raise @model.Configuration("invalid retry budget")
  }
}

///|
/// retry_index starts at zero. Saturating growth avoids integer overflow.
pub fn Retry::delay(self : Retry, retry_index : Int32) -> Int32 raise {
  self.validate()
  if retry_index < 0 || retry_index >= self.max_retries {
    raise @model.InvalidInput("retry budget exhausted")
  }
  let mut delay = self.initial_ms
  for _ in 0..<retry_index {
    delay = if delay >= self.maximum_ms / 2 {
      self.maximum_ms
    } else {
      delay * 2
    }
  }
  delay
}
