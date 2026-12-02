# Delivery tracker

| Plan area | Delivered evidence |
| --- | --- |
| Foundation and license | moon.mod, LICENSE, THIRD_PARTY_NOTICES.md |
| Native network feasibility | transport/probe_test.mbt, probes/network_test.mbt |
| Unified model | model and checked README.mbt.md |
| Adapter lifecycle / device registry | adapter, Registry, Mock |
| MQTT | adapter/mqtt, bounded core integration, independent broker example |
| Modbus TCP | adapter/modbus, FC03/04, numeric layouts, strict MBAP |
| Modbus RTU | adapter/rtu, FC03/04 serial collection, CRC, Linux pseudo-terminal integration test |
| CoAP | adapter/coap, read-only UDP GET, JSON telemetry, configuration-to-JSONL integration test |
| Device discovery | Local DNS-SD enumeration of advertised MQTT, Modbus TCP and CoAP candidates using MoonDiscover. [Discovery guide](discovery.md) |
| Transform / validation / rules | dedicated packages and targeted tests |
| Buffer / retry / fan-out | buffer, router, sink and failure isolation tests |
| Runtime | concurrent per-device tasks, deadline cleanup, finite reconnect budget |
| Config / CLI / diagnostics | config, cmd/moonedge, diagnostics |
| Offline JSON Lines | Bounded disk buffering and ordered CLI replay after restart. [Offline replay example](offline.md) |
| Examples | mqtt_sensor, modbus_sensor, multi_protocol, external_mqtt |
| Necessary tests and benchmark | integration, boundary cases, benchmarks/pipeline |
| CI | .github/workflows/ci.yml, tools/check-key.mbtx |
| API / architecture / security | docs, generated interfaces, SECURITY.md |
| Proposal and provenance | docs/proposal.md, development-log.md, third_party |
| Development issues | [Issues #1–#12](https://github.com/mik1e80/moonedge/issues?q=is%3Aissue) record scope, acceptance criteria and evidence |
| Continuous operation check | 120-second native Modbus loopback run with 1106 events delivered and peer disconnect observed |
| Registry package | `mik1e80/moonedge@0.1.0` published and installed in a separate project. [Mooncakes package](https://mooncakes.io/docs/mik1e80/moonedge) · [Closed release issue #12](https://github.com/mik1e80/moonedge/issues/12) |

## Follow-up deliverables

- **Physical device validation.** Run read-only collection against a physical
  Modbus TCP device and a physical Modbus RTU device over RS-485. Record the
  device models, firmware, register maps, serial settings and host OS. Compare
  collected values and units with device readings. Disconnect and reconnect one
  device while another collector is running, then record the error and recovery
  counters and representative JSON Lines output.
  [Hardware validation procedure and configuration templates](modbus-hardware-validation.md)
- **Longer resource observation.** Extend the 120-second loopback check and
  record memory, open handles and delivery counters over time.
- **Additional scope.** Evaluate multi-unit RTU scheduling and record a
  demonstration video.

No artificial source-count padding or empty commits were used. See Git history
for individual functional stages and fixes, and verification.md for actual results.
