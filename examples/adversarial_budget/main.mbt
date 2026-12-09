///|
fn main {
  let asn =
    #|GuardMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Node ::= SEQUENCE {
    #|    val INTEGER (0..15),
    #|    next Node OPTIONAL
    #|  }
    #|  Small ::= SEQUENCE {
    #|    flag BOOLEAN,
    #|    code INTEGER (0..7)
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
  println(
    "=== Example 10: adversarial_budget (rejecting malformed & bomb inputs) ===",
  )
  // 1. Truncated bitstream (empty)
  match @per.decode_per(schema, "Small", [], @per.variant_uper(), budget) {
    Ok(_) => println("UNEXPECTED OK on truncated input")
    Err(e) => println("1. Truncated input rejected : \{e.to_display()}")
  }
  // 2. Non-zero trailing padding bits: valid 4-bit payload 1_010 -> 0xA0; corrupt bit 7 -> 0xA1
  match
    @per.decode_per(schema, "Small", [b'\xA1'], @per.variant_uper(), budget) {
    Ok(_) => println("UNEXPECTED OK on non-zero trailing bits")
    Err(e) => println("2. Non-zero trailing pad    : \{e.to_display()}")
  }
  // 3. Range overflow on encode (code = 99 outside 0..7)
  match
    @per.encode_json_per(
      schema,
      "Small",
      "{\"flag\":true,\"code\":99}",
      @per.variant_uper(),
      budget,
    ) {
    Ok(_) => println("UNEXPECTED OK on range overflow")
    Err(e) => println("3. Range overflow rejected  : \{e.to_display()}")
  }
  // 4. Depth bomb: all-1 bits force recursive Node.next=present until max_depth trips!
  let tight = @per.CodecBudget::default().with_max_depth(4)
  let bomb : Array[Byte] = [
    b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\xFF',
  ]
  match @per.decode_per(schema, "Node", bomb, @per.variant_uper(), tight) {
    Ok(_) => println("UNEXPECTED OK on depth bomb")
    Err(e) => println("4. Depth bomb stopped       : \{e.to_display()}")
  }
  // 5. Bit budget exceeded
  let tiny = @per.CodecBudget::default().with_max_bits(8)
  match
    @per.decode_per(
      schema,
      "Small",
      [b'\xA0', b'\x00'],
      @per.variant_uper(),
      tiny,
    ) {
    Ok(_) => println("UNEXPECTED OK on bit budget")
    Err(e) => println("5. Bit budget enforced      : \{e.to_display()}")
  }
}
