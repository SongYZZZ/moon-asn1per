///|
test "strict JSON parse and canonical serialize roundtrip" {
  let raw = "{\"id\":42,\"ok\":true,\"none\":null,\"items\":[-10,0,9999999999],\"name\":\"hi\\n\\\"there\\\"\"}"
  match parse_json_value(raw) {
    Ok(v) => {
      let out = value_to_json(v)
      match parse_json_value(out) {
        Ok(v2) =>
          assert_true(per_value_equal(v, v2), msg="JSON roundtrip equal")
        Err(e) => assert_true(false, msg=e.to_display())
      }
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
}

///|
test "strict JSON parses floats for REAL, rejects floats for INTEGER, and rejects duplicate keys, leading zeros, and trailing junk" {
  match parse_json_value("3.14") {
    Ok(RealVal(d)) => assert_true(d == 3.14, msg="parsed 3.14 as RealVal")
    _ => assert_true(false, msg="expected RealVal(3.14)")
  }
  let int_schema = match
    parse_asn1_module(
      "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER END",
    ) {
    Ok(s) => s
    Err(_) => abort("unreachable")
  }
  match validate_value(int_schema, "I", RealVal(3.14), CodecBudget::default()) {
    Ok(_) => assert_true(false, msg="expected float rejection for INTEGER")
    Err(e) => inspect(e.kind().to_string(), content="TypeMismatch")
  }
  match parse_json_value("{\"a\":1,\"a\":2}") {
    Ok(_) => assert_true(false, msg="expected duplicate key rejection")
    Err(e) => inspect(e.kind().to_string(), content="DuplicateField")
  }
  match parse_json_value("01") {
    Ok(_) => assert_true(false, msg="expected leading zero rejection")
    Err(e) => inspect(e.kind().to_string(), content="SyntaxError")
  }
  match parse_json_value("true false") {
    Ok(_) => assert_true(false, msg="expected trailing junk rejection")
    Err(e) => inspect(e.kind().to_string(), content="SyntaxError")
  }
}

///|
test "bitstring_to_bin_string and bin_string_to_bitstring roundtrip" {
  match bin_string_to_bitstring("10110011011") {
    Ok(pair) => {
      let (bytes, bit_len) = pair
      assert_true(bit_len == 11, msg="11 bits")
      inspect(bytes_to_hex(bytes), content="b360")
      inspect(bitstring_to_bin_string(bytes, bit_len), content="10110011011")
    }
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match bin_string_to_bitstring("102") {
    Ok(_) => assert_true(false, msg="expected invalid bit char")
    Err(e) => inspect(e.kind().to_string(), content="TypeMismatch")
  }
}

///|
test "validate_value enforces schema constraints and rejects unknown/missing fields" {
  let asn =
    #|ValMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Rec ::= SEQUENCE {
    #|    n INTEGER (0..10),
    #|    code IA5String (FROM ("AB")) (SIZE (1..4)),
    #|    opt BOOLEAN OPTIONAL
    #|  }
    #|END
  let schema = match parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      assert_true(false, msg=e.to_display())
      abort("unreachable")
    }
  }
  let budget = CodecBudget::default()
  let good = match parse_json_value("{\"n\":5,\"code\":\"ABA\"}") {
    Ok(v) => v
    Err(e) => {
      assert_true(false, msg=e.to_display())
      abort("unreachable")
    }
  }
  match validate_value(schema, "Rec", good, budget) {
    Ok(_) => assert_true(true)
    Err(e) => assert_true(false, msg=e.to_display())
  }
  let bad_range = match parse_json_value("{\"n\":11,\"code\":\"A\"}") {
    Ok(v) => v
    Err(_) => abort("unreachable")
  }
  match validate_value(schema, "Rec", bad_range, budget) {
    Ok(_) => assert_true(false, msg="expected OutOfRange")
    Err(e) => inspect(e.kind().to_string(), content="OutOfRange")
  }
  let bad_alpha = match parse_json_value("{\"n\":1,\"code\":\"C\"}") {
    Ok(v) => v
    Err(_) => abort("unreachable")
  }
  match validate_value(schema, "Rec", bad_alpha, budget) {
    Ok(_) => assert_true(false, msg="expected InvalidAlphabetChar")
    Err(e) => inspect(e.kind().to_string(), content="InvalidAlphabetChar")
  }
  let missing_req = match parse_json_value("{\"code\":\"A\"}") {
    Ok(v) => v
    Err(_) => abort("unreachable")
  }
  match validate_value(schema, "Rec", missing_req, budget) {
    Ok(_) => assert_true(false, msg="expected MissingField")
    Err(e) => inspect(e.kind().to_string(), content="MissingField")
  }
  let unknown_f = match
    parse_json_value("{\"n\":1,\"code\":\"A\",\"extra\":true}") {
    Ok(v) => v
    Err(_) => abort("unreachable")
  }
  match validate_value(schema, "Rec", unknown_f, budget) {
    Ok(_) => assert_true(false, msg="expected UnknownField")
    Err(e) => inspect(e.kind().to_string(), content="UnknownField")
  }
}
