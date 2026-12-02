///|
async fn main {
  try {
    let args = @env.args()
    if args.length() == 1 || (args.length() == 2 && args[1] == "--help") {
      @stdio.stdout.write(
        "MoonEdge 0.1.0\nUsage: moonedge check-config <file> | run <file> | replay <file> | discover <interface-ipv4> <protocol> [duration-ms] | --version\n",
      )
      return
    }
    if args.length() == 2 && args[1] == "--version" {
      @stdio.stdout.write("moonedge 0.1.0\n")
      return
    }
    if args[1] == "discover" {
      if args.length() < 4 || args.length() > 5 {
        raise @model.Configuration("invalid discovery arguments")
      }
      let duration_ms = if args.length() == 5 {
        @string.parse_int(args[4]) catch {
          _ => raise @model.Configuration("invalid discovery duration")
        }
      } else {
        3000
      }
      let candidates = @discovery.browse(args[2], args[3], duration_ms~)
      @stdio.stdout.write(
        Json::array(candidates.map(c => c.json())).stringify() + "\n",
      )
      return
    }
    if args.length() != 3 ||
      (args[1] != "run" && args[1] != "check-config" && args[1] != "replay") {
      raise @model.Configuration("invalid command arguments")
    }
    let cfg = @config.parse(read_config(args[2]), lookup=@env.get_env_var)
    if args[1] == "check-config" {
      @stdio.stdout.write(
        "{\"valid\":true,\"devices\":\{cfg.jobs.length()},\"sinks\":\{cfg.routes.length()}}\n",
      )
      return
    }
    if args[1] == "replay" {
      let delivered = @async.with_timeout(cfg.drain_timeout_ms, () => {
        cfg.replay()
      })
      @stdio.stdout.write("{\"replayed\":\{delivered}}\n")
      return
    }
    let report = @runtime.run(
      cfg.jobs,
      cfg.routes,
      duration_ms=cfg.duration_ms,
      drain_timeout_ms=cfg.drain_timeout_ms,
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

///|
async fn read_config(path : String) -> String {
  let file = @fs.open(path[:], mode=@fs.ReadOnly)
  defer file.close()
  if !(file.kind() is @fs.Regular) {
    raise @model.Configuration("configuration must be a regular file")
  }
  let bytes : Array[Byte] = []
  for ;; {
    guard @io.Reader::read_some(file, max_len=8192) is Some(chunk) else {
      break
    }
    if bytes.length() + chunk.length() > 1048576 {
      raise @model.Configuration("configuration exceeds 1 MiB")
    }
    for byte in chunk {
      bytes.push(byte)
    }
  }
  @utf8.decode(Bytes::from_array(bytes))
}
