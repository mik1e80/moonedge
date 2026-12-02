# Discover advertised devices

Choose the IPv4 address assigned to your local interface. Browse one protocol
for up to 30 seconds:

```text
moon run cmd/moonedge --target native -- discover 192.168.1.10 mqtt 3000
moon run cmd/moonedge --target native -- discover 192.168.1.10 modbus_tcp 3000
moon run cmd/moonedge --target native -- discover 192.168.1.10 coap 3000
```

MoonEdge uses MoonDiscover to browse local DNS-SD advertisements for
`_mqtt._tcp.local.`, `_modbus._tcp.local.`, and `_coap._udp.local.`. A device or gateway must
advertise the corresponding service. Results contain the advertised instance,
IPv4 address, and port. An empty array means no complete advertisement was
observed in the window. The command does not probe arbitrary addresses or ports.

Review the returned candidates before manually adding a device to a gateway
configuration. A local advertisement has no authentication. Discovery does
not connect to the candidate, change configuration, or infer MQTT topics and
Modbus register maps or CoAP paths. The browser is closed when its observation
window ends.

The focused test feeds PTR, SRV, TXT and A records into the DNS-SD engine
and verifies deduplication, expiration, and incomplete and unrelated filtering.
