// Comprehensive ITU-T X.691 worked examples and edge-case unit tests across UPER & APER.

///|
test "X.691 §12 BOOLEAN true and false in UPER and APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BOOLEAN END",
  )
  expect_encode_hex(s, "B", "true", variant_uper(), "80")
  expect_encode_hex(s, "B", "false", variant_uper(), "00")
  expect_encode_hex(s, "B", "true", variant_aper(), "80")
  expect_encode_hex(s, "B", "false", variant_aper(), "00")
}

///|
test "X.691 §18 NULL produces single 0x00 octet at top level" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN N ::= NULL END",
  )
  expect_encode_hex(s, "N", "null", variant_uper(), "00")
  expect_encode_hex(s, "N", "null", variant_aper(), "00")
}

///|
test "X.691 §13 single-value constrained INTEGER uses 0 bits" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a INTEGER (7..7), b BOOLEAN } END",
  )
  expect_encode_hex(s, "S", "{\"a\":7,\"b\":true}", variant_uper(), "80")
  expect_encode_hex(s, "S", "{\"a\":7,\"b\":true}", variant_aper(), "80")
}

///|
test "X.691 §13 1-bit constrained INTEGER (0..1)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (0..1) END",
  )
  expect_encode_hex(s, "I", "0", variant_uper(), "00")
  expect_encode_hex(s, "I", "1", variant_uper(), "80")
  expect_encode_hex(s, "I", "1", variant_aper(), "80")
}

///|
test "X.691 §13 negative constrained INTEGER (-10..10)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (-10..10) END",
  )
  // span=21 -> 5 bits; -10 -> 0 (00000 -> 00), 0 -> 10 (01010 -> 50), 10 -> 20 (10100 -> a0)
  expect_encode_hex(s, "I", "-10", variant_uper(), "00")
  expect_encode_hex(s, "I", "0", variant_uper(), "50")
  expect_encode_hex(s, "I", "10", variant_uper(), "a0")
}

///|
test "X.691 §13 constrained INTEGER range 255 vs 256 APER alignment difference" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= SEQUENCE { f BOOLEAN, x INTEGER (0..254) } B ::= SEQUENCE { f BOOLEAN, x INTEGER (0..255) } END",
  )
  // Range 255 (0..254): unaligned in APER -> 1 + 0x55 (01010101) = 10101010 1(0000000) -> aa80
  expect_encode_hex(s, "A", "{\"f\":true,\"x\":85}", variant_aper(), "aa80")
  // Range 256 (0..255): aligned in APER -> 1(0000000) + 0x55 -> 8055
  expect_encode_hex(s, "B", "{\"f\":true,\"x\":85}", variant_aper(), "8055")
  // Both unaligned in UPER -> aa80
  expect_encode_hex(s, "B", "{\"f\":true,\"x\":85}", variant_uper(), "aa80")
}

///|
test "X.691 §13 constrained INTEGER range 65536 (0..65535) in UPER vs APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, x INTEGER (0..65535) } END",
  )
  expect_encode_hex(s, "S", "{\"f\":true,\"x\":4660}", variant_aper(), "801234")
  // UPER: 1 + 00010010 00110100 = 10001001 00011010 0(0000000) -> 891a00
  expect_encode_hex(s, "S", "{\"f\":true,\"x\":4660}", variant_uper(), "891a00")
}

///|
test "X.691 §13 constrained INTEGER > 65536 indefinite-length APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (0..1000000) END",
  )
  // delta=0 -> 1 octet (len=1 -> delta=0 -> 00) -> align 0x00 -> 0x00 -> 0000
  expect_encode_hex(s, "I", "0", variant_aper(), "0000")
  // delta=256 -> 2 octets (len=2 -> delta=1 -> 01) -> align 0x40 -> 0100 -> 400100
  expect_encode_hex(s, "I", "256", variant_aper(), "400100")
  // delta=65536 -> 3 octets (len=3 -> delta=2 -> 10) -> align 0x80 -> 010000 -> 80010000
  expect_encode_hex(s, "I", "65536", variant_aper(), "80010000")
}

///|
test "X.691 §13 semi-constrained INTEGER (1..MAX) in UPER and APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (1..MAX) END",
  )
  // v=1 -> delta=0 -> len=1, 0x00 -> 0100
  expect_encode_hex(s, "I", "1", variant_uper(), "0100")
  expect_encode_hex(s, "I", "1", variant_aper(), "0100")
  // v=256 -> delta=255 -> len=1, 0xFF -> 01ff
  expect_encode_hex(s, "I", "256", variant_uper(), "01ff")
  // v=257 -> delta=256 -> len=2, 0x0100 -> 020100
  expect_encode_hex(s, "I", "257", variant_uper(), "020100")
}

///|
test "X.691 §13 semi-constrained negative lower bound (-100..MAX)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (-100..MAX) END",
  )
  assert_roundtrip_both(s, "I", PerValue::IntVal(-100L), "lb")
  assert_roundtrip_both(s, "I", PerValue::IntVal(0L), "zero")
  assert_roundtrip_both(s, "I", PerValue::IntVal(9999999L), "big")
}

///|
test "X.691 §13 unconstrained INTEGER boundary values" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER END",
  )
  expect_encode_hex(s, "I", "0", variant_uper(), "0100")
  expect_encode_hex(s, "I", "127", variant_uper(), "017f")
  expect_encode_hex(s, "I", "128", variant_uper(), "020080")
  expect_encode_hex(s, "I", "-1", variant_uper(), "01ff")
  expect_encode_hex(s, "I", "-128", variant_uper(), "0180")
  expect_encode_hex(s, "I", "-129", variant_uper(), "02ff7f")
}

///|
test "X.691 §13 unconstrained INTEGER 64-bit extremes" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER END",
  )
  assert_roundtrip_both(
    s,
    "I",
    PerValue::IntVal(9223372036854775807L),
    "i64 max",
  )
  assert_roundtrip_both(
    s,
    "I",
    PerValue::IntVal(-9223372036854775808L),
    "i64 min",
  )
  assert_roundtrip_both(s, "I", PerValue::IntVal(4294967296L), "2^32")
  assert_roundtrip_both(s, "I", PerValue::IntVal(-4294967296L), "-2^32")
}

///|
test "X.691 §13 extensible semi-constrained INTEGER (10..MAX, ...)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (10..MAX, ...) END",
  )
  assert_roundtrip_both(s, "I", PerValue::IntVal(10L), "in-root lb")
  assert_roundtrip_both(s, "I", PerValue::IntVal(500L), "in-root high")
  assert_roundtrip_both(s, "I", PerValue::IntVal(9L), "ext below lb")
  assert_roundtrip_both(s, "I", PerValue::IntVal(-999L), "ext neg")
}

///|
test "X.691 §14 single-item non-extensible ENUMERATED uses 0 bits" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { e ENUMERATED { only(0) }, b BOOLEAN } END",
  )
  expect_encode_hex(s, "S", "{\"e\":\"only\",\"b\":true}", variant_uper(), "80")
  expect_encode_hex(s, "S", "{\"e\":\"only\",\"b\":true}", variant_aper(), "80")
}

///|
test "X.691 §14 ENUMERATED negative and sparse numeric values sorted in root" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { hi(100), neg(-5), mid(0) } END",
  )
  // Sorted: neg(-5)=0, mid(0)=1, hi(100)=2 (2 bits)
  expect_encode_hex(s, "E", "\"neg\"", variant_uper(), "00")
  expect_encode_hex(s, "E", "\"mid\"", variant_uper(), "40")
  expect_encode_hex(s, "E", "\"hi\"", variant_uper(), "80")
}

///|
test "X.691 §14 ENUMERATED auto-numbered identifiers" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a, b, c, d } END",
  )
  expect_encode_hex(s, "E", "\"a\"", variant_uper(), "00")
  expect_encode_hex(s, "E", "\"d\"", variant_uper(), "c0")
}

///|
test "X.691 §16 fixed BIT STRING <= 16 bits unaligned in APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, b BIT STRING (SIZE (16)) } END",
  )
  // 1 + 0xAA55 -> 1_10101010_01010101 -> d52a80
  expect_encode_hex(
    s,
    "S",
    "{\"f\":true,\"b\":\"1010101001010101\"}",
    variant_aper(),
    "d52a80",
  )
}

///|
test "X.691 §16 fixed BIT STRING > 16 bits aligned in APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, b BIT STRING (SIZE (17)) } END",
  )
  // 1 + 7 pad -> 80 + 10101010 01010101 1(0000000) -> 80aa5580
  expect_encode_hex(
    s,
    "S",
    "{\"f\":true,\"b\":\"10101010010101011\"}",
    variant_aper(),
    "80aa5580",
  )
}

///|
test "X.691 §16 zero-length BIT STRING SIZE(0)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, b BIT STRING (SIZE (0)) } END",
  )
  expect_encode_hex(s, "S", "{\"f\":true,\"b\":\"\"}", variant_uper(), "80")
  expect_encode_hex(s, "S", "{\"f\":true,\"b\":\"\"}", variant_aper(), "80")
}

///|
test "X.691 §16 BIT STRING with named bits syntax parsed and encoded" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Flags ::= BIT STRING { a(0), b(1), c(2) } (SIZE (3)) END",
  )
  expect_encode_hex(s, "Flags", "\"101\"", variant_uper(), "a0")
}

///|
test "X.691 §16 extensible BIT STRING SIZE(2..4, ...) in-root and extension" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING (SIZE (2..4, ...)) END",
  )
  assert_roundtrip_both(s, "B", PerValue::BitVal([b'\xA0'], 3), "bs in root")
  assert_roundtrip_both(
    s,
    "B",
    PerValue::BitVal([b'\xDE', b'\xAD'], 12),
    "bs ext",
  )
}

///|
test "X.691 §17 fixed OCTET STRING SIZE(0), SIZE(1), SIZE(2), SIZE(3)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O0 ::= OCTET STRING (SIZE (0)) O1 ::= OCTET STRING (SIZE (1)) O2 ::= OCTET STRING (SIZE (2)) O3 ::= OCTET STRING (SIZE (3)) END",
  )
  assert_roundtrip_both(s, "O0", PerValue::OctetVal([]), "o0")
  assert_roundtrip_both(s, "O1", PerValue::OctetVal([b'\x7F']), "o1")
  assert_roundtrip_both(s, "O2", PerValue::OctetVal([b'\x12', b'\x34']), "o2")
  assert_roundtrip_both(
    s,
    "O3",
    PerValue::OctetVal([b'\x12', b'\x34', b'\x56']),
    "o3",
  )
}

///|
test "X.691 §17 semi-constrained OCTET STRING SIZE(2..MAX)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OCTET STRING (SIZE (2..MAX)) END",
  )
  assert_roundtrip_both(s, "O", PerValue::OctetVal([b'\xAA', b'\xBB']), "min 2")
  let big : Array[Byte] = []
  for i = 0; i < 200; i = i + 1 {
    big.push(i.to_byte())
  }
  assert_roundtrip_both(s, "O", PerValue::OctetVal(big), "200 bytes")
}

///|
test "X.691 §30 VisibleString fixed and variable sizes" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN V ::= VisibleString (SIZE (1..10)) END",
  )
  assert_roundtrip_both(s, "V", PerValue::StrVal("Hello!"), "visible")
  assert_roundtrip_both(s, "V", PerValue::StrVal("~"), "tilde")
}

///|
test "X.691 §30 PrintableString full punctuation set" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= PrintableString (SIZE (1..32)) END",
  )
  assert_roundtrip_both(
    s,
    "P",
    PerValue::StrVal("A-Z a-z 0-9 '()+,-./:=?"),
    "printable",
  )
}

///|
test "X.691 §30 NumericString space and digits" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN N ::= NumericString (SIZE (1..20)) END",
  )
  assert_roundtrip_both(s, "N", PerValue::StrVal(" 0123456789 "), "numeric")
}

///|
test "X.691 §30 UTF8String multibyte CJK and emoji" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN U ::= UTF8String END",
  )
  assert_roundtrip_both(s, "U", PerValue::StrVal(""), "utf8 empty")
  assert_roundtrip_both(
    s,
    "U",
    PerValue::StrVal("车联网 V2X 5G信令"),
    "utf8 zh",
  )
}

///|
test "X.691 §30 extensible string SIZE(1..4, ...)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String (SIZE (1..4, ...)) END",
  )
  assert_roundtrip_both(s, "S", PerValue::StrVal("OK"), "str in root")
  assert_roundtrip_both(s, "S", PerValue::StrVal("LONGER-STRING"), "str ext")
}

///|
test "X.691 §30 FROM alphabet with reversed order in spec still sorts ascending" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String (FROM (\"DCBA\")) (SIZE (4)) END",
  )
  // Sorted: A=00, B=01, C=10, D=11 -> "ABCD" = 00011011 = 0x1b
  expect_encode_hex(s, "S", "\"ABCD\"", variant_uper(), "1b")
  expect_encode_hex(s, "S", "\"ABCD\"", variant_aper(), "1b")
}

///|
test "X.691 §30 FROM alphabet size 3 uses 2 bits in UPER and APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String (FROM (\"XYZ\")) (SIZE (3)) END",
  )
  // X=00, Y=01, Z=10 -> "XYZ" = 000110(00) -> 0x18
  expect_encode_hex(s, "S", "\"XYZ\"", variant_uper(), "18")
  expect_encode_hex(s, "S", "\"XYZ\"", variant_aper(), "18")
}

///|
test "X.691 §30 FROM alphabet size 5 uses 3 bits UPER vs 4 bits APER" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= IA5String (FROM (\"ABCDE\")) (SIZE (2)) END",
  )
  // UPER: 2 * 3 = 6 bits: A(000) E(100) -> 000100(00) = 0x10
  expect_encode_hex(s, "S", "\"AE\"", variant_uper(), "10")
  // APER: 2 * 4 = 8 bits: A(0000) E(0100) -> 0x04
  expect_encode_hex(s, "S", "\"AE\"", variant_aper(), "04")
}

///|
test "X.691 §19 empty SEQUENCE produces 0 bits (0x00 at top level)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Empty ::= SEQUENCE { } END",
  )
  expect_encode_hex(s, "Empty", "{}", variant_uper(), "00")
  expect_encode_hex(s, "Empty", "{}", variant_aper(), "00")
}

///|
test "X.691 §19 SEQUENCE with 10 OPTIONAL fields all omitted vs all present" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Many ::= SEQUENCE { f0 BOOLEAN OPTIONAL, f1 BOOLEAN OPTIONAL, f2 BOOLEAN OPTIONAL, f3 BOOLEAN OPTIONAL, f4 BOOLEAN OPTIONAL, f5 BOOLEAN OPTIONAL, f6 BOOLEAN OPTIONAL, f7 BOOLEAN OPTIONAL, f8 BOOLEAN OPTIONAL, f9 BOOLEAN OPTIONAL } END",
  )
  // All omitted: 10 zero bits -> 0000
  expect_encode_hex(s, "Many", "{}", variant_uper(), "0000")
  // All present & true: 20 one bits -> fffff0
  let all = "{\"f0\":true,\"f1\":true,\"f2\":true,\"f3\":true,\"f4\":true,\"f5\":true,\"f6\":true,\"f7\":true,\"f8\":true,\"f9\":true}"
  expect_encode_hex(s, "Many", all, variant_uper(), "fffff0")
}

///|
test "X.691 §19 SEQUENCE DEFAULT boolean, string, and enum restoration" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Mode ::= ENUMERATED { off(0), on(1) } Cfg ::= SEQUENCE { b BOOLEAN DEFAULT TRUE, s IA5String (SIZE (1..8)) DEFAULT \"ok\", m Mode DEFAULT on } END",
  )
  let budget = CodecBudget::default()
  // All default -> 3 zero presence bits -> 0x00
  expect_encode_hex(s, "Cfg", "{}", variant_uper(), "00")
  match decode_per_to_json(s, "Cfg", [b'\x00'], variant_uper(), budget) {
    Ok(out) => inspect(out, content="{\"b\":true,\"s\":\"ok\",\"m\":\"on\"}")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §19 SEQUENCE extensible with no extensions present writes single 0 ext bit" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ..., b INTEGER (0..7) OPTIONAL } END",
  )
  // ext=0 + a=1 -> 01(000000) -> 0x40
  expect_encode_hex(s, "S", "{\"a\":true}", variant_uper(), "40")
  expect_encode_hex(s, "S", "{\"a\":true}", variant_aper(), "40")
}

///|
test "X.691 §19 SEQUENCE with multiple extension additions where only 2nd is present" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ..., e1 INTEGER (0..7) OPTIONAL, e2 INTEGER (0..7) OPTIONAL, e3 BOOLEAN OPTIONAL } END",
  )
  assert_roundtrip_both(
    s,
    "S",
    PerValue::SeqVal([
      NamedVal::new("a", PerValue::BoolVal(true)),
      NamedVal::new("e2", PerValue::IntVal(5L)),
    ]),
    "only e2",
  )
}

///|
test "X.691 §19 SEQUENCE with empty-encoding extension (NULL) wraps as 1-octet Open Type 0x00" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ..., marker NULL OPTIONAL } END",
  )
  assert_roundtrip_both(
    s,
    "S",
    PerValue::SeqVal([
      NamedVal::new("a", PerValue::BoolVal(false)),
      NamedVal::new("marker", PerValue::NullVal),
    ]),
    "null ext",
  )
}

///|
test "X.691 §20 fixed SEQUENCE OF SIZE(3) omits length determinant" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SEQUENCE (SIZE (3)) OF BOOLEAN END",
  )
  // 101(00000) -> a0
  expect_encode_hex(s, "L", "[true,false,true]", variant_uper(), "a0")
  expect_encode_hex(s, "L", "[true,false,true]", variant_aper(), "a0")
}

///|
test "X.691 §20 variable SEQUENCE OF SIZE(0..7)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SEQUENCE (SIZE (0..7)) OF INTEGER (0..3) END",
  )
  assert_roundtrip_both(s, "L", PerValue::SeqOfVal([]), "empty list")
  assert_roundtrip_both(
    s,
    "L",
    PerValue::SeqOfVal([
      PerValue::IntVal(0L),
      PerValue::IntVal(1L),
      PerValue::IntVal(2L),
      PerValue::IntVal(3L),
    ]),
    "4 items",
  )
}

///|
test "X.691 §20 extensible SEQUENCE OF SIZE(1..2, ...) in-root and extension" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SEQUENCE (SIZE (1..2, ...)) OF BOOLEAN END",
  )
  assert_roundtrip_both(
    s,
    "L",
    PerValue::SeqOfVal([PerValue::BoolVal(true)]),
    "in-root",
  )
  assert_roundtrip_both(
    s,
    "L",
    PerValue::SeqOfVal([
      PerValue::BoolVal(true),
      PerValue::BoolVal(false),
      PerValue::BoolVal(true),
      PerValue::BoolVal(true),
    ]),
    "ext 4 items",
  )
}

///|
test "X.691 §20 nested SEQUENCE OF SEQUENCE" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Pt ::= SEQUENCE { x INTEGER (-10..10), y INTEGER (-10..10) } Poly ::= SEQUENCE (SIZE (1..4)) OF Pt END",
  )
  let j = "[{\"x\":-5,\"y\":5},{\"x\":0,\"y\":0},{\"x\":10,\"y\":-10}]"
  let budget = CodecBudget::default()
  match encode_json_per(s, "Poly", j, variant_uper(), budget) {
    Ok(enc) =>
      match decode_per_to_json(s, "Poly", enc.bytes, variant_uper(), budget) {
        Ok(out) => inspect(out, content=j)
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §23 single-alternative CHOICE uses 0 bits for index" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { only BOOLEAN } END",
  )
  expect_encode_hex(s, "C", "{\"only\":true}", variant_uper(), "80")
  expect_encode_hex(s, "C", "{\"only\":true}", variant_aper(), "80")
}

///|
test "X.691 §23 CHOICE with 2, 3, 5 alternatives root indices" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C5 ::= CHOICE { a NULL, b NULL, c NULL, d NULL, e NULL } END",
  )
  // 5 alts -> 3 bits: a=000(00), b=001(20), c=010(40), d=011(60), e=100(80)
  expect_encode_hex(s, "C5", "{\"a\":null}", variant_uper(), "00")
  expect_encode_hex(s, "C5", "{\"e\":null}", variant_uper(), "80")
}

///|
test "X.691 §23 CHOICE nested inside CHOICE with extensions" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Inner ::= CHOICE { i INTEGER (0..7), ..., s IA5String (SIZE (1..4)) } Outer ::= CHOICE { inner Inner, ..., flag BOOLEAN } END",
  )
  assert_roundtrip_both(
    s,
    "Outer",
    PerValue::ChoiceVal(
      "inner",
      PerValue::ChoiceVal("s", PerValue::StrVal("HI")),
    ),
    "nested ext choice",
  )
  assert_roundtrip_both(
    s,
    "Outer",
    PerValue::ChoiceVal("flag", PerValue::BoolVal(true)),
    "outer ext choice",
  )
}

///|
test "X.691 guarded recursive linked list encodes and decodes cleanly" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Node ::= SEQUENCE { v INTEGER (0..15), next Node OPTIONAL } END",
  )
  let j = "{\"v\":1,\"next\":{\"v\":2,\"next\":{\"v\":3}}}"
  let budget = CodecBudget::default()
  match encode_json_per(s, "Node", j, variant_uper(), budget) {
    Ok(enc) =>
      match decode_per_to_json(s, "Node", enc.bytes, variant_uper(), budget) {
        Ok(out) => inspect(out, content=j)
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 TypeRef chains and aliases resolve transparently" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= INTEGER (0..31) B ::= A C ::= B Wrap ::= SEQUENCE { val C } END",
  )
  expect_encode_hex(s, "Wrap", "{\"val\":21}", variant_uper(), "a8")
  expect_encode_hex(s, "Wrap", "{\"val\":21}", variant_aper(), "a8")
}

///|
test "X.691 explicit tags syntax in ASN.1 module skipped cleanly" {
  let s = must_parse_schema(
    "M DEFINITIONS EXPLICIT TAGS ::= BEGIN Rec ::= SEQUENCE { a [0] INTEGER (0..7), b [1] IMPLICIT BOOLEAN } END",
  )
  assert_roundtrip_both(
    s,
    "Rec",
    PerValue::SeqVal([
      NamedVal::new("a", PerValue::IntVal(5L)),
      NamedVal::new("b", PerValue::BoolVal(true)),
    ]),
    "tagged fields",
  )
}

///|
test "X.691 module OID header and EXTENSIBILITY IMPLIED parsed cleanly" {
  let s = must_parse_schema(
    "OidMod { iso(1) member-body(2) 840 } DEFINITIONS AUTOMATIC TAGS EXTENSIBILITY IMPLIED ::= BEGIN X ::= BOOLEAN END",
  )
  assert_roundtrip_both(s, "X", PerValue::BoolVal(true), "oid module")
}

///|
test "X.691 INTEGER named numbers syntax parsed cleanly" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Speed ::= INTEGER { standstill(0), unavailable(16383) } (0..16383) END",
  )
  assert_roundtrip_both(s, "Speed", PerValue::IntVal(16383L), "named int")
}

///|
test "X.691 SEQUENCE SIZE(...) OF without outer parens parsed cleanly" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Arr ::= SEQUENCE SIZE (1..4) OF INTEGER (0..7) END",
  )
  assert_roundtrip_both(
    s,
    "Arr",
    PerValue::SeqOfVal([PerValue::IntVal(1L), PerValue::IntVal(6L)]),
    "seq size no outer parens",
  )
}

///|
test "X.691 SEQUENCE with second extension end marker '...'" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Rec ::= SEQUENCE { a BOOLEAN, ..., e1 INTEGER (0..7) OPTIONAL, ... } END",
  )
  assert_roundtrip_both(
    s,
    "Rec",
    PerValue::SeqVal([
      NamedVal::new("a", PerValue::BoolVal(true)),
      NamedVal::new("e1", PerValue::IntVal(4L)),
    ]),
    "double ellipsis",
  )
}

///|
test "X.691 BIT STRING hex+bit_len JSON object coercion" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING (SIZE (1..32)) END",
  )
  let budget = CodecBudget::default()
  let j = "{\"hex\":\"a5c0\",\"bit_len\":11}"
  match encode_json_per(s, "B", j, variant_uper(), budget) {
    Ok(enc) =>
      match decode_per_to_json(s, "B", enc.bytes, variant_uper(), budget) {
        Ok(out) => inspect(out, content="\"10100101110\"")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 large BIT STRING > 1024 bits serializes as hex+bit_len JSON object" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING END",
  )
  let budget = CodecBudget::default()
  let raw : Array[Byte] = []
  for i = 0; i < 150; i = i + 1 {
    raw.push((i & 0xFF).to_byte())
  }
  let v = PerValue::BitVal(raw, 1200)
  match encode_per(s, "B", v, variant_uper(), budget) {
    Ok(enc) =>
      match decode_per_to_json(s, "B", enc, variant_uper(), budget) {
        Ok(j) => {
          assert_true(
            j.contains("\"bit_len\":1200"),
            msg="large bitstring JSON object",
          )
          match encode_json_per(s, "B", j, variant_uper(), budget) {
            Ok(enc2) =>
              assert_true(
                same_bytes(enc, enc2.bytes),
                msg="re-encode identical",
              )
            Err(e) => assert_true(false, msg=e.to_display())
          }
        }
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 APER constrained integer boundaries around 255, 256, 65535, 65536, 65537" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { p BOOLEAN, a INTEGER (0..254), b INTEGER (0..255), c INTEGER (0..65534), d INTEGER (0..65535), e INTEGER (0..65536) } END",
  )
  let v = PerValue::SeqVal([
    NamedVal::new("p", PerValue::BoolVal(true)),
    NamedVal::new("a", PerValue::IntVal(254L)),
    NamedVal::new("b", PerValue::IntVal(255L)),
    NamedVal::new("c", PerValue::IntVal(65534L)),
    NamedVal::new("d", PerValue::IntVal(65535L)),
    NamedVal::new("e", PerValue::IntVal(65536L)),
  ])
  assert_roundtrip_both(s, "S", v, "aper boundaries")
}

///|
test "X.691 bit-offset trace covers entire byte range without gaps" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { a BOOLEAN, b INTEGER (0..15), c IA5String (SIZE (2)) } END",
  )
  let budget = CodecBudget::default()
  let j = "{\"a\":true,\"b\":9,\"c\":\"OK\"}"
  match encode_json_per(s, "P", j, variant_uper(), budget) {
    Ok(enc) => {
      let mut cursor = 0
      for i = 0; i < enc.trace.length(); i = i + 1 {
        let e = enc.trace[i]
        assert_true(e.start_bit == cursor, msg="contiguous trace at \{i}")
        cursor = cursor + e.bit_len
      }
      assert_true(
        cursor == enc.bytes.length() * 8,
        msg="trace ends at byte boundary",
      )
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 relaxed strict_trailing_zero_bits allows non-zero trailing pad" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BOOLEAN END",
  )
  let relaxed = CodecBudget::default().with_strict_trailing_zero_bits(false)
  match decode_per(s, "B", [b'\xFF', b'\xAA'], variant_uper(), relaxed) {
    Ok(v) =>
      assert_true(
        per_value_equal(v, PerValue::BoolVal(true)),
        msg="relaxed decode",
      )
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 schema_diff reports added types and renamed fields as compatible/info" {
  let s1 = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN T ::= SEQUENCE { oldName BOOLEAN } END",
  )
  let s2 = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN T ::= SEQUENCE { newName BOOLEAN } Extra ::= NULL END",
  )
  match diff_schemas(s1, s2) {
    Ok(rep) => {
      assert_true(
        rep.is_wire_compatible(),
        msg="rename + add type is wire compatible",
      )
      assert_true(rep.items.length() == 2, msg="2 info items")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 schema_diff detects removed type and changed ENUMERATED root" {
  let s1 = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), b(1) } Gone ::= NULL END",
  )
  let s2 = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), b(2) } END",
  )
  match diff_schemas(s1, s2) {
    Ok(rep) => {
      assert_true(!rep.is_wire_compatible(), msg="breaking")
      assert_true(rep.breaking_count() == 2, msg="2 breaking changes")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 schema_diff detects compatible CHOICE and ENUMERATED extension additions" {
  let s1 = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), ... } C ::= CHOICE { x BOOLEAN, ... } END",
  )
  let s2 = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), ..., b(1) } C ::= CHOICE { x BOOLEAN, ..., y INTEGER (0..7) } END",
  )
  match diff_schemas(s1, s2) {
    Ok(rep) => assert_true(rep.is_wire_compatible(), msg=rep.to_display())
    Err(e) => assert_true(false, msg=e.to_display())
  }
}
