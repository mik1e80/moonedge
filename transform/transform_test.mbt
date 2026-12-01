///|
test "mapping scaling missing and failed conversion" {
  let event = @model.Event::new("t", @model.Mock, 0L, {
    "raw": @model.Text("256"),
    "zero": @model.Number(0.0),
  })
  let mapping : @transform.Mapping = {
    from: "raw",
    to: "temperature",
    conversion: @transform.Numeric,
    scale: 0.1,
    offset: 0.0,
    unit: Some("C"),
  }
  let result = @transform.apply(event, [mapping], keep_unmapped=false)
  assert_true(result.values["temperature"] == @model.Number(25.6))
  assert_eq(result.units["temperature"], "C")
  assert_true(!event.values.contains("temperature"))
  let missing = @transform.apply(event, [{ ..mapping, from: "absent", }])
  assert_true(missing.values["temperature"] == @model.Missing)
  try @transform.numeric(@model.Text("NaN")) catch {
    _ => ()
  } noraise {
    _ => fail("NaN accepted")
  }
}
