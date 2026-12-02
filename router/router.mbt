///|
pub(all) struct Stats {
  mut matched : Int64
  mut delivered : Int64
  mut failed : Int64
  mut retried : Int64
  mut dropped : Int64
}

///|
pub struct Route {
  name : String
  predicate : @rules.Predicate
  destination : &@sink.Sink
  queue : @buffer.Queue[@model.Event]
  retry : @buffer.Retry
  timeout_ms : Int32
  wake : @async.CondVar
  counters : Stats
  mut closing : Bool
  mut started : Bool
}

///|
pub fn Route::new(
  name : String,
  destination : &@sink.Sink,
  predicate~ : @rules.Predicate = @rules.Always,
  capacity~ : Int32 = 256,
  overflow~ : @buffer.Overflow = @buffer.RejectNewest,
  retry~ : @buffer.Retry = { max_retries: 3, initial_ms: 50, maximum_ms: 1000, },
  timeout_ms~ : Int32 = 3000,
) -> Route raise {
  retry.validate()
  if name.is_empty() || timeout_ms < 1 || timeout_ms > 60000 {
    raise @model.Configuration("invalid route")
  }
  {
    name,
    destination,
    predicate,
    queue: @buffer.Queue::new(capacity, policy=overflow),
    retry,
    timeout_ms,
    wake: @async.CondVar::Cond(),
    closing: false,
    started: false,
    counters: {
      matched: 0L,
      delivered: 0L,
      failed: 0L,
      retried: 0L,
      dropped: 0L,
    },
  }
}

///|
pub fn Route::name(self : Route) -> String {
  self.name
}

///|
pub fn Route::stats(self : Route) -> Stats {
  { ..self.counters, }
}

///|
pub fn Route::pending(self : Route) -> Int32 {
  self.queue.length()
}

///|
pub fn Route::offer(self : Route, event : @model.Event) -> Unit raise {
  if self.closing {
    raise @model.Closed
  }
  if !self.predicate.matches(event) {
    return
  }
  self.counters.matched += 1L
  match self.queue.offer(event.snapshot()) {
    @buffer.Accepted => ()
    _ => self.counters.dropped += 1L
  }
  self.wake.signal()
}

///|
pub fn Route::finish(self : Route) -> Unit {
  self.closing = true
  self.queue.close()
  self.wake.broadcast()
}

///|
/// Exactly one worker per route. Each output has its own queue and retry budget.
pub async fn Route::run(self : Route) -> Unit {
  if self.started {
    raise @model.Configuration("route worker already started")
  }
  self.started = true
  defer self.destination.close()
  defer {
    self.finish()
    while self.queue.pop() is Some(_) {
      ()
    }
    // Every matched event must have a terminal outcome, including the one
    // removed from the queue when cancellation interrupted a write or retry.
    self.counters.dropped = self.counters.matched -
      self.counters.delivered -
      self.counters.failed
  }
  for ;; {
    match self.queue.pop() {
      None => {
        if self.closing {
          break
        }
        self.wake.wait()
      }
      Some(event) =>
        for attempt = 0; ; attempt = attempt + 1 {
          let succeeded = try {
            @async.with_timeout(self.timeout_ms, () => {
              self.destination.write(event.snapshot())
            })
            true
          } catch {
            error => {
              if @async.is_being_cancelled() {
                raise error
              }
              false
            }
          }
          if succeeded {
            self.counters.delivered += 1L
            break
          }
          if attempt >= self.retry.max_retries {
            self.counters.failed += 1L
            break
          }
          self.counters.retried += 1L
          @async.sleep(self.retry.delay(attempt))
        }
    }
  }
}
