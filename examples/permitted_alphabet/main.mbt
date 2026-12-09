///|
fn main {
  let asn =
    #|AlphabetDemo DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  PlainIA5 ::= IA5String (SIZE (12))
    #|  HexCompact ::= IA5String (FROM ("0".."9" | "A".."F")) (SIZE (12))
    #|  DnaCompact ::= VisibleString (FROM ("ACGT")) (SIZE (12))
    #|  DialNum ::= NumericString (SIZE (12))
    #|END
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  let cases : Array[(String, String)] = [
    ("PlainIA5", "DEADBEEF0123"),
    ("HexCompact", "DEADBEEF0123"),
    ("DnaCompact", "ACGTACGTACGT"),
    ("DialNum", "010 88881234"),
  ]
  println(
    "=== Example 7: permitted_alphabet (FROM(...) character-set bit compaction) ===",
  )
  for i = 0; i < cases.length(); i = i + 1 {
    let (root, text) = cases[i]
    match
      @per.encode_per_with_trace(
        schema,
        root,
        @per.PerValue::StrVal(text),
        @per.variant_uper(),
        budget,
      ) {
      Ok(enc) => {
        println(
          "\{root} (\"\{text}\"): \{enc.total_bits} bits (\{enc.bytes.length()} bytes) hex=\{@per.bytes_to_hex(enc.bytes)}",
        )
        match
          @per.decode_per(schema, root, enc.bytes, @per.variant_uper(), budget) {
          Ok(dec) => println("  round-trip: \{@per.value_to_json(dec)}")
          Err(e) => println("  decode error: \{e.to_display()}")
        }
      }
      Err(e) => println("encode error: \{e.to_display()}")
    }
  }
}
