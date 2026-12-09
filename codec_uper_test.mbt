///|
fn must_parse_schema(asn : String) -> Schema {
  match parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => abort("must_parse_schema failed: \{e.to_display()}")
  }
}

///|
fn must_parse_json(j : String) -> PerValue {
  match parse_json_value(j) {
    Ok(v) => v
    Err(e) => abort("must_parse_json failed: \{e.to_display()}")
  }
}

///|
test "UPER basic SEQUENCE with constrained INT, BOOLEAN, OPTIONAL, and DEFAULT" {
  let asn =
    #|BasicMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Frame ::= SEQUENCE {
    #|    version INTEGER (0..7),
    #|    active BOOLEAN,
    #|    tag INTEGER (0..255) OPTIONAL,
    #|    retries INTEGER (0..7) DEFAULT 3
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  // Case 1: optional omitted, default equals 3 -> omitted on wire!
  // Bitmap: 0 (tag), 0 (retries) + 010 (version=2) + 1 (active=true) = 000101(00) -> 0x14 (6 bits!)
  let v1 = must_parse_json("{\"version\":2,\"active\":true,\"retries\":3}")
  match encode_per_with_trace(schema, "Frame", v1, variant_uper(), budget) {
    Ok(res) => {
      assert_true(
        res.total_bits == 6,
        msg="expected 6 bits, got \{res.total_bits}",
      )
      inspect(bytes_to_hex(res.bytes), content="14")
      assert_true(res.trace.length() >= 3, msg="trace entries recorded")
      match decode_per(schema, "Frame", res.bytes, variant_uper(), budget) {
        Ok(dec) => assert_true(per_value_equal(dec, v1), msg="roundtrip v1")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // Case 2: optional present, retries non-default (5)
  let v2 = must_parse_json(
    "{\"version\":7,\"active\":false,\"tag\":170,\"retries\":5}",
  )
  match encode_per(schema, "Frame", v2, variant_uper(), budget) {
    Ok(bytes) =>
      match decode_per(schema, "Frame", bytes, variant_uper(), budget) {
        Ok(dec) => assert_true(per_value_equal(dec, v2), msg="roundtrip v2")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "UPER ENUMERATED sorts root values by numeric order and encodes extensions" {
  let asn =
    #|EnumMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Color ::= ENUMERATED {
    #|    red(10),
    #|    green(2),
    #|    blue(5),
    #|    ...,
    #|    amber(100),
    #|    violet(50)
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  // Sorted root order: green(2)=0, blue(5)=1, red(10)=2
  // Ext bit 0 + 2-bit index: green -> 000(00000)=0x00, blue -> 001=0x20, red -> 010=0x40
  match encode_per(schema, "Color", EnumVal("green"), variant_uper(), budget) {
    Ok(b) => inspect(bytes_to_hex(b), content="00")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match encode_per(schema, "Color", EnumVal("blue"), variant_uper(), budget) {
    Ok(b) => inspect(bytes_to_hex(b), content="20")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match encode_per(schema, "Color", EnumVal("red"), variant_uper(), budget) {
    Ok(b) => inspect(bytes_to_hex(b), content="40")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // Extension violet is index 1 (declaration order, NOT sorted!): ext=1, ns_small(1)=0_000001 -> 10000001 -> 0x81
  match encode_per(schema, "Color", EnumVal("violet"), variant_uper(), budget) {
    Ok(b) => {
      inspect(bytes_to_hex(b), content="81")
      match decode_per(schema, "Color", b, variant_uper(), budget) {
        Ok(dec) =>
          assert_true(
            per_value_equal(dec, EnumVal("violet")),
            msg="decode violet",
          )
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "UPER CHOICE root and extensible Open Type alternatives" {
  let asn =
    #|ChoiceMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Msg ::= CHOICE {
    #|    ping NULL,
    #|    count INTEGER (0..15),
    #|    name IA5String (SIZE (1..8)),
    #|    ...,
    #|    extra INTEGER (0..255)
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let cases = [
    "{\"ping\":null}", "{\"count\":11}", "{\"name\":\"Hello\"}", "{\"extra\":200}",
  ]
  for i = 0; i < cases.length(); i = i + 1 {
    let j = cases[i]
    match encode_json_per(schema, "Msg", j, variant_uper(), budget) {
      Ok(enc) =>
        match
          decode_per_to_json(schema, "Msg", enc.bytes, variant_uper(), budget) {
          Ok(out_j) => inspect(out_j, content=j)
          Err(e) => assert_true(false, msg="decode \{j}: \{e.to_display()}")
        }
      Err(e) => assert_true(false, msg="encode \{j}: \{e.to_display()}")
    }
  }
}

///|
test "UPER BIT STRING, OCTET STRING, UTF8String, and SEQUENCE OF roundtrip" {
  let asn =
    #|DataMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Packet ::= SEQUENCE {
    #|    flags BIT STRING (SIZE (5)),
    #|    dynBits BIT STRING (SIZE (0..16)),
    #|    hash OCTET STRING (SIZE (4)),
    #|    blob OCTET STRING (SIZE (0..32)),
    #|    label UTF8String,
    #|    samples SEQUENCE (SIZE (0..8)) OF INTEGER (-100..100)
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let j = "{\"flags\":\"10110\",\"dynBits\":\"110011001\",\"hash\":\"deadbeef\",\"blob\":\"010203\",\"label\":\"V2X-中文-测试\",\"samples\":[-100,0,42,100]}"
  match encode_json_per(schema, "Packet", j, variant_uper(), budget) {
    Ok(enc) =>
      match
        decode_per_to_json(schema, "Packet", enc.bytes, variant_uper(), budget) {
        Ok(out) => inspect(out, content=j)
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "UPER matches asn1tools 0.169.0 probe vectors byte-for-byte" {
  let asn =
    #|Probe DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  BsVar ::= SEQUENCE { a BOOLEAN, b BIT STRING (SIZE (0..4)) }
    #|  OsVar ::= SEQUENCE { a BOOLEAN, b OCTET STRING (SIZE (0..4)) }
    #|  StrFix2 ::= SEQUENCE { a BOOLEAN, b IA5String (SIZE (2)) }
    #|  StrFix3 ::= SEQUENCE { a BOOLEAN, b IA5String (SIZE (3)) }
    #|  StrVar2 ::= SEQUENCE { a BOOLEAN, b IA5String (SIZE (0..2)) }
    #|  StrVar1 ::= SEQUENCE { a BOOLEAN, b IA5String (SIZE (0..1)) }
    #|  DefSeq ::= SEQUENCE { a BOOLEAN, b INTEGER (0..7) DEFAULT 3 }
    #|  UtfSeq ::= SEQUENCE { a BOOLEAN, b UTF8String (SIZE (1..5)) }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let vectors : Array[(String, String, String)] = [
    ("BsVar", "{\"a\":true,\"b\":\"\"}", "80"),
    ("BsVar", "{\"a\":true,\"b\":\"1\"}", "98"),
    ("OsVar", "{\"a\":true,\"b\":\"\"}", "80"),
    ("OsVar", "{\"a\":true,\"b\":\"ab\"}", "9ab0"),
    ("StrFix2", "{\"a\":true,\"b\":\"AB\"}", "c184"),
    ("StrFix3", "{\"a\":true,\"b\":\"ABC\"}", "c1850c"),
    ("StrVar2", "{\"a\":true,\"b\":\"AB\"}", "d06100"),
    ("StrVar2", "{\"a\":true,\"b\":\"\"}", "80"),
    ("StrVar1", "{\"a\":true,\"b\":\"A\"}", "e080"),
    ("DefSeq", "{\"a\":true}", "40"),
    ("DefSeq", "{\"a\":true,\"b\":3}", "40"),
    ("UtfSeq", "{\"a\":true,\"b\":\"hi\"}", "81343480"),
  ]
  for i = 0; i < vectors.length(); i = i + 1 {
    let (root, json_in, expected_hex) = vectors[i]
    match encode_json_per(schema, root, json_in, variant_uper(), budget) {
      Ok(enc) => {
        let got = bytes_to_hex(enc.bytes)
        assert_true(
          got == expected_hex,
          msg="UPER \{root} \{json_in}: expected \{expected_hex}, got \{got}",
        )
        match decode_per(schema, root, enc.bytes, variant_uper(), budget) {
          Ok(_) => ()
          Err(e) =>
            assert_true(false, msg="UPER decode \{root}: \{e.to_display()}")
        }
      }
      Err(e) => assert_true(false, msg="UPER encode \{root}: \{e.to_display()}")
    }
  }
}
