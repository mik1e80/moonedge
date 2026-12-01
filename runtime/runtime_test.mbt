///|
struct Broken {}

///|
impl @adapter.Adapter for Broken with fn id(_self) {
  "broken"
}

///|
impl @adapter.Adapter for Broken with fn connect(_self) {
  raise @model.Protocol("fixture offline")
}

///|
impl @adapter.Adapter for Broken with fn next(_self) {
  None
}

///|
impl @adapter.Adapter for Broken with fn close(_self) {
  ()
}

///|
async test "offline device is isolated from healthy collector" {
  let memory = @sink.Memory::new()
  let route = @router.Route::new("out", memory)
  let processor = @runtime.Pipeline::new()
  let jobs : Array[@runtime.Job] = [
    { input: Broken::{ }, source: @model.Custom("broken"), processor, },
    {
      input: @adapter.Mock::new("healthy", count=3, interval_ms=1),
      source: @model.Mock,
      processor,
    },
  ]
  let report = @runtime.run(jobs, [route], duration_ms=3000, retry={
    max_retries: 1,
    initial_ms: 1,
    maximum_ms: 1,
  })
  assert_eq(report.processed, 3L)
  assert_eq(memory.snapshot().length(), 3)
  assert_eq(report.devices[0].errors, 2L)
  assert_true(report.devices[0].status == @adapter.Stopped)
}
