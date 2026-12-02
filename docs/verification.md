# Verification evidence

Initial checks on 2026-12-01 used Windows x64, native backend, MSVC and MoonBit
`moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`.
Isolated toolchain was installed alongside the checkout. Global toolchain was
not replaced. MQTT 0.3.17 needs the newer `#derive` syntax.

Verification used selected tests and dedicated runs for the scenarios below.

| Command / scenario | Observed result |
| --- | --- |
| `moon test transport --target native` | 2 TCP fragmentation/deadline cases passed |
| `moon test probes --target native` | 2 MQTT/Modbus native wire probes passed |
| `moon test model --target native` | 2 zero/missing/invalid payload cases passed |
| `moon test adapter/adapter_test.mbt --target native` | lifecycle/registry isolation passed |
| `moon test adapter/mqtt/mqtt_test.mbt --target native` | repeated readings have distinct sequences; frame cap and pre-SUBACK retained delivery passed |
| `moon test adapter/mqtt/rejection_test.mbt --target native` | invalid topics, refused connection/subscription, wrong SUBACK, malformed lengths and payloads passed |
| `moon test adapter/modbus/modbus_test.mbt --target native` | codec and loopback collection passed; partial response timeout and disconnect both close the stream |
| `moon test adapter/modbus/boundary_test.mbt --target native` | truncated/mutated headers, FC04 and non-finite float rejection passed |
| `moon test transform --target native` | mapping, scaling and missing data passed |
| `moon test validation --target native` | required fields, zero and freshness passed |
| `moon test rules --target native` | typed comparisons and boolean composition passed |
| `moon test buffer --target native` | wrap, overflow, closure and retry cap passed |
| `moon test router --target native` | healthy output delivered while failed output stopped after 3 attempts |
| `moon test config --target native` | invalid config and environment-only secrets passed |
| `moon test runtime --target native` | offline device isolated; healthy device delivered 3 events |
| `moon test integration/gateway_test.mbt --target native` | 6 real TCP events normalized and appended as valid JSONL |
| `moon test integration/recovery_test.mbt --target native` | reconnect, 100 devices/200 events and deadline cleanup passed |
| CLI basic configuration | 5 events received and delivered, no errors or drops |
| multi-protocol example | 3 MQTT + 3 Modbus events; both memory and console delivered 6 |
| Independent MQTT broker | Aedes CLI 1.0.2, loopback TCP 18884, native subscriber received published 25.6 |
| `moon check --target native --deny-warn` | passed |
| `moon run tools/check-key.mbtx` | selected checks, native build, integration and demo passed locally |
| GitHub Actions Ubuntu native | [focused CI passed on the initial delivery](https://github.com/mik1e80/moonedge/actions/runs/46642808136); follow-up results are on the Actions page |

## 0.1.0 release verification

The focused Ubuntu CI run included CoAP JSON telemetry, DNS-SD discovery,
Modbus RTU frame checks and a Linux pseudo-terminal test. The serial test
verified scaling to JSON Lines and port release after a partial reply timed out.
The offline spool test reopened the spool and replayed two records in order,
checked that a second replay returned zero and verified the configured capacity.
[Ubuntu CI results](https://github.com/mik1e80/moonedge/actions/runs/46825806938)

A separate MoonBit project installed `mik1e80/moonedge@0.1.0` from the registry
and ran a native program that used the package's configuration parser.
[Release tracking issue](https://github.com/mik1e80/moonedge/issues/12)

## Single-device Modbus TCP simulation

On 2026-12-02, the native example started one simulated Modbus TCP device on a
local loopback connection and collected three readings.

```text
moon run examples/modbus_sensor --target native
```

The `modbus-sensor` device emitted 25, 26 and 27 °C with quality `good` and
sequence numbers 1–3. The device reported three received readings, zero errors
and zero rejections. The memory and console outputs each delivered all three
events with zero failures, retries or drops.

Physical device validation remains pending.
[Hardware validation procedure](modbus-hardware-validation.md)

## Continuous operation spot check

```text
moon run benchmarks/soak --target native --release -- 120
```

On Windows x64, the gateway received and delivered 1106 sequential FC03
readings on one loopback TCP connection. Device errors, sink failures, retries,
drops and processing errors were all zero. The fixture observed EOF after the
runtime deadline. The sink retains only the last sequence number. The optional
duration argument accepts 1–14400 seconds. This run validates bounded-duration
delivery and disconnection. It does not measure heap or descriptor trends.

## 30-minute Modbus TCP simulation

On 2026-12-02, from 15:16 to 15:46 (UTC+8), the Windows x64 native release
build ran for 1,800.111 seconds from process launch to exit. The benchmark
uses one FC03 collector with a 100 ms polling interval, one simulated Modbus TCP
device over loopback, and one counting sink that checks the value and sequence
of every event.

```text
moon build benchmarks/soak --target native --release
./_build/native/release/build/benchmarks/soak/soak.exe 1800
```

PowerShell sampled the benchmark process directly at startup, every 30 seconds,
and once 5 seconds before the configured end. The 61 samples include both the
collector and simulated device in the same process. Private bytes measure
process-private committed memory. Working set measures resident memory.
[Full resource samples in bytes](verification-data/modbus-tcp-30m-2026-12-02.csv)

| Elapsed | Private memory (KiB) | Working set (KiB) | Open handles |
| --- | ---: | ---: | ---: |
| Startup | 1,688 | 8,292 | 131 |
| 5 min | 1,624 | 8,268 | 131 |
| 10 min | 1,624 | 8,368 | 131 |
| 15 min | 1,624 | 8,368 | 131 |
| 20 min | 1,660 | 8,392 | 131 |
| 25 min | 1,624 | 8,368 | 131 |
| 29 min 55 s | 1,624 | 8,368 | 131 |
| Sampled range | 1,620–1,700 | 8,268–8,400 | 131 |

The collector received 16,876 readings. The pipeline processed all 16,876 and
the counting sink matched and delivered all of them. Device errors, rejected
readings, processing errors, filtered events, output failures, retries and
drops were all zero. The simulated device observed EOF after collection ended,
and the benchmark exited with code 0.

The samples showed bounded variation in memory and a constant handle count
during this run. Physical device validation remains pending.

## Independent broker reproduction

Run these commands in separate terminals.

```text
npm exec --yes --package=aedes-cli@1.0.2 -- aedes --host 127.0.0.1 --port 18884
moon run examples/external_mqtt --target native -- 18884
```

Stop the broker with Ctrl+C afterwards. Aedes is test tooling only; no Node.js is
required to build or run the gateway. The embedded examples use original minimal
wire peers; they must not be described as independent production brokers.

## Pipeline benchmark

`moon run benchmarks/pipeline --target native --release`
100,000 events, 126 ms, capacity 256, checksum 2560000.000004825 (floating-point
accumulation). This measures transform + validation + rule + ring operations,
excluding network, JSON encoding and disk I/O. One local timing is not a latency,
throughput or production capacity guarantee.

Physical device validation remains a follow-up deliverable. The offline spool
test establishes ordered replay after reopening the spool. Crash recovery and
end-to-end delivery durability remain unmeasured.
[Delivery tracker](delivery-tracker.md)
