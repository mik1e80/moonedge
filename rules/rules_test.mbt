///|
test "boolean composition typed comparison and missing semantics" {
  let event = @model.Event::new("r", @model.Mock, 0L, {
    "t": @model.Number(31.0),
    "status": @model.Text("online"),
  })
  let rule = @rules.All([
    @rules.Compare("t", @rules.Greater, @model.Number(30.0)),
    @rules.Compare("status", @rules.Equal, @model.Text("online")),
  ])
  assert_true(rule.matches(event))
  assert_true(
    !@rules.Compare("missing", @rules.NotEqual, @model.Number(0.0)).matches(
      event,
    ),
  )
  assert_eq(@rules.select(event, ["t"]).values.length(), 1)
}
