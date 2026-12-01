///|
/// Interoperability probe against a separately launched local broker.
async fn main {
  @async.with_timeout(5000, () => {
    let args = @env.args()
    let port = if args.length() > 1 {
      @string.parse_int(args[1])
    } else {
      18884
    }
    let subscriber = @mqtt.Mqtt::new(
      "external", "127.0.0.1", port, "moonedge/interop",
    )
    defer subscriber.close()
    subscriber.connect()
    let publisher = @transport.connect("127.0.0.1", port, 1000)
    defer publisher.close()
    let connect = @mqttproto.encode_connect(
      @mqttproto.ConnectPacket::new("moonedge-probe-publisher"),
    )
    publisher.write(Bytes::from_array(connect.map(x => x.to_byte())))
    let connack = @transport.read_exactly(publisher, 4, 1000)
    if connack != b"\x20\x02\x00\x00" {
      raise @model.Protocol("publisher connection rejected")
    }
    let frame = @mqttproto.encode_publish(
      @mqttproto.PublishPacket::new(
        "moonedge/interop",
        @mqttproto.utf8_encode("{\"temperature\":25.6}"),
        @mqttproto.qos0(),
        false,
        false,
        0,
      ),
    )
    publisher.write(Bytes::from_array(frame.map(x => x.to_byte())))
    let event = subscriber.next().unwrap()
    if event.values["temperature"] != @model.Number(25.6) {
      raise @model.Protocol("external broker mismatch")
    }
    println(event.json().stringify())
    println("external MQTT broker interoperability: passed")
  })
}
