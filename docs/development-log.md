# Development record — 2026-12-01

The supplied conversation's plan was retrieved before implementation. Its dates
were omitted at the user's request. The repository was empty and defaulted to
main; work was implemented in meaningful sequential commits and pushed in batches.
The Git history is the authoritative development record, not a fabricated daily log.

Decisions and findings:

1. Verified native async TCP fragmentation and cancellation before core expansion.
2. Selected the existing MQTT core instead of implementing another MQTT codec.
3. Discovered the existing global compiler (0.10.17) cannot handle the dependency's
   `#derive`; installed an isolated compatible toolchain in the workspace.
4. Wrapped the transport-independent MQTT core in async socket I/O instead of
   using the dependency's blocking high-level client, preserving device isolation.
5. Validated MQTT and Modbus wire exchanges before introducing shared models.
6. Model constructors reject non-finite values; snapshot boundaries copy maps.
7. Implemented original read-only Modbus validation and register conversion.
8. Added transforms, quality checks, predicates, ring queues and independent sinks.
9. Built structured collectors, configuration, CLI and three network examples.
10. Independent Aedes MQTT interop passed. Protocol review found PUBLISH may arrive
    before SUBACK; added a bounded pre-ack buffer and targeted regression.
11. Verified reconnect/resubscribe, 100-device isolation and deadline socket closure.
12. Measured a small reproducible native pipeline benchmark; did not infer network
    throughput, latency percentiles or long-term memory stability from it.
13. Centralized only critical checks in a MoonBit script. Its nested build cache
    was initially staged, then removed from tracking with recursive ignore rules.
14. Registry publication preflight reported missing login; no package was published.

AI assisted code and prose were checked using local compiler, selected tests and
real loopback TCP. No external project source was copied into application code.
Conceptual ecosystem references and upstream licensing are in THIRD_PARTY_NOTICES.
Long soaks, hardware validation, video and registry login are explicitly not
claimed as completed. They do not replace the concrete first-release evidence.
