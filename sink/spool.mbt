///|
/// A disk-backed JSON Lines sink. Success means the event was accepted into
/// the spool. Replay appends in order and may repeat a partially committed write.
pub struct Spool {
  directory : String
  output : String
  max_records : Int32
  record_bytes : Int32
}

///|
pub fn Spool::new(
  directory : String,
  output : String,
  max_records~ : Int32 = 128,
  record_bytes~ : Int32 = 262144,
) -> Spool raise {
  ignore(JsonLines::new(directory))
  ignore(JsonLines::new(output))
  if directory == output ||
    max_records < 1 ||
    max_records > 4096 ||
    record_bytes < 1 ||
    record_bytes > 1048576 ||
    max_records.to_int64() * record_bytes.to_int64() > 67108864L {
    raise @model.Configuration("invalid spool limits or paths")
  }
  { directory, output, max_records, record_bytes, }
}

///|
async fn[T] Spool::with_lock(self : Spool, work : async () -> T) -> T {
  @fs.mkdir(self.directory[:], permission=0o700, allow_exist=true)
  let lock = @fs.open(
    (self.directory + "/lock")[:],
    mode=@fs.ReadWrite,
    permission=0o600,
    create_mode=@fs.OpenOrCreate,
  )
  defer lock.close()
  lock.lock(@fs.Exclusive)
  defer lock.unlock()
  work()
}

///|
async fn Spool::records(self : Spool) -> Array[String] {
  let directory = @fs.opendir(self.directory[:])
  defer directory.close()
  let records : Array[String] = []
  while directory.next() is Some(entry) {
    let name = entry.name
    if name == "lock" || name == "pending.tmp" {
      continue
    }
    // The dedicated directory contains only the records created by this sink.
    if !name.has_prefix("event-") ||
      name.length() != 21 ||
      !name.has_suffix(".jsonl") ||
      !name[6:15].iter().all(c => c >= '0' && c <= '9') {
      raise @model.Output("unexpected entry in spool directory")
    }
    if records.length() >= 4096 {
      raise @model.Output("spool record limit exceeded")
    }
    records.push(name)
  }
  records.sort()
  records
}

///|
async fn Spool::flush(self : Spool, records : Array[String]) -> Int32 {
  // In particular, do not allow configured output to append to its own journal.
  let directory = @fs.realpath(self.directory[:])
  let target = self.output.replace_all(old="\\", new="/")
  let mut cut = 0
  for i in 0..<target.length() {
    if target[i] == '/' {
      cut = i + 1
    }
  }
  let parent = if cut == 0 { "." } else { target[:cut].to_owned() }
  let destination = if @fs.exists(self.output[:]) {
    @fs.realpath(self.output[:])
  } else {
    @fs.realpath(parent[:]) + "/" + target[cut:].to_owned()
  }
  let prefix = directory.replace_all(old="\\", new="/") + "/"
  if destination
    .replace_all(old="\\", new="/")
    .to_lower()
    .has_prefix(prefix.to_lower()) {
    raise @model.Output("output cannot be inside its spool directory")
  }
  let output = @fs.open(
    self.output[:],
    mode=@fs.WriteOnly,
    append=true,
    create_mode=@fs.OpenOrCreate,
  )
  defer output.close()
  let mut delivered = 0
  for name in records {
    let path = self.directory + "/" + name
    if !(@fs.kind(path[:], follow_symlink=false) is @fs.Regular) {
      raise @model.Output("spool record is not a regular file")
    }
    let record = @fs.open(path[:], mode=@fs.ReadOnly)
    let bytes = {
      defer record.close()
      let length = record.size()
      if length < 2L || length > self.record_bytes.to_int64() {
        raise @model.Output("spool record size outside configured limit")
      }
      record.read_exactly(length.to_int())
    }
    if bytes[bytes.length() - 1] != b'\n' {
      raise @model.Output("incomplete spool record")
    }
    output.write(bytes)
    output.sync()
    @fs.remove(path[:])
    delivered += 1
  }
  delivered
}

///|
/// Flush records accepted by this spool, including from a previous process.
/// A failed output leaves the oldest undelivered record available for retry.
pub async fn Spool::replay(self : Spool) -> Int32 {
  self.with_lock(() => {
    let records = self.records()
    if records.is_empty() {
      0
    } else {
      self.flush(records)
    }
  })
}

///|
pub impl Sink for Spool with fn write(self, event) {
  let bytes = @utf8.encode(event.json().stringify() + "\n")
  if bytes.length() > self.record_bytes {
    raise @model.Output("reading exceeds spool record size")
  }
  self.with_lock(() => {
    let mut records = self.records()
    if records.length() >= self.max_records {
      ignore(self.flush(records))
      records = []
    }
    let next = if records.last() is Some(last) {
      @string.parse_int(last[6:15]) + 1
    } else {
      1
    }
    if next >= 1000000000 {
      raise @model.Output("spool sequence exhausted")
    }
    let digits = "000000000" + next.to_string()
    let name = "event-" + digits[digits.length() - 9:].to_owned() + ".jsonl"
    let pending = self.directory + "/pending.tmp"
    let path = self.directory + "/" + name
    let file = @fs.open(
      pending[:],
      mode=@fs.WriteOnly,
      permission=0o600,
      create_mode=@fs.CreateOrTruncate,
    )
    {
      defer file.close()
      file.write(bytes)
      file.sync()
    }
    @fs.rename(pending[:], path[:], replace=false)
    records.push(name)
    // The durable queue has accepted the event regardless of destination status.
    ignore(self.flush(records)) catch {
      error => if @async.is_being_cancelled() { raise error }
    }
  })
}

///|
pub impl Sink for Spool with fn close(_self) {
  ()
}
