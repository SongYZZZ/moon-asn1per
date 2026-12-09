// Adversarial malformed-input harness: truncations, bit flips, bombs, illegal determinants, zero panics.

///|
test "adversarial: every single byte truncation (0..len-1) rejected cleanly in UPER and APER" {
  let s = must_parse_schema(
    (
      #|AdvMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Msg ::= SEQUENCE {
      #|    id INTEGER (0..65535),
      #|    name IA5String (SIZE (4..12)),
      #|    raw OCTET STRING (SIZE (4)),
      #|    ...,
      #|    ext INTEGER (0..1000) OPTIONAL
      #|  }
      #|END
    ),
  )
  let budget = CodecBudget::default()
  let j = "{\"id\":12345,\"name\":\"TESTMSG\",\"raw\":\"deadbeef\",\"ext\":777}"
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    let bytes = match encode_json_per(s, "Msg", j, variants[vi], budget) {
      Ok(r) => r.bytes
      Err(e) => abort(e.to_display())
    }
    for cut = 0; cut < bytes.length(); cut = cut + 1 {
      let trunc : Array[Byte] = []
      for k = 0; k < cut; k = k + 1 {
        trunc.push(bytes[k])
      }
      match decode_per(s, "Msg", trunc, variants[vi], budget) {
        Ok(_) =>
          assert_true(false, msg="expected error on truncation len=\{cut}")
        Err(_) => ()
      }
    }
  }
}

///|
test "adversarial: single-bit flip sweep over entire payload never panics" {
  let s = must_parse_schema(
    (
      #|FlipMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Frame ::= SEQUENCE {
      #|    mode ENUMERATED { a(0), b(1), c(2), ..., d(3) },
      #|    val INTEGER (0..500),
      #|    code IA5String (FROM ("0".."9" | "A".."F")) (SIZE (4)),
      #|    opt BOOLEAN OPTIONAL,
      #|    ...
      #|  }
      #|END
    ),
  )
  let budget = CodecBudget::default()
  let j = "{\"mode\":\"d\",\"val\":250,\"code\":\"A1B2\",\"opt\":true}"
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    let orig = match encode_json_per(s, "Frame", j, variants[vi], budget) {
      Ok(r) => r.bytes
      Err(e) => abort(e.to_display())
    }
    let total_bits = orig.length() * 8
    for bit = 0; bit < total_bits; bit = bit + 1 {
      let mutated : Array[Byte] = []
      for k = 0; k < orig.length(); k = k + 1 {
        mutated.push(orig[k])
      }
      let bi = bit / 8
      let shift = 7 - bit % 8
      mutated[bi] = (mutated[bi].to_int() ^ (1 << shift)).to_byte()
      // Must return either Ok or Err — never panic!
      let _ = decode_per(s, "Frame", mutated, variants[vi], budget)
    }
  }
  assert_true(true)
}

///|
test "adversarial: 300 random fuzz byte buffers never panic decoder" {
  let s = must_parse_schema(
    (
      #|FuzzMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Root ::= SEQUENCE {
      #|    c CHOICE { x INTEGER (0..100), y OCTET STRING (SIZE (0..32)), ..., z UTF8String },
      #|    list SEQUENCE (SIZE (0..10, ...)) OF INTEGER (-50..50, ...),
      #|    ...
      #|  }
      #|END
    ),
  )
  let rng = DetPrng::new(99991)
  let budget = CodecBudget::default().with_max_items(256).with_max_fragments(4)
  for i = 0; i < 300; i = i + 1 {
    let len = rng.next_range(0, 40)
    let buf = rng.next_bytes(len)
    let _ = decode_per(s, "Root", buf, variant_uper(), budget)
    let _ = decode_per(s, "Root", buf, variant_aper(), budget)
  }
  assert_true(true)
}

///|
test "adversarial: illegal fragmented length multipliers 0xC0 and 0xC5..0xFF rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OCTET STRING END",
  )
  let budget = CodecBudget::default()
  let bad_hdrs : Array[Byte] = [b'\xC0', b'\xC5', b'\xC6', b'\xFF']
  for i = 0; i < bad_hdrs.length(); i = i + 1 {
    match decode_per(s, "O", [bad_hdrs[i], b'\x00'], variant_uper(), budget) {
      Ok(_) => assert_true(false, msg="expected InvalidLengthDeterminant")
      Err(e) =>
        inspect(e.kind().to_string(), content="InvalidLengthDeterminant")
    }
  }
}

///|
test "adversarial: constrained integer decoded value exceeding upper bound rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (0..2) END",
  )
  let budget = CodecBudget::default()
  // 2 bits: 11 (3) > 2 -> OutOfRange!
  match decode_per(s, "I", [b'\xC0'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
}

///|
test "adversarial: ENUMERATED decoded root index out of range rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), b(1), c(2) } END",
  )
  let budget = CodecBudget::default()
  // 3 items -> 2 bits; 11 (3) out of range!
  match decode_per(s, "E", [b'\xC0'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
}

///|
test "adversarial: ENUMERATED unknown extension index rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), ..., b(1) } END",
  )
  let budget = CodecBudget::default()
  // ext=1, ns_small=5 -> 1_0_000101 = 0x85
  match decode_per(s, "E", [b'\x85'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected InvalidExtension")
    Err(e) => inspect(e.kind().to_string(), content="InvalidExtension")
  }
}

///|
test "adversarial: CHOICE unknown root index and unknown extension index rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { a NULL, b NULL, c NULL, ..., d NULL } END",
  )
  let budget = CodecBudget::default()
  // ext=0 + 11 (idx 3 > 2) -> 01100000 = 0x60
  match decode_per(s, "C", [b'\x60'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange on CHOICE root")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
  // ext=1 + ns_small(2) + open type (1 byte 0x00) -> 1_0_000010 = 0x82, 0x01, 0x00
  match
    decode_per(s, "C", [b'\x82', b'\x01', b'\x00'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected InvalidExtension on CHOICE ext")
    Err(e) => inspect(e.kind().to_string(), content="InvalidExtension")
  }
}

///|
test "adversarial: invalid UTF-8 bytes in UTF8String rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN U ::= UTF8String END",
  )
  let budget = CodecBudget::default()
  // len=2, invalid UTF-8 0xFF 0xFE
  match
    decode_per(s, "U", [b'\x02', b'\xFF', b'\xFE'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected InvalidAlphabetChar on bad UTF-8")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
}

///|
test "adversarial: invalid permitted alphabet index on wire rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String (FROM (\"ABC\")) (SIZE (1)) END",
  )
  let budget = CodecBudget::default()
  // 3 chars -> 2 bits; index 3 (11 -> 0xC0) is invalid!
  match decode_per(s, "S", [b'\xC0'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected InvalidAlphabetChar")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
}

///|
test "adversarial: invalid NumericString index 11..15 on wire rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN N ::= NumericString (SIZE (1)) END",
  )
  let budget = CodecBudget::default()
  // 11 chars -> 4 bits; 0xF0 (15) invalid!
  match decode_per(s, "N", [b'\xF0'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected InvalidAlphabetChar")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
}

///|
test "adversarial: integer > 8 octets triggers IntegerOverflow" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER END",
  )
  let budget = CodecBudget::default()
  let buf : Array[Byte] = [
    b'\x09', b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08',
    b'\x09',
  ]
  match decode_per(s, "I", buf, variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected IntegerOverflow")
    Err(e) => inspect(e.kind().to_string(), content="IntegerOverflow")
  }
}

///|
test "adversarial: zero-length unconstrained integer rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER END",
  )
  let budget = CodecBudget::default()
  match decode_per(s, "I", [b'\x00'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected error on 0-octet int")
    Err(_) => assert_true(true)
  }
}

///|
test "adversarial: depth bomb rejected by max_depth budget" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Node ::= SEQUENCE { next Node OPTIONAL } END",
  )
  let tight = CodecBudget::default().with_max_depth(5)
  match decode_per(s, "Node", [b'\xFF', b'\xFF'], variant_uper(), tight) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
}

///|
test "adversarial: max_items budget stops huge SEQUENCE OF length claim" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SEQUENCE OF BOOLEAN END",
  )
  let tight = CodecBudget::default().with_max_items(10)
  // Length determinant says 50 items (0x32), followed by 7 bytes
  match
    decode_per(
      s,
      "L",
      [b'\x32', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00'],
      variant_uper(),
      tight,
    ) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on max_items")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
}

///|
test "adversarial: max_string_len budget stops oversized string decode" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String END",
  )
  let tight = CodecBudget::default().with_max_string_len(4)
  // Length 10
  match
    decode_per(
      s,
      "S",
      [
        b'\x0A', b'\x41', b'\x41', b'\x41', b'\x41', b'\x41', b'\x41', b'\x41', b'\x41',
        b'\x41',
      ],
      variant_uper(),
      tight,
    ) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on max_string_len")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
}

///|
test "adversarial: max_fragments budget stops multi-fragment payload" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OCTET STRING END",
  )
  let raw : Array[Byte] = []
  for i = 0; i < 32768; i = i + 1 {
    raw.push((i & 0xFF).to_byte())
  }
  let big_budget = CodecBudget::default()
  let wire = match
    encode_per(s, "O", PerValue::OctetVal(raw), variant_uper(), big_budget) {
    Ok(b) => b
    Err(e) => abort(e.to_display())
  }
  // 32768 is 1 fragment (0xC2); try 80000 (2 fragments: 65536 + 16384? Wait: 65536 + 14464 = 1 frag; 82000 = 65536 + 16384 + 80 = 2 frags!)
  let raw2 : Array[Byte] = []
  for i = 0; i < 82000; i = i + 1 {
    raw2.push((i & 0xFF).to_byte())
  }
  let wire2 = match
    encode_per(s, "O", PerValue::OctetVal(raw2), variant_uper(), big_budget) {
    Ok(b) => b
    Err(e) => abort(e.to_display())
  }
  let _ = wire
  let tight = CodecBudget::default().with_max_fragments(1)
  match decode_per(s, "O", wire2, variant_uper(), tight) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on max_fragments")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
}

///|
test "adversarial: APER non-zero alignment padding bit inside payload rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, x INTEGER (0..255) } END",
  )
  let budget = CodecBudget::default()
  // Valid APER for f=true, x=0x55 is 0x80 0x55. Setting bit 3 (alignment pad) to 1 -> 0x90 0x55!
  match decode_per(s, "S", [b'\x90', b'\x55'], variant_aper(), budget) {
    Ok(_) =>
      assert_true(
        false,
        msg="expected NonZeroTrailingBits on APER alignment pad",
      )
    Err(e) => inspect(e.kind().to_string(), content="NonZeroTrailingBits")
  }
}

///|
test "adversarial: non-zero padding inside Open Type extension rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ..., e BOOLEAN OPTIONAL } END",
  )
  let budget = CodecBudget::default()
  let wire = match
    encode_json_per(s, "S", "{\"a\":true,\"e\":true}", variant_uper(), budget) {
    Ok(r) => r.bytes
    Err(e) => abort(e.to_display())
  }
  // Last byte contains the Open Type for e=true (10000000 = 0x80) aligned inside the bit stream;
  // flip LSB of open type content!
  let bad = wire.copy()
  bad[bad.length() - 1] = (bad[bad.length() - 1].to_int() | 0x01).to_byte()
  match decode_per(s, "S", bad, variant_uper(), budget) {
    Ok(_) =>
      assert_true(
        false,
        msg="expected rejection on corrupted extension padding",
      )
    Err(_) => assert_true(true)
  }
}

///|
test "adversarial: 0-bit message with non-zero byte rejected when strict" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN N ::= NULL END",
  )
  let budget = CodecBudget::default()
  match decode_per(s, "N", [b'\x01'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected NonZeroTrailingBits")
    Err(e) => inspect(e.kind().to_string(), content="NonZeroTrailingBits")
  }
}

///|
test "adversarial: JSON deep nesting rejected without stack overflow" {
  let sb = StringBuilder::new()
  for _i = 0; _i < 80; _i = _i + 1 {
    sb.write_char('[')
  }
  for _i = 0; _i < 80; _i = _i + 1 {
    sb.write_char(']')
  }
  match parse_json_value(sb.to_string()) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on deep JSON")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
}

///|
test "adversarial: JSON integer overflow rejected" {
  match parse_json_value("99999999999999999999999999999") {
    Ok(_) => assert_true(false, msg="expected IntegerOverflow")
    Err(e) => inspect(e.kind().to_string(), content="IntegerOverflow")
  }
}

///|
test "adversarial: ASN.1 parser rejects deep nesting, bad FROM range, and malformed extensions" {
  let bad1 = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { [[ a BOOLEAN ]] } END"
  match parse_asn1_module(bad1) {
    Ok(_) => assert_true(false, msg="expected SyntaxError on [[ before ...")
    Err(e) => inspect(e.kind().to_string(), content="SyntaxError")
  }
  let bad2 = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String (FROM (\"Z\"..\"A\")) END"
  match parse_asn1_module(bad2) {
    Ok(_) =>
      assert_true(
        false,
        msg="expected InvalidConstraint on reversed FROM range",
      )
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let bad3 = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { ..., [[ ]] } END"
  match parse_asn1_module(bad3) {
    Ok(_) =>
      assert_true(
        false,
        msg="expected InvalidConstraint on empty extension group",
      )
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let bad4 = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= CHOICE { } END"
  match parse_asn1_module(bad4) {
    Ok(_) =>
      assert_true(false, msg="expected InvalidConstraint on empty CHOICE")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let bad5 = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= ENUMERATED { } END"
  match parse_asn1_module(bad5) {
    Ok(_) =>
      assert_true(false, msg="expected InvalidConstraint on empty ENUMERATED")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "adversarial: CLI handles unknown commands, missing flags, and bad inputs without panic" {
  assert_true(run_cli(["nope"]).has_prefix("{\"ok\":false"), msg="unknown cmd")
  assert_true(
    run_cli(["encode", "--variant"]).has_prefix("{\"ok\":false"),
    msg="missing variant",
  )
  assert_true(
    run_cli(["encode", "--variant", "xer", "s", "r", "v"]).has_prefix(
      "{\"ok\":false",
    ),
    msg="bad variant",
  )
  assert_true(
    run_cli(["trace", "--format", "xml", "s", "r", "v"]).has_prefix(
      "{\"ok\":false",
    ),
    msg="bad format",
  )
  assert_true(
    run_cli(["bench", "0"]).has_prefix("{\"ok\":false"),
    msg="bench 0",
  )
  assert_true(
    run_cli(["decode", "M DEFINITIONS ::= BEGIN B ::= BOOLEAN END", "B", "zz"]).has_prefix(
      "{\"ok\":false",
    ),
    msg="bad hex",
  )
}
