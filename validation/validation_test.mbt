///|
test "validation distinguishes zero missing range and freshness" {
  let event = @model.Event::new("v", @model.Mock, 100L, {
    "t": @model.Number(0.0),
  })
  let constraint : @validation.Constraint = {
    field: "t",
    required: true,
    expected: @validation.Numeric,
    minimum: Some(0.0),
    maximum: Some(100.0),
  }
  let (valid, issues) = @validation.validate(event, [constraint])
  assert_true(valid.quality == @model.Good)
  assert_eq(issues.length(), 0)
  let (invalid, _) = @validation.validate(event, [
    { ..constraint, field: "absent", },
  ])
  assert_true(invalid.quality == @model.Invalid)
  let (stale, _) = @validation.validate(event, [], now_ms=200L, max_age_ms=10L)
  assert_true(stale.quality == @model.Stale)
}
