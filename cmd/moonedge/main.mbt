///|
async fn main {
  try {
    let args = @env.args()
    if args.length() == 1 || (args.length() == 2 && args[1] == "--help") {
      @stdio.stdout.write(
        "MoonEdge 0.1.0\nUsage: moonedge check-config <file> | run <file> | --version\n",
      )
      return
    }
    if args.length() == 2 && args[1] == "--version" {
      @stdio.stdout.write("moonedge 0.1.0\n")
      return
    }
    if args.length() != 3 || (args[1] != "run" && args[1] != "check-config") {
      raise @model.Configuration("invalid command arguments")
    }
    if @fs.file_size(args[2][:]) > 1048576L {
      raise @model.Configuration("configuration exceeds 1 MiB")
    }
    let content = @fs.read_file(args[2][:])
    let cfg = @config.parse(content.text(), lookup=@env.get_env_var)
    if args[1] == "check-config" {
      @stdio.stdout.write(
        "{\"valid\":true,\"devices\":\{cfg.jobs.length()},\"sinks\":\{cfg.routes.length()}}\n",
      )
      return
    }
    let report = @runtime.run(
      cfg.jobs,
      cfg.routes,
      duration_ms=cfg.duration_ms,
      max_events_per_device=cfg.max_events_per_device,
      retry=cfg.retry,
    )
    @stdio.stderr.write(@diagnostics.report(report).stringify() + "\n")
  } catch {
    error => {
      @stdio.stderr.write(@diagnostics.error(error).stringify() + "\n")
      @env.exit(2)
    }
  }
}
