///|
test "16K/32K/64K fragmentation roundtrip on OCTET STRING in UPER and APER" {
  let asn =
    #|FragOct DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Frame ::= SEQUENCE {
    #|    flag BOOLEAN,
    #|    payload OCTET STRING
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let sizes = [16383, 16384, 16385, 32768, 49152, 65536, 70000]
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    for si = 0; si < sizes.length(); si = si + 1 {
      let n = sizes[si]
      let raw : Array[Byte] = []
      for i = 0; i < n; i = i + 1 {
        raw.push(((i * 13 + 5) & 0xFF).to_byte())
      }
      let v = PerValue::SeqVal([
        NamedVal::new("flag", PerValue::BoolVal(true)),
        NamedVal::new("payload", PerValue::OctetVal(raw)),
      ])
      match encode_per(schema, "Frame", v, variants[vi], budget) {
        Ok(enc) =>
          match decode_per(schema, "Frame", enc, variants[vi], budget) {
            Ok(dec) =>
              assert_true(
                per_value_equal(dec, v),
                msg="OCTET STRING frag \{n} (\{variants[vi].to_string()})",
              )
            Err(e) =>
              assert_true(
                false,
                msg="decode OCTET STRING \{n}: \{e.to_display()}",
              )
          }
        Err(e) =>
          assert_true(false, msg="encode OCTET STRING \{n}: \{e.to_display()}")
      }
    }
  }
}

///|
test "16K/32K fragmentation roundtrip on BIT STRING in UPER and APER" {
  let asn =
    #|FragBit DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  BitsFrame ::= SEQUENCE {
    #|    lead BOOLEAN,
    #|    bits BIT STRING
    #|  }
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let bit_sizes = [16383, 16384, 16385, 32771]
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    for si = 0; si < bit_sizes.length(); si = si + 1 {
      let bl = bit_sizes[si]
      let byte_len = (bl + 7) / 8
      let raw : Array[Byte] = []
      for i = 0; i < byte_len; i = i + 1 {
        raw.push(((i * 29 + 11) & 0xFF).to_byte())
      }
      let v = PerValue::SeqVal([
        NamedVal::new("lead", PerValue::BoolVal(true)),
        NamedVal::new("bits", PerValue::BitVal(raw, bl)),
      ])
      match encode_per(schema, "BitsFrame", v, variants[vi], budget) {
        Ok(enc) =>
          match decode_per(schema, "BitsFrame", enc, variants[vi], budget) {
            Ok(dec) =>
              assert_true(
                per_value_equal(dec, v),
                msg="BIT STRING frag \{bl} (\{variants[vi].to_string()})",
              )
            Err(e) => assert_true(false, msg=e.to_display())
          }
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
  }
}

///|
test "16K fragmentation roundtrip on SEQUENCE OF and IA5String in UPER and APER" {
  let asn =
    #|FragSeq DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  BoolList ::= SEQUENCE OF BOOLEAN
    #|  BigText ::= IA5String
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  // SEQUENCE OF 16385 booleans
  let bools : Array[PerValue] = []
  for i = 0; i < 16385; i = i + 1 {
    bools.push(BoolVal(i % 3 == 0))
  }
  let v_list = PerValue::SeqOfVal(bools)
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    match encode_per(schema, "BoolList", v_list, variants[vi], budget) {
      Ok(enc) =>
        match decode_per(schema, "BoolList", enc, variants[vi], budget) {
          Ok(dec) =>
            assert_true(
              per_value_equal(dec, v_list),
              msg="SEQ OF 16385 (\{variants[vi].to_string()})",
            )
          Err(e) => assert_true(false, msg=e.to_display())
        }
      Err(e) => assert_true(false, msg=e.to_display())
    }
  }
  // IA5String of 16385 chars
  let sb = StringBuilder::new()
  for i = 0; i < 16385; i = i + 1 {
    sb.write_char((65 + i % 26).to_char().unwrap())
  }
  let big_s = PerValue::StrVal(sb.to_string())
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    match encode_per(schema, "BigText", big_s, variants[vi], budget) {
      Ok(enc) =>
        match decode_per(schema, "BigText", enc, variants[vi], budget) {
          Ok(dec) =>
            assert_true(
              per_value_equal(dec, big_s),
              msg="IA5String 16385 (\{variants[vi].to_string()})",
            )
          Err(e) => assert_true(false, msg=e.to_display())
        }
      Err(e) => assert_true(false, msg=e.to_display())
    }
  }
}

///|
test "extensible SIZE constraint switches to fragmented unconstrained length outside root" {
  let asn =
    #|ExtSize DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Buf ::= OCTET STRING (SIZE (1..4, ...))
    #|END
  let schema = must_parse_schema(asn)
  let budget = CodecBudget::default()
  let small = PerValue::OctetVal([b'\x01', b'\x02'])
  let big : Array[Byte] = []
  for i = 0; i < 10; i = i + 1 {
    big.push(i.to_byte())
  }
  let large = PerValue::OctetVal(big)
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    match encode_per(schema, "Buf", small, variants[vi], budget) {
      Ok(enc) =>
        match decode_per(schema, "Buf", enc, variants[vi], budget) {
          Ok(dec) =>
            assert_true(per_value_equal(dec, small), msg="ext size in-root")
          Err(e) => assert_true(false, msg=e.to_display())
        }
      Err(e) => assert_true(false, msg=e.to_display())
    }
    match encode_per(schema, "Buf", large, variants[vi], budget) {
      Ok(enc) =>
        match decode_per(schema, "Buf", enc, variants[vi], budget) {
          Ok(dec) =>
            assert_true(per_value_equal(dec, large), msg="ext size out-of-root")
          Err(e) => assert_true(false, msg=e.to_display())
        }
      Err(e) => assert_true(false, msg=e.to_display())
    }
  }
}
