///|
async test "dual protocol normalize validate route and append JSON Lines" {
  let dir = @fs.tmpdir(prefix="moonedge-")
  defer (@fs.rmdir(dir[:], recursive=true) catch { _ => () })
  let path = dir + "/events.jsonl"
  let (report, events) = @demo.run(
    "multi",
    print_events=false,
    output_path=path,
  )
  assert_eq(report.processed, 6L)
  assert_eq(report.routes["jsonl"].delivered, 6L)
  assert_eq(events.filter(e => e.source == @model.Mqtt).length(), 3)
  assert_eq(events.filter(e => e.source == @model.ModbusTcp).length(), 3)
  assert_true(
    events.all(e => e.quality == @model.Good && e.values.contains("temperature")),
  )
  let data = @fs.read_file(path[:]).text()
  let lines = data.split("\n").filter(line => !line.is_empty()).collect()
  assert_eq(lines.length(), 6)
  for line in lines {
    ignore(@json.parse(line))
  }
}
