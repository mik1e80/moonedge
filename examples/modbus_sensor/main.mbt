///|
async fn main {
  let (report, _) = @demo.run("modbus")
  println(@diagnostics.report(report).stringify())
}
