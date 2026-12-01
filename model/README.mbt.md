# Event model

All adapters share this model. Missing differs from numeric zero. Int64 timestamps
and sequence counters serialize as decimal strings; timestamps are Unix epoch ms.

```mbt check
///|
test "create event without inventing a device timestamp" {
  let event = @model.Event::new("sensor", @model.Mock, 1000L, {
    "temperature": @model.Number(0.0),
    "humidity": @model.Missing,
  })
  assert_eq(event.observed_ms, None)
  assert_true(event.values["temperature"] == @model.Number(0.0))
}
```
