///|
test "APER matches asn1tools 0.169.0 probe vectors byte-for-byte" {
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
    ("BsVar", "{\"a\":true,\"b\":\"1\"}", "9080"),
    ("OsVar", "{\"a\":true,\"b\":\"\"}", "80"),
    ("OsVar", "{\"a\":true,\"b\":\"ab\"}", "90ab"),
    ("StrFix2", "{\"a\":true,\"b\":\"AB\"}", "a0a100"),
    ("StrFix3", "{\"a\":true,\"b\":\"ABC\"}", "80414243"),
    ("StrVar2", "{\"a\":true,\"b\":\"AB\"}", "c04142"),
    ("StrVar2", "{\"a\":true,\"b\":\"\"}", "80"),
    ("StrVar1", "{\"a\":true,\"b\":\"A\"}", "d040"),
    ("DefSeq", "{\"a\":true}", "40"),
    ("DefSeq", "{\"a\":true,\"b\":3}", "40"),
    ("UtfSeq", "{\"a\":true,\"b\":\"hi\"}", "80026869"),
  ]
  for i = 0; i < vectors.length(); i = i + 1 {
    let (root, json_in, expected_hex) = vectors[i]
    match encode_json_per(schema, root, json_in, variant_aper(), budget) {
      Ok(enc) => {
        let got = bytes_to_hex(enc.bytes)
        assert_true(
          got == expected_hex,
          msg="APER \{root} \{json_in}: expected \{expected_hex}, got \{got}",
        )
        match decode_per(schema, root, enc.bytes, variant_aper(), budget) {
          Ok(_) => ()
          Err(e) =>
            assert_true(false, msg="APER decode \{root}: \{e.to_display()}")
        }
      }
      Err(e) => assert_true(false, msg="APER encode \{root}: \{e.to_display()}")
    }
  }
}

///|
test "APER fixed OCTET STRING <= 2 bytes unaligned vs >= 3 bytes aligned" {
  let asn =
    #|OctMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Fix2 ::= SEQUENCE { f BOOLEAN, o OCTET STRING (SIZE (2)) }
    #|  Fix3 ::= SEQUENCE { f BOOLEAN, o OCTET STRING (SIZE (3)) }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  // Fix2: 1 + 0xAA + 0x55 -> 1_1010101_0_0101010_1(0000000) -> d52a80
  match
    encode_json_per(
      schema,
      "Fix2",
      "{\"f\":true,\"o\":\"aa55\"}",
      variant_aper(),
      budget,
    ) {
    Ok(enc) => {
      inspect(bytes_to_hex(enc.bytes), content="d52a80")
      match
        decode_per_to_json(schema, "Fix2", enc.bytes, variant_aper(), budget) {
        Ok(out) => inspect(out, content="{\"f\":true,\"o\":\"aa55\"}")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // Fix3: 1 + 7 zero pad -> 0x80 + aa55cc
  match
    encode_json_per(
      schema,
      "Fix3",
      "{\"f\":true,\"o\":\"aa55cc\"}",
      variant_aper(),
      budget,
    ) {
    Ok(enc) => {
      inspect(bytes_to_hex(enc.bytes), content="80aa55cc")
      match
        decode_per_to_json(schema, "Fix3", enc.bytes, variant_aper(), budget) {
        Ok(out) => inspect(out, content="{\"f\":true,\"o\":\"aa55cc\"}")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "APER complex telecom S1AP-like nested SEQUENCE, CHOICE, and extensions roundtrip" {
  let asn =
    #|S1apLite DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Cause ::= CHOICE {
    #|    radioNetwork INTEGER (0..35),
    #|    transport INTEGER (0..1),
    #|    nas INTEGER (0..3),
    #|    ...,
    #|    misc INTEGER (0..255)
    #|  }
    #|  InitUe ::= SEQUENCE {
    #|    enbUeId INTEGER (0..16777215),
    #|    nasPdu OCTET STRING (SIZE (1..256)),
    #|    plmn NumericString (SIZE (5..6)),
    #|    cause Cause OPTIONAL,
    #|    ...,
    #|    rrcCause ENUMERATED { emergency(0), highPriority(1), mtAccess(2), ..., moData(3) } OPTIONAL,
    #|    [[
    #|      sliceId INTEGER (0..255),
    #|      sliceDesc IA5String (FROM ("A".."Z" | "0".."9")) (SIZE (1..8)) OPTIONAL
    #|    ]]
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let j = "{\"enbUeId\":1048575,\"nasPdu\":\"0741710809\",\"plmn\":\"46000\",\"cause\":{\"misc\":99},\"rrcCause\":\"moData\",\"sliceId\":7,\"sliceDesc\":\"EMBB01\"}"
  match encode_json_per(schema, "InitUe", j, variant_aper(), budget) {
    Ok(enc) =>
      match
        decode_per_with_trace(
          schema,
          "InitUe",
          enc.bytes,
          variant_aper(),
          budget,
        ) {
        Ok(dec) => {
          inspect(value_to_json(dec.value), content=j)
          assert_true(
            dec.trace.length() >= 8,
            msg="expected detailed decode trace",
          )
        }
        Err(e) => assert_true(false, msg=e.to_display())
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}
