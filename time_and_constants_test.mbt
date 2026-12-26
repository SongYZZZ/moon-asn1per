///|
test "ASN.1 parser resolves named integer constants in INTEGER bounds, SIZE constraints, and DEFAULT values" {
  let asn =
    #|TelecomConsts DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  minCellId INTEGER ::= 0
    #|  maxCellId INTEGER ::= 31
    #|  maxBearers INTEGER ::= 4
    #|  defaultPrio INTEGER ::= 3
    #|  aliasMax INTEGER ::= maxCellId
    #|
    #|  RadioSetup ::= SEQUENCE {
    #|    cellId INTEGER (minCellId..aliasMax),
    #|    prio INTEGER (0..7) DEFAULT defaultPrio,
    #|    bearers SEQUENCE (SIZE (1..maxBearers)) OF INTEGER (0..15),
    #|    key OCTET STRING (SIZE (maxBearers))
    #|  }
    #|END
  let s = must_parse_schema(asn)
  let budget = CodecBudget::default()
  // When prio == 3 (defaultPrio), CANONICAL-PER omits the DEFAULT field!
  let json_default = "{\"cellId\":31,\"prio\":3,\"bearers\":[5,10],\"key\":\"01020304\"}"
  let cuper = match
    encode_json_per(s, "RadioSetup", json_default, variant_cuper(), budget) {
    Ok(r) => r
    Err(e) => abort(e.to_display())
  }
  let dec = match
    decode_per_to_json(s, "RadioSetup", cuper.bytes, variant_cuper(), budget) {
    Ok(r) => r
    Err(e) => abort(e.to_display())
  }
  assert_true(dec.contains("\"cellId\":31"), msg="cellId 31 roundtrip")
  assert_true(dec.contains("\"prio\":3"), msg="DEFAULT defaultPrio restored")

  // Out-of-range cellId 32 > aliasMax(31) is rejected
  match
    encode_json_per(
      s,
      "RadioSetup",
      "{\"cellId\":32,\"bearers\":[5],\"key\":\"01020304\"}",
      variant_uper(),
      budget,
    ) {
    Ok(_) => abort("expected cellId > aliasMax rejection")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }

  // Undefined constant in INTEGER constraint is rejected at SchemaParse stage
  match
    parse_asn1_module(
      "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN T ::= INTEGER (0..noSuchConst) END",
    ) {
    Ok(_) => abort("expected undefined constant error")
    Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
  }
}

///|
test "X.680 §46/§47 & X.690 §11.7/§11.8 GeneralizedTime and UTCTime enforce calendar and CANONICAL-PER rules" {
  let s = must_parse_schema(
    "TimeRules DEFINITIONS AUTOMATIC TAGS ::= BEGIN GT ::= GeneralizedTime UT ::= UTCTime END",
  )
  let budget = CodecBudget::default()

  // Valid in BASIC-PER: local time, +HHMM offset, comma decimal, trailing fractional 0, leap year 2024-02-29
  for
    valid_basic_gt in [
      "20240229235959Z", "202612261530", "20261226153000+0800", "20261226153000,25Z",
      "20261226153000.50Z",
    ] {
    match
      encode_per(
        s,
        "GT",
        PerValue::StrVal(valid_basic_gt),
        variant_uper(),
        budget,
      ) {
      Ok(enc) =>
        match decode_per(s, "GT", enc, variant_uper(), budget) {
          Ok(PerValue::StrVal(rt)) =>
            assert_true(rt == valid_basic_gt, msg="GT basic roundtrip")
          _ => abort("GT basic decode failed")
        }
      Err(e) => abort("unexpected basic GT error: " + e.to_display())
    }
  }

  // Rejected in CANONICAL-PER (`cuper` / `caper`): non-UTC, missing seconds, comma decimal, trailing fractional zero
  for
    non_canon_gt in [
      "202612261530Z", "20261226153000", "20261226153000+0800", "20261226153000,5Z",
      "20261226153000.50Z",
    ] {
    match
      encode_per(
        s,
        "GT",
        PerValue::StrVal(non_canon_gt),
        variant_cuper(),
        budget,
      ) {
      Ok(_) => abort("expected CANONICAL-PER rejection on " + non_canon_gt)
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
    // Also verify CANONICAL-PER decoder rejects BASIC-PER wire bytes carrying non-canonical time!
    let basic_wire = match
      encode_per(
        s,
        "GT",
        PerValue::StrVal(non_canon_gt),
        variant_uper(),
        budget,
      ) {
      Ok(r) => r
      Err(e) => abort(e.to_display())
    }
    match decode_per(s, "GT", basic_wire, variant_cuper(), budget) {
      Ok(_) =>
        abort("expected CANONICAL-PER decode rejection on " + non_canon_gt)
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }

  // Rejected in ALL PER modes: non-leap 2026-02-29, month 13, hour 24, bad timezone
  for
    bad_gt in [
      "20260229120000Z", "20261301120000Z", "20261201240000Z", "20261201126000Z",
      "20261201120000.Z", "20261201120000+2500", "20261201120000ZEXTRA",
    ] {
    match
      encode_per(s, "GT", PerValue::StrVal(bad_gt), variant_uper(), budget) {
      Ok(_) => abort("expected GT rejection on " + bad_gt)
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }

  // UTCTime: valid +0800 in Basic, rejected in Canonical; missing timezone rejected in both
  match
    encode_per(
      s,
      "UT",
      PerValue::StrVal("2612261530+0800"),
      variant_uper(),
      budget,
    ) {
    Ok(_) => ()
    Err(e) => abort("valid basic UTCTime rejected: " + e.to_display())
  }
  match
    encode_per(
      s,
      "UT",
      PerValue::StrVal("2612261530+0800"),
      variant_caper(),
      budget,
    ) {
    Ok(_) => abort("expected CANONICAL-PER UTCTime rejection without Z/SS")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  for bad_ut in ["261226153000", "260229120000Z", "261226250000Z"] {
    match
      encode_per(s, "UT", PerValue::StrVal(bad_ut), variant_uper(), budget) {
      Ok(_) => abort("expected UTCTime rejection on " + bad_ut)
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }
}

///|
test "X.680 §38 & X.691 §31 DURATION and TIME validate ISO 8601 structure" {
  let s = must_parse_schema(
    "IsoTimeMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN Dur ::= DURATION Tm ::= TIME END",
  )
  let budget = CodecBudget::default()

  for good_dur in ["P3Y6M4DT12H30M5S", "PT0.25S", "P4W", "P1.5Y"] {
    match
      encode_per(s, "Dur", PerValue::StrVal(good_dur), variant_uper(), budget) {
      Ok(enc) =>
        match decode_per(s, "Dur", enc, variant_uper(), budget) {
          Ok(PerValue::StrVal(rt)) => assert_true(rt == good_dur)
          _ => abort("DURATION decode failed")
        }
      Err(e) => abort("valid DURATION rejected: " + e.to_display())
    }
  }

  for bad_dur in ["P", "PT", "1Y2M", "P5S", "PT3D", "P1W2D", "P1.5Y2M", "P2M1Y"] {
    match
      encode_per(s, "Dur", PerValue::StrVal(bad_dur), variant_uper(), budget) {
      Ok(_) => abort("expected DURATION rejection on " + bad_dur)
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }

  for bad_tm in ["NOT_A_TIME", "25:00:00Z", "12:60:00", "24:01:00", "12::00"] {
    match
      encode_per(s, "Tm", PerValue::StrVal(bad_tm), variant_uper(), budget) {
      Ok(_) => abort("expected TIME rejection on " + bad_tm)
      Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
    }
  }
}
