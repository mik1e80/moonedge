///|
extern "c" fn pty_open() -> Int32 = "moonedge_fixture_pty_open"

///|
extern "c" fn pty_port(master : Int32) -> Bytes = "moonedge_fixture_pty_port"

///|
#borrow(output)
extern "c" fn pty_read(
  master : Int32,
  output : FixedArray[Byte],
  size : Int32,
) -> Int32 = "moonedge_fixture_pty_read"

///|
#borrow(data)
extern "c" fn pty_write(master : Int32, data : Bytes, size : Int32) -> Int32 = "moonedge_fixture_pty_write"

///|
extern "c" fn pty_close(master : Int32) -> Unit = "moonedge_fixture_pty_close"

///|
async fn read_request(master : Int32) -> Bytes {
  let all : Array[Byte] = []
  let scratch = FixedArray::make(8, b'\x00')
  while all.length() < 8 {
    let n = pty_read(master, scratch, 8 - all.length())
    assert_true(n >= 0)
    for i in 0..<n {
      all.push(scratch[i])
    }
    if n == 0 {
      @async.sleep(2)
    }
  }
  Bytes::from_array(all)
}

///|
async test "Linux serial RTU reaches the configured pipeline and closes on a partial reply" {
  if !(@async.platform is Linux) {
    return
  }
  @async.with_timeout(5000, () => {
    let master = pty_open()
    assert_true(master >= 0)
    defer pty_close(master)
    let port = @utf8.decode(pty_port(master)[:])
    let folder = @fs.tmpdir(prefix="moonedge-rtu-")
    defer (@fs.rmdir(folder[:], recursive=true) catch { _ => () })
    let path = folder + "/serial.jsonl"
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        assert_eq(read_request(master), b"\x01\x03\x00\x00\x00\x01\x84\x0a")
        let reply = b"\x01\x03\x02\x00\x2a\x39\x9b"
        assert_eq(pty_write(master, reply, reply.length()), reply.length())
        assert_eq(read_request(master), b"\x01\x03\x00\x00\x00\x01\x84\x0a")
        assert_eq(pty_write(master, b"\x01\x03\x02", 3), 3)
      })
      let valid = Json::object({
        "id": Json("meter"),
        "protocol": Json("modbus_rtu"),
        "serial_port": Json(port),
        "baud": Json(19200),
        "parity": Json("none"),
        "timeout_ms": Json(250),
        "interval_ms": Json(5),
        "fields": @json.parse("[{\"name\":\"r\",\"offset\":0}]"),
        "pipeline": @json.parse(
          "{\"mappings\":[{\"from\":\"r\",\"to\":\"temperature\",\"scale\":0.5}]}",
        ),
      })
      let sinks = Json::array([
        Json::object({
          "name": Json("rtu"),
          "type": Json("jsonl"),
          "path": Json(path),
        }),
      ])
      let cfg = @config.parse(
        Json::object({ "devices": Json::array([valid]), "sinks": sinks }).stringify(),
      )
      let report = @runtime.run(cfg.jobs, cfg.routes, duration_ms=3000, retry={
        max_retries: 0,
        initial_ms: 1,
        maximum_ms: 1,
      })
      assert_eq(report.devices[0].received, 1L)
      assert_eq(report.devices[0].errors, 1L)
      assert_eq(report.routes["rtu"].delivered, 1L)
      cfg.jobs[0].input.connect()
      cfg.jobs[0].input.close()
      let content = @fs.read_file(path[:]).text()
      assert_true(
        @json.parse(content[:])
        is {
          "source": String("modbus_rtu"),
          "values": { "temperature": Number(21.0, ..), .. },
          ..
        },
      )
    })
  })
}
