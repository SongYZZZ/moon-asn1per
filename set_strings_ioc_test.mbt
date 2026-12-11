///|
test "X.691 §21 SET automatic tags vs explicit tags [2],[0],[1] canonical sorting" {
  let s_auto = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN SetAuto ::= SET { c BOOLEAN, a INTEGER (0..15), b IA5String (SIZE (2)) OPTIONAL } END",
  )
  expect_encode_hex(
    s_auto,
    "SetAuto",
    "{\"c\":true,\"a\":9,\"b\":\"OK\"}",
    variant_uper(),
    "e67cb0",
  )
  expect_encode_hex(
    s_auto,
    "SetAuto",
    "{\"c\":true,\"a\":9,\"b\":\"OK\"}",
    variant_aper(),
    "e53d2c",
  )

  let s_exp = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN SetExplicit ::= SET { c [2] BOOLEAN, a [0] INTEGER (0..15), b [1] IA5String (SIZE (2)) OPTIONAL } END",
  )
  expect_encode_hex(
    s_exp,
    "SetExplicit",
    "{\"c\":true,\"a\":9,\"b\":\"OK\"}",
    variant_uper(),
    "ccf970",
  )
  expect_encode_hex(
    s_exp,
    "SetExplicit",
    "{\"c\":true,\"a\":9,\"b\":\"OK\"}",
    variant_aper(),
    "ca7a5c",
  )
}

///|
test "X.691 §21 SET sorts Universal, Application, Context, Private tags, untagged CHOICE, and keeps extensions unsorted" {
  let s = must_parse_schema(
    (
      #|TagSort DEFINITIONS IMPLICIT TAGS ::= BEGIN
      #|  SubChoice ::= CHOICE { hi [5] BOOLEAN, lo [1] INTEGER (0..7) }
      #|  AppInt ::= [APPLICATION 0] INTEGER (0..15)
      #|  Rec ::= SET {
      #|    priv [PRIVATE 1] BOOLEAN,
      #|    ch SubChoice,
      #|    str IA5String (SIZE (2)),
      #|    app AppInt,
      #|    flag BOOLEAN,
      #|    ...,
      #|    extZ [99] BOOLEAN OPTIONAL,
      #|    extA [10] INTEGER (0..7) OPTIONAL
      #|  }
      #|END
    ),
  )
  // Canonical root tag order:
  // 1. flag: [UNIVERSAL 1]
  // 2. str:  [UNIVERSAL 22]
  // 3. app:  [APPLICATION 0]
  // 4. ch:   [CONTEXT 1] (smallest tag in SubChoice root: [1] < [5]!)
  // 5. priv: [PRIVATE 1]
  // Extensions: declaration order extZ (#0), extA (#1)
  let v = PerValue::SeqVal([
    NamedVal::new("priv", PerValue::BoolVal(false)),
    NamedVal::new("ch", PerValue::ChoiceVal("hi", PerValue::BoolVal(true))),
    NamedVal::new("str", PerValue::StrVal("AZ")),
    NamedVal::new("app", PerValue::IntVal(12L)),
    NamedVal::new("flag", PerValue::BoolVal(true)),
    NamedVal::new("extA", PerValue::IntVal(5L)),
  ])
  assert_roundtrip_all4(
    s, "Rec", v, "SET full tag class hierarchy + extensions",
  )
}

///|
test "X.680 §27.3 / §29.3 duplicate canonical tags in SET or CHOICE root rejected" {
  let dup_set = "M DEFINITIONS IMPLICIT TAGS ::= BEGIN S ::= SET { a INTEGER (0..7), b INTEGER (0..15) } END"
  match parse_asn1_module(dup_set) {
    Ok(_) => assert_true(false, msg="expected duplicate tag error in SET")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let dup_choice = "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { a [0] BOOLEAN, b [0] NULL } END"
  match parse_asn1_module(dup_choice) {
    Ok(_) => assert_true(false, msg="expected duplicate tag error in CHOICE")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "X.691 §22 SET OF Basic-PER caller order vs Canonical-PER padded-octet sorting" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SET (SIZE (1..8)) OF INTEGER (0..15) END",
  )
  let budget = CodecBudget::default()
  // Items [12, 3, 9]:
  // 3 items -> len index 2 (010 in 3 bits)
  // Basic-UPER keeps [12 (1100), 3 (0011), 9 (1001)] -> 010_1100_0011_1001_0 = 0x5872
  expect_encode_hex(s, "L", "[12,3,9]", variant_uper(), "5872")
  // Canonical-UPER sorts padded 1-byte encodings [0x30 (3), 0x90 (9), 0xc0 (12)]
  // -> 010_0011_1001_1100_0 = 01000111 00111000 = 0x4738!
  match encode_json_per(s, "L", "[12,3,9]", variant_cuper(), budget) {
    Ok(res) => {
      inspect(bytes_to_hex(res.bytes), content="4738")
      match decode_per_to_json(s, "L", res.bytes, variant_cuper(), budget) {
        Ok(j) => inspect(j, content="[3,9,12]")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §19.5 Canonical-PER rejects SEQUENCE/SET wire encoding that explicitly transmits DEFAULT value" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { x INTEGER (0..7) DEFAULT 3 } END",
  )
  let budget = CodecBudget::default()
  // Wire bytes with presence bit = 1 followed by 011 (3): 1_011_0000 = 0xB0
  // Valid in Basic-UPER (decodes x=3), but rejected in Canonical-UPER!
  match decode_per(s, "S", [b'\xB0'], variant_uper(), budget) {
    Ok(v) => inspect(value_to_json(v), content="{\"x\":3}")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match decode_per(s, "S", [b'\xB0'], variant_cuper(), budget) {
    Ok(_) => assert_true(false, msg="expected Canonical-PER DEFAULT violation")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "X.691 §16.2–§16.3 named-bit BIT STRING trailing-zero stripping and flag-name array bridge" {
  let s = must_parse_schema(
    (
      #|FlagsMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Flags ::= BIT STRING { read(0), write(1), exec(2), admin(3) }
      #|  BoundedFlags ::= BIT STRING { read(0), write(1), exec(2), admin(3) } (SIZE (2..8))
      #|  WithDef ::= SEQUENCE { f Flags DEFAULT { read, exec } }
      #|END
    ),
  )
  // "1010" -> trailing '0' stripped -> 3 bits "101" -> 03 a0
  expect_encode_hex(s, "Flags", "\"1010\"", variant_uper(), "03a0")
  expect_encode_hex(s, "Flags", "[\"read\",\"exec\"]", variant_uper(), "03a0")
  // "0000" -> all trailing '0' stripped -> 0 bits -> 00
  expect_encode_hex(s, "Flags", "\"0000\"", variant_uper(), "00")
  expect_encode_hex(s, "Flags", "[]", variant_uper(), "00")
  // Bounded SIZE(2..8): "1000" stripped down to min=2 ("10") -> len=2 (000) + 10 -> 00010_000 = 0x10 UPER, 0080 APER
  expect_encode_hex(s, "BoundedFlags", "\"1000\"", variant_uper(), "10")
  expect_encode_hex(s, "BoundedFlags", "\"1000\"", variant_aper(), "0080")
  expect_encode_hex(s, "BoundedFlags", "\"0000\"", variant_uper(), "00")
  // DEFAULT { read, exec } omitted on wire -> 0 bit -> 0x00!
  expect_encode_hex(
    s,
    "WithDef",
    "{\"f\":[\"read\",\"exec\"]}",
    variant_uper(),
    "00",
  )
}

///|
test "X.691 §16.4 & §17.3 BIT STRING and OCTET STRING (CONTAINING TargetType)" {
  let s = must_parse_schema(
    (
      #|ContainMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Inner ::= SEQUENCE { a INTEGER (0..15), b BOOLEAN }
      #|  OctWrap ::= OCTET STRING (CONTAINING Inner)
      #|  BitWrap ::= BIT STRING (CONTAINING Inner)
      #|END
    ),
  )
  // Inner { a: 9 (1001), b: true (1) } -> complete PER encoding = 0x98 (1 octet)
  // OctWrap -> length 01 + 98 = 0198
  expect_encode_hex(
    s,
    "OctWrap",
    "{\"a\":9,\"b\":true}",
    variant_uper(),
    "0198",
  )
  expect_encode_hex(
    s,
    "OctWrap",
    "{\"a\":9,\"b\":true}",
    variant_aper(),
    "0198",
  )
  // Pre-encoded raw hex string also accepted and decodes back to typed Inner
  let budget = CodecBudget::default()
  match encode_json_per(s, "OctWrap", "\"98\"", variant_uper(), budget) {
    Ok(enc) => inspect(bytes_to_hex(enc.bytes), content="0198")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // BitWrap -> length 08 (8 bits) + 98 = 0898
  expect_encode_hex(
    s,
    "BitWrap",
    "{\"a\":9,\"b\":true}",
    variant_uper(),
    "0898",
  )
}

///|
test "X.691 §30 BMPString, UniversalString, FROM(...) compaction, and ISO646String" {
  let s = must_parse_schema(
    (
      #|UniStr DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Msg ::= SEQUENCE {
      #|    flag BOOLEAN,
      #|    bmpVar BMPString (SIZE (1..4)),
      #|    bmpFix1 BMPString (SIZE (1)),
      #|    bmpFix2 BMPString (SIZE (2)),
      #|    bmpUnb BMPString
      #|  }
      #|  Compact ::= SEQUENCE {
      #|    bFrom BMPString (FROM ("中" | "文" | "A" | "B")) (SIZE (3)),
      #|    uPlain UniversalString (SIZE (1..3)),
      #|    uFrom UniversalString (FROM ("🚀" | "🛰" | "A")) (SIZE (2)),
      #|    iso ISO646String (SIZE (2))
      #|  }
      #|END
    ),
  )
  // Exact byte-for-byte match with asn1tools BMP_PLAIN probe!
  let bmp_json = "{\"flag\":true,\"bmpVar\":\"中A\",\"bmpFix1\":\"文\",\"bmpFix2\":\"AB\",\"bmpUnb\":\"Hi中\"}"
  expect_encode_hex(
    s,
    "Msg",
    bmp_json,
    variant_uper(),
    "a9c5a0082cb0e0082008406009000d29c5a0",
  )
  expect_encode_hex(
    s,
    "Msg",
    bmp_json,
    variant_aper(),
    "a04e2d004165870041004203004800694e2d",
  )
  // Compact BMPString (4 chars -> 2 bits/char!) & UniversalString (32-bit UCS-4 & FROM 2 bits/char!)
  let compact_v = must_parse_json(
    "{\"bFrom\":\"中文A\",\"uPlain\":\"A中🚀\",\"uFrom\":\"🚀A\",\"iso\":\"OK\"}",
  )
  assert_roundtrip_all4(s, "Compact", compact_v, "BMP/Universal/ISO646")
}

///|
test "X.691 §27, §30.6, §31 non-multiplier strings and all ASN.1 time types (GeneralizedTime, UTCTime, TIME, DATE, TIME-OF-DAY, DATE-TIME, DURATION)" {
  let s = must_parse_schema(
    (
      #|TimeAndStr DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  AllStr ::= SEQUENCE {
      #|    gen GeneralString,
      #|    gfx GraphicString,
      #|    ttx TeletexString,
      #|    t61 T61String,
      #|    vtx VideotexString,
      #|    od ObjectDescriptor
      #|  }
      #|  AllTime ::= SEQUENCE {
      #|    flag BOOLEAN,
      #|    gt GeneralizedTime,
      #|    ut UTCTime,
      #|    d DATE,
      #|    tod TIME-OF-DAY,
      #|    dt DATE-TIME
      #|  }
      #|  ExtraTime ::= SEQUENCE {
      #|    t TIME,
      #|    dur DURATION,
      #|    dImm DATE,
      #|    dPast DATE,
      #|    dRem DATE
      #|  }
      #|END
    ),
  )
  let v_str = must_parse_json(
    "{\"gen\":\"Gen-1\",\"gfx\":\"Gfx-2\",\"ttx\":\"Ttx-3\",\"t61\":\"T61-4\",\"vtx\":\"Vtx-5\",\"od\":\"ObjDesc-6\"}",
  )
  assert_roundtrip_all4(s, "AllStr", v_str, "non-known-multiplier strings")

  // Exact byte-for-byte match with asn1tools DATETIME_ALL probe!
  let dt_json = "{\"flag\":true,\"gt\":\"20261211063000Z\",\"ut\":\"261211063000Z\",\"d\":\"2026-12-11\",\"tod\":\"06:30:00\",\"dt\":\"2026-12-11T06:30:00\"}"
  expect_encode_hex(
    s,
    "AllTime",
    dt_json,
    variant_uper(),
    "87b260c9b3164c58b06ccd83061683593662c98b160d99b060c2d20b6a33c020b6a33c00",
  )
  expect_encode_hex(
    s,
    "AllTime",
    dt_json,
    variant_aper(),
    "800f32303236313231313036333030305a0d3236313231313036333030305a4005b519e01005b519e000",
  )

  // Cover all 4 DATE-ENCODING year branches (2005..2020, 1749..2004, remainder <1749) + TIME + DURATION
  let v_extra = must_parse_json(
    "{\"t\":\"06:30:00Z\",\"dur\":\"P1Y2M3DT4H\",\"dImm\":\"2020-02-29\",\"dPast\":\"1999-12-31\",\"dRem\":\"1600-01-01\"}",
  )
  assert_roundtrip_all4(
    s, "ExtraTime", v_extra, "TIME/DURATION/all DATE branches",
  )
}

///|
test "X.691 §28–§29 associated types EXTERNAL, EMBEDDED PDV, and CHARACTER STRING" {
  let s = must_parse_schema(
    (
      #|AssocMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  ExtT ::= EXTERNAL
      #|  PdvT ::= EMBEDDED PDV
      #|  CstrT ::= CHARACTER STRING
      #|END
    ),
  )
  // Exact match with asn1tools EXTERNAL probe!
  expect_encode_hex(
    s,
    "ExtT",
    "{\"direct-reference\":\"1.2.840.113549.1\",\"indirect-reference\":7,\"encoding\":{\"octet-aligned\":\"cafe\"}}",
    variant_uper(),
    "c0e550c910dee1a02020e81657f0",
  )
  let pdv_v = PerValue::SeqVal([
    NamedVal::new(
      "identification",
      PerValue::ChoiceVal("syntax", PerValue::OidVal("2.1.1")),
    ),
    NamedVal::new(
      "data-value",
      PerValue::OctetVal([b'\xDE', b'\xAD', b'\xBE', b'\xEF']),
    ),
  ])
  assert_roundtrip_all4(s, "PdvT", pdv_v, "EMBEDDED PDV")
  let cs_v = PerValue::SeqVal([
    NamedVal::new(
      "identification",
      PerValue::ChoiceVal("fixed", PerValue::NullVal),
    ),
    NamedVal::new(
      "string-value",
      PerValue::OctetVal([b'\x48', b'\x65', b'\x6C', b'\x6C', b'\x6F']),
    ),
  ])
  assert_roundtrip_all4(s, "CstrT", cs_v, "CHARACTER STRING")
}

///|
test "X.681 / X.683 Parameterized ASN.1 types and Information Object Class (CLASS) open types" {
  let s = must_parse_schema(
    (
      #|IocAndParam DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  EXPORTS ALL;
      #|  Envelope { Payload } ::= SEQUENCE {
      #|    id INTEGER (0..255),
      #|    body Payload
      #|  }
      #|  Pair { First, Second } ::= SEQUENCE {
      #|    first First,
      #|    second Second
      #|  }
      #|  EXT-PROTOCOL ::= CLASS {
      #|    &id INTEGER (0..65535) UNIQUE,
      #|    &criticality ENUMERATED { reject(0), ignore(1) } DEFAULT ignore,
      #|    &Value
      #|  } WITH SYNTAX {
      #|    ID &id
      #|    CRITICALITY &criticality
      #|    TYPE &Value
      #|  }
      #|  SupportedExts EXT-PROTOCOL ::= {
      #|    { ID 1 CRITICALITY reject TYPE BOOLEAN } |
      #|    { ID 2 CRITICALITY ignore TYPE IA5String (SIZE (1..8)) },
      #|    ...
      #|  }
      #|  InnerAlert ::= Pair { BOOLEAN, IA5String (SIZE (1..8)) }
      #|  ProtocolIe ::= SEQUENCE {
      #|    ieId EXT-PROTOCOL.&id ({SupportedExts}),
      #|    crit EXT-PROTOCOL.&criticality ({SupportedExts}{@ieId}),
      #|    val EXT-PROTOCOL.&Value ({SupportedExts}{@ieId})
      #|  }
      #|  Msg ::= Envelope { IA5String (SIZE (1..8)) }
      #|END
    ),
  )
  // Exact match with ITU-T X.683 / X.691 §30.5.7 (and asn1tools Direct / Envelope { ShortStr }):
  expect_encode_hex(
    s,
    "Msg",
    "{\"id\":42,\"body\":\"HELLO\"}",
    variant_uper(),
    "2a9222cc993c",
  )
  expect_encode_hex(
    s,
    "Msg",
    "{\"id\":42,\"body\":\"HELLO\"}",
    variant_aper(),
    "2a8048454c4c4f",
  )

  // Pack InnerAlert into ProtocolIe.val OpenType via encode_open_type_value / decode_open_type_value
  let budget = CodecBudget::default()
  let inner_val = must_parse_json("{\"first\":true,\"second\":\"V2X\"}")
  let open_payload = match
    encode_open_type_value(s, "InnerAlert", inner_val, variant_uper(), budget) {
    Ok(ov) => ov
    Err(e) => abort(e.to_display())
  }
  let ie_val = PerValue::SeqVal([
    NamedVal::new("ieId", PerValue::IntVal(201L)),
    NamedVal::new("crit", PerValue::EnumVal("reject")),
    NamedVal::new("val", open_payload),
  ])
  match encode_per(s, "ProtocolIe", ie_val, variant_uper(), budget) {
    Ok(wire) =>
      match decode_per(s, "ProtocolIe", wire, variant_uper(), budget) {
        Ok(SeqVal(fs)) => {
          assert_true(fs.length() == 3, msg="3 IE fields")
          match
            decode_open_type_value(
              s,
              "InnerAlert",
              fs[2].val,
              variant_uper(),
              budget,
            ) {
            Ok(unpacked) =>
              assert_true(
                per_value_equal(unpacked, inner_val),
                msg="IOC OpenType unpacked cleanly",
              )
            Err(e) => assert_true(false, msg=e.to_display())
          }
        }
        _ => assert_true(false, msg="expected SeqVal")
      }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "format_schema and diff_schemas support REAL, OID, SET, SET OF, BMPString, and tags" {
  let s1 = must_parse_schema(
    (
      #|Evo1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Rec ::= SET {
      #|    b [1] REAL,
      #|    a [0] OBJECT IDENTIFIER,
      #|    c [2] BMPString (SIZE (1..4)),
      #|    ...
      #|  }
      #|END
    ),
  )
  let s2 = must_parse_schema(
    (
      #|Evo2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  Rec ::= SET {
      #|    a [0] OBJECT IDENTIFIER,
      #|    b [1] REAL,
      #|    c [2] BMPString (SIZE (1..4)),
      #|    ...,
      #|    d SET (SIZE (1..4)) OF INTEGER (0..7) OPTIONAL
      #|  }
      #|END
    ),
  )
  // Re-ordering root fields in SET with fixed tags [0],[1],[2] + appending extension is wire-compatible!
  match diff_schemas(s1, s2) {
    Ok(rep) => assert_true(rep.is_wire_compatible(), msg=rep.to_display())
    Err(e) => assert_true(false, msg=e.to_display())
  }
  let printed = format_schema(s2)
  match parse_asn1_module(printed) {
    Ok(reparsed) => assert_true(reparsed.type_count() == 1, msg="re-parsed SET")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §21 SET with [[ ... ]] version-bracketed extension group and unknown Open Type skipping" {
  let v1 = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SET { b [1] BOOLEAN, a [0] INTEGER (0..7), ... } END",
  )
  let v2 = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SET { b [1] BOOLEAN, a [0] INTEGER (0..7), ..., [[ x INTEGER (0..15), y IA5String (SIZE (2)) OPTIONAL ]] } END",
  )
  let budget = CodecBudget::default()
  let msg2 = must_parse_json("{\"b\":true,\"a\":5,\"x\":11,\"y\":\"HI\"}")
  let wire = match encode_per(v2, "S", msg2, variant_uper(), budget) {
    Ok(b) => b
    Err(e) => abort(e.to_display())
  }
  // v2 decodes full SET + extension group
  match decode_per(v2, "S", wire, variant_uper(), budget) {
    Ok(dec2) => assert_true(per_value_equal(dec2, msg2), msg="v2 SET group")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  // v1 cleanly skips unknown extension group Open Type
  match decode_per_to_json(v1, "S", wire, variant_uper(), budget) {
    Ok(j1) => inspect(j1, content="{\"a\":5,\"b\":true}")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "X.691 §22 SET OF Canonical-APER sorts composite SEQUENCE elements deterministically" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Item ::= SEQUENCE { k INTEGER (0..255), ok BOOLEAN } Bag ::= SET OF Item END",
  )
  let budget = CodecBudget::default()
  let a = must_parse_json(
    "[{\"k\":200,\"ok\":true},{\"k\":12,\"ok\":false},{\"k\":12,\"ok\":true}]",
  )
  let b = must_parse_json(
    "[{\"k\":12,\"ok\":true},{\"k\":200,\"ok\":true},{\"k\":12,\"ok\":false}]",
  )
  let bytes_a = match encode_per(s, "Bag", a, variant_caper(), budget) {
    Ok(w) => w
    Err(e) => abort(e.to_display())
  }
  let bytes_b = match encode_per(s, "Bag", b, variant_caper(), budget) {
    Ok(w) => w
    Err(e) => abort(e.to_display())
  }
  assert_true(
    same_bytes(bytes_a, bytes_b),
    msg="Canonical-APER produces identical bytes regardless of input SET OF permutation",
  )
}

///|
test "X.691 §23 CHOICE in IMPLICIT TAGS sorts root alternatives by Universal canonical tag" {
  let s = must_parse_schema(
    "M DEFINITIONS IMPLICIT TAGS ::= BEGIN C ::= CHOICE { str IA5String (SIZE (1)), num INTEGER (0..7), flag BOOLEAN } END",
  )
  // Universal tags: flag=[U 1] (index 0: 00), num=[U 2] (index 1: 01), str=[U 22] (index 2: 10)
  // flag=true -> 00 + 1 -> 001_00000 = 0x20!
  expect_encode_hex(s, "C", "{\"flag\":true}", variant_uper(), "20")
  // num=5 -> 01 + 101 -> 01101_000 = 0x68!
  expect_encode_hex(s, "C", "{\"num\":5}", variant_uper(), "68")
}

///|
test "X.691 §30 BMPString APER SIZE(1) vs SIZE(2) alignment and non-BMP character rejection" {
  let s = must_parse_schema(
    (
      #|BmpAlign DEFINITIONS AUTOMATIC TAGS ::= BEGIN
      #|  B1 ::= SEQUENCE { p BOOLEAN, b BMPString (SIZE (1)) }
      #|  B2 ::= SEQUENCE { p BOOLEAN, b BMPString (SIZE (2)) }
      #|END
    ),
  )
  // B1: 1 * 16 = 16 <= 16 -> NO APER alignment! 1 + 0x0041 -> 1_0000000 0_0100000 1_0000000 = 80 20 80
  expect_encode_hex(
    s,
    "B1",
    "{\"p\":true,\"b\":\"A\"}",
    variant_aper(),
    "802080",
  )
  // B2: 2 * 16 = 32 > 16 -> APER aligns! 1(pad7) + 0041 0042 = 80 00 41 00 42
  expect_encode_hex(
    s,
    "B2",
    "{\"p\":true,\"b\":\"AB\"}",
    variant_aper(),
    "8000410042",
  )
  // Non-BMP emoji '🚀' (U+1F680 > 0xFFFF) rejected in BMPString
  match
    encode_json_per(
      s,
      "B1",
      "{\"p\":true,\"b\":\"🚀\"}",
      variant_uper(),
      CodecBudget::default(),
    ) {
    Ok(_) =>
      assert_true(false, msg="expected InvalidAlphabetChar on non-BMP char")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
}

///|
test "X.691 §30 UniversalString APER SIZE(1) aligns (1*32 > 16) and rejects invalid codepoint > 0x10FFFF" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN U1 ::= SEQUENCE { p BOOLEAN, u UniversalString (SIZE (1)) } END",
  )
  expect_encode_hex(
    s,
    "U1",
    "{\"p\":true,\"u\":\"🚀\"}",
    variant_aper(),
    "800001f680",
  )
  // Wire codepoint 0x00110000 (> 0x10FFFF) rejected on decode
  match
    decode_per(
      s,
      "U1",
      [b'\x80', b'\x00', b'\x11', b'\x00', b'\x00'],
      variant_aper(),
      CodecBudget::default(),
    ) {
    Ok(_) => assert_true(false, msg="expected >0x10FFFF rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
}

///|
test "X.691 §31 DATE, TIME-OF-DAY, DATE-TIME, and GeneralizedTime reject malformed values" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN D ::= DATE T ::= TIME-OF-DAY DT ::= DATE-TIME GT ::= GeneralizedTime END",
  )
  let budget = CodecBudget::default()
  let bad_dates = [
    "2026-00-10", "2026-13-10", "2026-12-00", "2026-12-32", "26-12-11",
  ]
  for i = 0; i < bad_dates.length(); i = i + 1 {
    match
      encode_per(s, "D", PerValue::StrVal(bad_dates[i]), variant_uper(), budget) {
      Ok(_) => abort("expected DATE error on '\{bad_dates[i]}'")
      Err(_) => ()
    }
  }
  let bad_times = ["25:00:00", "12:60:00", "12:00:61", "12-00-00"]
  for i = 0; i < bad_times.length(); i = i + 1 {
    match
      encode_per(s, "T", PerValue::StrVal(bad_times[i]), variant_uper(), budget) {
      Ok(_) => abort("expected TIME-OF-DAY error on '\{bad_times[i]}'")
      Err(_) => ()
    }
  }
  match
    encode_per(
      s,
      "DT",
      PerValue::StrVal("2026-12-11_06:30:00"),
      variant_uper(),
      budget,
    ) {
    Ok(_) => assert_true(false, msg="expected DATE-TIME separator error")
    Err(e) => inspect(e.kind().to_string(), content="SyntaxError")
  }
  match encode_per(s, "GT", PerValue::StrVal(""), variant_uper(), budget) {
    Ok(_) => assert_true(false, msg="expected empty GeneralizedTime error")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "X.691 §11.2 standalone OPEN_TYPE / ANY DEFINED BY parsing, roundtrip, and 0-octet rejection" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN Legacy ::= SEQUENCE { id INTEGER (0..255), body ANY DEFINED BY id, extra OPEN_TYPE } END",
  )
  let budget = CodecBudget::default()
  let v = PerValue::SeqVal([
    NamedVal::new("id", PerValue::IntVal(7L)),
    NamedVal::new("body", PerValue::OctetVal([b'\xCA', b'\xFE'])),
    NamedVal::new("extra", PerValue::OctetVal([b'\x00'])),
  ])
  assert_roundtrip_all4(s, "Legacy", v, "ANY DEFINED BY + OPEN_TYPE")
  match
    encode_json_per(
      s,
      "Legacy",
      "{\"id\":7,\"body\":\"\",\"extra\":\"00\"}",
      variant_uper(),
      budget,
    ) {
    Ok(_) => assert_true(false, msg="expected empty OPEN_TYPE rejection")
    Err(e) => inspect(e.kind().to_string(), content="InvalidLengthDeterminant")
  }
}

///|
test "X.691 §29 EXTERNAL single-ASN1-type and arbitrary BIT STRING alternatives" {
  let s = must_parse_schema(
    "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= EXTERNAL END",
  )
  let v1 = PerValue::SeqVal([
    NamedVal::new("direct-reference", PerValue::OidVal("2.1.1")),
    NamedVal::new(
      "encoding",
      PerValue::ChoiceVal(
        "single-ASN1-type",
        PerValue::OctetVal([b'\xDE', b'\xAD', b'\xBE', b'\xEF']),
      ),
    ),
  ])
  assert_roundtrip_all4(s, "E", v1, "EXTERNAL single-ASN1-type")
  let v2 = PerValue::SeqVal([
    NamedVal::new("indirect-reference", PerValue::IntVal(42L)),
    NamedVal::new("data-value-descriptor", PerValue::StrVal("raw-bits")),
    NamedVal::new(
      "encoding",
      PerValue::ChoiceVal("arbitrary", PerValue::BitVal([b'\xB4'], 6)),
    ),
  ])
  assert_roundtrip_all4(s, "E", v2, "EXTERNAL arbitrary BIT STRING")
}

///|
test "schema_diff detects breaking changes on REAL base-10 constraint and CONTAINING target" {
  let a1 = must_parse_schema(
    "M1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL W ::= OCTET STRING (CONTAINING BOOLEAN) END",
  )
  let a2 = must_parse_schema(
    "M2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN R ::= REAL (WITH COMPONENTS { ..., base (10) }) W ::= OCTET STRING (CONTAINING NULL) END",
  )
  match diff_schemas(a1, a2) {
    Ok(rep) => {
      assert_true(!rep.is_wire_compatible(), msg="expected breaking")
      assert_true(rep.breaking_count() == 2, msg="2 breaking changes")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}
