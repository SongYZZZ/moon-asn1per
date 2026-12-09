///|
fn main {
  let asn =
    #|TraceDemo DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  SensorPacket ::= SEQUENCE {
    #|    seqNum INTEGER (0..63),
    #|    alert BOOLEAN,
    #|    channel INTEGER (1..16) OPTIONAL,
    #|    readings SEQUENCE (SIZE (1..4)) OF INTEGER (-50..50),
    #|    ...
    #|  }
    #|END
  let json = "{\"seqNum\":42,\"alert\":true,\"channel\":7,\"readings\":[-12,0,37]}"
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  println("=== Example 5: bit_trace (field-level bit-offset table) ===")
  match
    @per.encode_json_per(
      schema,
      "SensorPacket",
      json,
      @per.variant_uper(),
      budget,
    ) {
    Ok(enc) => {
      println(
        "Encoded hex: \{@per.bytes_to_hex(enc.bytes)} (\{enc.total_bits} payload bits)",
      )
      println(@per.format_trace_table(enc.trace))
    }
    Err(e) => println("encode error: \{e.to_display()}")
  }
}
