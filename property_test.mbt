// Deterministic fixed-seed property tests (1,200+ randomized iterations across UPER & APER).

///|
test "property: 200 randomized constrained/extensible/unconstrained INTEGER roundtrips (UPER & APER)" {
  let s = must_parse_schema(
    "PropInt DEFINITIONS AUTOMATIC TAGS ::= BEGIN Bundle ::= SEQUENCE { a INTEGER (0..1), b INTEGER (-500..500), c INTEGER (0..65535), d INTEGER (0..10000000), e INTEGER (-10..10, ...), f INTEGER (100..MAX), g INTEGER } END",
  )
  let rng = DetPrng::new(1001)
  for i = 0; i < 200; i = i + 1 {
    let e_val = if rng.next_bool() {
      rng.next_range_i64(-10L, 10L)
    } else {
      rng.next_range_i64(-100000L, 100000L)
    }
    let v = PerValue::SeqVal([
      NamedVal::new("a", PerValue::IntVal(rng.next_range_i64(0L, 1L))),
      NamedVal::new("b", PerValue::IntVal(rng.next_range_i64(-500L, 500L))),
      NamedVal::new("c", PerValue::IntVal(rng.next_range_i64(0L, 65535L))),
      NamedVal::new("d", PerValue::IntVal(rng.next_range_i64(0L, 10000000L))),
      NamedVal::new("e", PerValue::IntVal(e_val)),
      NamedVal::new("f", PerValue::IntVal(rng.next_range_i64(100L, 100000000L))),
      NamedVal::new(
        "g",
        PerValue::IntVal(rng.next_range_i64(-1000000000L, 1000000000L)),
      ),
    ])
    assert_roundtrip_both(s, "Bundle", v, "prop int #\{i}")
  }
}

///|
test "property: 200 randomized V2X CAM-like nested composite frames (UPER & APER)" {
  let s = must_parse_schema(
    (
      #|PropV2X DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  StType ::= ENUMERATED { unknown(0), ped(1), car(5), truck(7), ..., rsu(15), tram(11) }
      #|  Cam ::= SEQUENCE {
      #|    ver INTEGER (0..255),
      #|    id INTEGER (0..4294967295),
      #|    st StType,
      #|    lat INTEGER (-900000000..900000001),
      #|    lon INTEGER (-1800000000..1800000001),
      #|    spd INTEGER (0..16383) OPTIONAL,
      #|    plate IA5String (FROM ("A".."Z" | "0".."9" | "-")) (SIZE (1..10)) OPTIONAL,
      #|    dir INTEGER (0..3) DEFAULT 0,
      #|    ...,
      #|    extFlag BOOLEAN OPTIONAL,
      #|    [[
      #|      lane INTEGER (0..15),
      #|      tag VisibleString (SIZE (1..6)) OPTIONAL
      #|    ]]
      #|  }
      #|END
    ),
  )
  let rng = DetPrng::new(2026)
  let enums = ["unknown", "ped", "car", "truck", "rsu", "tram"]
  for i = 0; i < 200; i = i + 1 {
    let fields : Array[NamedVal] = [
      NamedVal::new("ver", PerValue::IntVal(rng.next_range_i64(0L, 255L))),
      NamedVal::new("id", PerValue::IntVal(rng.next_range_i64(0L, 4294967295L))),
      NamedVal::new("st", PerValue::EnumVal(enums[rng.next_range(0, 5)])),
      NamedVal::new(
        "lat",
        PerValue::IntVal(rng.next_range_i64(-900000000L, 900000001L)),
      ),
      NamedVal::new(
        "lon",
        PerValue::IntVal(rng.next_range_i64(-1800000000L, 1800000001L)),
      ),
    ]
    if rng.next_bool() {
      fields.push(
        NamedVal::new("spd", PerValue::IntVal(rng.next_range_i64(0L, 16383L))),
      )
    }
    if rng.next_bool() {
      let plen = rng.next_range(1, 10)
      fields.push(
        NamedVal::new(
          "plate",
          PerValue::StrVal(
            rng.next_string_from("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-", plen),
          ),
        ),
      )
    }
    fields.push(
      NamedVal::new("dir", PerValue::IntVal(rng.next_range_i64(0L, 3L))),
    )
    if rng.next_bool() {
      fields.push(NamedVal::new("extFlag", PerValue::BoolVal(rng.next_bool())))
    }
    if rng.next_bool() {
      fields.push(
        NamedVal::new("lane", PerValue::IntVal(rng.next_range_i64(0L, 15L))),
      )
      if rng.next_bool() {
        let tlen = rng.next_range(1, 6)
        fields.push(
          NamedVal::new(
            "tag",
            PerValue::StrVal(rng.next_string_from("ABCDEF012345", tlen)),
          ),
        )
      }
    }
    assert_roundtrip_both(s, "Cam", PerValue::SeqVal(fields), "prop v2x #\{i}")
  }
}

///|
test "property: 200 randomized extensible CHOICE and SEQUENCE OF payloads (UPER & APER)" {
  let s = must_parse_schema(
    (
      #|PropChoice DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Item ::= CHOICE {
      #|    b BOOLEAN,
      #|    n INTEGER (-100..100),
      #|    o OCTET STRING (SIZE (0..12)),
      #|    bits BIT STRING (SIZE (0..25)),
      #|    ...,
      #|    txt NumericString (SIZE (1..10)),
      #|    u UTF8String
      #|  }
      #|  Batch ::= SEQUENCE (SIZE (0..8, ...)) OF Item
      #|END
    ),
  )
  let rng = DetPrng::new(3033)
  for i = 0; i < 200; i = i + 1 {
    let count = rng.next_range(0, 11)
    let items : Array[PerValue] = []
    for _j = 0; _j < count; _j = _j + 1 {
      let kind = rng.next_range(0, 5)
      let item : PerValue = if kind == 0 {
        PerValue::ChoiceVal("b", PerValue::BoolVal(rng.next_bool()))
      } else if kind == 1 {
        PerValue::ChoiceVal(
          "n",
          PerValue::IntVal(rng.next_range_i64(-100L, 100L)),
        )
      } else if kind == 2 {
        let olen = rng.next_range(0, 12)
        PerValue::ChoiceVal("o", PerValue::OctetVal(rng.next_bytes(olen)))
      } else if kind == 3 {
        let bl = rng.next_range(0, 25)
        let bytes = rng.next_bytes((bl + 7) / 8)
        PerValue::ChoiceVal("bits", PerValue::BitVal(bytes, bl))
      } else if kind == 4 {
        let slen = rng.next_range(1, 10)
        PerValue::ChoiceVal(
          "txt",
          PerValue::StrVal(rng.next_string_from(" 0123456789", slen)),
        )
      } else {
        let slen = rng.next_range(0, 8)
        PerValue::ChoiceVal(
          "u",
          PerValue::StrVal(rng.next_string_from("abcdefXYZ012", slen)),
        )
      }
      items.push(item)
    }
    assert_roundtrip_both(
      s,
      "Batch",
      PerValue::SeqOfVal(items),
      "prop batch #\{i}",
    )
  }
}

///|
test "property: 200 randomized string types and FROM permitted alphabets (UPER & APER)" {
  let s = must_parse_schema(
    (
      #|PropStr DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  S ::= SEQUENCE {
      #|    ia5 IA5String (SIZE (0..16)),
      #|    vis VisibleString (SIZE (1..8)),
      #|    num NumericString (SIZE (2..10)),
      #|    prn PrintableString (SIZE (0..12)),
      #|    hex IA5String (FROM ("0".."9" | "A".."F")) (SIZE (1..12)),
      #|    dna VisibleString (FROM ("ACGT")) (SIZE (0..16))
      #|  }
      #|END
    ),
  )
  let rng = DetPrng::new(4049)
  for i = 0; i < 200; i = i + 1 {
    let v = PerValue::SeqVal([
      NamedVal::new(
        "ia5",
        PerValue::StrVal(
          rng.next_string_from("abcXYZ0123!@# ", rng.next_range(0, 16)),
        ),
      ),
      NamedVal::new(
        "vis",
        PerValue::StrVal(
          rng.next_string_from("HelloWorld_09", rng.next_range(1, 8)),
        ),
      ),
      NamedVal::new(
        "num",
        PerValue::StrVal(
          rng.next_string_from(" 0123456789", rng.next_range(2, 10)),
        ),
      ),
      NamedVal::new(
        "prn",
        PerValue::StrVal(
          rng.next_string_from("Az09 '()+,-./:=?", rng.next_range(0, 12)),
        ),
      ),
      NamedVal::new(
        "hex",
        PerValue::StrVal(
          rng.next_string_from("0123456789ABCDEF", rng.next_range(1, 12)),
        ),
      ),
      NamedVal::new(
        "dna",
        PerValue::StrVal(rng.next_string_from("ACGT", rng.next_range(0, 16))),
      ),
    ])
    assert_roundtrip_both(s, "S", v, "prop str #\{i}")
  }
}

///|
test "property: 200 randomized JSON bridge roundtrips preserve canonical wire bytes" {
  let s = must_parse_schema(
    (
      #|PropJson DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Rec ::= SEQUENCE {
      #|    flag BOOLEAN,
      #|    count INTEGER (-128..127),
      #|    raw OCTET STRING (SIZE (0..8)),
      #|    bits BIT STRING (SIZE (0..17)),
      #|    choice CHOICE { a INTEGER (0..7), b IA5String (SIZE (1..6)) }
      #|  }
      #|END
    ),
  )
  let rng = DetPrng::new(5051)
  let budget = CodecBudget::default()
  for i = 0; i < 200; i = i + 1 {
    let bl = rng.next_range(0, 17)
    let c_val = if rng.next_bool() {
      PerValue::ChoiceVal("a", PerValue::IntVal(rng.next_range_i64(0L, 7L)))
    } else {
      PerValue::ChoiceVal(
        "b",
        PerValue::StrVal(rng.next_string_from("abcdef", rng.next_range(1, 6))),
      )
    }
    let v = PerValue::SeqVal([
      NamedVal::new("flag", PerValue::BoolVal(rng.next_bool())),
      NamedVal::new("count", PerValue::IntVal(rng.next_range_i64(-128L, 127L))),
      NamedVal::new(
        "raw",
        PerValue::OctetVal(rng.next_bytes(rng.next_range(0, 8))),
      ),
      NamedVal::new("bits", PerValue::BitVal(rng.next_bytes((bl + 7) / 8), bl)),
      NamedVal::new("choice", c_val),
    ])
    let b1 = match encode_per(s, "Rec", v, variant_uper(), budget) {
      Ok(b) => b
      Err(e) => abort("encode 1 failed #\{i}: \{e.to_display()}")
    }
    let j = match decode_per_to_json(s, "Rec", b1, variant_uper(), budget) {
      Ok(s) => s
      Err(e) => abort("decode_to_json failed #\{i}: \{e.to_display()}")
    }
    let b2 = match encode_json_per(s, "Rec", j, variant_uper(), budget) {
      Ok(r) => r.bytes
      Err(e) => abort("re-encode json failed #\{i}: \{e.to_display()}")
    }
    assert_true(same_bytes(b1, b2), msg="canonical wire bytes match at #\{i}")
  }
}

///|
test "property: 200 randomized v2->v1 forward-compatibility skipping trials" {
  let v1 = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= SEQUENCE { id INTEGER (0..255), ok BOOLEAN, ... } END",
  )
  let v2 = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= SEQUENCE { id INTEGER (0..255), ok BOOLEAN, ..., x INTEGER (-1000..1000) OPTIONAL, y OCTET STRING (SIZE (0..16)) OPTIONAL, [[ z BOOLEAN, w IA5String (SIZE (1..8)) OPTIONAL ]] } END",
  )
  let rng = DetPrng::new(6067)
  let budget = CodecBudget::default()
  for i = 0; i < 200; i = i + 1 {
    let id_v = rng.next_range_i64(0L, 255L)
    let ok_v = rng.next_bool()
    let fields : Array[NamedVal] = [
      NamedVal::new("id", PerValue::IntVal(id_v)),
      NamedVal::new("ok", PerValue::BoolVal(ok_v)),
    ]
    if rng.next_bool() {
      fields.push(
        NamedVal::new("x", PerValue::IntVal(rng.next_range_i64(-1000L, 1000L))),
      )
    }
    if rng.next_bool() {
      fields.push(
        NamedVal::new(
          "y",
          PerValue::OctetVal(rng.next_bytes(rng.next_range(0, 16))),
        ),
      )
    }
    if rng.next_bool() {
      fields.push(NamedVal::new("z", PerValue::BoolVal(rng.next_bool())))
      if rng.next_bool() {
        fields.push(
          NamedVal::new(
            "w",
            PerValue::StrVal(
              rng.next_string_from("ABCD01", rng.next_range(1, 8)),
            ),
          ),
        )
      }
    }
    let expected_v1 = PerValue::SeqVal([
      NamedVal::new("id", PerValue::IntVal(id_v)),
      NamedVal::new("ok", PerValue::BoolVal(ok_v)),
    ])
    let var_i = if i % 2 == 0 { variant_uper() } else { variant_aper() }
    match encode_per(v2, "E", PerValue::SeqVal(fields), var_i, budget) {
      Ok(bytes) =>
        match decode_per(v1, "E", bytes, var_i, budget) {
          Ok(dec) =>
            assert_true(per_value_equal(dec, expected_v1), msg="v2->v1 #\{i}")
          Err(e) => abort("v2->v1 decode failed #\{i}: \{e.to_display()}")
        }
      Err(e) => abort("v2 encode failed #\{i}: \{e.to_display()}")
    }
  }
}
