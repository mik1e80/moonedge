///|
struct Failing {
  mut calls : Int32
}

///|
impl @sink.Sink for Failing with fn write(self, _event) {
  self.calls += 1
  raise @model.Output("fixture failure")
}

///|
impl @sink.Sink for Failing with fn close(_self) {
  ()
}

///|
async test "failing route cannot block healthy sink and retry is bounded" {
  let good = @sink.Memory::new()
  let bad = Failing::{ calls: 0, }
  let retry : @buffer.Retry = { max_retries: 2, initial_ms: 1, maximum_ms: 2, }
  let healthy = @router.Route::new("good", good, retry~)
  let failing = @router.Route::new("bad", bad, retry~)
  let event = @model.Event::new("r", @model.Mock, 0L, {
    "v": @model.Number(1.0),
  })
  healthy.offer(event)
  failing.offer(event)
  healthy.finish()
  failing.finish()
  @async.with_task_group(group => {
    group.spawn_bg(() => healthy.run())
    failing.run()
  })
  assert_eq(good.snapshot().length(), 1)
  assert_eq(bad.calls, 3)
  assert_eq(failing.stats().failed, 1L)
  assert_eq(failing.stats().retried, 2L)
}
