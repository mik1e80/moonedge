///|
pub(all) struct Candidate {
  protocol : String
  instance : String
  host : String
  port : Int32
}

///|
pub fn Candidate::json(self : Candidate) -> Json {
  Json::object({
    "protocol": Json(self.protocol),
    "instance": Json(self.instance),
    "host": Json(self.host),
    "port": Json(self.port),
  })
}

///|
fn service_name(protocol : String) -> @dnsname.DnsName raise {
  @dnsname.DnsName::parse(
    match protocol {
      "mqtt" => "_mqtt._tcp.local."
      "modbus_tcp" => "_modbus._tcp.local."
      "coap" => "_coap._udp.local."
      _ => raise @model.Configuration("unknown discovery protocol")
    },
  )
}

///|
/// Project complete DNS-SD advertisements into reviewable IPv4 candidates.
pub fn candidates(
  snapshots : Array[@engine.ServiceSnapshot],
  protocol : String,
) -> Array[Candidate] raise {
  let name = service_name(protocol)
  let result : Array[Candidate] = []
  let seen : Map[(String, String, Int32), Unit] = Map([])
  for snapshot in snapshots {
    if !snapshot.complete || !snapshot.service_type.same_name(name) {
      continue
    }
    let instance = snapshot.instance.to_presentation()
    for
      endpoint in snapshot.endpoints(
        (address, port) => {
          address.length() == 4 &&
          address[0] > 0 &&
          address[0] < 224 &&
          port > 0 &&
          port <= 65535
        },
        ipv4_only=true,
      ) {
      let host = @dnsname.address_text(endpoint.address)
      let key = (instance, host, endpoint.port)
      if !seen.contains(key) {
        seen[key] = ()
        result.push({ protocol, instance, host, port: endpoint.port, })
      }
    }
  }
  result.sort_by((left, right) => {
    let order = left.instance.compare(right.instance)
    if order != 0 {
      order
    } else {
      let host_order = left.host.compare(right.host)
      if host_order != 0 {
        host_order
      } else {
        left.port.compare(right.port)
      }
    }
  })
  result
}

///|
/// Browse the selected local interface for one known service type. Callers
/// review candidates before adopting them into a collection configuration.
pub async fn browse(
  interface_ipv4 : String,
  protocol : String,
  duration_ms~ : Int32 = 3000,
) -> Array[Candidate] {
  let service = service_name(protocol)
  if duration_ms < 1 || duration_ms > 30000 {
    raise @model.Configuration("discovery duration outside 1..30000ms")
  }
  let parts = interface_ipv4.split(".").collect()
  if parts.length() != 4 ||
    !parts.all(part => {
      !part.is_empty() &&
      part.length() <= 3 &&
      part.iter().all(c => c >= '0' && c <= '9')
    }) {
    raise @model.Configuration("discovery requires an IPv4 interface address")
  }
  let address = @socket.Addr::parse(interface_ipv4 + ":0") catch {
    _ => raise @model.Configuration("invalid discovery interface")
  }
  if address.is_ipv6() || address.is_multicast() || address.ip() == 0U {
    raise @model.Configuration("discovery requires a specific IPv4 interface")
  }
  let browser = @native.Browser::open(address.ip())
  defer browser.close()
  ignore(browser.browse(service))
  let mut snapshots = []
  browser.run(duration_ms, _ => (), on_tick=() => {
    snapshots = browser.snapshots()
  })
  candidates(snapshots, protocol)
}
