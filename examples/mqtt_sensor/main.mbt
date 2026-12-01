///|
async fn main {
  let (report, _) = @demo.run("mqtt")
  println(@diagnostics.report(report).stringify())
}
