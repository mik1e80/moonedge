///|
pub(all) struct Job {
  input : &@adapter.Adapter
  source : @model.Source
  processor : &Processor
}

///|
pub(all) struct Report {
  devices : Array[@adapter.Device]
  routes : Map[String, @router.Stats]
  processed : Int64
  filtered : Int64
  processing_errors : Int64
}

///|
priv struct Counts {
  mut processed : Int64
  mut filtered : Int64
  mut errors : Int64
}

///|
async fn collect(
  job : Job,
  registry : @adapter.Registry,
  routes : Array[@router.Route],
  retry : @buffer.Retry,
  max_events : Int32,
  counts : Counts,
) -> Unit {
  let id = job.input.id()
  defer job.input.close()
  let mut retries = 0
  let mut received = 0
  for ;; {
    registry.update(id, @adapter.Connecting)
    let done = try {
      job.input.connect()
      registry.update(id, @adapter.Online)
      for ;; {
        let next = job.input.next() catch {
          @adapter.RejectedReading => {
            registry.update(id, @adapter.Online, rejected=true)
            continue
          }
          error => raise error
        }
        guard next is Some(event) else {
          registry.update(id, @adapter.Exhausted)
          return
        }
        if event.device_id != id || event.source != job.source {
          raise @model.InvalidInput("adapter event identity mismatch")
        }
        registry.update(id, @adapter.Online, received=true)
        received += 1
        let processed = job.processor.process(event) catch {
          _ => {
            counts.errors += 1L
            None
          }
        }
        match processed {
          Some(event) => {
            counts.processed += 1L
            for route in routes {
              route.offer(event)
            }
          }
          None => counts.filtered += 1L
        }
        if max_events > 0 && received >= max_events {
          registry.update(id, @adapter.Exhausted)
          return
        }
      }
      true
    } catch {
      _ => {
        registry.update(id, @adapter.Backoff, failed=true)
        false
      }
    }
    if done {
      return
    }
    job.input.close()
    if retries >= retry.max_retries {
      registry.update(id, @adapter.Stopped)
      return
    }
    @async.sleep(retry.delay(retries))
    retries += 1
  }
}

///|
/// Structured concurrency: collection cancellation closes every adapter, then
/// output workers have a shared drain deadline. Unfinished deliveries count as
/// drops. Retry budget is per device for this run.
pub async fn run(
  jobs : Array[Job],
  routes : Array[@router.Route],
  duration_ms~ : Int32 = 30000,
  drain_timeout_ms~ : Int32 = 5000,
  max_events_per_device~ : Int32 = 0,
  retry~ : @buffer.Retry = {
    max_retries: 3,
    initial_ms: 100,
    maximum_ms: 2000,
  },
) -> Report {
  retry.validate()
  if jobs.is_empty() ||
    jobs.length() > 256 ||
    routes.is_empty() ||
    routes.length() > 64 ||
    duration_ms < 1 ||
    duration_ms > 86400000 ||
    drain_timeout_ms < 1 ||
    drain_timeout_ms > 60000 ||
    max_events_per_device < 0 {
    raise @model.Configuration("invalid runtime limits")
  }
  let registry = @adapter.Registry::new()
  for job in jobs {
    registry.register(job.input.id(), job.source)
  }
  let names : Map[String, Bool] = Map([])
  for route in routes {
    if names.contains(route.name()) {
      raise @model.Configuration("duplicate route name")
    }
    names[route.name()] = true
  }
  let counts = Counts::{ processed: 0L, filtered: 0L, errors: 0L, }
  @async.with_task_group(outputs => {
    let workers = routes.map(route => outputs.spawn(() => route.run()))
    defer (for route in routes {
      route.finish()
    })
    ignore(
      @async.with_timeout_opt(duration_ms, () => {
        @async.with_task_group(collectors => {
          for job in jobs {
            collectors.spawn_bg(() => {
              collect(
                job, registry, routes, retry, max_events_per_device, counts,
              )
            })
          }
        })
      }),
    )
    for route in routes {
      route.finish()
    }
    if @async.with_timeout_opt(drain_timeout_ms, () => {
        for worker in workers {
          worker.wait()
        }
      })
      is None {
      for worker in workers {
        worker.cancel()
      }
    }
  })
  let devices = jobs.map(job => {
    let device = registry.get(job.input.id()).unwrap()
    if device.status is @adapter.Online ||
      device.status is @adapter.Connecting ||
      device.status is @adapter.Backoff {
      device.status = @adapter.Stopped
    }
    device
  })
  let stats : Map[String, @router.Stats] = Map([])
  for route in routes {
    stats[route.name()] = route.stats()
  }
  {
    devices,
    routes: stats,
    processed: counts.processed,
    filtered: counts.filtered,
    processing_errors: counts.errors,
  }
}
