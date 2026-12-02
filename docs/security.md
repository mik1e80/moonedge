# Security and reliability design

- Only read functions 03 and 04 are encoded for Modbus. No write API exists.
- MQTT frames are bounded before body allocation, including pre-SUBACK buffering.
- TCP connect/read/write deadlines close a failed partially read connection.
- JSON payloads reject duplicate keys, nested values and non-finite numbers.
- Config is incrementally read with a byte cap; schema and array limits apply.
- Device and sink retries have finite budgets with capped arithmetic.
- Each output owns a fixed-capacity ring and records loss on overflow/exhaustion.
- Each collector has independent connection state; output failures are isolated.
- CLI diagnostics only print stable categories. No raw library/OS errors,
  credentials, configuration or payloads are echoed on error paths.
- Credentials are environment references; config has no inline password field.
  Source tests use synthetic secrets and original synthetic protocol fixtures.
- Async cancellation invokes deferred socket/file cleanup. Duration expiry
  starts a bounded output drain. Process signals may interrupt the drain.

Residual operational responsibilities:

Plain TCP exposes credentials and measurements to the network. Use loopback,
trusted segments or externally protected tunnels and broker ACLs. Configure
read-only Modbus access at the network/device boundary. This framework does not
implement identity management, endpoint ACL enforcement, certificate validation,
or a secure multi-tenant sandbox. Only install trusted custom plugins.

QoS0 and clean sessions can lose messages during downtime. Queue overflow,
retry exhaustion, shutdown signals and crashes can also lose data. A failed sink
write can have partial side effects, so retries may duplicate events or leave a
partial JSONL record. The optional JSONL spool protects accepted records across
process restarts and can replay them more than once. Use a trusted, dedicated
spool directory and configure its limit independently of destination log rotation.
Consumers should use device_id/sequence as run-local diagnostics, not a global
deduplication key across process restarts. Repeated source messages are retained.

Bounded memory queues do not bound total file growth. Configure external file
rotation, disk quotas, least-privilege credentials and process supervision. Retry
and timeout guarantees require cooperative async implementations; arbitrary
blocking custom code can stop the event loop. Long soak/leak tests and real
industrial hardware validation remain outside the evidence collected so far.
