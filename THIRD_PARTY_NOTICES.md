# Third-party notices and provenance

MoonEdge source is Apache-2.0. It is an original integration framework; it is not
a line-by-line port. Dependencies are downloaded by Moon, not vendored or modified.

| Dependency | Version / license | Use |
| --- | --- | --- |
| [moonbitlang/async](https://github.com/moonbitlang/async) | 0.22.6 / Apache-2.0 | Runtime networking, deadlines, structured concurrency and filesystem. The standalone check script pins 0.22.5. |
| [MoonDiscover](https://github.com/mik1e80/MoonDiscover) | 0.3.0 / Apache-2.0 | Native DNS-SD browsing and endpoint resolution |
| [Duckweed/moon-mqtt](https://github.com/Duckweed-yhb/moon-mqtt) | 0.3.17 / MIT, Copyright 2026 Duckweed-yhb | MQTT protocol and ClientCore state machine |
| [moonbitlang/core](https://github.com/moonbitlang/core) | bundled with toolchain / Apache-2.0 | standard containers, JSON, UTF-8 and environment |

Redistributions including dependencies must retain their license/notice files.
The MQTT MIT license is retained under `third_party/licenses/moon-mqtt-MIT.txt`.
The root LICENSE contains Apache-2.0 terms. Runtime builds include upstream
platform-specific code under its upstream notices. MoonEdge's serial layer uses
the Windows and POSIX system APIs.

Conceptual references consulted on 2026-12-01:

- [Telegraf](https://github.com/influxdata/telegraf), MIT: an established Go
  collection/processing/output agent, useful as a separation-of-concerns reference.
- [eKuiper](https://github.com/lf-edge/ekuiper), Apache-2.0: edge stream processing,
  useful for considering the boundary between source, rules and sink.
- [OASIS MQTT 3.1.1](https://docs.oasis-open.org/mqtt/mqtt/v3.1.1/os/mqtt-v3.1.1-os.html)
  and [Modbus specifications](https://www.modbus.org/modbus-specifications):
  protocol behavior references; documents are not redistributed.

No source, fixtures or datasets were copied from Telegraf or eKuiper. MoonEdge
deliberately has a smaller typed MoonBit API and no SQL engine or broad plugin catalog.
Protocol byte fixtures and small loopback peers were authored for this project.
They are not copied conformance suites and are not a protocol certification.

Independent MQTT interop used `aedes-cli@1.0.2` (MIT) via npm as a separately
running test broker. It is not a runtime dependency or redistributed component.
CI uses actions/checkout and hustcer/setup-moonbit; their source is not vendored.

AI assisted design, implementation, test construction and documentation under
human authorization. Compiler-generated interfaces are marked accordingly. See
[development log](docs/development-log.md) for decisions and verification limits.
