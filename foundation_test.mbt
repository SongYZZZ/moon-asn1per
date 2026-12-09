///|
test "library_version reports 0.1.0 at M0" {
  inspect(library_version(), content="0.1.0")
}

///|
test "CodecBudget default and builders" {
  let b = CodecBudget::default()
  assert_true(b.max_bits == 8388608, msg="default max_bits")
  assert_true(b.max_depth == 64, msg="default max_depth")
  assert_true(b.max_fragments == 64, msg="default max_fragments")
  assert_true(b.strict_trailing_zero_bits, msg="strict trailing default")
  let b2 = b
    .with_max_bits(1024)
    .with_max_depth(8)
    .with_strict_trailing_zero_bits(false)
  assert_true(b2.max_bits == 1024, msg="updated max_bits")
  assert_true(b2.max_depth == 8, msg="updated max_depth")
  assert_true(!b2.strict_trailing_zero_bits, msg="updated strict")
}

///|
test "check_budget validates positive limits" {
  match check_budget(CodecBudget::default()) {
    Ok(_) => assert_true(true)
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match check_budget(CodecBudget::default().with_max_bits(0)) {
    Ok(_) => assert_true(false, msg="expected error for zero max_bits")
    Err(e) => {
      inspect(e.stage().to_string(), content="Budget")
      inspect(e.kind().to_string(), content="BudgetExceeded")
    }
  }
}

///|
test "parse_variant parses uper and aper case-insensitively" {
  match parse_variant("UPER") {
    Ok(v) => inspect(v.to_string(), content="uper")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match parse_variant("aper") {
    Ok(v) => inspect(v.to_string(), content="aper")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match parse_variant("ber") {
    Ok(_) => assert_true(false, msg="expected error for ber")
    Err(e) => {
      inspect(e.stage().to_string(), content="ValueValidate")
      inspect(e.kind().to_string(), content="UnsupportedFeature")
    }
  }
}
