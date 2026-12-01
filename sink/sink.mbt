///|
/// Implementations must cooperate with cancellation and release resources.
/// A failed write may have side effects; retry can duplicate data.
pub(open) trait Sink {
  async fn write(Self, @model.Event) -> Unit
  fn close(Self) -> Unit
}

///|
pub struct Console {}

///|
pub fn Console::new() -> Console {
  Console::{ }
}

///|
pub impl Sink for Console with fn write(_self, event) {
  @stdio.stdout.write(event.json().stringify() + "\n")
}

///|
pub impl Sink for Console with fn close(_self) {
  ()
}

///|
pub struct JsonLines {
  path : String
}

///|
pub fn JsonLines::new(path : String) -> JsonLines raise {
  if path.is_empty() || path.contains("\n") || path.contains("\u0000") {
    raise @model.Configuration("invalid output path")
  }
  { path, }
}

///|
pub impl Sink for JsonLines with fn write(self, event) {
  @fs.write_file(
    self.path[:],
    event.json().stringify() + "\n",
    append=true,
    create_mode=@fs.OpenOrCreate,
  )
}

///|
pub impl Sink for JsonLines with fn close(_self) {
  ()
}

///|
pub struct Memory {
  events : Array[@model.Event]
  capacity : Int32
}

///|
pub fn Memory::new(capacity~ : Int32 = 1024) -> Memory raise {
  if capacity < 1 || capacity > 65536 {
    raise @model.Configuration("invalid memory sink limit")
  }
  { events: [], capacity, }
}

///|
pub fn Memory::snapshot(self : Memory) -> Array[@model.Event] {
  self.events.map(e => e.snapshot())
}

///|
pub impl Sink for Memory with fn write(self, event) {
  if self.events.length() >= self.capacity {
    raise @model.Output("memory sink full")
  }
  self.events.push(event.snapshot())
}

///|
pub impl Sink for Memory with fn close(_self) {
  ()
}
