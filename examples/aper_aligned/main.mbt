///|
fn main {
  let asn =
    #|AlignCompare DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  SignallingPdu ::= SEQUENCE {
    #|    urgent BOOLEAN,
    #|    procedureCode INTEGER (0..255),
    #|    transactionId INTEGER (0..65535),
    #|    payload OCTET STRING (SIZE (4)),
    #|    callsign IA5String (SIZE (4..8))
    #|  }
    #|END
  let json = "{\"urgent\":true,\"procedureCode\":21,\"transactionId\":4097,\"payload\":\"deadbeef\",\"callsign\":\"CCA123\"}"
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  println("=== Example 4: aper_aligned (UPER vs APER comparison) ===")
  match
    @per.encode_json_per(
      schema,
      "SignallingPdu",
      json,
      @per.variant_uper(),
      budget,
    ) {
    Ok(u) =>
      println(
        "UPER: \{u.total_bits} bits (\{u.bytes.length()} bytes) hex=\{@per.bytes_to_hex(u.bytes)}",
      )
    Err(e) => println("UPER error: \{e.to_display()}")
  }
  match
    @per.encode_json_per(
      schema,
      "SignallingPdu",
      json,
      @per.variant_aper(),
      budget,
    ) {
    Ok(a) => {
      println(
        "APER: \{a.total_bits} bits (\{a.bytes.length()} bytes) hex=\{@per.bytes_to_hex(a.bytes)}",
      )
      match
        @per.decode_per_to_json(
          schema,
          "SignallingPdu",
          a.bytes,
          @per.variant_aper(),
          budget,
        ) {
        Ok(dec) => println("APER round-trip match: \{dec == json}")
        Err(e) => println("APER decode error: \{e.to_display()}")
      }
    }
    Err(e) => println("APER error: \{e.to_display()}")
  }
}
