# API and extension guide

Generated `pkg.generated.mbti` files in each package are the exact API reference.
Regenerate with `moon info --target native`; do not edit interfaces by hand.

| Package | Entry points |
| --- | --- |
| model | `Event::new`, `Event::snapshot`, `Event::json`, `decode_values` |
| adapter | `Adapter`, `Registry`, `Mock` |
| adapter/mqtt | `Mqtt::new` implementing Adapter |
| adapter/modbus | `Request`, `Field`, `RegisterType`, `Modbus::new` |
| transform | `Mapping`, `apply`, `numeric` |
| validation | `Constraint`, `validate` returns event and issues |
| rules | `Predicate::matches`, `select` |
| buffer | `Queue`, `Overflow`, `Retry` |
| sink | `Sink`, `Console`, `JsonLines`, bounded `Memory` |
| router | `Route::new/offer/run/finish/stats` |
| runtime | `Processor`, `Pipeline`, `Job`, `run` and `Report` |
| config | `parse` with environment lookup callback |

`Event.values` maps fields to Number/Flag/Text/Missing. Observed device time is
optional, received time is required; both use nonnegative Unix epoch milliseconds.
Built-in protocol adapters currently use gateway receipt time and leave device
observation time absent. Int64 JSON values are decimal strings. Unit metadata
is attached by transform mappings. Quality is Good/Invalid/Stale/Uncertain.

To add a protocol, implement `adapter.Adapter` for your own concrete type:
`id` identifies the registered device, async `connect` establishes resources,
async `next` returns an event/None or raises, sync `close` releases sockets and
must be idempotent. Keep network operations cancellable and bounded. Construct
events through `Event::new`. Pass the instance in a `runtime.Job` with its source
and processor. No model or runtime code change is required.

To add processing, implement `runtime.Processor::process`: return `None` to
filter, or `Some(event)` to continue. Do not block. To add output, implement
`sink.Sink::write` asynchronously and `close` idempotently. Each route owns one
sink worker; sharing a mutable sink between routes requires your own protection.
Create fresh routes/adapters for each runtime invocation; routes are single-use.

The public event struct permits advanced construction; callers must maintain
finite numeric values and timestamp invariants. Validation checks non-finite
values again. Snapshot boundaries isolate map mutation, but arbitrary custom
processors and sinks remain trusted application code, not a security sandbox.

Model examples in `model/README.mbt.md` are compiler-checked executable docs.
