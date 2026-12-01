///|
priv struct Counter {
  mut sequence : Int64
}

///|
impl @sink.Sink for Counter with fn write(self, event) {
  if event.sequence != self.sequence + 1L ||
    event.values.get("temperature") != Some(@model.Number(256.0)) {
    raise @model.Output("unexpected event in soak run")
  }
  self.sequence = event.sequence
}

///|
impl @sink.Sink for Counter with fn close(_self) {
  ()
}

///|
// A fixture performs one continuous FC03 read stream until the client disconnects.
async fn serve(server : @socket.TcpServer) -> Unit {
  let (peer, _) = server.accept()
  defer peer.close()
  while peer.read_some(max_len=1) is Some(first) {
    let rest = peer.read_exactly(11)
    if rest[1:] != b"\x00\x00\x00\x06\x01\x03\x00\x00\x00\x01"[:] {
      raise @model.Protocol("unexpected request in soak run")
    }
    let response = Bytes::from_array([first[0], rest[0]]) +
      b"\x00\x00\x00\x05\x01\x03\x02\x01\x00"
    peer.write(response)
  }
}

///|
async fn main {
  let args = @env.args()
  let seconds = match args {
    [_] => 120
    [_, seconds] => @string.parse_int(seconds)
    _ => raise @model.Configuration("usage: soak [seconds]")
  }
  if seconds < 1 || seconds > 14400 {
    raise @model.Configuration(
      "soak duration must be between 1 and 14400 seconds",
    )
  }
  let duration_ms = seconds * 1000
  @async.with_timeout(duration_ms + 5000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      let peer = group.spawn(() => serve(server))
      let counter = Counter::{ sequence: 0L, }
      let route = @router.Route::new("counter", counter, capacity=32)
      let input = @modbus.Modbus::new(
        "soak",
        "127.0.0.1",
        server.addr.port(),
        { transaction: 1, unit: 1, function: 3, address: 0, count: 1, },
        [
          {
            name: "temperature",
            kind: @modbus.U16,
            offset: 0,
            low_word_first: false,
          },
        ],
        interval_ms=100,
      )
      let report = @runtime.run(
        [
          {
            input,
            source: @model.ModbusTcp,
            processor: @runtime.Pipeline::new(),
          },
        ],
        [route],
        duration_ms~,
      )
      // The test fixture must see EOF after the collector closes its socket.
      peer.wait()
      let stats = report.routes["counter"]
      if counter.sequence < seconds.to_int64() * 4L ||
        report.processed != counter.sequence ||
        stats.delivered != counter.sequence ||
        stats.failed != 0L ||
        stats.dropped != 0L ||
        stats.retried != 0L ||
        report.devices[0].errors != 0L {
        raise @model.Protocol("soak run did not meet its delivery assertions")
      }
      println(@diagnostics.report(report).stringify())
    })
  })
}
