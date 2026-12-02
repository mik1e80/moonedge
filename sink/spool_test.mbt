///|
async test "offline spool survives restart preserves order and rejects overflow" {
  let dir = @fs.tmpdir(prefix="moonedge-spool-")
  defer (@fs.rmdir(dir[:], recursive=true) catch { _ => () })
  let journal = dir + "/journal"
  let destination = dir + "/output/events.jsonl"
  let spool = @sink.Spool::new(
    journal,
    destination,
    max_records=2,
    record_bytes=4096,
  )
  let writer : &@sink.Sink = spool
  for sequence in [1L, 2L] {
    writer.write(
      @model.Event::new("fixture", @model.Mock, 0L, Map([]), sequence~),
    )
  }
  try
    writer.write(
      @model.Event::new("fixture", @model.Mock, 0L, Map([]), sequence=3L),
    )
  catch {
    _ => ()
  } noraise {
    _ => fail("offline spool exceeded capacity")
  }
  assert_false(@fs.exists(destination[:]))

  @fs.mkdir((dir + "/output")[:])
  let reopened = @sink.Spool::new(
    journal,
    destination,
    max_records=2,
    record_bytes=4096,
  )
  assert_eq(reopened.replay(), 2)
  assert_eq(reopened.replay(), 0)
  let expected = StringBuilder()
  for sequence in [1L, 2L] {
    expected.write_string(
      @model.Event::new("fixture", @model.Mock, 0L, Map([]), sequence~)
      .json()
      .stringify(),
    )
    expected.write_string("\n")
  }
  assert_eq(@fs.read_file(destination[:]).text(), expected.to_string())
}
