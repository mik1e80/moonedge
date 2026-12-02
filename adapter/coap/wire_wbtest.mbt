///|
test "CoAP options reject truncation duplicate format and blockwise responses" {
  assert_eq(payload(b"\xc1\x32\xff{}", 0), b"{}")
  for
    packet in [
      b"\xdd\x00", b"\xc2\x32", b"\xc1\x32\x01\x32\xff{}", b"\xc1\x32\xb1\x00\xff{}",
      b"\xc1\x32\xff",
    ] {
    try payload(packet, 0) catch {
      @model.Protocol(_) => ()
      error => raise error
    } noraise {
      _ => fail("invalid CoAP response options accepted")
    }
  }
}
