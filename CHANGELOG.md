# Changelog

## Unreleased

- Discover advertised MQTT and Modbus TCP endpoints with local DNS-SD.
- Collect JSON telemetry over read-only CoAP GET and browse advertised CoAP services.
- Collect Modbus RTU registers over Windows and Linux serial ports with FC03/FC04, CRC validation and configurable field conversion.

- Add opt-in bounded disk buffering and ordered CLI replay for JSON Lines outputs.

- Preserve MQTT and Modbus sessions when a complete reading contains invalid
  data, and report rejected readings separately from connection errors.
- Add a configurable output drain deadline with drop accounting for pending
  and interrupted deliveries.
- Send MQTT keepalive during continuous inbound traffic and detect missed
  PINGRESP even while the broker keeps publishing.

## 0.1.0 — 2026-12-01 development baseline

- Native async MQTT QoS0 and read-only Modbus TCP adapters with protocol limits.
- Typed events, registry, transformations, validation, rules and projection.
- Concurrent collector isolation and bounded per-output queues/retries.
- Console/JSONL/custom sinks, strict config, CLI and sanitized statistics.
- Three self-contained network demos and independent MQTT broker probe.
- Focused CI, recovery/concurrency/boundary checks and pipeline benchmark.
- Architecture, security, API, provenance and initial project proposal.

Registry publication remains pending authentication. No stable 1.0 release,
long-running stability claim or industrial hardware certification is made.
