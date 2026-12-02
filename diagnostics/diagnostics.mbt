///|
fn status(status : @adapter.Status) -> String {
  match status {
    @adapter.Registered => "registered"
    @adapter.Connecting => "connecting"
    @adapter.Online => "online"
    @adapter.Backoff => "backoff"
    @adapter.Exhausted => "exhausted"
    @adapter.Stopped => "stopped"
  }
}

///|
pub fn report(report : @runtime.Report) -> Json {
  let devices = report.devices.map(d => {
    Json::object({
      "id": Json(d.id),
      "protocol": Json(d.protocol.name()),
      "status": Json(status(d.status)),
      "received": Json(d.received),
      "errors": Json(d.errors),
      "rejected": Json(d.rejected),
    })
  })
  let routes : Map[String, Json] = Map([])
  for name, s in report.routes {
    routes[name] = Json::object({
      "matched": Json(s.matched),
      "delivered": Json(s.delivered),
      "failed": Json(s.failed),
      "retried": Json(s.retried),
      "dropped": Json(s.dropped),
    })
  }
  Json::object({
    "devices": Json::array(devices),
    "routes": Json::object(routes),
    "processed": Json(report.processed),
    "filtered": Json(report.filtered),
    "processing_errors": Json(report.processing_errors),
  })
}

///|
/// Never echo arbitrary errors: OS/library messages can include private paths,
/// payloads or broker credentials. Error categories are stable CLI output.
pub fn error(error : Error) -> Json {
  let code = match error {
    @adapter.RejectedReading => "invalid_input"
    @model.Configuration(_) => "configuration"
    @model.InvalidInput(_) => "invalid_input"
    @model.Protocol(_) => "protocol"
    @model.Output(_) => "output"
    @model.Closed => "closed"
    _ => "operation_failed"
  }
  Json::object({ "error": Json(code) })
}
