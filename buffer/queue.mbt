///|
pub(all) enum Overflow {
  RejectNewest
  DropOldest
}

///|
pub(all) enum Offer {
  Accepted
  Rejected
  Evicted
}

///|
/// Fixed allocation ring. Pop clears slots so consumed events can be reclaimed.
pub struct Queue[T] {
  slots : FixedArray[T?]
  policy : Overflow
  mut head : Int32
  mut size : Int32
  mut discarded : Int64
  mut closed : Bool
}

///|
pub fn[T] Queue::new(
  capacity : Int32,
  policy~ : Overflow = RejectNewest,
) -> Queue[T] raise {
  if capacity < 1 || capacity > 65536 {
    raise @model.Configuration("queue capacity outside 1..65536")
  }
  {
    slots: FixedArray::make(capacity, None),
    policy,
    head: 0,
    size: 0,
    discarded: 0L,
    closed: false,
  }
}

///|
pub fn[T] Queue::length(self : Queue[T]) -> Int32 {
  self.size
}

///|
pub fn[T] Queue::capacity(self : Queue[T]) -> Int32 {
  self.slots.length()
}

///|
pub fn[T] Queue::dropped(self : Queue[T]) -> Int64 {
  self.discarded
}

///|
pub fn[T] Queue::close(self : Queue[T]) -> Unit {
  self.closed = true
}

///|
pub fn[T] Queue::offer(self : Queue[T], value : T) -> Offer raise {
  if self.closed {
    raise @model.Closed
  }
  let mut result = Accepted
  if self.size == self.capacity() {
    self.discarded += 1L
    if self.policy is RejectNewest {
      return Rejected
    }
    self.slots[self.head] = None
    self.head = (self.head + 1) % self.capacity()
    self.size -= 1
    result = Evicted
  }
  self.slots[(self.head + self.size) % self.capacity()] = Some(value)
  self.size += 1
  result
}

///|
pub fn[T] Queue::pop(self : Queue[T]) -> T? {
  if self.size == 0 {
    return None
  }
  let value = self.slots[self.head]
  self.slots[self.head] = None
  self.head = (self.head + 1) % self.capacity()
  self.size -= 1
  value
}
