///|
test "redteam boundary: constrained INTEGER exact [lb, ub] endpoints and lb-1 / ub+1 rejection" {
  let s = must_parse_schema(
    (
      #|BoundsMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  NegSpan ::= INTEGER (-128..127)
      #|  Byte255 ::= INTEGER (0..255)
      #|  Word64K ::= INTEGER (10..65545)
      #|  U32Span ::= INTEGER (0..4294967295)
      #|  Single7 ::= INTEGER (7..7)
      #|END
    ),
  )
  let budget = CodecBudget::default()
  let cases : Array[(String, Int64, Int64)] = [
    ("NegSpan", -128L, 127L),
    ("Byte255", 0L, 255L),
    ("Word64K", 10L, 65545L),
    ("U32Span", 0L, 4294967295L),
    ("Single7", 7L, 7L),
  ]
  for i = 0; i < cases.length(); i = i + 1 {
    let (ty_name, lb, ub) = cases[i]
    // Exact endpoints lb and ub succeed in all 4 variants
    assert_roundtrip_all4(s, ty_name, PerValue::IntVal(lb), "\{ty_name} lb")
    assert_roundtrip_all4(s, ty_name, PerValue::IntVal(ub), "\{ty_name} ub")
    // Adjacent out-of-bounds lb - 1 and ub + 1 MUST fail with OutOfRange
    match
      encode_per(s, ty_name, PerValue::IntVal(lb - 1L), variant_uper(), budget) {
      Ok(_) => abort("expected OutOfRange for \{ty_name} lb-1")
      Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
    }
    match
      encode_per(s, ty_name, PerValue::IntVal(ub + 1L), variant_aper(), budget) {
      Ok(_) => abort("expected OutOfRange for \{ty_name} ub+1")
      Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
    }
  }
}

///|
test "redteam boundary: semi-constrained INTEGER lb endpoint and lb-1 rejection" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Semi ::= INTEGER (-50..MAX) END",
  )
  let budget = CodecBudget::default()
  assert_roundtrip_all4(s, "Semi", PerValue::IntVal(-50L), "semi lb")
  assert_roundtrip_all4(s, "Semi", PerValue::IntVal(0L), "semi 0")
  assert_roundtrip_all4(
    s,
    "Semi",
    PerValue::IntVal(9223372036854775700L),
    "semi near max",
  )
  match encode_per(s, "Semi", PerValue::IntVal(-51L), variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange for semi lb-1")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
}

///|
test "redteam boundary: Int64 MIN/MAX extremes and 9-octet two's-complement overflow rejection" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Big ::= INTEGER END",
  )
  let i64_min = -9223372036854775808L
  let i64_max = 9223372036854775807L
  assert_roundtrip_all4(s, "Big", PerValue::IntVal(i64_min), "Int64::MIN")
  assert_roundtrip_all4(s, "Big", PerValue::IntVal(i64_max), "Int64::MAX")
  assert_roundtrip_all4(s, "Big", PerValue::IntVal(-1L), "-1")
  assert_roundtrip_all4(s, "Big", PerValue::IntVal(0L), "0")
  // 9-octet unconstrained integer on wire -> IntegerOverflow
  let nine_bytes : Array[Byte] = [
    b'\x09', b'\x00', b'\x80', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
    b'\x00',
  ]
  match
    decode_per(s, "Big", nine_bytes, variant_uper(), CodecBudget::default()) {
    Ok(_) => assert_true(false, msg="expected IntegerOverflow on 9-octet int")
    Err(e) => inspect(e.kind().to_string(), content="IntegerOverflow")
  }
}

///|
test "redteam boundary: length determinant & fragmentation thresholds 0, 1, 127, 128, 16383, 16384, 16385, 32768, 49152, 65535, 65536" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OCTET STRING END",
  )
  let thresholds = [
    0, 1, 127, 128, 16383, 16384, 16385, 32768, 49152, 65535, 65536,
  ]
  for ti = 0; ti < thresholds.length(); ti = ti + 1 {
    let n = thresholds[ti]
    let buf : Array[Byte] = []
    for i = 0; i < n; i = i + 1 {
      buf.push(((i * 13 + 5) & 0xFF).to_byte())
    }
    assert_roundtrip_both(s, "O", PerValue::OctetVal(buf), "octet len=\{n}")
  }
}

///|
test "redteam boundary: empty arrays, single-element arrays, and zero-length strings" {
  let s = must_parse_schema(
    (
      #|EmptyMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Bundle ::= SEQUENCE {
      #|    arr SEQUENCE (SIZE (0..4)) OF INTEGER (0..7),
      #|    setArr SET OF BOOLEAN,
      #|    ia5 IA5String (SIZE (0..8)),
      #|    bmp BMPString (SIZE (0..4)),
      #|    utf8 UTF8String,
      #|    bits BIT STRING (SIZE (0..8))
      #|  }
      #|END
    ),
  )
  let empty_v = PerValue::SeqVal([
    NamedVal::new("arr", PerValue::SeqOfVal([])),
    NamedVal::new("setArr", PerValue::SeqOfVal([])),
    NamedVal::new("ia5", PerValue::StrVal("")),
    NamedVal::new("bmp", PerValue::StrVal("")),
    NamedVal::new("utf8", PerValue::StrVal("")),
    NamedVal::new("bits", PerValue::BitVal([], 0)),
  ])
  assert_roundtrip_all4(s, "Bundle", empty_v, "all empty")
  let single_v = PerValue::SeqVal([
    NamedVal::new("arr", PerValue::SeqOfVal([PerValue::IntVal(7L)])),
    NamedVal::new("setArr", PerValue::SeqOfVal([PerValue::BoolVal(true)])),
    NamedVal::new("ia5", PerValue::StrVal("A")),
    NamedVal::new("bmp", PerValue::StrVal("中")),
    NamedVal::new("utf8", PerValue::StrVal("λ")),
    NamedVal::new("bits", PerValue::BitVal([b'\x80'], 1)),
  ])
  assert_roundtrip_all4(s, "Bundle", single_v, "all single-element")
}

///|
test "redteam boundary: OBJECT IDENTIFIER arc0/arc1 boundaries (0.0, 0.39, 1.0, 1.39, 2.0, 2.999) and invalid 0.40, 1.40, 3.0, non-minimal VLQ, truncated VLQ" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OBJECT IDENTIFIER END",
  )
  let budget = CodecBudget::default()
  let valid_oids = ["0.0", "0.39", "1.0", "1.39", "2.0", "2.40", "2.999.1"]
  for i = 0; i < valid_oids.length(); i = i + 1 {
    assert_roundtrip_all4(
      s,
      "O",
      PerValue::OidVal(valid_oids[i]),
      valid_oids[i],
    )
  }
  let invalid_oids = [
    "", "1", "0.40", "1.40", "3.0", "1.2..3", "1.02.3", ".1.2",
  ]
  for i = 0; i < invalid_oids.length(); i = i + 1 {
    match
      encode_per(
        s,
        "O",
        PerValue::OidVal(invalid_oids[i]),
        variant_uper(),
        budget,
      ) {
      Ok(_) => abort("expected OID rejection for '\{invalid_oids[i]}'")
      Err(_) => assert_true(true)
    }
  }
  // Wire decode: 0-length OID rejected
  match decode_per(s, "O", [b'\x00'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected empty OID decode error")
    Err(e) => inspect(e.kind().to_string(), content="InvalidLengthDeterminant")
  }
  // Wire decode: leading 0x80 non-minimal VLQ rejected
  match
    decode_per(s, "O", [b'\x02', b'\x80', b'\x01'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected non-minimal VLQ rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  // Wire decode: truncated VLQ (last byte has MSB 1) rejected
  match
    decode_per(s, "O", [b'\x02', b'\x2a', b'\x86'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected truncated VLQ rejection")
    Err(e) => inspect(e.kind().to_string(), content="UnexpectedEof")
  }
}

///|
test "redteam boundary: REAL malformed headers, truncated mantissa, non-minimal exponent, and powers of 2" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL END",
  )
  let budget = CodecBudget::default()
  // Powers of 2 across IEEE-754 exponent extremes
  let exps = [-1074, -1022, -52, -1, 0, 1, 52, 1023]
  for i = 0; i < exps.length(); i = i + 1 {
    let v = scale_pow2(1.0, exps[i])
    assert_roundtrip_all4(s, "R", PerValue::RealVal(v), "2^\{exps[i]}")
    assert_roundtrip_all4(s, "R", PerValue::RealVal(-v), "-2^\{exps[i]}")
  }
  // Malformed special octet 0x44
  match decode_per(s, "R", [b'\x01', b'\x44'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected invalid special REAL error")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  // Reserved binary base bits 11 (0xB0)
  match
    decode_per(
      s,
      "R",
      [b'\x03', b'\xB0', b'\x00', b'\x01'],
      variant_uper(),
      budget,
    ) {
    Ok(_) => assert_true(false, msg="expected reserved base rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  // Missing mantissa octets (header 0x80 + 1-byte exp 0x00, no mantissa!)
  match
    decode_per(s, "R", [b'\x02', b'\x80', b'\x00'], variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected missing mantissa EOF")
    Err(e) => inspect(e.kind().to_string(), content="UnexpectedEof")
  }
  // Non-minimal 2-byte exponent 0x00 0x01 (header 0x81)
  match
    decode_per(
      s,
      "R",
      [b'\x04', b'\x81', b'\x00', b'\x01', b'\x01'],
      variant_uper(),
      budget,
    ) {
    Ok(_) => assert_true(false, msg="expected non-minimal exponent rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "redteam boundary: truncated inputs and non-zero alignment / trailing padding bits rejected" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Msg ::= SEQUENCE { flag BOOLEAN, code INTEGER (0..255), oid OBJECT IDENTIFIER } END",
  )
  let budget = CodecBudget::default()
  let v = must_parse_json(
    "{\"flag\":true,\"code\":170,\"oid\":\"1.2.840.113549.1.1.11\"}",
  )
  let aper_bytes = match encode_per(s, "Msg", v, variant_aper(), budget) {
    Ok(b) => b
    Err(e) => abort(e.to_display())
  }
  // Every prefix truncation 0..(len-1) MUST fail cleanly without panic
  for cut = 0; cut < aper_bytes.length(); cut = cut + 1 {
    let prefix : Array[Byte] = []
    for j = 0; j < cut; j = j + 1 {
      prefix.push(aper_bytes[j])
    }
    match decode_per(s, "Msg", prefix, variant_aper(), budget) {
      Ok(_) => abort("expected truncation error at \{cut} bytes")
      Err(_) => ()
    }
  }
  // Corrupt APER alignment padding bit after `flag` (bit 1 of byte 0: 0x80 -> 0xC0)
  let corrupted : Array[Byte] = []
  for i = 0; i < aper_bytes.length(); i = i + 1 {
    corrupted.push(aper_bytes[i])
  }
  corrupted[0] = b'\xC0'
  match decode_per(s, "Msg", corrupted, variant_aper(), budget) {
    Ok(_) => assert_true(false, msg="expected NonZeroTrailingBits on APER pad")
    Err(e) => inspect(e.kind().to_string(), content="NonZeroTrailingBits")
  }
}

///|
test "redteam boundary: bounded SIZE(min..max) exact min/max endpoints and min-1 / max+1 rejection across 5 container/string types" {
  let s = must_parse_schema(
    (
      #|SizeBounds DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Bs ::= BIT STRING (SIZE (2..5))
      #|  Os ::= OCTET STRING (SIZE (2..4))
      #|  Bmp ::= BMPString (SIZE (1..3))
      #|  So ::= SEQUENCE (SIZE (1..3)) OF BOOLEAN
      #|  SetO ::= SET (SIZE (2..4)) OF INTEGER (0..7)
      #|END
    ),
  )
  let budget = CodecBudget::default()
  // Exact min and max succeed
  assert_roundtrip_all4(s, "Bs", PerValue::BitVal([b'\xC0'], 2), "Bs min=2")
  assert_roundtrip_all4(s, "Bs", PerValue::BitVal([b'\xF8'], 5), "Bs max=5")
  assert_roundtrip_all4(
    s,
    "Os",
    PerValue::OctetVal([b'\x01', b'\x02']),
    "Os min=2",
  )
  assert_roundtrip_all4(
    s,
    "Os",
    PerValue::OctetVal([b'\x01', b'\x02', b'\x03', b'\x04']),
    "Os max=4",
  )
  assert_roundtrip_all4(s, "Bmp", PerValue::StrVal("中"), "Bmp min=1")
  assert_roundtrip_all4(s, "Bmp", PerValue::StrVal("中文A"), "Bmp max=3")
  assert_roundtrip_all4(
    s,
    "So",
    PerValue::SeqOfVal([PerValue::BoolVal(true)]),
    "So min=1",
  )
  assert_roundtrip_all4(
    s,
    "So",
    PerValue::SeqOfVal([
      PerValue::BoolVal(true),
      PerValue::BoolVal(false),
      PerValue::BoolVal(true),
    ]),
    "So max=3",
  )
  assert_roundtrip_all4(
    s,
    "SetO",
    PerValue::SeqOfVal([PerValue::IntVal(1L), PerValue::IntVal(2L)]),
    "SetO min=2",
  )
  assert_roundtrip_all4(
    s,
    "SetO",
    PerValue::SeqOfVal([
      PerValue::IntVal(1L),
      PerValue::IntVal(2L),
      PerValue::IntVal(3L),
      PerValue::IntVal(4L),
    ]),
    "SetO max=4",
  )

  // Adjacent min-1 and max+1 rejected
  let bad_json : Array[(String, String)] = [
    ("Bs", "\"1\""),
    ("Bs", "\"101010\""),
    ("Os", "\"01\""),
    ("Os", "\"0102030405\""),
    ("Bmp", "\"\""),
    ("Bmp", "\"中文AB\""),
    ("So", "[]"),
    ("So", "[true,false,true,false]"),
    ("SetO", "[1]"),
    ("SetO", "[1,2,3,4,5]"),
  ]
  for i = 0; i < bad_json.length(); i = i + 1 {
    let (ty_name, j) = bad_json[i]
    match encode_json_per(s, ty_name, j, variant_uper(), budget) {
      Ok(_) => abort("expected OutOfRange on \{ty_name} with \{j}")
      Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
    }
  }
}

///|
test "redteam boundary: extensible INTEGER (lb..ub, ...) and SIZE (min..max, ...) at lb-1, lb, ub, ub+1" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN EI ::= INTEGER (10..20, ...) EO ::= OCTET STRING (SIZE (2..3, ...)) END",
  )
  // lb-1=9 (ext=1), lb=10 (ext=0), ub=20 (ext=0), ub+1=21 (ext=1)
  let int_vals = [9L, 10L, 20L, 21L]
  for i = 0; i < int_vals.length(); i = i + 1 {
    assert_roundtrip_all4(
      s,
      "EI",
      PerValue::IntVal(int_vals[i]),
      "ext int \{int_vals[i]}",
    )
  }
  // min-1=1 (ext=1), min=2 (ext=0), max=3 (ext=0), max+1=4 (ext=1)
  let lens = [1, 2, 3, 4]
  for i = 0; i < lens.length(); i = i + 1 {
    let buf : Array[Byte] = []
    for k = 0; k < lens[i]; k = k + 1 {
      buf.push((k + 1).to_byte())
    }
    assert_roundtrip_all4(
      s,
      "EO",
      PerValue::OctetVal(buf),
      "ext octet len \{lens[i]}",
    )
  }
}

///|
test "redteam boundary: CodecBudget limits enforced on BMPString, OID, and recursive SET" {
  let s = must_parse_schema(
    (
      #|BudgetSet DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  B ::= BMPString
      #|  O ::= OBJECT IDENTIFIER
      #|  Node ::= SET { id [0] INTEGER (0..7), next [1] Node OPTIONAL }
      #|END
    ),
  )
  let tiny_str = CodecBudget::default().with_max_string_len(3)
  match
    encode_per(s, "B", PerValue::StrVal("中文AB"), variant_uper(), tiny_str) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on BMPString")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
  let tiny_items = CodecBudget::default().with_max_items(3)
  match
    encode_per(
      s,
      "O",
      PerValue::OidVal("1.2.840.113549.1.1.11"),
      variant_uper(),
      tiny_items,
    ) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on OID octets")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
  let shallow = CodecBudget::default().with_max_depth(2)
  let deep_node = must_parse_json(
    "{\"id\":1,\"next\":{\"id\":2,\"next\":{\"id\":3,\"next\":{\"id\":4}}}}",
  )
  match encode_per(s, "Node", deep_node, variant_uper(), shallow) {
    Ok(_) => assert_true(false, msg="expected BudgetExceeded on deep SET")
    Err(e) => inspect(e.kind().to_string(), content="BudgetExceeded")
  }
}

///|
test "redteam boundary: X.691 §15.1 BASIC-PER accepts non-canonical REAL forms while §15.2 CANONICAL-PER rejects them" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL END",
  )
  let budget = CodecBudget::default()
  // 1) Base-8 (header 0x90: binary=1, sign=0, base=01->8, F=0, exp_fmt=00), exp=1, mantissa=3 -> 3 * 8^1 = 24.0
  let base8_wire : Array[Byte] = [b'\x03', b'\x90', b'\x01', b'\x03']
  match decode_per(s, "R", base8_wire, variant_uper(), budget) {
    Ok(PerValue::RealVal(v)) => assert_eq(v, 24.0)
    _ => abort("expected BASIC-PER to decode base-8 REAL = 24.0")
  }
  assert_true(decode_per(s, "R", base8_wire, variant_cuper(), budget) is Err(_))

  // 2) Even mantissa (header 0x80: base=2, F=0), exp=-2 (0xFE), mantissa=6 -> 6 * 2^-2 = 1.5
  let even_m_wire : Array[Byte] = [b'\x03', b'\x80', b'\xFE', b'\x06']
  match decode_per(s, "R", even_m_wire, variant_uper(), budget) {
    Ok(PerValue::RealVal(v)) => assert_eq(v, 1.5)
    _ => abort("expected BASIC-PER to decode even-mantissa REAL = 1.5")
  }
  assert_true(
    decode_per(s, "R", even_m_wire, variant_cuper(), budget) is Err(_),
  )

  // 3) Multi-octet exponent format (header 0x83) used for 1-byte exponent (el=1) -> 3 * 2^-1 = 1.5
  let exp_fmt3_wire : Array[Byte] = [
    b'\x04', b'\x83', b'\x01', b'\xFF', b'\x03',
  ]
  match decode_per(s, "R", exp_fmt3_wire, variant_uper(), budget) {
    Ok(PerValue::RealVal(v)) => assert_eq(v, 1.5)
    _ => abort("expected BASIC-PER to decode exp_fmt=3 REAL = 1.5")
  }
  assert_true(
    decode_per(s, "R", exp_fmt3_wire, variant_cuper(), budget) is Err(_),
  )

  // 4) ISO 6093 NR2 decimal REAL (header 0x02, "1,5") accepted in BASIC-PER, rejected in CANONICAL-PER
  let nr2_wire : Array[Byte] = [b'\x04', b'\x02', b'1', b',', b'5']
  match decode_per(s, "R", nr2_wire, variant_uper(), budget) {
    Ok(PerValue::RealVal(v)) => assert_eq(v, 1.5)
    _ => abort("expected BASIC-PER to decode ISO 6093 NR2 decimal REAL = 1.5")
  }
  assert_true(decode_per(s, "R", nr2_wire, variant_cuper(), budget) is Err(_))
}

///|
test "redteam boundary: SemiConstrained SIZE (min..MAX) decode enforcement, CANONICAL SET OF order, UTF8String SIZE, calendar DATE, named OID leading zero, and JSON UTF-16 surrogates" {
  let s = must_parse_schema(
    (
      #|RedTeamExtra DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  SemiOct ::= OCTET STRING (SIZE (3..MAX))
      #|  SemiBit ::= BIT STRING (SIZE (4..MAX))
      #|  SemiSeq ::= SEQUENCE (SIZE (2..MAX)) OF INTEGER (0..15)
      #|  SetNums ::= SET OF INTEGER (0..15)
      #|  UtfBounded ::= UTF8String (SIZE (2..4))
      #|  CalDate ::= DATE
      #|  Tod ::= TIME-OF-DAY
      #|  Oid ::= OBJECT IDENTIFIER
      #|END
    ),
  )
  let budget = CodecBudget::default()

  // 1) Semi-constrained decode rejects below-minimum lengths (2 < 3 octets, 3 < 4 bits, 1 < 2 items)
  assert_true(
    decode_per(
      s,
      "SemiOct",
      [b'\x02', b'\xAA', b'\xBB'],
      variant_uper(),
      budget,
    )
    is Err(_),
  )
  assert_true(
    decode_per(s, "SemiBit", [b'\x03', b'\xA0'], variant_uper(), budget)
    is Err(_),
  )
  assert_true(
    decode_per(s, "SemiSeq", [b'\x01', b'\x90'], variant_uper(), budget)
    is Err(_),
  )

  // 2) CANONICAL-PER SET OF rejects unsorted wire elements while BASIC-PER accepts them
  let unsorted_wire = encode_json_per(
      s,
      "SetNums",
      "[12, 3]",
      variant_uper(),
      budget,
    ).unwrap().bytes
  assert_true(
    decode_per(s, "SetNums", unsorted_wire, variant_uper(), budget) is Ok(_),
  )
  assert_true(
    decode_per(s, "SetNums", unsorted_wire, variant_cuper(), budget) is Err(_),
  )
  let sorted_wire = encode_json_per(
      s,
      "SetNums",
      "[12, 3]",
      variant_cuper(),
      budget,
    ).unwrap().bytes
  assert_true(
    decode_per(s, "SetNums", sorted_wire, variant_cuper(), budget) is Ok(_),
  )

  // 3) UTF8String SIZE (2..4) counts Unicode scalar characters (including JSON UTF-16 surrogate pairs)
  let ok_surrogate = encode_json_per(
    s,
    "UtfBounded",
    "\"A\\uD83D\\uDE80\"",
    variant_uper(),
    budget,
  )
  assert_true(ok_surrogate is Ok(_))
  let dec_surrogate = decode_per(
    s,
    "UtfBounded",
    ok_surrogate.unwrap().bytes,
    variant_uper(),
    budget,
  ).unwrap()
  assert_true(per_value_equal(dec_surrogate, PerValue::StrVal("A🚀")))
  assert_true(
    encode_json_per(s, "UtfBounded", "\"A\"", variant_uper(), budget) is Err(_),
  )
  assert_true(
    encode_json_per(s, "UtfBounded", "\"ABCDE\"", variant_uper(), budget)
    is Err(_),
  )
  assert_true(parse_json_value("\"\\uD83D\"") is Err(_))

  // 4) Calendar DATE & TIME-OF-DAY boundary checks (leap year 2024-02-29 ok, 2025-02-29 & 2026-04-31 rejected; 24:00:00 ok, 24:01:00 rejected)
  assert_true(
    encode_json_per(s, "CalDate", "\"2024-02-29\"", variant_uper(), budget)
    is Ok(_),
  )
  assert_true(
    encode_json_per(s, "CalDate", "\"2025-02-29\"", variant_uper(), budget)
    is Err(_),
  )
  assert_true(
    encode_json_per(s, "CalDate", "\"2026-04-31\"", variant_uper(), budget)
    is Err(_),
  )
  assert_true(
    encode_json_per(s, "Tod", "\"24:00:00\"", variant_uper(), budget) is Ok(_),
  )
  assert_true(
    encode_json_per(s, "Tod", "\"24:01:00\"", variant_uper(), budget) is Err(_),
  )

  // 5) Named OID arc leading zero rejected ("{ iso(1) member-body(02) }")
  assert_true(
    encode_json_per(
      s,
      "Oid",
      "\"{ iso(1) member-body(02) }\"",
      variant_uper(),
      budget,
    )
    is Err(_),
  )
}
