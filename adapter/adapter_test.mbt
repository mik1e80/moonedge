///|
async test "mock lifecycle and registry snapshots" {
  let registry = @adapter.Registry::new()
  registry.register("a", @model.Mock)
  try registry.register("a", @model.Mock) catch {
    _ => ()
  } noraise {
    _ => fail("duplicate device")
  }
  let input : &@adapter.Adapter = @adapter.Mock::new(
    "a",
    count=1,
    interval_ms=0,
  )
  input.connect()
  assert_true(input.next() is Some(_))
  assert_true(input.next() is None)
  registry.update("a", @adapter.Online, received=true)
  let copy = registry.get("a").unwrap()
  copy.received = 99L
  assert_eq(registry.get("a").unwrap().received, 1L)
  input.close()
  try input.next() catch {
    @model.Closed => ()
    e => raise e
  } noraise {
    _ => fail("closed adapter read")
  }
}
