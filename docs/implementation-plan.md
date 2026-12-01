# Implementation plan

Source: supplied conversation “MoonEdge 项目概述”, retrieved 2026-12-01.
The schedule is intentionally omitted. Each stage is a meaningful commit.

1. Establish reproducible MoonBit project and dependency decision record.
2. Verify native TCP, MQTT and Modbus transport with loopback peers.
3. Unified typed events, timestamp semantics, quality and errors.
4. Register devices and expose adapter lifecycle contracts and mock input.
5. MQTT read-only subscriptions, JSON payload mapping and bounded input.
6. Modbus TCP holding/input register collection and strict response checks.
7. Field mapping, type conversion and unit scaling.
8. Required fields, ranges, finite numbers and quality validation.
9. Deterministic predicates, boolean composition and field selection.
10. Bounded ring queue, overflow policies and retry budget.
11. Conditional fan-out, independent sink retries and statistics.
12. JSON configuration, limits, secret handling and CLI.
13. Concurrent collection, isolation, reconnect and graceful resource cleanup.
14. Console/file/custom sinks and runnable examples.
15. Focused protocol/integration regression checks, benchmark and CI.
16. Architecture, API, security, provenance and application materials.

Use MoonBit for implementation and automation. No arbitrary rule scripting,
Modbus writes, broker implementation, database or exactly-once promise.
Run only focused necessary tests, never the full suite during this task.
Record actual evidence separately from future soak/performance/publishing work.
