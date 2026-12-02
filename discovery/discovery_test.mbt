///|
test "discover lists complete requested endpoints once and omits expired records" {
  let engine = @engine.Engine::new(seed=4U)
  let service = @dnsname.DnsName::parse("_modbus._tcp.local.")
  let instance = @dnsname.DnsName::parse("meter._modbus._tcp.local.")
  let partial = @dnsname.DnsName::parse("incomplete._modbus._tcp.local.")
  let target = @dnsname.DnsName::parse("meter.local.")
  ignore(engine.browse(service, "fixture", 0L))
  let pointer : @wire.Record = {
    name: service,
    rr_type: 12,
    rr_class: 1,
    ttl: 2U,
    cache_flush: false,
    data: @wire.Ptr(instance),
    section: @wire.Answer,
  }
  engine.ingest_message(
    {
      id: 0,
      flags: 0x8400,
      questions: [],
      records: [
        pointer,
        pointer,
        { ..pointer, data: @wire.Ptr(partial), },
        {
          ..pointer,
          name: instance,
          rr_type: 33,
          data: @wire.Srv(0, 0, 1502, target),
        },
        {
          ..pointer,
          name: instance,
          rr_type: 16,
          data: @wire.Txt(@dnsname.TxtRecord::from_entries([])),
        },
        {
          ..pointer,
          name: target,
          rr_type: 1,
          data: @wire.A(b"\xc0\x00\x02\x01"),
        },
      ],
    },
    "fixture",
    0L,
  )
  let discovered = @discovery.candidates(engine.snapshots(), "modbus_tcp")
  assert_eq(discovered.length(), 1)
  assert_eq(discovered[0].host, "192.0.2.1")
  assert_eq(discovered[0].port, 1502)
  assert_true(@discovery.candidates(engine.snapshots(), "mqtt").is_empty())
  engine.advance(3000L)
  assert_true(
    @discovery.candidates(engine.snapshots(), "modbus_tcp").is_empty(),
  )
}
