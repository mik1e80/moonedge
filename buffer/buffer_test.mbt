///|
test "ring wrap overflow closure and bounded retry" {
  let queue : @buffer.Queue[Int32] = @buffer.Queue::new(
    2,
    policy=@buffer.DropOldest,
  )
  ignore(queue.offer(1))
  ignore(queue.offer(2))
  assert_true(queue.offer(3) is @buffer.Evicted)
  assert_eq(queue.pop(), Some(2))
  assert_eq(queue.pop(), Some(3))
  assert_eq(queue.pop(), None)
  assert_eq(queue.dropped(), 1L)
  queue.close()
  try queue.offer(4) catch {
    @model.Closed => ()
    e => raise e
  } noraise {
    _ => fail("closed queue accepted")
  }
  let retry : @buffer.Retry = {
    max_retries: 4,
    initial_ms: 10,
    maximum_ms: 25,
  }
  assert_eq(retry.delay(0), 10)
  assert_eq(retry.delay(2), 25)
  let reject : @buffer.Queue[Int32] = @buffer.Queue::new(1)
  ignore(reject.offer(1))
  assert_true(reject.offer(2) is @buffer.Rejected)
  assert_eq(reject.pop(), Some(1))
}
