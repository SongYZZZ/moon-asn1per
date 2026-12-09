///|
fn main {
  let asn =
    #|FragDemo DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  FirmwareChunk ::= SEQUENCE {
    #|    chunkId INTEGER (0..255),
    #|    data OCTET STRING
    #|  }
    #|END
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  let sizes = [16384, 35000]
  println(
    "=== Example 8: fragmentation_16k (ITU-T X.691 16K/32K fragmentation & reassembly) ===",
  )
  for si = 0; si < sizes.length(); si = si + 1 {
    let n = sizes[si]
    let payload : Array[Byte] = []
    for i = 0; i < n; i = i + 1 {
      payload.push(((i * 19 + 3) & 0xFF).to_byte())
    }
    let val = @per.PerValue::SeqVal([
      @per.NamedVal::new("chunkId", @per.PerValue::IntVal((si + 1).to_int64())),
      @per.NamedVal::new("data", @per.PerValue::OctetVal(payload)),
    ])
    match
      @per.encode_per_with_trace(
        schema,
        "FirmwareChunk",
        val,
        @per.variant_aper(),
        budget,
      ) {
      Ok(enc) => {
        println(
          "Payload \{n} bytes -> APER wire \{enc.bytes.length()} bytes (header bytes: \{@per.bytes_to_hex([enc.bytes[0], enc.bytes[1]])})",
        )
        match
          @per.decode_per(
            schema,
            "FirmwareChunk",
            enc.bytes,
            @per.variant_aper(),
            budget,
          ) {
          Ok(dec) =>
            println(
              "  Reassembled exact match: \{@per.per_value_equal(dec, val)}",
            )
          Err(e) => println("  decode error: \{e.to_display()}")
        }
      }
      Err(e) => println("encode error: \{e.to_display()}")
    }
  }
}
