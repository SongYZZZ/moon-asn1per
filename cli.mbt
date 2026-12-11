///|
/// Format a `PerError` as a structured JSON CLI error response.
fn cli_error_json(e : PerError) -> String {
  let stage = json_escape_string(e.stage().to_string())
  let kind = json_escape_string(e.kind().to_string())
  let path = json_escape_string(e.path())
  let msg = json_escape_string(e.message())
  "{\"ok\":false,\"error\":{\"stage\":\{stage},\"kind\":\{kind},\"bit_offset\":\{e.bit_offset()},\"path\":\{path},\"message\":\{msg}}}"
}

///|
/// Format a simple usage/argument error as JSON.
fn cli_usage_error(msg : String) -> String {
  cli_error_json(make_error(ValueValidate, SyntaxError, 0, "cli", msg))
}

///|
/// Strip leading program/runtime executable paths from `@env.args()` across
/// `native`, `js` (`[node, script, ...]`), and `wasm-gc` backends.
pub fn strip_program_name(args : Array[String]) -> Array[String] {
  let mut idx = 0
  while idx < args.length() {
    let a = args[idx]
    if is_known_cli_command(a) {
      break
    }
    if is_program_path(a) {
      idx = idx + 1
    } else {
      break
    }
  }
  let out : Array[String] = []
  for i = idx; i < args.length(); i = i + 1 {
    out.push(args[i])
  }
  out
}

///|
fn is_known_cli_command(s : String) -> Bool {
  let lower = s.to_lower()
  lower == "version" ||
  lower == "--version" ||
  lower == "-v" ||
  lower == "help" ||
  lower == "--help" ||
  lower == "-h" ||
  lower == "parse-schema" ||
  lower == "validate-schema" ||
  lower == "encode" ||
  lower == "decode" ||
  lower == "trace" ||
  lower == "roundtrip" ||
  lower == "bench"
}

///|
fn is_program_path(arg : String) -> Bool {
  let lower = arg.to_lower()
  if lower == "node" || lower == "deno" || lower == "bun" || lower == "wasmtime" {
    return true
  }
  let has_sep = arg.contains("/") || arg.contains("\\")
  if has_sep &&
    (
      lower.has_suffix(".exe") ||
      lower.has_suffix(".js") ||
      lower.has_suffix(".cjs") ||
      lower.has_suffix(".mjs") ||
      lower.has_suffix(".wasm") ||
      lower.has_suffix("/main") ||
      lower.has_suffix("\\main") ||
      lower.has_suffix("/node") ||
      lower.has_suffix("\\node")
    ) {
    return true
  }
  if lower.has_suffix(".exe") ||
    lower.has_suffix(".wasm") ||
    lower.has_suffix(".js") ||
    lower.has_suffix(".mjs") ||
    lower.has_suffix(".cjs") {
    return true
  }
  false
}

///|
/// Parse optional `--variant uper|aper` and `--format json|table` flags from CLI args.
fn parse_cli_flags(
  args : Array[String],
) -> Result[(PerVariant, String, Array[String]), PerError] {
  let mut variant = Uper
  let mut format = "json"
  let positional : Array[String] = []
  let mut i = 0
  while i < args.length() {
    let a = args[i]
    if a == "--variant" || a == "-V" {
      if i + 1 >= args.length() {
        return Err(
          make_error(
            ValueValidate,
            SyntaxError,
            0,
            "cli",
            "missing value after --variant",
          ),
        )
      }
      match parse_variant(args[i + 1]) {
        Ok(v) => variant = v
        Err(e) => return Err(e)
      }
      i = i + 2
    } else if a == "--format" || a == "-f" {
      if i + 1 >= args.length() {
        return Err(
          make_error(
            ValueValidate,
            SyntaxError,
            0,
            "cli",
            "missing value after --format",
          ),
        )
      }
      let fmt = args[i + 1].to_lower()
      if fmt != "json" && fmt != "table" {
        return Err(
          make_error(
            ValueValidate,
            UnsupportedFeature,
            0,
            "cli",
            "unsupported --format '\{fmt}', expected 'json' or 'table'",
          ),
        )
      }
      format = fmt
      i = i + 2
    } else {
      positional.push(a)
      i = i + 1
    }
  }
  Ok((variant, format, positional))
}

///|
fn parse_positive_int(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for ch in s {
    if !is_ascii_digit(ch) {
      return None
    }
    let d = ch.to_int() - '0'.to_int()
    if acc > (2147483647 - d) / 10 {
      return None
    }
    acc = acc * 10 + d
  }
  if acc <= 0 {
    None
  } else {
    Some(acc)
  }
}

///|
/// Pure cross-target CLI entrypoint returning deterministic JSON (or table for `trace --format table`).
pub fn run_cli(args : Array[String]) -> String {
  if args.length() == 0 {
    return cli_help_json()
  }
  let cmd = args[0].to_lower()
  let rest : Array[String] = []
  for i = 1; i < args.length(); i = i + 1 {
    rest.push(args[i])
  }
  if cmd == "version" || cmd == "--version" || cmd == "-v" {
    let ver = json_escape_string(library_version())
    return "{\"ok\":true,\"name\":\"SongYZZZ/moon-asn1per\",\"version\":\{ver}}"
  }
  if cmd == "help" || cmd == "--help" || cmd == "-h" {
    return cli_help_json()
  }
  let (variant, fmt, pos) = match parse_cli_flags(rest) {
    Ok(t) => t
    Err(e) => return cli_error_json(e)
  }
  let budget = CodecBudget::default()
  if cmd == "parse-schema" {
    if pos.length() != 1 {
      return cli_usage_error("usage: parse-schema <asn1_module>")
    }
    match parse_asn1_module(pos[0]) {
      Ok(schema) => {
        let names = schema.type_names()
        let sb = StringBuilder()
        sb.write_string("{\"ok\":true,\"module\":")
        sb.write_string(json_escape_string(schema.module_name))
        sb.write_string(",\"type_count\":\{names.length()},\"types\":[")
        for i = 0; i < names.length(); i = i + 1 {
          if i > 0 {
            sb.write_char(',')
          }
          sb.write_string(json_escape_string(names[i]))
        }
        sb.write_string("],\"canonical\":")
        sb.write_string(json_escape_string(format_schema(schema)))
        sb.write_char('}')
        sb.to_string()
      }
      Err(e) => cli_error_json(e)
    }
  } else if cmd == "validate-schema" {
    if pos.length() != 1 {
      return cli_usage_error("usage: validate-schema <asn1_module>")
    }
    match parse_asn1_module(pos[0]) {
      Ok(schema) => {
        let m = json_escape_string(schema.module_name)
        "{\"ok\":true,\"valid\":true,\"module\":\{m},\"type_count\":\{schema.type_count()}}"
      }
      Err(e) => cli_error_json(e)
    }
  } else if cmd == "encode" {
    if pos.length() != 3 {
      return cli_usage_error(
        "usage: encode [--variant uper|aper|cuper|caper] <asn1_module> <root_type> <json_value>",
      )
    }
    let schema = match parse_asn1_module(pos[0]) {
      Ok(s) => s
      Err(e) => return cli_error_json(e)
    }
    match encode_json_per(schema, pos[1], pos[2], variant, budget) {
      Ok(res) => {
        let v_s = json_escape_string(variant.to_string())
        let hex_s = json_escape_string(bytes_to_hex(res.bytes))
        "{\"ok\":true,\"variant\":\{v_s},\"hex\":\{hex_s},\"bytes\":\{res.bytes.length()},\"bits\":\{res.total_bits}}"
      }
      Err(e) => cli_error_json(e)
    }
  } else if cmd == "decode" {
    if pos.length() != 3 {
      return cli_usage_error(
        "usage: decode [--variant uper|aper|cuper|caper] <asn1_module> <root_type> <hex_bytes>",
      )
    }
    let schema = match parse_asn1_module(pos[0]) {
      Ok(s) => s
      Err(e) => return cli_error_json(e)
    }
    let bytes = match hex_to_bytes(pos[2]) {
      Ok(b) => b
      Err(e) => return cli_error_json(e)
    }
    match decode_per_with_trace(schema, pos[1], bytes, variant, budget) {
      Ok(res) => {
        let v_s = json_escape_string(variant.to_string())
        let val_json = value_to_json(res.value)
        "{\"ok\":true,\"variant\":\{v_s},\"value\":\{val_json},\"bits\":\{res.total_bits}}"
      }
      Err(e) => cli_error_json(e)
    }
  } else if cmd == "trace" {
    if pos.length() != 3 {
      return cli_usage_error(
        "usage: trace [--variant uper|aper|cuper|caper] [--format json|table] <asn1_module> <root_type> <json_value>",
      )
    }
    let schema = match parse_asn1_module(pos[0]) {
      Ok(s) => s
      Err(e) => return cli_error_json(e)
    }
    match encode_json_per(schema, pos[1], pos[2], variant, budget) {
      Ok(res) =>
        if fmt == "table" {
          format_trace_table(res.trace)
        } else {
          let v_s = json_escape_string(variant.to_string())
          let hex_s = json_escape_string(bytes_to_hex(res.bytes))
          let tr = format_trace_json(res.trace)
          "{\"ok\":true,\"variant\":\{v_s},\"hex\":\{hex_s},\"bits\":\{res.total_bits},\"trace\":\{tr}}"
        }
      Err(e) => cli_error_json(e)
    }
  } else if cmd == "roundtrip" {
    if pos.length() != 3 {
      return cli_usage_error(
        "usage: roundtrip [--variant uper|aper|cuper|caper] <asn1_module> <root_type> <json_value>",
      )
    }
    let schema = match parse_asn1_module(pos[0]) {
      Ok(s) => s
      Err(e) => return cli_error_json(e)
    }
    let enc = match encode_json_per(schema, pos[1], pos[2], variant, budget) {
      Ok(r) => r
      Err(e) => return cli_error_json(e)
    }
    match decode_per_with_trace(schema, pos[1], enc.bytes, variant, budget) {
      Ok(dec) => {
        let v_s = json_escape_string(variant.to_string())
        let hex_s = json_escape_string(bytes_to_hex(enc.bytes))
        let val_json = value_to_json(dec.value)
        "{\"ok\":true,\"variant\":\{v_s},\"hex\":\{hex_s},\"bytes\":\{enc.bytes.length()},\"bits\":\{enc.total_bits},\"decoded\":\{val_json}}"
      }
      Err(e) => cli_error_json(e)
    }
  } else if cmd == "bench" {
    let iters = if pos.length() == 0 {
      1000
    } else if pos.length() == 1 {
      match parse_positive_int(pos[0]) {
        Some(n) => n
        None => return cli_usage_error("bench iterations must be positive int")
      }
    } else {
      return cli_usage_error("usage: bench [iterations]")
    }
    run_cli_bench(iters)
  } else {
    cli_usage_error("unknown command '\{args[0]}'; run 'help' for usage")
  }
}

///|
fn cli_help_json() -> String {
  let ver = json_escape_string(library_version())
  "{\"ok\":true,\"name\":\"SongYZZZ/moon-asn1per\",\"version\":\{ver},\"commands\":[\"version\",\"help\",\"parse-schema\",\"validate-schema\",\"encode\",\"decode\",\"trace\",\"roundtrip\",\"bench\"]}"
}

///|
fn run_cli_bench(iterations : Int32) -> String {
  let asn =
    #|BenchV2X DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  StationType ::= ENUMERATED { unknown(0), pedestrian(1), passengerCar(5), ..., rsu(15) }
    #|  CamLite ::= SEQUENCE {
    #|    protocolVersion INTEGER (0..255),
    #|    stationId INTEGER (0..4294967295),
    #|    stationType StationType,
    #|    latitude INTEGER (-900000000..900000001),
    #|    longitude INTEGER (-1800000000..1800000001),
    #|    speed INTEGER (0..16383),
    #|    heading INTEGER (0..3601),
    #|    plate IA5String (FROM ("A".."Z" | "0".."9" | "-")) (SIZE (1..10)) OPTIONAL,
    #|    ...
    #|  }
    #|END
  let schema = match parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => return cli_error_json(e)
  }
  let budget = CodecBudget::default()
  let mut uper_bytes = 0
  let mut aper_bytes = 0
  for i = 0; i < iterations; i = i + 1 {
    let speed = i * 17 % 16384
    let heading = i * 31 % 3602
    let v = SeqVal([
      NamedVal::new("protocolVersion", IntVal(2L)),
      NamedVal::new("stationId", IntVal((100000 + i).to_int64())),
      NamedVal::new("stationType", EnumVal("passengerCar")),
      NamedVal::new("latitude", IntVal(312304160L)),
      NamedVal::new("longitude", IntVal(1214737010L)),
      NamedVal::new("speed", IntVal(speed.to_int64())),
      NamedVal::new("heading", IntVal(heading.to_int64())),
      NamedVal::new("plate", StrVal("SH-A12345")),
    ])
    match encode_per(schema, "CamLite", v, Uper, budget) {
      Ok(b) => {
        uper_bytes = uper_bytes + b.length()
        match decode_per(schema, "CamLite", b, Uper, budget) {
          Ok(_) => ()
          Err(e) => return cli_error_json(e)
        }
      }
      Err(e) => return cli_error_json(e)
    }
    match encode_per(schema, "CamLite", v, Aper, budget) {
      Ok(b) => {
        aper_bytes = aper_bytes + b.length()
        match decode_per(schema, "CamLite", b, Aper, budget) {
          Ok(_) => ()
          Err(e) => return cli_error_json(e)
        }
      }
      Err(e) => return cli_error_json(e)
    }
  }
  "{\"ok\":true,\"iterations\":\{iterations},\"uper_total_bytes\":\{uper_bytes},\"aper_total_bytes\":\{aper_bytes}}"
}
