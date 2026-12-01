///|
fn main raise {
  let input = @model.Event::new("bench", @model.Mock, 0L, {
    "raw": @model.Number(256.0),
  })
  let mapping : @transform.Mapping = {
    from: "raw",
    to: "temperature",
    conversion: @transform.Numeric,
    scale: 0.1,
    offset: 0.0,
    unit: Some("C"),
  }
  let constraint : @validation.Constraint = {
    field: "temperature",
    required: true,
    expected: @validation.Numeric,
    minimum: Some(-50.0),
    maximum: Some(150.0),
  }
  let rule = @rules.Compare("temperature", @rules.Greater, @model.Number(20.0))
  let queue : @buffer.Queue[@model.Event] = @buffer.Queue::new(256)
  let begin = @env.now()
  let mut checksum = 0.0
  for _ in 0..<100000 {
    let converted = @transform.apply(input, [mapping])
    let (validated, _) = @validation.validate(converted, [constraint])
    if rule.matches(validated) {
      ignore(queue.offer(validated))
      let event = queue.pop().unwrap()
      if event.values["temperature"] is @model.Number(n) {
        checksum += n
      }
    }
  }
  let elapsed = @env.now() - begin
  println(
    "{\"events\":100000,\"elapsed_ms\":\{elapsed},\"checksum\":\{checksum},\"queue_capacity\":256}",
  )
}
