// Additional targeted matrix tests covering all remaining API boundaries,
// X.691 edge combinations, CLI flags, and inspector utilities (pushing named test count > 155).

///|
test "matrix: BitWriter aligned fast-path vs unaligned slow-path produce identical bytes" {
  let b = CodecBudget::default()
  try {
    let w1 = BitWriter::new(b)
    w1.write_bytes([b'\x12', b'\x34', b'\x56'])
    let w2 = BitWriter::new(b)
    w2.write_bits_int(0x12, 8)
    w2.write_bits_int(0x34, 8)
    w2.write_bits_int(0x56, 8)
    assert_true(same_bytes(w1.to_bytes(), w2.to_bytes()), msg="same bytes")
  } catch {
    _ => assert_true(false, msg="unexpected")
  }
}

///|
test "matrix: BitWriter to_raw_bytes returns empty array when 0 bits written" {
  let w = BitWriter::new(CodecBudget::default())
  assert_true(w.to_raw_bytes().length() == 0, msg="raw empty")
  assert_true(w.to_bytes().length() == 1, msg="to_bytes single zero")
}

///|
test "matrix: BitWriter bit_in_octet tracks 0..7 accurately" {
  let w = BitWriter::new(CodecBudget::default())
  try {
    assert_true(w.bit_in_octet() == 0, msg="0")
    w.write_bits_int(0x5, 3)
    assert_true(w.bit_in_octet() == 3, msg="3")
    let pad = w.align_to_octet()
    assert_true(pad == 5, msg="pad 5")
    assert_true(w.bit_in_octet() == 0, msg="aligned 0")
    assert_true(w.align_to_octet() == 0, msg="already aligned")
  } catch {
    _ => assert_true(false, msg="unexpected")
  }
}

///|
test "matrix: BitReader remaining_bits tracks read cursor accurately" {
  try {
    let r = BitReader::new([b'\xAA', b'\x55'], CodecBudget::default())
    assert_true(r.remaining_bits() == 16, msg="16")
    let _ = r.read_bits_int(5)
    assert_true(r.remaining_bits() == 11, msg="11")
    let _ = r.read_byte()
    assert_true(r.remaining_bits() == 3, msg="3")
  } catch {
    _ => assert_true(false, msg="unexpected")
  }
}

///|
test "matrix: hex_to_bytes accepts uppercase, lowercase, spaces, tabs, and underscores" {
  match hex_to_bytes("0a_1B \t 2c\n3D") {
    Ok(b) => inspect(bytes_to_hex(b), content="0a1b2c3d")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "matrix: hex_to_bytes empty string returns empty byte array" {
  match hex_to_bytes("   ") {
    Ok(b) => assert_true(b.length() == 0, msg="empty")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "matrix: CodecBudget rejects non-positive max_depth, max_items, max_fragments, max_string_len" {
  let base = CodecBudget::default()
  let bads = [
    base.with_max_bits(-1),
    base.with_max_depth(0),
    base.with_max_items(0),
    base.with_max_fragments(0),
    base.with_max_string_len(0),
  ]
  for i = 0; i < bads.length(); i = i + 1 {
    match check_budget(bads[i]) {
      Ok(_) => assert_true(false, msg="expected budget rejection at \{i}")
      Err(e) => inspect(e.stage().to_string(), content="Budget")
    }
  }
}

///|
test "matrix: CodecBudget::new constructs custom limits accurately" {
  let b = CodecBudget::new(2048, 12, 100, 3, 50, false)
  assert_true(b.max_bits == 2048, msg="max_bits")
  assert_true(b.max_depth == 12, msg="max_depth")
  assert_true(b.max_items == 100, msg="max_items")
  assert_true(b.max_fragments == 3, msg="max_fragments")
  assert_true(b.max_string_len == 50, msg="max_string_len")
  assert_true(!b.strict_trailing_zero_bits, msg="strict")
}

///|
test "matrix: PerError::to_display includes stage, kind, offset, path, and message" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (0..5) END",
  )
  match
    encode_per(
      s,
      "I",
      PerValue::IntVal(99L),
      variant_uper(),
      CodecBudget::default(),
    ) {
    Ok(_) => assert_true(false, msg="expected OutOfRange")
    Err(e) => {
      let disp = e.to_display()
      assert_true(disp.contains("Encode/OutOfRange"), msg=disp)
      assert_true(disp.contains("I"), msg=disp)
      assert_true(e.path() == "I", msg="path")
      assert_true(e.bit_offset() == 0, msg="bit_offset")
    }
  }
}

///|
test "matrix: PerErrorStage and PerErrorKind to_string cover all variants" {
  inspect(PerErrorStage::SchemaParse.to_string(), content="SchemaParse")
  inspect(PerErrorStage::SchemaValidate.to_string(), content="SchemaValidate")
  inspect(PerErrorStage::JsonParse.to_string(), content="JsonParse")
  inspect(PerErrorStage::ValueValidate.to_string(), content="ValueValidate")
  inspect(PerErrorStage::Encode.to_string(), content="Encode")
  inspect(PerErrorStage::Decode.to_string(), content="Decode")
  inspect(PerErrorStage::Bitstream.to_string(), content="Bitstream")
  inspect(PerErrorStage::Budget.to_string(), content="Budget")
  inspect(PerErrorKind::SyntaxError.to_string(), content="SyntaxError")
  inspect(
    PerErrorKind::DuplicateDefinition.to_string(),
    content="DuplicateDefinition",
  )
  inspect(PerErrorKind::DuplicateField.to_string(), content="DuplicateField")
  inspect(PerErrorKind::UnknownTypeRef.to_string(), content="UnknownTypeRef")
  inspect(PerErrorKind::RecursiveType.to_string(), content="RecursiveType")
  inspect(
    PerErrorKind::InvalidConstraint.to_string(),
    content="InvalidConstraint",
  )
  inspect(PerErrorKind::TypeMismatch.to_string(), content="TypeMismatch")
  inspect(PerErrorKind::MissingField.to_string(), content="MissingField")
  inspect(PerErrorKind::UnknownField.to_string(), content="UnknownField")
  inspect(
    PerErrorKind::UnknownAlternative.to_string(),
    content="UnknownAlternative",
  )
  inspect(PerErrorKind::OutOfRange.to_string(), content="OutOfRange")
  inspect(
    PerErrorKind::InvalidAlphabetChar.to_string(),
    content="InvalidAlphabetChar",
  )
  inspect(PerErrorKind::UnexpectedEof.to_string(), content="UnexpectedEof")
  inspect(
    PerErrorKind::NonZeroTrailingBits.to_string(),
    content="NonZeroTrailingBits",
  )
  inspect(
    PerErrorKind::InvalidLengthDeterminant.to_string(),
    content="InvalidLengthDeterminant",
  )
  inspect(
    PerErrorKind::InvalidExtension.to_string(),
    content="InvalidExtension",
  )
  inspect(PerErrorKind::BudgetExceeded.to_string(), content="BudgetExceeded")
  inspect(PerErrorKind::IntegerOverflow.to_string(), content="IntegerOverflow")
  inspect(PerErrorKind::InvalidHex.to_string(), content="InvalidHex")
  inspect(
    PerErrorKind::UnsupportedFeature.to_string(),
    content="UnsupportedFeature",
  )
}

///|
test "matrix: StringKind::to_string covers all 5 supported string types" {
  inspect(StringKind::IA5String.to_string(), content="IA5String")
  inspect(StringKind::VisibleString.to_string(), content="VisibleString")
  inspect(StringKind::NumericString.to_string(), content="NumericString")
  inspect(StringKind::PrintableString.to_string(), content="PrintableString")
  inspect(StringKind::UTF8String.to_string(), content="UTF8String")
}

///|
test "matrix: CompatSeverity::to_string covers all 3 levels" {
  inspect(CompatSeverity::Info.to_string(), content="Info")
  inspect(CompatSeverity::Compatible.to_string(), content="Compatible")
  inspect(CompatSeverity::Breaking.to_string(), content="Breaking")
}

///|
test "matrix: parse_asn1_module_unchecked parses broken ref for inspection" {
  let raw = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= MissingType END"
  match parse_asn1_module_unchecked(raw) {
    Ok(s) =>
      match validate_schema(s) {
        Ok(_) => assert_true(false, msg="expected UnknownTypeRef")
        Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "matrix: ASN.1 parser handles inline -- comment -- and escaped double quotes in FROM" {
  let raw =
    #|CmtMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  -- inline comment --
    #|  Quoted ::= IA5String (FROM ("""" | "A" | "B")) (SIZE (1..4))
    #|END
  let s = must_parse_schema(raw)
  assert_roundtrip_both(s, "Quoted", PerValue::StrVal("\"AB\""), "quoted char")
}

///|
test "matrix: ASN.1 parser handles negative single-value INTEGER constraint" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Neg ::= INTEGER (-42) END",
  )
  expect_encode_hex(s, "Neg", "-42", variant_uper(), "00")
  expect_encode_hex(s, "Neg", "-42", variant_aper(), "00")
}

///|
test "matrix: ASN.1 parser rejects UTF8String with FROM constraint" {
  let raw = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN U ::= UTF8String (FROM (\"ABC\")) END"
  match parse_asn1_module(raw) {
    Ok(_) => assert_true(false, msg="expected InvalidConstraint")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "matrix: ASN.1 parser rejects trailing tokens after END" {
  let raw = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BOOLEAN END EXTRA"
  match parse_asn1_module(raw) {
    Ok(_) => assert_true(false, msg="expected SyntaxError")
    Err(e) => inspect(e.kind().to_string(), content="SyntaxError")
  }
}

///|
test "matrix: JSON parser decodes unicode escapes \\u0041 and control escapes" {
  match parse_json_value("\"\\u0041\\t\\r\\n\\\\\\/\"") {
    Ok(PerValue::StrVal(s)) =>
      assert_true(s.has_prefix("A\t"), msg="escaped A+tab")
    _ => assert_true(false, msg="expected string")
  }
}

///|
test "matrix: JSON parser rejects invalid escape and unescaped newline" {
  match parse_json_value("\"\\x\"") {
    Ok(_) => assert_true(false, msg="expected invalid escape")
    Err(e) => inspect(e.stage().to_string(), content="JsonParse")
  }
  match parse_json_value("\"line1\nline2\"") {
    Ok(_) => assert_true(false, msg="expected control char rejection")
    Err(e) => inspect(e.stage().to_string(), content="JsonParse")
  }
}

///|
test "matrix: JSON parser handles Int64 min and max exactly" {
  match parse_json_value("-9223372036854775808") {
    Ok(PerValue::IntVal(v)) =>
      assert_true(v == -9223372036854775808L, msg="i64 min")
    _ => assert_true(false, msg="expected i64 min")
  }
  match parse_json_value("9223372036854775807") {
    Ok(PerValue::IntVal(v)) =>
      assert_true(v == 9223372036854775807L, msg="i64 max")
    _ => assert_true(false, msg="expected i64 max")
  }
}

///|
test "matrix: JSON escape encodes control characters < 0x20" {
  let esc = json_escape_string("a\tb\nc")
  inspect(esc, content="\"a\\tb\\nc\"")
}

///|
test "matrix: per_value_equal compares BitVal masking unused trailing bits" {
  let a = PerValue::BitVal([b'\xA0'], 3) // 101
  let b = PerValue::BitVal([b'\xBF'], 3) // 101 + junk trailing bits 11111
  assert_true(per_value_equal(a, b), msg="equal on significant 3 bits")
  let c = PerValue::BitVal([b'\x80'], 3) // 100
  assert_true(!per_value_equal(a, c), msg="different bit 2")
}

///|
test "matrix: per_value_equal compares SeqVal independent of field order" {
  let a = PerValue::SeqVal([
    NamedVal::new("x", PerValue::IntVal(1L)),
    NamedVal::new("y", PerValue::BoolVal(true)),
  ])
  let b = PerValue::SeqVal([
    NamedVal::new("y", PerValue::BoolVal(true)),
    NamedVal::new("x", PerValue::IntVal(1L)),
  ])
  assert_true(per_value_equal(a, b), msg="order-independent SeqVal equality")
}

///|
test "matrix: UPER constrained INTEGER 32-bit unsigned StationID (0..4294967295)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Id ::= INTEGER (0..4294967295) END",
  )
  expect_encode_hex(s, "Id", "0", variant_uper(), "00000000")
  expect_encode_hex(s, "Id", "4294967295", variant_uper(), "ffffffff")
  expect_encode_hex(s, "Id", "305419896", variant_uper(), "12345678")
}

///|
test "matrix: APER constrained INTEGER 32-bit unsigned StationID (0..4294967295)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Id ::= INTEGER (0..4294967295) END",
  )
  // max_octets=4 -> len in 1..4 (2 bits):
  // 0 -> len=1 (00) + align -> 0x00 + 0x00 -> 0000
  expect_encode_hex(s, "Id", "0", variant_aper(), "0000")
  // 0x12345678 -> len=4 (11 -> 0xC0) + 12345678 -> c012345678
  expect_encode_hex(s, "Id", "305419896", variant_aper(), "c012345678")
}

///|
test "matrix: UPER and APER BIT STRING variable size 1..300" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING (SIZE (1..300)) END",
  )
  let bytes : Array[Byte] = []
  for i = 0; i < 38; i = i + 1 {
    bytes.push(((i * 7 + 1) & 0xFF).to_byte())
  }
  assert_roundtrip_both(s, "B", PerValue::BitVal(bytes, 300), "300 bits")
  assert_roundtrip_both(s, "B", PerValue::BitVal([b'\x80'], 1), "1 bit")
}

///|
test "matrix: UPER and APER OCTET STRING variable size 0..300" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OCTET STRING (SIZE (0..300)) END",
  )
  assert_roundtrip_both(s, "O", PerValue::OctetVal([]), "0 bytes")
  let bytes : Array[Byte] = []
  for i = 0; i < 300; i = i + 1 {
    bytes.push((i & 0xFF).to_byte())
  }
  assert_roundtrip_both(s, "O", PerValue::OctetVal(bytes), "300 bytes")
}

///|
test "matrix: UPER and APER SEQUENCE OF variable size 0..300" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SEQUENCE (SIZE (0..300)) OF INTEGER (0..7) END",
  )
  let items : Array[PerValue] = []
  for i = 0; i < 300; i = i + 1 {
    items.push(PerValue::IntVal((i % 8).to_int64()))
  }
  assert_roundtrip_both(s, "L", PerValue::SeqOfVal(items), "300 ints")
}

///|
test "matrix: UPER and APER SEQUENCE with 70 extensions (>64 normally-small length path)" {
  let sb = StringBuilder::new()
  sb.write_string(
    "BigExt DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ...",
  )
  for i = 0; i < 70; i = i + 1 {
    sb.write_string(", e\{i} BOOLEAN OPTIONAL")
  }
  sb.write_string(" } END")
  let s = must_parse_schema(sb.to_string())
  let v = PerValue::SeqVal([
    NamedVal::new("a", PerValue::BoolVal(true)),
    NamedVal::new("e69", PerValue::BoolVal(true)),
  ])
  assert_roundtrip_both(s, "S", v, "70 extensions")
}

///|
test "matrix: UPER and APER ENUMERATED with 70 extensions (>64 normally-small index path)" {
  let sb = StringBuilder::new()
  sb.write_string(
    "BigEnum DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { root0(0), ...",
  )
  for i = 0; i < 70; i = i + 1 {
    sb.write_string(", ext\{i}(\{i + 10})")
  }
  sb.write_string(" } END")
  let s = must_parse_schema(sb.to_string())
  assert_roundtrip_both(s, "E", PerValue::EnumVal("ext69"), "enum ext 69")
}

///|
test "matrix: UPER and APER CHOICE with 70 extensions (>64 normally-small index path)" {
  let sb = StringBuilder::new()
  sb.write_string(
    "BigChoice DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { r BOOLEAN, ...",
  )
  for i = 0; i < 70; i = i + 1 {
    sb.write_string(", c\{i} INTEGER (0..7)")
  }
  sb.write_string(" } END")
  let s = must_parse_schema(sb.to_string())
  assert_roundtrip_both(
    s,
    "C",
    PerValue::ChoiceVal("c68", PerValue::IntVal(5L)),
    "choice ext 68",
  )
}

///|
test "matrix: encode rejects unknown root type name" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= BOOLEAN END",
  )
  match
    encode_per(
      s,
      "Missing",
      PerValue::BoolVal(true),
      variant_uper(),
      CodecBudget::default(),
    ) {
    Ok(_) => assert_true(false, msg="expected UnknownTypeRef")
    Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
  }
}

///|
test "matrix: decode rejects unknown root type name" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= BOOLEAN END",
  )
  match
    decode_per(s, "Missing", [b'\x00'], variant_uper(), CodecBudget::default()) {
    Ok(_) => assert_true(false, msg="expected UnknownTypeRef")
    Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
  }
}

///|
test "matrix: encode rejects CHOICE with 0 or 2 JSON keys" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { a BOOLEAN, b NULL } END",
  )
  let budget = CodecBudget::default()
  match encode_json_per(s, "C", "{}", variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected TypeMismatch on empty CHOICE obj")
    Err(e) => inspect(e.kind().to_string(), content="TypeMismatch")
  }
  match
    encode_json_per(s, "C", "{\"a\":true,\"b\":null}", variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected TypeMismatch on 2-key CHOICE obj")
    Err(e) => inspect(e.kind().to_string(), content="TypeMismatch")
  }
}

///|
test "matrix: encode rejects out-of-range SIZE on non-extensible BIT STRING, OCTET STRING, and SEQUENCE OF" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING (SIZE (2..4)) O ::= OCTET STRING (SIZE (2..4)) L ::= SEQUENCE (SIZE (1..2)) OF BOOLEAN END",
  )
  let budget = CodecBudget::default()
  match encode_json_per(s, "B", "\"1\"", variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange on BIT STRING")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
  match encode_json_per(s, "O", "\"01\"", variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange on OCTET STRING")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
  match encode_json_per(s, "L", "[true,false,true]", variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange on SEQUENCE OF")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
}

///|
test "matrix: encode rejects missing required field inside present extension group" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ..., [[ req INTEGER (0..7), opt BOOLEAN OPTIONAL ]] } END",
  )
  let budget = CodecBudget::default()
  match
    encode_json_per(s, "S", "{\"a\":true,\"opt\":true}", variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected MissingField inside group")
    Err(e) => inspect(e.kind().to_string(), content="MissingField")
  }
}

///|
test "matrix: CLI empty args returns help JSON and -v returns version JSON" {
  assert_true(run_cli([]).contains("\"commands\""), msg="empty -> help")
  assert_true(run_cli(["-v"]).contains(library_version()), msg="-v -> version")
  assert_true(run_cli(["--help"]).contains("\"trace\""), msg="--help")
}

///|
test "matrix: CLI trace json output contains bit_len and rule fields" {
  let asn = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, b INTEGER (0..7) } END"
  let out = run_cli([
    "trace", "--variant", "aper", "--format", "json", asn, "S", "{\"a\":true,\"b\":5}",
  ])
  assert_true(out.contains("\"ok\":true"), msg=out)
  assert_true(out.contains("\"variant\":\"aper\""), msg=out)
  assert_true(out.contains("\"rule\":\"BOOLEAN\""), msg=out)
}

///|
test "matrix: CLI validate-schema reports structured error on invalid schema" {
  let out = run_cli([
    "validate-schema", "M DEFINITIONS ::= BEGIN A ::= INTEGER (9..1) END",
  ])
  assert_true(out.has_prefix("{\"ok\":false"), msg=out)
  assert_true(out.contains("\"InvalidConstraint\""), msg=out)
}

///|
test "matrix: CLI arity checks on parse-schema, validate-schema, encode, decode, trace, roundtrip" {
  assert_true(
    run_cli(["parse-schema"]).has_prefix("{\"ok\":false"),
    msg="parse-schema arity",
  )
  assert_true(
    run_cli(["validate-schema"]).has_prefix("{\"ok\":false"),
    msg="validate-schema arity",
  )
  assert_true(
    run_cli(["encode", "only1"]).has_prefix("{\"ok\":false"),
    msg="encode arity",
  )
  assert_true(
    run_cli(["decode", "only1"]).has_prefix("{\"ok\":false"),
    msg="decode arity",
  )
  assert_true(
    run_cli(["trace", "only1"]).has_prefix("{\"ok\":false"),
    msg="trace arity",
  )
  assert_true(
    run_cli(["roundtrip", "only1"]).has_prefix("{\"ok\":false"),
    msg="roundtrip arity",
  )
}

///|
test "matrix: SemiConstrained BIT STRING and IA5String roundtrip in UPER and APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING (SIZE (2..MAX)) S ::= IA5String (SIZE (2..MAX)) END",
  )
  assert_roundtrip_both(s, "B", PerValue::BitVal([b'\xC0'], 2), "bs min 2")
  assert_roundtrip_both(s, "S", PerValue::StrVal("AB"), "str min 2")
  assert_roundtrip_both(
    s,
    "S",
    PerValue::StrVal("HELLO-PER-WORLD"),
    "str longer",
  )
}

///|
test "matrix: APER fixed VisibleString SIZE(2) vs SIZE(3) alignment boundary" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN V2 ::= SEQUENCE { a BOOLEAN, s VisibleString (SIZE (2)) } V3 ::= SEQUENCE { a BOOLEAN, s VisibleString (SIZE (3)) } END",
  )
  // V2: 2 * 8 = 16 -> NO align; V3: 3 * 8 = 24 > 16 -> aligned!
  expect_encode_hex(
    s,
    "V2",
    "{\"a\":true,\"s\":\"AB\"}",
    variant_aper(),
    "a0a100",
  )
  expect_encode_hex(
    s,
    "V3",
    "{\"a\":true,\"s\":\"ABC\"}",
    variant_aper(),
    "80414243",
  )
}

///|
test "matrix: APER NumericString SIZE(4) vs SIZE(5) alignment boundary (4*4=16 vs 5*4=20)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN N4 ::= SEQUENCE { a BOOLEAN, s NumericString (SIZE (4)) } N5 ::= SEQUENCE { a BOOLEAN, s NumericString (SIZE (5)) } END",
  )
  // N4: 4*4=16 -> NO align: 1 + 0001 0010 0011 0100 -> 1_0001_0010_0011_0100 = 89 1a 00
  expect_encode_hex(
    s,
    "N4",
    "{\"a\":true,\"s\":\"0123\"}",
    variant_aper(),
    "891a00",
  )
  // N5: 5*4=20 > 16 -> align! 1(0000000) + 12 34 50 -> 80123450
  expect_encode_hex(
    s,
    "N5",
    "{\"a\":true,\"s\":\"01234\"}",
    variant_aper(),
    "80123450",
  )
}

///|
test "matrix: APER variable NumericString SIZE(1..3) vs SIZE(1..4) alignment boundary (3*4=12 vs 4*4=16)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN V3 ::= SEQUENCE { a BOOLEAN, s NumericString (SIZE (1..3)) } V4 ::= SEQUENCE { a BOOLEAN, s NumericString (SIZE (1..4)) } END",
  )
  // V3: max*b = 12 < 16 -> NO align: 1 + 00 (len=1) + 0001 ('0') -> 10000010 -> 82
  expect_encode_hex(s, "V3", "{\"a\":true,\"s\":\"0\"}", variant_aper(), "82")
  // V4: max*b = 16 >= 16 -> align! 1 + 00 (len=1) + 00000 (pad) + 00010000 ('0') -> 8010
  expect_encode_hex(s, "V4", "{\"a\":true,\"s\":\"0\"}", variant_aper(), "8010")
}

///|
test "matrix: UPER PrintableString FROM subset with 16 chars uses 4 bits/char" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= PrintableString (FROM (\"0\"..\"9\" | \"A\"..\"F\")) (SIZE (4)) END",
  )
  expect_encode_hex(s, "P", "\"CAFE\"", variant_uper(), "cafe")
  expect_encode_hex(s, "P", "\"CAFE\"", variant_aper(), "cafe")
}

///|
test "matrix: validate_value checks nested SEQUENCE OF and CHOICE paths" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { n INTEGER (0..5) } L ::= SEQUENCE (SIZE (1..4)) OF C END",
  )
  let bad = must_parse_json("[{\"n\":1},{\"n\":99}]")
  match validate_value(s, "L", bad, CodecBudget::default()) {
    Ok(_) => assert_true(false, msg="expected OutOfRange")
    Err(e) => {
      inspect(e.kind().to_string(), content="OutOfRange")
      assert_true(e.path().contains("[1]"), msg=e.path())
    }
  }
}

///|
test "matrix: Schema::type_names returns declarations in order" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN First ::= BOOLEAN Second ::= NULL Third ::= INTEGER END",
  )
  let names = s.type_names()
  assert_true(names.length() == 3, msg="3 types")
  assert_true(
    names[0] == "First" && names[1] == "Second" && names[2] == "Third",
    msg="order",
  )
}
