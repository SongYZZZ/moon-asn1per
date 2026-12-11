///|
fn assert_roundtrip_all4(
  schema : Schema,
  root : String,
  val : PerValue,
  label : String,
) -> Unit {
  let budget = CodecBudget::default()
  let variants = [
    variant_uper(),
    variant_aper(),
    variant_cuper(),
    variant_caper(),
  ]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    let v = variants[vi]
    match encode_per(schema, root, val, v, budget) {
      Ok(bytes) =>
        match decode_per(schema, root, bytes, v, budget) {
          Ok(dec) =>
            if !per_value_equal(dec, val) {
              abort(
                "roundtrip mismatch (\{v.to_string()}) \{label}: expected \{value_to_json(val)}, got \{value_to_json(dec)}",
              )
            }
          Err(e) =>
            abort(
              "decode failed (\{v.to_string()}) \{label}: \{e.to_display()}",
            )
        }
      Err(e) =>
        abort("encode failed (\{v.to_string()}) \{label}: \{e.to_display()}")
    }
  }
}

///|
test "X.691 §15 REAL +0.0, -0.0, +INF, -INF, and NaN exact wire vectors" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Msg ::= SEQUENCE { flag BOOLEAN, r REAL } END",
  )
  // +0.0 -> 0 content octets: UPER 1 + 00000000 -> 8000; APER 1(pad7) + 00 -> 8000
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":0.0}",
    variant_uper(),
    "8000",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":0.0}",
    variant_aper(),
    "8000",
  )
  // -0.0 -> [0x43] per X.690 §8.5.9
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"-0.0\"}",
    variant_aper(),
    "800143",
  )
  // +INF -> [0x40], -INF -> [0x41], NaN -> [0x42]
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"INF\"}",
    variant_uper(),
    "80a000",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"INF\"}",
    variant_aper(),
    "800140",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"-INF\"}",
    variant_uper(),
    "80a080",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"-INF\"}",
    variant_aper(),
    "800141",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"NaN\"}",
    variant_uper(),
    "80a100",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":\"NaN\"}",
    variant_aper(),
    "800142",
  )
}

///|
test "X.691 §15 REAL binary base-2 odd-mantissa normalization matches X.690 §11.3.1" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Msg ::= SEQUENCE { flag BOOLEAN, r REAL } END",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":1.0}",
    variant_uper(),
    "81c0000080",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":1.0}",
    variant_aper(),
    "8003800001",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":2.0}",
    variant_aper(),
    "8003800101",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":1.5}",
    variant_uper(),
    "81c07f8180",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":1.5}",
    variant_aper(),
    "800380ff03",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":-3.25}",
    variant_uper(),
    "81e07f0680",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":-3.25}",
    variant_aper(),
    "8003c0fe0d",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":100.0}",
    variant_aper(),
    "8003800219",
  )
  // 255.0 = 255 * 2^0: minimal unsigned mantissa is single byte 0xff (X.690 §8.5.7.5)
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":255.0}",
    variant_aper(),
    "80038000ff",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":0.1}",
    variant_aper(),
    "800980c90ccccccccccccd",
  )
  // 2-octet signed exponent (1e-100 -> exp -381 = 0xfe83)
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"r\":1e-100}",
    variant_aper(),
    "800a81fe8301bff2ee48e053",
  )
}

///|
test "X.691 §15 REAL decodes binary base-8, base-16, scale factor F, and 3/4-octet exponents" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL END",
  )
  let budget = CodecBudget::default()
  // Base 8 (bits 5..4 = 01 -> 0x90), F=0, exp=1, mantissa=3 -> 3 * 8^1 = 24.0
  match
    decode_per(
      s,
      "R",
      [b'\x03', b'\x90', b'\x01', b'\x03'],
      variant_uper(),
      budget,
    ) {
    Ok(RealVal(v)) => assert_true(v == 24.0, msg="base 8 -> 24.0")
    _ => assert_true(false, msg="expected 24.0")
  }
  // Base 16 (bits 5..4 = 10 -> 0xA0) | F=2 (bits 3..2 = 10 -> 0x08) => 0xA8, exp=1, mantissa=1 -> 1 * 2^2 * 16^1 = 64.0
  match
    decode_per(
      s,
      "R",
      [b'\x03', b'\xA8', b'\x01', b'\x01'],
      variant_uper(),
      budget,
    ) {
    Ok(RealVal(v)) => assert_true(v == 64.0, msg="base 16 F=2 -> 64.0")
    _ => assert_true(false, msg="expected 64.0")
  }
  // Canonical-PER rejects base 8 / non-zero F / even mantissa
  match
    decode_per(
      s,
      "R",
      [b'\x03', b'\x90', b'\x01', b'\x03'],
      variant_cuper(),
      budget,
    ) {
    Ok(_) => assert_true(false, msg="expected canonical base-8 rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  match
    decode_per(
      s,
      "R",
      [b'\x03', b'\x80', b'\x00', b'\x02'],
      variant_cuper(),
      budget,
    ) {
    Ok(_) =>
      assert_true(false, msg="expected canonical even mantissa rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "X.691 §15 REAL base-10 ISO 6093 NR3 canonical encoding and NR1/NR2/NR3 decoding" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Dec ::= REAL (WITH COMPONENTS { ..., base (10) }) END",
  )
  let budget = CodecBudget::default()
  // 1.5 -> "\x0315.E-1" (7 octets: 03 31 35 2e 45 2d 31)
  expect_encode_hex(s, "Dec", "1.5", variant_aper(), "070331352e452d31")
  // 1.0 -> "\x031.E+0" (6 octets: 03 31 2e 45 2b 30)
  expect_encode_hex(s, "Dec", "1.0", variant_aper(), "0603312e452b30")
  // Decode NR1 (0x01 "  -42") and NR2 (0x02 "3,25" with comma decimal mark)
  let nr1 = [b'\x06', b'\x01', b' ', b' ', b'-', b'4', b'2']
  match decode_per(s, "Dec", nr1, variant_uper(), budget) {
    Ok(RealVal(v)) => assert_true(v == -42.0, msg="NR1 -42")
    _ => assert_true(false, msg="expected -42.0")
  }
  let nr2 = [b'\x05', b'\x02', b'3', b',', b'2', b'5']
  match decode_per(s, "Dec", nr2, variant_uper(), budget) {
    Ok(RealVal(v)) => assert_true(v == 3.25, msg="NR2 3,25")
    _ => assert_true(false, msg="expected 3.25")
  }
}

///|
test "X.691 §15 REAL subnormal, DBL_MAX, and DEFAULT PLUS-INFINITY roundtrip across 4 PER variants" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { x REAL, lim REAL DEFAULT PLUS-INFINITY, off REAL DEFAULT -3.25 } END",
  )
  // Default omission when lim == +INF and off == -3.25 -> 2-bit bitmap 00!
  let v_def = PerValue::SeqVal([
    NamedVal::new("x", PerValue::RealVal(1.5)),
    NamedVal::new("lim", PerValue::RealVal(real_pos_inf())),
    NamedVal::new("off", PerValue::RealVal(-3.25)),
  ])
  assert_roundtrip_all4(s, "S", v_def, "REAL defaults omitted")
  // Subnormal min positive 5e-324 (0x1 bit) & DBL_MAX
  let min_sub = 1UL.reinterpret_as_double()
  let max_dbl = 0x7FEFFFFFFFFFFFFFUL.reinterpret_as_double()
  assert_roundtrip_all4(
    s,
    "S",
    SeqVal([
      NamedVal::new("x", RealVal(min_sub)),
      NamedVal::new("lim", RealVal(max_dbl)),
      NamedVal::new("off", RealVal(real_neg_zero())),
    ]),
    "REAL subnormal + DBL_MAX + -0.0",
  )
}

///|
test "X.691 §24 OBJECT IDENTIFIER exact UPER and APER vectors and curly-brace syntax" {
  let s = must_parse_schema(
    (
      #|OidMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Msg ::= SEQUENCE {
      #|    flag BOOLEAN,
      #|    oid OBJECT IDENTIFIER,
      #|    alg OBJECT IDENTIFIER DEFAULT { iso(1) member-body(2) us(840) 113549 }
      #|  }
      #|END
    ),
  )
  // When alg equals DEFAULT { 1 2 840 113549 }, presence bit is 0:
  let s_simple = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Msg ::= SEQUENCE { flag BOOLEAN, oid OBJECT IDENTIFIER } END",
  )
  expect_encode_hex(
    s_simple,
    "Msg",
    "{\"flag\":true,\"oid\":\"1.2.840.113549.1.1.11\"}",
    variant_uper(),
    "84954324437b8680808580",
  )
  expect_encode_hex(
    s_simple,
    "Msg",
    "{\"flag\":true,\"oid\":\"1.2.840.113549.1.1.11\"}",
    variant_aper(),
    "80092a864886f70d01010b",
  )
  // Curly-brace input & DEFAULT matching
  let v = must_parse_json(
    "{\"flag\":true,\"oid\":\"{ joint-iso-itu-t ds(5) attributeType(4) 3 }\",\"alg\":\"1.2.840.113549\"}",
  )
  let budget = CodecBudget::default()
  match encode_per(s, "Msg", v, variant_cuper(), budget) {
    Ok(bytes) =>
      match decode_per(s, "Msg", bytes, variant_cuper(), budget) {
        Ok(dec) =>
          inspect(
            value_to_json(dec),
            content="{\"flag\":true,\"oid\":\"2.5.4.3\",\"alg\":\"1.2.840.113549\"}",
          )
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §24 OBJECT IDENTIFIER supports 64-bit+ and 128-bit UUID arcs without overflow" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Msg ::= SEQUENCE { flag BOOLEAN, oid OBJECT IDENTIFIER } END",
  )
  // 2.18446744073709551615.1 -> first combined subid = 2*40 + (2^64 - 1) = 2^64 + 79 (> UInt64::MAX!)
  expect_encode_hex(
    s,
    "Msg",
    "{\"flag\":true,\"oid\":\"2.18446744073709551615.1\"}",
    variant_aper(),
    "800b8280808080808080804f01",
  )
  // ITU-T X.667 128-bit UUID OID: 2.25.329800735698586629295641978511506172918
  let uuid_oid = PerValue::SeqVal([
    NamedVal::new("flag", PerValue::BoolVal(false)),
    NamedVal::new(
      "oid",
      PerValue::OidVal("2.25.329800735698586629295641978511506172918"),
    ),
  ])
  assert_roundtrip_all4(s, "Msg", uuid_oid, "128-bit UUID OID")
}

///|
test "X.691 §25 RELATIVE-OID and §26 OID-IRI / RELATIVE-OID-IRI roundtrip and validation" {
  let s = must_parse_schema(
    (
      #|IriMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Bundle ::= SEQUENCE {
      #|    flag BOOLEAN,
      #|    rel RELATIVE-OID,
      #|    emptyRel RELATIVE-OID,
      #|    iri OID-IRI,
      #|    relIri RELATIVE-OID-IRI
      #|  }
      #|END
    ),
  )
  let v = PerValue::SeqVal([
    NamedVal::new("flag", PerValue::BoolVal(true)),
    NamedVal::new("rel", PerValue::OidVal("8571.3.2")),
    NamedVal::new("emptyRel", PerValue::OidVal("")),
    NamedVal::new(
      "iri",
      PerValue::StrVal("/ISO/Registration-Authority/19785/中文"),
    ),
    NamedVal::new("relIri", PerValue::StrVal("ASN1/Module/v3")),
  ])
  assert_roundtrip_all4(s, "Bundle", v, "RELATIVE-OID and IRIs")
  // Reject OID-IRI without leading '/' and RELATIVE-OID-IRI with leading '/'
  let budget = CodecBudget::default()
  let bad_iri = must_parse_json(
    "{\"flag\":true,\"rel\":\"1.2\",\"emptyRel\":\"\",\"iri\":\"no-slash\",\"relIri\":\"ok\"}",
  )
  match validate_value(s, "Bundle", bad_iri, budget) {
    Ok(_) => assert_true(false, msg="expected InvalidConstraint on OID-IRI")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let bad_rel_iri = must_parse_json(
    "{\"flag\":true,\"rel\":\"1.2\",\"emptyRel\":\"\",\"iri\":\"/ok\",\"relIri\":\"/bad\"}",
  )
  match validate_value(s, "Bundle", bad_rel_iri, budget) {
    Ok(_) =>
      assert_true(false, msg="expected InvalidConstraint on RELATIVE-OID-IRI")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "X.691 §15 REAL 3-octet and multi-octet signed exponents decode accurately" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL END",
  )
  let budget = CodecBudget::default()
  // 3-octet exponent (0x82): exp = 0x008000 (32768) -> saturates to +INF cleanly
  match
    decode_per(
      s,
      "R",
      [b'\x05', b'\x82', b'\x00', b'\x80', b'\x00', b'\x01'],
      variant_uper(),
      budget,
    ) {
    Ok(RealVal(v)) =>
      assert_true(v.is_pos_inf(), msg="3-octet large pos exp -> +INF")
    _ => assert_true(false, msg="expected +INF")
  }
  // 3-octet negative exponent: exp = 0xFF7FFF (-32769) with sign=1 (0xC2) -> saturates to -0.0
  match
    decode_per(
      s,
      "R",
      [b'\x05', b'\xC2', b'\xFF', b'\x7F', b'\xFF', b'\x01'],
      variant_uper(),
      budget,
    ) {
    Ok(RealVal(v)) =>
      assert_true(is_negative_zero(v), msg="3-octet neg underflow -> -0.0")
    _ => assert_true(false, msg="expected -0.0")
  }
  // 4-octet exponent format (0x83, len=4): exp = 0x01000000 -> +INF
  match
    decode_per(
      s,
      "R",
      [b'\x07', b'\x83', b'\x04', b'\x01', b'\x00', b'\x00', b'\x00', b'\x01'],
      variant_uper(),
      budget,
    ) {
    Ok(RealVal(v)) => assert_true(v.is_pos_inf(), msg="4-octet exp -> +INF")
    _ => assert_true(false, msg="expected +INF")
  }
}

///|
test "X.691 §15 REAL string and bare JSON special value aliases" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL END",
  )
  let aliases = [
    ("\"PLUS-INFINITY\"", "0140"),
    ("\"+Infinity\"", "0140"),
    ("\"+INF\"", "0140"),
    ("Infinity", "0140"),
    ("\"MINUS-INFINITY\"", "0141"),
    ("\"-Infinity\"", "0141"),
    ("-Infinity", "0141"),
    ("\"NOT-A-NUMBER\"", "0142"),
    ("NaN", "0142"),
    ("\"-0\"", "0143"),
    ("-0", "0143"),
  ]
  for i = 0; i < aliases.length(); i = i + 1 {
    let (json_lit, hex_exp) = aliases[i]
    expect_encode_hex(s, "R", json_lit, variant_aper(), hex_exp)
  }
}

///|
test "X.691 §15 REAL deterministic property roundtrip across 80 random floats and 4 variants" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { p BOOLEAN, r REAL } END",
  )
  let rng = DetPrng::new(20260301)
  for _i = 0; _i < 80; _i = _i + 1 {
    let sign = if rng.next_bool() { -1.0 } else { 1.0 }
    let mant = rng.next_range_i64(1L, 9007199254740991L).to_double()
    let exp = rng.next_range(-300, 300)
    let d = sign * scale_pow2(mant, exp)
    let v = PerValue::SeqVal([
      NamedVal::new("p", PerValue::BoolVal(rng.next_bool())),
      NamedVal::new("r", PerValue::RealVal(d)),
    ])
    assert_roundtrip_all4(s, "S", v, "random float")
  }
}

///|
test "X.691 §24 OBJECT IDENTIFIER root arc named identifiers and multi-byte VLQ thresholds" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OBJECT IDENTIFIER END",
  )
  let budget = CodecBudget::default()
  let curly_cases = [
    ("{ itu-t 0 1 }", "0.0.1"),
    ("{ ccitt 9 2 }", "0.9.2"),
    ("{ recommendation 4 127 }", "0.4.127"),
    (
      "{ iso 3 128 16383 16384 2097151 2097152 }", "1.3.128.16383.16384.2097151.2097152",
    ),
    ("{ joint-iso-ccitt 999 0 }", "2.999.0"),
  ]
  for i = 0; i < curly_cases.length(); i = i + 1 {
    let (inp, canonical) = curly_cases[i]
    match encode_per(s, "O", PerValue::StrVal(inp), variant_uper(), budget) {
      Ok(bytes) =>
        match decode_per(s, "O", bytes, variant_uper(), budget) {
          Ok(OidVal(got)) => inspect(got, content=canonical)
          _ => abort("expected OidVal")
        }
      Err(e) => abort(e.to_display())
    }
  }
}

///|
test "X.691 §25 RELATIVE-OID DEFAULT omission and restoration" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { r RELATIVE-OID DEFAULT { 8571 3 2 } } END",
  )
  expect_encode_hex(s, "S", "{\"r\":\"8571.3.2\"}", variant_uper(), "00")
  let budget = CodecBudget::default()
  match decode_per_to_json(s, "S", [b'\x00'], variant_uper(), budget) {
    Ok(j) => inspect(j, content="{\"r\":\"8571.3.2\"}")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §26 OID-IRI and RELATIVE-OID-IRI reject empty, trailing-slash, and double-slash segments" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= OID-IRI B ::= RELATIVE-OID-IRI END",
  )
  let budget = CodecBudget::default()
  let bad_a = ["", "/", "/ISO/", "/ISO//840"]
  for i = 0; i < bad_a.length(); i = i + 1 {
    match
      encode_per(s, "A", PerValue::StrVal(bad_a[i]), variant_uper(), budget) {
      Ok(_) => abort("expected OID-IRI error on '\{bad_a[i]}'")
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }
  let bad_b = ["", "Arc/", "Arc//Sub"]
  for i = 0; i < bad_b.length(); i = i + 1 {
    match
      encode_per(s, "B", PerValue::StrVal(bad_b[i]), variant_uper(), budget) {
      Ok(_) => abort("expected RELATIVE-OID-IRI error on '\{bad_b[i]}'")
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }
}

///|
test "PerVariant canonical variants and CLI --variant cuper/caper roundtrip" {
  assert_true(!variant_uper().is_aligned() && !variant_uper().is_canonical())
  assert_true(variant_aper().is_aligned() && !variant_aper().is_canonical())
  assert_true(!variant_cuper().is_aligned() && variant_cuper().is_canonical())
  assert_true(variant_caper().is_aligned() && variant_caper().is_canonical())
  match parse_variant("canonical-uper") {
    Ok(v) => inspect(v.to_string(), content="cuper")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match parse_variant("CANONICAL-APER") {
    Ok(v) => inspect(v.to_string(), content="caper")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  let asn = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SET (SIZE (1..8)) OF INTEGER (0..15) END"
  let out = run_cli(["roundtrip", "--variant", "cuper", asn, "L", "[12,3,9]"])
  assert_true(out.contains("\"ok\":true"), msg=out)
  assert_true(out.contains("\"hex\":\"4738\""), msg=out)
  assert_true(out.contains("[3,9,12]"), msg=out)
}

///|
test "X.680 StringKind::to_string and universal_tag_number cover all 15 restricted string and time kinds" {
  let kinds : Array[(StringKind, String, Int32)] = [
    (ObjectDescriptor, "ObjectDescriptor", 7),
    (UTF8String, "UTF8String", 12),
    (NumericString, "NumericString", 18),
    (PrintableString, "PrintableString", 19),
    (TeletexString, "TeletexString", 20),
    (VideotexString, "VideotexString", 21),
    (IA5String, "IA5String", 22),
    (UTCTime, "UTCTime", 23),
    (GeneralizedTime, "GeneralizedTime", 24),
    (GraphicString, "GraphicString", 25),
    (VisibleString, "VisibleString", 26),
    (ISO646String, "ISO646String", 26),
    (GeneralString, "GeneralString", 27),
    (UniversalString, "UniversalString", 28),
    (BMPString, "BMPString", 30),
  ]
  for i = 0; i < kinds.length(); i = i + 1 {
    let (k, name, u_tag) = kinds[i]
    inspect(k.to_string(), content=name)
    assert_true(k.universal_tag_number() == u_tag, msg=name)
  }
}

///|
test "X.680 AsnTag and TaggingMode ordering and formatting" {
  let t_u = AsnTag::new(Universal, 16)
  let t_a = AsnTag::new(Application, 1)
  let t_c = AsnTag::new(ContextSpecific, 0)
  let t_p = AsnTag::new(Private, 9)
  assert_true(t_u.compare(t_a) < 0, msg="Universal < Application")
  assert_true(t_a.compare(t_c) < 0, msg="Application < Context")
  assert_true(t_c.compare(t_p) < 0, msg="Context < Private")
  inspect(t_u.to_string(), content="[UNIVERSAL 16]")
  inspect(t_a.to_string(), content="[APPLICATION 1]")
  inspect(t_c.to_string(), content="[0]")
  inspect(t_p.to_string(), content="[PRIVATE 9]")
  inspect(TaggingMode::AutomaticTags.to_string(), content="AUTOMATIC TAGS")
  inspect(TaggingMode::ImplicitTags.to_string(), content="IMPLICIT TAGS")
  inspect(TaggingMode::ExplicitTags.to_string(), content="EXPLICIT TAGS")
}

///|
test "X.691 §24 OBJECT IDENTIFIER 1-byte vs 2-byte first subidentifier boundary (2.47 = 127 vs 2.48 = 128)" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OBJECT IDENTIFIER END",
  )
  // 2 * 40 + 47 = 127 (0x7f -> 1 content octet!)
  expect_encode_hex(s, "O", "\"2.47\"", variant_aper(), "017f")
  // 2 * 40 + 48 = 128 (0x81 0x00 -> 2 content octets!)
  expect_encode_hex(s, "O", "\"2.48\"", variant_aper(), "028100")
}

///|
test "X.691 §31 TIME-OF-DAY leap second 23:59:60 and 24:00:00 endpoints" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN T ::= TIME-OF-DAY END",
  )
  assert_roundtrip_all4(s, "T", PerValue::StrVal("23:59:60"), "leap second")
  assert_roundtrip_all4(s, "T", PerValue::StrVal("24:00:00"), "end of day")
  assert_roundtrip_all4(s, "T", PerValue::StrVal("00:00:00"), "start of day")
}

///|
test "X.691 §21 SET DEFAULT restoration on omitted root fields" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SET { b [1] BOOLEAN DEFAULT TRUE, a [0] INTEGER (0..7) DEFAULT 5 } END",
  )
  // Both fields equal default -> 2 presence bits 00 -> wire 0x00
  expect_encode_hex(s, "S", "{\"b\":true,\"a\":5}", variant_uper(), "00")
  match
    decode_per_to_json(
      s,
      "S",
      [b'\x00'],
      variant_uper(),
      CodecBudget::default(),
    ) {
    Ok(j) => inspect(j, content="{\"a\":5,\"b\":true}")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.680 BitStringNamed rejects duplicate bit names, duplicate bit positions, and negative positions" {
  let dup_name = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING { a(0), a(1) } END"
  match parse_asn1_module(dup_name) {
    Ok(_) => assert_true(false, msg="expected duplicate bit name")
    Err(e) => inspect(e.kind().to_string(), content="DuplicateField")
  }
  let dup_pos = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING { a(0), b(0) } END"
  match parse_asn1_module(dup_pos) {
    Ok(_) => assert_true(false, msg="expected duplicate bit pos")
    Err(e) => inspect(e.kind().to_string(), content="DuplicateField")
  }
  let neg_pos = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING { a(-1) } END"
  match parse_asn1_module(neg_pos) {
    Ok(_) => assert_true(false, msg="expected negative bit pos rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "X.683 Parameterized type arity mismatch and undefined template rejected" {
  let bad_arity = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Box { T } ::= SEQUENCE { x T } A ::= Box { BOOLEAN, NULL } END"
  match parse_asn1_module(bad_arity) {
    Ok(_) => assert_true(false, msg="expected arity mismatch")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let missing_tpl = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN A ::= UnknownTpl { BOOLEAN } END"
  match parse_asn1_module(missing_tpl) {
    Ok(_) => assert_true(false, msg="expected undefined template")
    Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
  }
}

///|
test "X.681 Information Object Class unknown field reference rejected" {
  let bad_ioc = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN CLS ::= CLASS { &id INTEGER } A ::= CLS.&missing END"
  match parse_asn1_module(bad_ioc) {
    Ok(_) => assert_true(false, msg="expected unknown IOC field")
    Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
  }
}

///|
test "value_to_json and parse_json_value preserve RealVal identity including integer-valued floats and -0.0" {
  let vals = [
    PerValue::RealVal(0.0),
    PerValue::RealVal(real_neg_zero()),
    PerValue::RealVal(1.0),
    PerValue::RealVal(-42.0),
    PerValue::RealVal(3.125),
  ]
  for i = 0; i < vals.length(); i = i + 1 {
    let j = value_to_json(vals[i])
    match parse_json_value(j) {
      Ok(parsed) => {
        // For "-0.0", JSON emits string "-0.0" which coerces back to -0.0 in REAL
        let s = must_parse_schema(
          "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL END",
        )
        let b1 = match
          encode_per(s, "R", vals[i], variant_uper(), CodecBudget::default()) {
          Ok(b) => b
          Err(e) => abort(e.to_display())
        }
        let b2 = match
          encode_per(s, "R", parsed, variant_uper(), CodecBudget::default()) {
          Ok(b) => b
          Err(e) => abort(e.to_display())
        }
        assert_true(same_bytes(b1, b2), msg="REAL JSON wire roundtrip \{j}")
      }
      Err(e) => abort(e.to_display())
    }
  }
}

///|
test "ASN.1 parser supports DEFAULT bitstring '...'B, hexstring '...'H, and EXPORTS/IMPORTS headers" {
  let asn =
    #|HdrMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  EXPORTS Packet;
    #|  Packet ::= SEQUENCE {
    #|    mask BIT STRING (SIZE (4)) DEFAULT '1010'B,
    #|    magic OCTET STRING (SIZE (2)) DEFAULT 'CAFE'H
    #|  }
    #|END
  let s = must_parse_schema(asn)
  expect_encode_hex(
    s,
    "Packet",
    "{\"mask\":\"1010\",\"magic\":\"cafe\"}",
    variant_uper(),
    "00",
  )
}
