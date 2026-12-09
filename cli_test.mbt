///|
test "run_cli version, help, parse-schema, and validate-schema" {
  let v = run_cli(["version"])
  assert_true(v.contains("\"ok\":true"), msg="version ok")
  assert_true(
    v.contains(library_version()),
    msg="version matches single source",
  )
  let h = run_cli(["help"])
  assert_true(h.contains("\"roundtrip\""), msg="help lists roundtrip")
  let asn = "CliMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN Ping ::= SEQUENCE { id INTEGER (0..15), ok BOOLEAN } END"
  let ps = run_cli(["parse-schema", asn])
  assert_true(ps.contains("\"module\":\"CliMod\""), msg="parse-schema module")
  let vs = run_cli(["validate-schema", asn])
  assert_true(vs.contains("\"valid\":true"), msg="validate-schema valid")
}

///|
test "run_cli encode, decode, trace, and roundtrip in UPER and APER" {
  let asn = "CliMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN Ping ::= SEQUENCE { id INTEGER (0..15), ok BOOLEAN } END"
  let enc = run_cli([
    "encode", "--variant", "uper", asn, "Ping", "{\"id\":10,\"ok\":true}",
  ])
  // 1010 + 1 = 10101(000) -> 0xa8
  assert_true(enc.contains("\"hex\":\"a8\""), msg="uper hex a8, got \{enc}")
  let dec = run_cli(["decode", "--variant", "uper", asn, "Ping", "a8"])
  assert_true(dec.contains("\"id\":10"), msg="decoded id=10")
  assert_true(dec.contains("\"ok\":true"), msg="decoded ok=true")
  let tr = run_cli([
    "trace", "--format", "table", asn, "Ping", "{\"id\":10,\"ok\":true}",
  ])
  assert_true(tr.contains("BIT_RANGE"), msg="trace table header")
  let rt = run_cli([
    "roundtrip", "--variant", "aper", asn, "Ping", "{\"id\":7,\"ok\":false}",
  ])
  assert_true(rt.contains("\"variant\":\"aper\""), msg="aper roundtrip")
  let bench = run_cli(["bench", "10"])
  assert_true(bench.contains("\"iterations\":10"), msg="bench 10 ok")
}

///|
test "strip_program_name handles native, js, and wasm-gc argv shapes" {
  let native_args = ["D:\\build\\main.exe", "version"]
  let js_args = [
    "C:\\Program Files\\nodejs\\node.exe", "D:\\build\\main.js", "help",
  ]
  let wasm_args = ["main.wasm", "encode", "s", "r", "v"]
  let r1 = strip_program_name(native_args)
  let r2 = strip_program_name(js_args)
  let r3 = strip_program_name(wasm_args)
  assert_true(r1.length() == 1 && r1[0] == "version", msg="native strip")
  assert_true(r2.length() == 1 && r2[0] == "help", msg="js strip")
  assert_true(r3.length() == 4 && r3[0] == "encode", msg="wasm strip")
}
