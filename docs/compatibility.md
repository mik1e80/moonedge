# Compatibility

Development baseline: MoonBit 1.0.0-rc1+3c0520448 (2026-11-26), native target,
Windows x64/MSVC. CI runs focused native checks on Ubuntu with the latest stable
toolchain; inspect the Actions run for the exact resolved compiler version.

Runtime dependencies are pinned to async 0.22.6, moon-mqtt 0.3.17, and
MoonDiscover (dnssd) 0.3.0 in `moon.mod`.
The MQTT dependency uses `#derive`, unsupported by the previously installed
0.10.17 compiler. Upgrade or use an isolated toolchain before building.

The gateway and I/O-facing packages support native only. Pure model/transform/
validation/rule/queue packages do not require sockets, but this release has no
cross-backend compatibility claim or cross-backend test campaign.

Modbus RTU serial access uses a thin Windows and Linux native layer. Async's
platform-specific network/filesystem implementation is a transitive runtime dependency. An MSVC
EINVAL macro redefinition warning originates in async's C shim on Windows and
does not represent a MoonEdge MoonBit warning.

Library use currently requires a Git checkout. Registry publication is pending
Mooncakes authentication. The local `moon publish --dry-run` attempt stopped
with `Registry login is required; run moon login`; no release was created.
The local `moon package` check is independent of authentication. It verifies
the module and creates `_build/publish/mik1e80-moonedge-0.1.0.zip`. Registry
publication and namespace ownership are tracked in
[issue #12](https://github.com/mik1e80/moonedge/issues/12).
