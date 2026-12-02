# Dependency decisions

- Native backend, `moonbitlang/async@0.22.6` (Apache-2.0): asynchronous TCP,
  deadlines, structured task groups and file I/O. Local toolchain 0.10.17.
- `Duckweed/moon-mqtt@0.3.17` (MIT): use its transport-independent `core`
  state machine and `protocol` codec. Its synchronous `client` would block
  other devices; MoonEdge supplies async I/O around the existing core instead.
  Set a bounded frame limit, request QoS 0, clean sessions and resubscribe
  after reconnect. No MQTT codec is copied or reimplemented.
- Modbus TCP: small original read-only function 03/04 codec, checked against
  independent wire fixtures and a MoonBit loopback device.
- JSON: MoonBit core.
- Modbus RTU: reuse the Modbus TCP register interpretation in MoonBit. A small
  native layer handles serial port configuration and byte I/O.
- Reuse MoonDiscover `mik1e80/dnssd@0.3.0` for DNS-SD. Its native socket
  implementation ships with the dependency.
- CoAP: original read-only JSON GET adapter on the existing async UDP runtime.

Registry investigation: `moon search mqtt --limit 6`, 2026-12-01. Exact public
signatures are verified from installed package source and `moon ide doc`.
Protocol peers are original test fixtures, not production brokers.
