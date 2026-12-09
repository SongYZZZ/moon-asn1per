///|
test "validate_schema accepts valid composite schema and formats canonically" {
  let schema = Schema::new("DemoMod", [
    TypeDef::new("SmallInt", Integer(Constrained(0L, 1023L, false))),
    TypeDef::new(
      "Msg",
      Sequence(
        [
          SeqField::required("id", TypeRef("SmallInt")),
          SeqField::optional("flag", Boolean),
          SeqField::with_default(
            "mode",
            Integer(Constrained(0L, 3L, false)),
            DefInt(1L),
          ),
        ],
        true,
        [
          Single(
            SeqField::optional(
              "note",
              RestrictedString(
                IA5String,
                Bounded(1, 16, false),
                Some("ABCD0123"),
              ),
            ),
          ),
          Group([
            SeqField::required("extA", Boolean),
            SeqField::optional("extB", Null),
          ]),
        ],
      ),
    ),
  ])
  match validate_schema(schema) {
    Ok(_) => assert_true(true)
    Err(e) => assert_true(false, msg=e.to_display())
  }
  assert_true(schema.type_count() == 2, msg="2 types")
  let printed = format_schema(schema)
  assert_true(
    printed.contains("DemoMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN"),
    msg="header",
  )
  assert_true(
    printed.contains("SmallInt ::= INTEGER (0..1023)"),
    msg="SmallInt",
  )
  assert_true(printed.contains("FROM (\"ABCD0123\")"), msg="FROM alphabet")
  assert_true(printed.contains("[["), msg="extension group")
}

///|
test "validate_schema rejects duplicate type definitions" {
  let schema = Schema::new("DupMod", [
    TypeDef::new("A", Boolean),
    TypeDef::new("A", Null),
  ])
  match validate_schema(schema) {
    Ok(_) => assert_true(false, msg="expected duplicate error")
    Err(e) => inspect(e.kind().to_string(), content="DuplicateDefinition")
  }
}

///|
test "validate_schema rejects invalid integer bounds lb > ub" {
  let schema = Schema::new("BadBounds", [
    TypeDef::new("X", Integer(Constrained(100L, 50L, false))),
  ])
  match validate_schema(schema) {
    Ok(_) => assert_true(false, msg="expected invalid constraint")
    Err(e) => inspect(e.kind().to_string(), content="InvalidConstraint")
  }
}

///|
test "validate_schema rejects unknown TypeRef" {
  let schema = Schema::new("MissingRef", [
    TypeDef::new(
      "Outer",
      Sequence([SeqField::required("x", TypeRef("Nope"))], false, []),
    ),
  ])
  match validate_schema(schema) {
    Ok(_) => assert_true(false, msg="expected UnknownTypeRef")
    Err(e) => inspect(e.kind().to_string(), content="UnknownTypeRef")
  }
}

///|
test "validate_schema rejects unguarded recursive cycle but permits optional recursion" {
  let bad = Schema::new("BadCycle", [
    TypeDef::new(
      "A",
      Sequence([SeqField::required("b", TypeRef("B"))], false, []),
    ),
    TypeDef::new(
      "B",
      Sequence([SeqField::required("a", TypeRef("A"))], false, []),
    ),
  ])
  match validate_schema(bad) {
    Ok(_) => assert_true(false, msg="expected RecursiveType")
    Err(e) => inspect(e.kind().to_string(), content="RecursiveType")
  }
  let ok_guarded = Schema::new("GuardedCycle", [
    TypeDef::new(
      "Node",
      Sequence(
        [
          SeqField::required("val", Integer(Constrained(0L, 255L, false))),
          SeqField::optional("next", TypeRef("Node")),
        ],
        false,
        [],
      ),
    ),
  ])
  match validate_schema(ok_guarded) {
    Ok(_) => assert_true(true)
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "validate_schema rejects duplicate sequence fields and enum values" {
  let dup_seq = Schema::new("DupSeq", [
    TypeDef::new(
      "S",
      Sequence(
        [SeqField::required("x", Boolean), SeqField::required("x", Null)],
        false,
        [],
      ),
    ),
  ])
  match validate_schema(dup_seq) {
    Ok(_) => assert_true(false, msg="expected DuplicateField")
    Err(e) => inspect(e.kind().to_string(), content="DuplicateField")
  }
  let dup_enum = Schema::new("DupEnum", [
    TypeDef::new(
      "E",
      Enumerated([EnumItem::new("a", 0L), EnumItem::new("b", 0L)], false, []),
    ),
  ])
  match validate_schema(dup_enum) {
    Ok(_) => assert_true(false, msg="expected DuplicateField for enum value")
    Err(e) => inspect(e.kind().to_string(), content="DuplicateField")
  }
}

///|
test "compute_effective_alphabet computes UPER and APER bit widths" {
  try {
    let ia5 = compute_effective_alphabet(IA5String, None, "ia5")
    assert_true(ia5.bits_uper == 7, msg="IA5 UPER 7 bits")
    assert_true(ia5.bits_aper == 8, msg="IA5 APER 8 bits")
    assert_true(ia5.use_raw_code_uper, msg="IA5 uses raw ASCII")

    let num = compute_effective_alphabet(NumericString, None, "num")
    assert_true(num.codes.length() == 11, msg="NumericString has 11 chars")
    assert_true(num.bits_uper == 4, msg="NumericString UPER 4 bits")
    assert_true(num.bits_aper == 4, msg="NumericString APER 4 bits")
    assert_true(!num.use_raw_code_uper, msg="NumericString uses index mapping")

    let custom = compute_effective_alphabet(IA5String, Some("CAB"), "custom")
    assert_true(custom.codes.length() == 3, msg="3 unique chars")
    assert_true(custom.codes[0] == 'A'.to_int(), msg="sorted A first")
    assert_true(custom.bits_uper == 2, msg="3 chars -> 2 bits UPER")
    assert_true(custom.bits_aper == 2, msg="3 chars -> 2 bits APER")
  } catch {
    _ => assert_true(false, msg="alphabet calculation failed")
  }
}

///|
test "format_trace_table and format_trace_json produce structured output" {
  let entries = [
    BitTraceEntry::new("Msg.flag", 0, 1, "BOOLEAN", "true"),
    BitTraceEntry::new("Msg.val", 1, 7, "CONSTRAINED_INT", "42"),
  ]
  let tbl = format_trace_table(entries)
  assert_true(tbl.contains("[0..1)"), msg="range 0..1")
  assert_true(tbl.contains("[1..8)"), msg="range 1..8")
  let js = format_trace_json(entries)
  assert_true(js.contains("\"path\":\"Msg.flag\""), msg="json path")
  assert_true(js.contains("\"bit_len\":7"), msg="json bit_len")
}
