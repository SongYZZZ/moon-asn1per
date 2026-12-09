///|
test "parse_asn1_module parses full V2X-style module with comments and constraints" {
  let src =
    #|V2XDemo DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  -- Single line comment
    #|  StationID ::= INTEGER (0..4294967295)
    #|  Latitude ::= INTEGER (-900000000..900000001)
    #|  /* Block comment */
    #|  StationType ::= ENUMERATED {
    #|    unknown(0),
    #|    pedestrian(1),
    #|    passengerCar(5),
    #|    ...,
    #|    roadSideUnit(15)
    #|  }
    #|  Plate ::= IA5String (FROM ("A".."Z" | "0".."9" | "-")) (SIZE (1..12))
    #|  CamFrame ::= SEQUENCE {
    #|    stationId StationID,
    #|    stationType StationType,
    #|    latitude Latitude,
    #|    plate Plate OPTIONAL,
    #|    active BOOLEAN DEFAULT TRUE,
    #|    ...,
    #|    extFlag BOOLEAN OPTIONAL,
    #|    [[
    #|      extraCode INTEGER (0..255),
    #|      extraTag VisibleString (SIZE (2..8)) OPTIONAL
    #|    ]]
    #|  }
    #|END
  match parse_asn1_module(src) {
    Ok(schema) => {
      inspect(schema.module_name, content="V2XDemo")
      assert_true(schema.automatic_tags, msg="automatic tags true")
      assert_true(schema.type_count() == 5, msg="5 types parsed")
      // Round-trip via format_schema -> parse_asn1_module
      let formatted = format_schema(schema)
      match parse_asn1_module(formatted) {
        Ok(s2) => assert_true(s2.type_count() == 5, msg="re-parsed 5 types")
        Err(e) => assert_true(false, msg="re-parse failed: \{e.to_display()}")
      }
    }
    Err(e) => assert_true(false, msg="parse failed: \{e.to_display()}")
  }
}

///|
test "parse_asn1_module parses CHOICE, SEQUENCE OF, BIT STRING, OCTET STRING, and UTF8String" {
  let src =
    #|TelecomMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Payload ::= CHOICE {
    #|    raw OCTET STRING (SIZE (0..255)),
    #|    bits BIT STRING (SIZE (1..32, ...)),
    #|    text UTF8String,
    #|    nums SEQUENCE (SIZE (1..8)) OF INTEGER (-10..10, ...),
    #|    ...,
    #|    note PrintableString (SIZE (1..64))
    #|  }
    #|END
  match parse_asn1_module(src) {
    Ok(schema) => {
      assert_true(schema.type_count() == 1, msg="1 type")
      match schema.find_type("Payload") {
        Some(Choice(root, ext, exts)) => {
          assert_true(root.length() == 4, msg="4 root alts")
          assert_true(ext, msg="extensible")
          assert_true(exts.length() == 1, msg="1 ext alt")
        }
        _ => assert_true(false, msg="expected Choice")
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "parse_asn1_module parses NumericString and semi-constrained ranges" {
  let src =
    #|IotMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Phone ::= NumericString (SIZE (4..16))
    #|  Counter ::= INTEGER (100..MAX)
    #|  Items ::= SEQUENCE OF BOOLEAN
    #|  FixedBin ::= BIT STRING (SIZE (12))
    #|END
  match parse_asn1_module(src) {
    Ok(schema) => assert_true(schema.type_count() == 4, msg="4 types")
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "parse_asn1_module rejects syntax errors and invalid schemas cleanly" {
  let bad_syntax = "BadMod DEFINITIONS ::= BEGIN A ::= INTEGER (10..5) END"
  match parse_asn1_module(bad_syntax) {
    Ok(_) => assert_true(false, msg="expected invalid bounds")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
  let unterminated = "BadMod DEFINITIONS ::= BEGIN /* oops"
  match parse_asn1_module(unterminated) {
    Ok(_) => assert_true(false, msg="expected syntax error")
    Err(e) => inspect(e.stage().to_string(), content="SchemaParse")
  }
  let missing_end = "BadMod DEFINITIONS ::= BEGIN A ::= BOOLEAN"
  match parse_asn1_module(missing_end) {
    Ok(_) => assert_true(false, msg="expected missing END")
    Err(e) => inspect(e.kind().to_string(), content="SyntaxError")
  }
  let bad_from = "BadMod DEFINITIONS ::= BEGIN S ::= NumericString (FROM (\"A\")) END"
  match parse_asn1_module(bad_from) {
    Ok(_) => assert_true(false, msg="expected invalid alphabet char")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
}
