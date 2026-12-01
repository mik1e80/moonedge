///|
async fn main {
  let (report, _) = @demo.run("multi")
  println(@diagnostics.report(report).stringify())
}
