///|
async test "configured CoAP readings use the normal pipeline and JSON Lines sink" {
  @async.with_timeout(4000, () => {
    let peer = @socket.UdpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer peer.close()
    let folder = @fs.tmpdir(prefix="moonedge-coap-")
    defer (@fs.rmdir(folder[:], recursive=true) catch { _ => () })
    let path = folder + "/coap.jsonl"
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let buffer = FixedArray::make(1152, b'\x00')
        let (len, source) = peer.recvfrom(buffer)
        assert_true(len > 12)
        let correlation = Bytes::from_array(
          Array::makei(10, i => buffer[i + 2]),
        )
        ignore(
          peer.sendto(
            b"\x68\x45" + correlation + b"\xc1\x32\xff{\"t\":42}",
            source,
          ),
        )
      })
      let config = @config.parse(
        Json::object({
          "devices": Json::array([
            Json::object({
              "id": Json("coap-fixture"),
              "protocol": Json("coap"),
              "host": Json("127.0.0.1"),
              "port": Json(peer.addr.port()),
              "path": Json("/t"),
              "pipeline": @json.parse(
                "{\"mappings\":[{\"from\":\"t\",\"to\":\"temperature\",\"scale\":0.5}]}",
              ),
            }),
          ]),
          "sinks": Json::array([
            Json::object({
              "name": Json("coap"),
              "type": Json("jsonl"),
              "path": Json(path),
            }),
          ]),
        }).stringify(),
      )
      let report = @runtime.run(
        config.jobs,
        config.routes,
        duration_ms=2000,
        max_events_per_device=1,
      )
      assert_eq(report.routes["coap"].delivered, 1L)
      let data = @fs.read_file(path[:]).text()
      assert_true(
        @json.parse(data[:])
        is {
          "source": String("coap"),
          "values": { "temperature": Number(21.0, ..), .. },
          ..
        },
      )
    })
  })
}
