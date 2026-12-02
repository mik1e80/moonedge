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

///|
struct BlockedOutput {
  mut writes : Int32
  mut closed : Bool
}

///|
impl @sink.Sink for BlockedOutput with fn write(self, _event) {
  self.writes += 1
  @async.sleep(30000)
}

///|
impl @sink.Sink for BlockedOutput with fn close(self) {
  self.closed = true
}

///|
async test "drain deadline counts interrupted and queued deliveries" {
  @async.with_timeout(2000, () => {
    let blocked = BlockedOutput::{ writes: 0, closed: false, }
    let memory = @sink.Memory::new()
    let slow = @router.Route::new("slow", blocked, timeout_ms=30000)
    let fast = @router.Route::new("fast", memory)
    let report = @runtime.run(
      [
        {
          input: @adapter.Mock::new("device", count=3, interval_ms=1),
          source: @model.Mock,
          processor: @runtime.Pipeline::new(),
        },
      ],
      [slow, fast],
      duration_ms=1000,
      drain_timeout_ms=50,
    )
    assert_eq(blocked.writes, 1)
    assert_true(blocked.closed)
    assert_eq(slow.pending(), 0)
    assert_eq(report.routes["slow"].dropped, 3L)
    assert_eq(report.routes["slow"].failed, 0L)
    assert_eq(report.routes["slow"].retried, 0L)
    assert_eq(report.routes["fast"].delivered, 3L)
  })
}
