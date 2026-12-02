# MoonEdge

[中文文档](README_CN.md) · [Architecture](docs/architecture.md) ·
[Configuration](docs/configuration.md) · [Verification](docs/verification.md)

MoonBit framework for read-only edge device collection, normalization, validation,
rules and bounded routing. MQTT, Modbus TCP, Modbus RTU and CoAP share one event
model. Protocol logic and the gateway are MoonBit, with a small native serial layer.

## Install as a dependency

Add the published version to an existing MoonBit module and build for the native target.

```text
moon add mik1e80/moonedge@0.1.0
```

[Mooncakes package](https://mooncakes.io/docs/mik1e80/moonedge) ·
[Library API](docs/api-reference.md)

## Run locally

Use MoonBit **1.0.0-rc1+3c0520448 or compatible newer toolchain**, a native C
compiler, and network access for the initial dependency download. The older
0.10.17 compiler cannot compile the selected MQTT dependency.

```text
git clone https://github.com/mik1e80/moonedge.git
cd moonedge
moon update
moon run examples/mqtt_sensor --target native
moon run examples/modbus_sensor --target native
moon run examples/multi_protocol --target native
```

These examples start deterministic wire peers on ephemeral loopback TCP ports.
They need no external broker, hardware, Node.js or Python. The multi-protocol
example receives three MQTT events and three Modbus events and verifies delivery.

## Gateway CLI

```text
moon run cmd/moonedge --target native -- check-config examples/config/basic.json
moon run cmd/moonedge --target native -- run examples/config/basic.json
```

Events go to stdout or configured JSON Lines files; the final device/route report
goes to stderr. Runs end at `duration_ms` (default 30 seconds) or when all sources
are exhausted. Duration expiry cancels collection, closes sockets and drains
accepted output queues within `drain_timeout_ms` (default 5 seconds). Entries
still queued or in flight at the deadline count as drops. Ctrl+C uses the async runtime's resource cleanup; queued
delivery during process cancellation is not guaranteed.

External device configurations are available for MQTT, Modbus TCP, Modbus RTU
and CoAP. MQTT authentication uses
environment variable references, never literal passwords in configuration.
[Configuration guide](docs/configuration.md) · [Protocol support](docs/protocol-support.md)

## Implemented

- Unified collection runs MQTT, Modbus TCP, Modbus RTU and CoAP in the same
  gateway. Events go through the same field mapping, validation, rules and routing.
- Failure isolation lets healthy collectors and outputs continue when a device
  disconnects or an output fails. Devices have finite reconnect budgets and
  each output has its own bounded queue and retries.
- Optional disk buffering for JSON Lines retains accepted records across restarts.
  The CLI can replay pending records in order without starting collectors.
  [Offline replay example](docs/offline.md)
- Local DNS-SD lists advertised MQTT, Modbus TCP and CoAP service candidates.
  [Discovery guide](docs/discovery.md)
- MQTT 3.1.1 asynchronous subscriptions at QoS 0, clean sessions, keepalive,
  bounded frames, reconnect/resubscribe and retained messages before SUBACK.
- Modbus TCP FC03/FC04, MBAP correlation, exception handling and U16/I16/U32/I32/F32
  fields with configurable word order. No device writes.
- Modbus RTU FC03/FC04 over Windows and Linux serial ports, with CRC validation
  and the same numeric layouts. See the [serial setup guide](docs/modbus-rtu.md).
- CoAP UDP GET for JSON telemetry.
- Typed events, missing/zero distinction, explicit quality, source and timestamps.
- Field conversion, scaling/units, validation, freshness, boolean rules and projection.
- Console, append-only JSONL and extension traits for adapters/processors/sinks.
- Strict JSON configuration, sanitized diagnostic categories and run statistics.

## Checks

```text
moon run tools/check-key.mbtx
moon run benchmarks/pipeline --target native --release
moon info --target native
```

The check script runs selected critical cases rather than the entire test suite.
[Actual evidence](docs/verification.md) includes an independent Aedes MQTT broker
exchange, 100-device concurrency and six-event dual-protocol JSONL delivery.

## Boundaries

Version 0.1.0 is a development baseline. Native backend is the supported gateway
target. No TLS, arbitrary rule scripts, database, broker,
industrial control, MQTT QoS1/2 ingestion or exactly-once delivery is provided.
Queue overflow and retry exhaustion can lose data; sink retries can duplicate it.
Deploy on trusted networks with external transport protection and device ACLs.

Physical device validation remains a follow-up deliverable.
[Delivery tracker](docs/delivery-tracker.md)

Apache-2.0. Dependencies and conceptual references are recorded in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
