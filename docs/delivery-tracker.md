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
| Transform / validation / rules | dedicated packages and targeted tests |
| Buffer / retry / fan-out | buffer, router, sink and failure isolation tests |
| Runtime | concurrent per-device tasks, deadline cleanup, finite reconnect budget |
| Config / CLI / diagnostics | config, cmd/moonedge, diagnostics |
| Examples | mqtt_sensor, modbus_sensor, multi_protocol, external_mqtt |
| Necessary tests and benchmark | integration, boundary cases, benchmarks/pipeline |
| CI | .github/workflows/ci.yml, tools/check-key.mbtx |
| API / architecture / security | docs, generated interfaces, SECURITY.md |
| Proposal and provenance | docs/proposal.md, development-log.md, third_party |
| Development issues | [Issues #1–#12](https://github.com/mik1e80/moonedge/issues?q=is%3Aissue) record scope, acceptance criteria and evidence |
| Continuous operation check | 120-second native Modbus loopback run with 1106 events delivered and peer disconnect observed |
| Registry package preparation | Local package verified. [Release tracking issue #12](https://github.com/mik1e80/moonedge/issues/12) records the publication blocker |

Further items retained from the plan, not silently marked complete:

- Mooncakes publication requires registry authentication (`moon login`).
- The 120-second run checks delivery and socket cleanup. Longer resource-leak
  and sustained throughput measurements remain outside the focused evidence.
- Real industrial hardware and additional independent Modbus implementations
  remain validation extensions beyond the original loopback device.
- JSON Lines now supports an opt-in offline spool and CLI replay. See [the offline example](offline.md).
- Device discovery uses MoonDiscover for explicitly scoped local DNS-SD browsing.
  See [device discovery](discovery.md).
- Multi-unit RTU bus scheduling, physical serial hardware validation and video remain future work.
- Official application submission and acceptance are external to this repository.

No artificial source-count padding or empty commits were used. See Git history
for individual functional stages and fixes, and verification.md for actual results.
