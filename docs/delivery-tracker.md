# Delivery tracker

| Plan area | Delivered evidence |
| --- | --- |
| Foundation and license | moon.mod, LICENSE, THIRD_PARTY_NOTICES.md |
| Native network feasibility | transport/probe_test.mbt, probes/network_test.mbt |
| Unified model | model and checked README.mbt.md |
| Adapter lifecycle / device registry | adapter, Registry, Mock |
| MQTT | adapter/mqtt, bounded core integration, independent broker example |
| Modbus TCP | adapter/modbus, FC03/04, numeric layouts, strict MBAP |
| Transform / validation / rules | dedicated packages and targeted tests |
| Buffer / retry / fan-out | buffer, router, sink and failure isolation tests |
| Runtime | concurrent per-device tasks, deadline cleanup, finite reconnect budget |
| Config / CLI / diagnostics | config, cmd/moonedge, diagnostics |
| Examples | mqtt_sensor, modbus_sensor, multi_protocol, external_mqtt |
| Necessary tests and benchmark | integration, boundary cases, benchmarks/pipeline |
| CI | .github/workflows/ci.yml, tools/check-key.mbtx |
| API / architecture / security | docs, generated interfaces, SECURITY.md |
| Proposal and provenance | docs/proposal.md, development-log.md, third_party |

Further items retained from the plan, not silently marked complete:

- Mooncakes publication requires registry authentication (`moon login`).
- Long soak/resource-leak and sustained network throughput tests were not run;
  this task intentionally uses only necessary key checks.
- Real industrial hardware and additional independent Modbus implementations
  remain validation extensions beyond the original loopback device.
- Optional offline spool, discovery, extra protocols and video are future work.
- Official application submission and acceptance are external to this repository.

No artificial source-count padding or empty commits were used. See Git history
for individual functional stages and fixes, and verification.md for actual results.
