///|
pub suberror TransportError {
  InvalidLimit
  Closed
} derive(Debug)

///|
/// Every connect/read/write has a deadline. A timed-out transaction must close
/// its connection because partial frames cannot safely be reused.
pub async fn connect(
  host : String,
  port : Int32,
  timeout_ms : Int32,
) -> @socket.Tcp {
  if port < 1 || port > 65535 || timeout_ms <= 0 {
    raise InvalidLimit
  }
  @async.with_timeout(timeout_ms, () => {
    @socket.Tcp::connect_to_host(host[:], port~)
  })
}

///|
pub async fn read_exactly(
  tcp : @socket.Tcp,
  size : Int32,
  timeout_ms : Int32,
) -> Bytes {
  if size < 0 || size > 65536 || timeout_ms <= 0 {
    raise InvalidLimit
  }
  @async.with_timeout(timeout_ms, () => tcp.read_exactly(size))
}

///|
pub async fn write(tcp : @socket.Tcp, data : Bytes, timeout_ms : Int32) -> Unit {
  if timeout_ms <= 0 {
    raise InvalidLimit
  }
  @async.with_timeout(timeout_ms, () => tcp.write(data))
}
