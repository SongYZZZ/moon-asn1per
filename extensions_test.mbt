///|
test "forward compatibility: v2 encoder with single & group extensions decoded by v1 schema" {
  let v1_asn =
    #|ProtoV1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Event ::= SEQUENCE {
    #|    id INTEGER (0..1023),
    #|    ok BOOLEAN,
    #|    ...
    #|  }
    #|END
  let v2_asn =
    #|ProtoV2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Event ::= SEQUENCE {
    #|    id INTEGER (0..1023),
    #|    ok BOOLEAN,
    #|    ...,
    #|    priority INTEGER (0..7) OPTIONAL,
    #|    [[
    #|      source IA5String (SIZE (1..16)),
    #|      detail OCTET STRING (SIZE (1..8)) OPTIONAL
    #|    ]]
    #|  }
    #|END
  let s1 = must_parse_schema(v1_asn)
  let s2 = must_parse_schema(v2_asn)
  let budget = CodecBudget::default()
  // Schema diff confirms v1 -> v2 is wire compatible!
  match diff_schemas(s1, s2) {
    Ok(rep) => {
      assert_true(rep.is_wire_compatible(), msg=rep.to_display())
      assert_true(rep.breaking_count() == 0, msg="0 breaking")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  let v2_json = "{\"id\":777,\"ok\":true,\"priority\":5,\"source\":\"NODE-A\",\"detail\":\"cafe\"}"
  let expected_v1 = "{\"id\":777,\"ok\":true}"
  let variants = [variant_uper(), variant_aper()]
  for i = 0; i < variants.length(); i = i + 1 {
    let var_i = variants[i]
    match encode_json_per(s2, "Event", v2_json, var_i, budget) {
      Ok(enc) => {
        // v2 decodes all fields including extension group
        match decode_per_to_json(s2, "Event", enc.bytes, var_i, budget) {
          Ok(dec2) => inspect(dec2, content=v2_json)
          Err(e) =>
            assert_true(false, msg="v2 decode failed: \{e.to_display()}")
        }
        // v1 cleanly skips both unknown Open Type extensions!
        match decode_per_with_trace(s1, "Event", enc.bytes, var_i, budget) {
          Ok(dec1) => {
            inspect(value_to_json(dec1.value), content=expected_v1)
            let tbl = format_trace_table(dec1.trace)
            assert_true(
              tbl.contains("OPEN_TYPE_SKIPPED"),
              msg="trace shows skipped Open Type",
            )
          }
          Err(e) =>
            assert_true(false, msg="v1 decode failed: \{e.to_display()}")
        }
      }
      Err(e) => assert_true(false, msg="v2 encode failed: \{e.to_display()}")
    }
  }
}

///|
test "schema_diff detects breaking root changes and extensibility toggles" {
  let a = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN T ::= SEQUENCE { x INTEGER (0..10), ... } END",
  )
  let b = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN T ::= SEQUENCE { x INTEGER (0..20) } END",
  )
  match diff_schemas(a, b) {
    Ok(rep) => {
      assert_true(!rep.is_wire_compatible(), msg="expected breaking")
      assert_true(rep.breaking_count() >= 2, msg="range + ext marker breaking")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "extensible constrained INTEGER encodes in-root vs out-of-root values in UPER and APER" {
  let asn =
    #|ExtIntMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Temp ::= INTEGER (-20..50, ...)
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let vals : Array[Int64] = [-100000L, -21L, -20L, 0L, 50L, 51L, 999999L]
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    for i = 0; i < vals.length(); i = i + 1 {
      let v = PerValue::IntVal(vals[i])
      match encode_per(schema, "Temp", v, variants[vi], budget) {
        Ok(bytes) =>
          match decode_per(schema, "Temp", bytes, variants[vi], budget) {
            Ok(dec) =>
              assert_true(per_value_equal(dec, v), msg="roundtrip \{vals[i]}")
            Err(e) => assert_true(false, msg=e.to_display())
          }
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
  }
}

///|
test "FROM permitted alphabet compaction across 1, 2, 4, 8, 16, 32 char alphabets" {
  let asn =
    #|AlphaMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  S1 ::= IA5String (FROM ("X")) (SIZE (4))
    #|  S2 ::= IA5String (FROM ("AB")) (SIZE (4))
    #|  S4 ::= VisibleString (FROM ("ACGT")) (SIZE (4))
    #|  S8 ::= PrintableString (FROM ("0".."7")) (SIZE (4))
    #|  S16 ::= IA5String (FROM ("0".."9" | "A".."F")) (SIZE (4))
    #|  Num ::= NumericString (SIZE (6))
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  // S1: 1 char alphabet -> 0 bits per char -> 0 bits total -> 0x00
  match
    encode_per_with_trace(schema, "S1", StrVal("XXXX"), variant_uper(), budget) {
    Ok(enc) => {
      assert_true(enc.total_bits == 0, msg="S1 uses 0 bits")
      match decode_per(schema, "S1", enc.bytes, variant_uper(), budget) {
        Ok(dec) =>
          assert_true(per_value_equal(dec, StrVal("XXXX")), msg="decode S1")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // S2: 2 chars -> 1 bit/char -> 4 bits total -> "ABBA" = 0110 -> 0x60
  match
    encode_per_with_trace(schema, "S2", StrVal("ABBA"), variant_uper(), budget) {
    Ok(enc) => {
      assert_true(enc.total_bits == 4, msg="S2 uses 4 bits")
      inspect(bytes_to_hex(enc.bytes), content="60")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // S4: 4 chars -> 2 bits/char -> 8 bits total -> "ACGT" = 00 01 10 11 = 0x1b
  match
    encode_per_with_trace(schema, "S4", StrVal("ACGT"), variant_uper(), budget) {
    Ok(enc) => {
      assert_true(enc.total_bits == 8, msg="S4 uses 8 bits")
      inspect(bytes_to_hex(enc.bytes), content="1b")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // S8: 8 chars -> 3 bits/char in UPER (12 bits), 4 bits/char in APER (16 bits)!
  match
    encode_per_with_trace(schema, "S8", StrVal("0127"), variant_uper(), budget) {
    Ok(enc) => assert_true(enc.total_bits == 12, msg="S8 UPER 12 bits")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match
    encode_per_with_trace(schema, "S8", StrVal("0127"), variant_aper(), budget) {
    Ok(enc) => {
      assert_true(enc.total_bits == 16, msg="S8 APER 16 bits")
      match decode_per(schema, "S8", enc.bytes, variant_aper(), budget) {
        Ok(dec) =>
          assert_true(
            per_value_equal(dec, StrVal("0127")),
            msg="S8 APER roundtrip",
          )
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // S16: 16 chars -> 4 bits/char -> 16 bits total
  match
    encode_per_with_trace(schema, "S16", StrVal("09AF"), variant_uper(), budget) {
    Ok(enc) => {
      assert_true(enc.total_bits == 16, msg="S16 16 bits")
      match decode_per(schema, "S16", enc.bytes, variant_uper(), budget) {
        Ok(dec) =>
          assert_true(per_value_equal(dec, StrVal("09AF")), msg="S16 roundtrip")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // NumericString: 11 chars -> 4 bits/char -> 24 bits total
  match
    encode_per_with_trace(
      schema,
      "Num",
      StrVal(" 01239"),
      variant_uper(),
      budget,
    ) {
    Ok(enc) => {
      assert_true(enc.total_bits == 24, msg="Num 24 bits")
      match decode_per(schema, "Num", enc.bytes, variant_uper(), budget) {
        Ok(dec) =>
          assert_true(
            per_value_equal(dec, StrVal(" 01239")),
            msg="Num roundtrip",
          )
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "SEQUENCE extension group with internal OPTIONAL and DEFAULT fields" {
  let asn =
    #|GroupMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Rec ::= SEQUENCE {
    #|    id INTEGER (0..7),
    #|    ...,
    #|    [[
    #|      a BOOLEAN,
    #|      b INTEGER (0..15) OPTIONAL,
    #|      c INTEGER (0..7) DEFAULT 2
    #|    ]]
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let j1 = "{\"id\":3,\"a\":true,\"c\":2}"
  let j2 = "{\"id\":4,\"a\":false,\"b\":11,\"c\":6}"
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    let v = variants[vi]
    match encode_json_per(schema, "Rec", j1, v, budget) {
      Ok(enc) =>
        match decode_per_to_json(schema, "Rec", enc.bytes, v, budget) {
          Ok(out) => inspect(out, content=j1)
          Err(e) => assert_true(false, msg=e.to_display())
        }
      Err(e) => assert_true(false, msg=e.to_display())
    }
    match encode_json_per(schema, "Rec", j2, v, budget) {
      Ok(enc) =>
        match decode_per_to_json(schema, "Rec", enc.bytes, v, budget) {
          Ok(out) => inspect(out, content=j2)
          Err(e) => assert_true(false, msg=e.to_display())
        }
      Err(e) => assert_true(false, msg=e.to_display())
    }
  }
}
