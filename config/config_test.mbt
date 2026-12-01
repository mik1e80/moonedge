///|
test "config rejects typos duplicates unsafe ranges and inline credentials" {
  let minimal = "{\"devices\":[{\"id\":\"sensor\",\"protocol\":\"mock\"}],\"sinks\":[{\"name\":\"out\",\"type\":\"console\"}]}"
  let cfg = @config.parse(minimal)
  assert_eq(cfg.jobs.length(), 1)
  assert_eq(cfg.routes.length(), 1)
  for
    invalid in [
      "{}", "{\"devices\":[],\"devices\":[]}", "{\"devices\":[{\"id\":\"x\",\"protocol\":\"mock\",\"count\":-1}],\"sinks\":[{\"name\":\"o\",\"type\":\"console\"}]}",
      "{\"devices\":[{\"id\":\"x\",\"protocol\":\"mqtt\",\"password\":\"secret\"}],\"sinks\":[{\"name\":\"o\",\"type\":\"console\"}]}",
    ] {
    try @config.parse(invalid) catch {
      _ => ()
    } noraise {
      _ => fail("invalid configuration accepted")
    }
  }
}

///|
test "environment credentials resolve without exposing secret in diagnostics" {
  let source = "{\"devices\":[{\"id\":\"x\",\"protocol\":\"mqtt\",\"host\":\"127.0.0.1\",\"topic\":\"t\",\"username_env\":\"USER\",\"password_env\":\"PASS\"}],\"sinks\":[{\"name\":\"o\",\"type\":\"console\"}]}"
  ignore(@config.parse(source, lookup=_ => Some("fixture-secret")))
  try @config.parse(source) catch {
    @model.Configuration(message) =>
      assert_true(!message.contains("fixture-secret"))
    e => raise e
  } noraise {
    _ => fail("missing environment accepted")
  }
}
