///|
test "zero missing timestamps and snapshot ownership" {
  let values = @model.decode_values("{\"zero\":0,\"missing\":null}")
  let event = @model.Event::new("sensor", @model.Mqtt, 1000L, values)
  values["zero"] = @model.Number(42.0)
  assert_true(event.values["zero"] == @model.Number(0.0))
  assert_true(event.values["missing"] == @model.Missing)
  assert_eq(event.observed_ms, None)
  assert_true(event.json().stringify().contains("\"received_ms\":\"1000\""))
}

///|
test "reject duplicate keys nested values and non finite input" {
  for payload in ["{\"a\":1,\"a\":2}", "{\"a\":[]}", "invalid", "{\"a\":1e999}"] {
    try @model.decode_values(payload) catch {
      _ => ()
    } noraise {
      _ => fail("accepted invalid payload")
    }
  }
  try
    @model.Event::new("x", @model.Mock, 0L, { "x": @model.Number(0.0 / 0.0) })
  catch {
    _ => ()
  } noraise {
    _ => fail("accepted NaN")
  }
}
