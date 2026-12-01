///|
async test "native TCP handles fragmented response and closure" {
  @async.with_timeout(3000, () => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let (peer, _) = server.accept()
        defer peer.close()
        assert_eq(peer.read_exactly(2), b"hi")
        peer.write(b"o")
        @async.sleep(5)
        peer.write(b"k")
      })
      let tcp = @transport.connect("127.0.0.1", server.addr.port(), 1000)
      defer tcp.close()
      @transport.write(tcp, b"hi", 1000)
      assert_eq(@transport.read_exactly(tcp, 2, 1000), b"ok")
    })
  })
}

///|
async test "TCP timeout cancels blocked reads" {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  defer server.close()
  let tcp = @transport.connect("127.0.0.1", server.addr.port(), 1000)
  defer tcp.close()
  let (peer, _) = server.accept()
  defer peer.close()
  try @transport.read_exactly(tcp, 1, 20) catch {
    @async.TimeoutError => ()
    e => raise e
  } noraise {
    _ => fail("expected deadline")
  }
}
