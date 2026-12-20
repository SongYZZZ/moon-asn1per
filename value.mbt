///|
/// Named field entry inside a `SEQUENCE` or `SET` value (`SeqVal`).
pub struct NamedVal {
  name : String
  val : PerValue
}

///|
/// Create a `NamedVal`.
pub fn NamedVal::new(name : String, val : PerValue) -> NamedVal {
  { name, val, }
}

///|
/// Typed ASN.1 runtime value DOM covering all ITU-T X.680 / X.691 data types.
pub(all) enum PerValue {
  BoolVal(Bool)
  NullVal
  IntVal(Int64)
  RealVal(Double)
  EnumVal(String)
  BitVal(Array[Byte], Int32) // (MSB-first packed bytes, exact bit length)
  OctetVal(Array[Byte])
  StrVal(String)
  OidVal(String) // canonical dotted arc string for OBJECT IDENTIFIER / RELATIVE-OID
  SeqVal(Array[NamedVal])
  SeqOfVal(Array[PerValue])
  ChoiceVal(String, PerValue)
}

///|
/// Exact IEEE-754 value equality (treating `NaN == NaN` as true and distinguishing `-0.0` from `+0.0`).
pub fn real_values_equal(x : Double, y : Double) -> Bool {
  if x.is_nan() && y.is_nan() {
    true
  } else if x == 0.0 && y == 0.0 {
    x.reinterpret_as_uint64() >> 63 == y.reinterpret_as_uint64() >> 63
  } else {
    x == y
  }
}

///|
/// Structural equality check for `PerValue`.
pub fn per_value_equal(a : PerValue, b : PerValue) -> Bool {
  match (a, b) {
    (BoolVal(x), BoolVal(y)) => x == y
    (NullVal, NullVal) => true
    (IntVal(x), IntVal(y)) => x == y
    (RealVal(x), RealVal(y)) => real_values_equal(x, y)
    (EnumVal(x), EnumVal(y)) => x == y
    (StrVal(x), StrVal(y)) => x == y
    (OidVal(x), OidVal(y)) => x == y
    (OidVal(x), StrVal(y)) => x == y
    (StrVal(x), OidVal(y)) => x == y
    (OctetVal(xs), OctetVal(ys)) => same_bytes(xs, ys)
    (BitVal(xb, xl), BitVal(yb, yl)) =>
      if xl != yl {
        false
      } else {
        same_bitstrings(xb, yb, xl)
      }
    (SeqOfVal(xs), SeqOfVal(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        if !per_value_equal(xs[i], ys[i]) {
          return false
        }
      }
      true
    }
    (SeqVal(xs), SeqVal(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        let mut found = false
        for j = 0; j < ys.length(); j = j + 1 {
          if xs[i].name == ys[j].name {
            if !per_value_equal(xs[i].val, ys[j].val) {
              return false
            }
            found = true
            break
          }
        }
        if !found {
          return false
        }
      }
      true
    }
    (ChoiceVal(an, av), ChoiceVal(bn, bv)) =>
      an == bn && per_value_equal(av, bv)
    _ => false
  }
}

///|
/// Byte-array structural equality helper.
pub fn same_bytes(a : Array[Byte], b : Array[Byte]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn same_bitstrings(a : Array[Byte], b : Array[Byte], bit_len : Int32) -> Bool {
  let full = bit_len / 8
  let rem = bit_len % 8
  let needed = (bit_len + 7) / 8
  if a.length() < needed || b.length() < needed {
    return false
  }
  for i = 0; i < full; i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  if rem > 0 {
    let mask = (0xFF << (8 - rem)) & 0xFF
    if (a[full].to_int() & mask) != (b[full].to_int() & mask) {
      return false
    }
  }
  true
}

///|
/// Convert a packed MSB-first bitstring into an ASCII `'0'`/`'1'` string.
pub fn bitstring_to_bin_string(data : Array[Byte], bit_len : Int32) -> String {
  let sb = StringBuilder()
  for i = 0; i < bit_len; i = i + 1 {
    let byte_idx = i / 8
    let shift = 7 - i % 8
    let bit = if byte_idx < data.length() {
      ((data[byte_idx].to_int() >> shift) & 1) == 1
    } else {
      false
    }
    sb.write_char(if bit { '1' } else { '0' })
  }
  sb.to_string()
}

///|
/// Parse an ASCII `'0'`/`'1'` bitstring into `(packed_bytes, bit_len)`.
pub fn bin_string_to_bitstring(
  bits : String,
  path~ : String = "",
) -> Result[(Array[Byte], Int32), PerError] {
  Ok(bin_string_to_bitstring_inner(bits, path)) catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn bin_string_to_bitstring_inner(
  bits : String,
  path : String,
) -> (Array[Byte], Int32) raise {
  let bytes : Array[Byte] = []
  let mut bit_len = 0
  for ch in bits {
    if ch != '0' && ch != '1' {
      raise make_error(
        ValueValidate,
        TypeMismatch,
        bit_len,
        path,
        "invalid bitstring character '\{ch}', expected '0' or '1'",
      )
    }
    let idx = bit_len % 8
    if idx == 0 {
      bytes.push(b'\x00')
    }
    if ch == '1' {
      let last = bytes.length() - 1
      let mask = 1 << (7 - idx)
      bytes[last] = (bytes[last].to_int() | mask).to_byte()
    }
    bit_len = bit_len + 1
  }
  (bytes, bit_len)
}

///|
/// Serialize a `PerValue` into canonical JER-style RFC 8259 JSON.
pub fn value_to_json(val : PerValue) -> String {
  let sb = StringBuilder()
  write_value_json(sb, val)
  sb.to_string()
}

///|
fn write_real_json(sb : StringBuilder, v : Double) -> Unit {
  if v.is_nan() {
    sb.write_string("\"NaN\"")
  } else if v.is_pos_inf() {
    sb.write_string("\"INF\"")
  } else if v.is_neg_inf() {
    sb.write_string("\"-INF\"")
  } else if is_negative_zero(v) {
    sb.write_string("\"-0.0\"")
  } else {
    let s = v.to_string()
    if !s.contains(".") && !s.contains("e") && !s.contains("E") {
      sb.write_string(s)
      sb.write_string(".0")
    } else {
      sb.write_string(s)
    }
  }
}

///|
fn write_value_json(sb : StringBuilder, val : PerValue) -> Unit {
  match val {
    BoolVal(b) => sb.write_string(if b { "true" } else { "false" })
    NullVal => sb.write_string("null")
    IntVal(v) => sb.write_string(v.to_string())
    RealVal(v) => write_real_json(sb, v)
    EnumVal(name) => sb.write_string(json_escape_string(name))
    StrVal(s) => sb.write_string(json_escape_string(s))
    OidVal(oid) => sb.write_string(json_escape_string(oid))
    OctetVal(bytes) => sb.write_string(json_escape_string(bytes_to_hex(bytes)))
    BitVal(bytes, bit_len) =>
      if bit_len <= 1024 {
        sb.write_string(
          json_escape_string(bitstring_to_bin_string(bytes, bit_len)),
        )
      } else {
        sb.write_string("{\"hex\":")
        sb.write_string(json_escape_string(bytes_to_hex(bytes)))
        sb.write_string(",\"bit_len\":\{bit_len}}")
      }
    SeqOfVal(items) => {
      sb.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_value_json(sb, items[i])
      }
      sb.write_char(']')
    }
    SeqVal(fields) => {
      sb.write_char('{')
      for i = 0; i < fields.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        sb.write_string(json_escape_string(fields[i].name))
        sb.write_char(':')
        write_value_json(sb, fields[i].val)
      }
      sb.write_char('}')
    }
    ChoiceVal(alt, inner) => {
      sb.write_char('{')
      sb.write_string(json_escape_string(alt))
      sb.write_char(':')
      write_value_json(sb, inner)
      sb.write_char('}')
    }
  }
}

///|
/// Strict JSON parser producing a generic `PerValue` tree (objects become `SeqVal`,
/// strings become `StrVal`, exact integers become `IntVal`, floating-point numbers become `RealVal`,
/// arrays become `SeqOfVal`). Rejects trailing garbage, leading zeros, duplicate object keys,
/// and deep nesting (> 64).
pub fn parse_json_value(json : String) -> Result[PerValue, PerError] {
  try {
    let chars : Array[Char] = []
    for ch in json {
      chars.push(ch)
    }
    let p : JsonParser = { chars, pos: 0, }
    p.skip_ws()
    let v = p.parse_val(0)
    p.skip_ws()
    if p.pos != p.chars.length() {
      raise make_error(
        JsonParse,
        SyntaxError,
        p.pos,
        "",
        "unexpected trailing content in JSON input",
      )
    }
    Ok(v)
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
priv struct JsonParser {
  chars : Array[Char]
  mut pos : Int32
}

///|
fn JsonParser::skip_ws(self : JsonParser) -> Unit {
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn JsonParser::parse_val(self : JsonParser, depth : Int32) -> PerValue raise {
  if depth > 64 {
    raise make_error(
      Budget,
      BudgetExceeded,
      self.pos,
      "",
      "JSON nesting exceeds limit (64)",
    )
  }
  self.skip_ws()
  if self.pos >= self.chars.length() {
    raise make_error(
      JsonParse,
      UnexpectedEof,
      self.pos,
      "",
      "unexpected end of JSON input",
    )
  }
  let ch = self.chars[self.pos]
  if ch == '{' {
    self.parse_object(depth + 1)
  } else if ch == '[' {
    self.parse_array(depth + 1)
  } else if ch == '"' {
    StrVal(self.parse_string())
  } else if ch == 't' {
    self.expect_literal("true")
    BoolVal(true)
  } else if ch == 'f' {
    self.expect_literal("false")
    BoolVal(false)
  } else if ch == 'n' {
    self.expect_literal("null")
    NullVal
  } else if ch == 'I' {
    self.expect_literal("Infinity")
    RealVal(real_pos_inf())
  } else if ch == 'N' {
    self.expect_literal("NaN")
    RealVal(real_nan())
  } else if ch == '-' &&
    self.pos + 1 < self.chars.length() &&
    self.chars[self.pos + 1] == 'I' {
    self.expect_literal("-Infinity")
    RealVal(real_neg_inf())
  } else if ch == '-' || is_ascii_digit(ch) {
    self.parse_number()
  } else {
    raise make_error(
      JsonParse,
      SyntaxError,
      self.pos,
      "",
      "unexpected JSON character '\{ch}'",
    )
  }
}

///|
fn JsonParser::expect_literal(self : JsonParser, lit : String) -> Unit raise {
  let start = self.pos
  for expected in lit {
    if self.pos >= self.chars.length() || self.chars[self.pos] != expected {
      raise make_error(
        JsonParse,
        SyntaxError,
        start,
        "",
        "expected JSON literal '\{lit}'",
      )
    }
    self.pos = self.pos + 1
  }
}

///|
fn JsonParser::parse_number(self : JsonParser) -> PerValue raise {
  let start = self.pos
  let sb = StringBuilder()
  let negative = self.chars[self.pos] == '-'
  if negative {
    sb.write_char('-')
    self.pos = self.pos + 1
  }
  if self.pos >= self.chars.length() || !is_ascii_digit(self.chars[self.pos]) {
    raise make_error(JsonParse, SyntaxError, start, "", "invalid JSON number")
  }
  // Reject leading zeros like `01` per RFC 8259
  if self.chars[self.pos] == '0' &&
    self.pos + 1 < self.chars.length() &&
    is_ascii_digit(self.chars[self.pos + 1]) {
    raise make_error(
      JsonParse,
      SyntaxError,
      start,
      "",
      "JSON number cannot have leading zeros",
    )
  }
  let int_start = self.pos
  while self.pos < self.chars.length() && is_ascii_digit(self.chars[self.pos]) {
    sb.write_char(self.chars[self.pos])
    self.pos = self.pos + 1
  }
  let int_end = self.pos
  let mut is_float = false
  if self.pos < self.chars.length() && self.chars[self.pos] == '.' {
    is_float = true
    sb.write_char('.')
    self.pos = self.pos + 1
    if self.pos >= self.chars.length() || !is_ascii_digit(self.chars[self.pos]) {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos,
        "",
        "expected digit after '.' in JSON number",
      )
    }
    while self.pos < self.chars.length() && is_ascii_digit(self.chars[self.pos]) {
      sb.write_char(self.chars[self.pos])
      self.pos = self.pos + 1
    }
  }
  if self.pos < self.chars.length() &&
    (self.chars[self.pos] == 'e' || self.chars[self.pos] == 'E') {
    is_float = true
    sb.write_char(self.chars[self.pos])
    self.pos = self.pos + 1
    if self.pos < self.chars.length() &&
      (self.chars[self.pos] == '+' || self.chars[self.pos] == '-') {
      sb.write_char(self.chars[self.pos])
      self.pos = self.pos + 1
    }
    if self.pos >= self.chars.length() || !is_ascii_digit(self.chars[self.pos]) {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos,
        "",
        "expected exponent digits in JSON number",
      )
    }
    while self.pos < self.chars.length() && is_ascii_digit(self.chars[self.pos]) {
      sb.write_char(self.chars[self.pos])
      self.pos = self.pos + 1
    }
  }
  if !is_float {
    if negative && int_end - int_start == 1 && self.chars[int_start] == '0' {
      return RealVal(real_neg_zero())
    }
    let mut acc : UInt64 = 0UL
    for i = int_start; i < int_end; i = i + 1 {
      let d = (self.chars[i].to_int() - '0'.to_int()).to_uint64()
      if acc > (0x8000000000000000UL - d) / 10UL {
        raise make_error(
          JsonParse,
          IntegerOverflow,
          start,
          "",
          "JSON integer overflows Int64",
        )
      }
      acc = acc * 10UL + d
    }
    let v : Int64 = if negative {
      if acc == 0x8000000000000000UL {
        0x8000000000000000UL.reinterpret_as_int64()
      } else if acc > 0x7FFFFFFFFFFFFFFFUL {
        raise make_error(
          JsonParse,
          IntegerOverflow,
          start,
          "",
          "negative JSON integer overflows Int64",
        )
      } else {
        0L - acc.reinterpret_as_int64()
      }
    } else if acc > 0x7FFFFFFFFFFFFFFFUL {
      raise make_error(
        JsonParse,
        IntegerOverflow,
        start,
        "",
        "positive JSON integer overflows Int64",
      )
    } else {
      acc.reinterpret_as_int64()
    }
    IntVal(v)
  } else {
    let raw = sb.to_string()
    let d = @string.parse_double(raw) catch {
      _ =>
        raise make_error(
          JsonParse,
          SyntaxError,
          start,
          "",
          "invalid JSON floating-point literal '\{raw}'",
        )
    }
    if d == 0.0 && negative {
      RealVal(real_neg_zero())
    } else {
      RealVal(d)
    }
  }
}

///|
fn JsonParser::parse_string(self : JsonParser) -> String raise {
  let start = self.pos
  self.pos = self.pos + 1 // skip '"'
  let sb = StringBuilder()
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    self.pos = self.pos + 1
    if ch == '"' {
      return sb.to_string()
    }
    if ch == '\\' {
      if self.pos >= self.chars.length() {
        raise make_error(
          JsonParse,
          UnexpectedEof,
          self.pos,
          "",
          "unterminated JSON escape",
        )
      }
      let esc = self.chars[self.pos]
      self.pos = self.pos + 1
      if esc == '"' {
        sb.write_char('"')
      } else if esc == '\\' {
        sb.write_char('\\')
      } else if esc == '/' {
        sb.write_char('/')
      } else if esc == 'b' {
        sb.write_char((8).to_char().unwrap())
      } else if esc == 'f' {
        sb.write_char((12).to_char().unwrap())
      } else if esc == 'n' {
        sb.write_char('\n')
      } else if esc == 'r' {
        sb.write_char('\r')
      } else if esc == 't' {
        sb.write_char('\t')
      } else if esc == 'u' {
        if self.pos + 4 > self.chars.length() {
          raise make_error(
            JsonParse,
            SyntaxError,
            self.pos,
            "",
            "truncated \\uXXXX JSON escape",
          )
        }
        let mut code = 0
        for _k = 0; _k < 4; _k = _k + 1 {
          let nib = hex_nibble(self.chars[self.pos], self.pos)
          code = (code << 4) | nib
          self.pos = self.pos + 1
        }
        if code >= 0xD800 && code <= 0xDBFF {
          if self.pos + 6 > self.chars.length() ||
            self.chars[self.pos] != '\\' ||
            self.chars[self.pos + 1] != 'u' {
            raise make_error(
              JsonParse,
              SyntaxError,
              self.pos - 4,
              "",
              "unpaired UTF-16 high surrogate in \\uXXXX escape",
            )
          }
          self.pos = self.pos + 2
          let mut low = 0
          for _k = 0; _k < 4; _k = _k + 1 {
            let nib = hex_nibble(self.chars[self.pos], self.pos)
            low = (low << 4) | nib
            self.pos = self.pos + 1
          }
          if low < 0xDC00 || low > 0xDFFF {
            raise make_error(
              JsonParse,
              SyntaxError,
              self.pos - 4,
              "",
              "expected UTF-16 low surrogate in 0xDC00..0xDFFF",
            )
          }
          let scalar = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
          sb.write_char(scalar.to_char().unwrap())
        } else {
          match code.to_char() {
            Some(c) => sb.write_char(c)
            None =>
              raise make_error(
                JsonParse,
                SyntaxError,
                self.pos - 4,
                "",
                "invalid Unicode scalar value in \\uXXXX escape",
              )
          }
        }
      } else {
        raise make_error(
          JsonParse,
          SyntaxError,
          self.pos - 1,
          "",
          "invalid JSON escape '\\\{esc}'",
        )
      }
    } else if ch.to_int() < 0x20 {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos - 1,
        "",
        "unescaped control character in JSON string",
      )
    } else {
      sb.write_char(ch)
    }
  }
  raise make_error(
    JsonParse,
    UnexpectedEof,
    start,
    "",
    "unterminated JSON string literal",
  )
}

///|
fn JsonParser::parse_array(self : JsonParser, depth : Int32) -> PerValue raise {
  self.pos = self.pos + 1 // '['
  let items : Array[PerValue] = []
  self.skip_ws()
  if self.pos < self.chars.length() && self.chars[self.pos] == ']' {
    self.pos = self.pos + 1
    return SeqOfVal(items)
  }
  while true {
    items.push(self.parse_val(depth))
    self.skip_ws()
    if self.pos >= self.chars.length() {
      raise make_error(
        JsonParse,
        UnexpectedEof,
        self.pos,
        "",
        "unterminated JSON array",
      )
    }
    let ch = self.chars[self.pos]
    if ch == ']' {
      self.pos = self.pos + 1
      break
    } else if ch == ',' {
      self.pos = self.pos + 1
    } else {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos,
        "",
        "expected ',' or ']' in JSON array",
      )
    }
  }
  SeqOfVal(items)
}

///|
fn JsonParser::parse_object(self : JsonParser, depth : Int32) -> PerValue raise {
  self.pos = self.pos + 1 // '{'
  let fields : Array[NamedVal] = []
  self.skip_ws()
  if self.pos < self.chars.length() && self.chars[self.pos] == '}' {
    self.pos = self.pos + 1
    return SeqVal(fields)
  }
  while true {
    self.skip_ws()
    if self.pos >= self.chars.length() || self.chars[self.pos] != '"' {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos,
        "",
        "expected JSON object key string",
      )
    }
    let key = self.parse_string()
    for i = 0; i < fields.length(); i = i + 1 {
      if fields[i].name == key {
        raise make_error(
          JsonParse,
          DuplicateField,
          self.pos,
          key,
          "duplicate JSON object key '\{key}'",
        )
      }
    }
    self.skip_ws()
    if self.pos >= self.chars.length() || self.chars[self.pos] != ':' {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos,
        key,
        "expected ':' after JSON object key '\{key}'",
      )
    }
    self.pos = self.pos + 1
    let v = self.parse_val(depth)
    fields.push(NamedVal::new(key, v))
    self.skip_ws()
    if self.pos >= self.chars.length() {
      raise make_error(
        JsonParse,
        UnexpectedEof,
        self.pos,
        "",
        "unterminated JSON object",
      )
    }
    let ch = self.chars[self.pos]
    if ch == '}' {
      self.pos = self.pos + 1
      break
    } else if ch == ',' {
      self.pos = self.pos + 1
    } else {
      raise make_error(
        JsonParse,
        SyntaxError,
        self.pos,
        "",
        "expected ',' or '}' in JSON object",
      )
    }
  }
  SeqVal(fields)
}

///|
/// Look up a named field inside an array of `NamedVal`.
fn find_named_val(fields : Array[NamedVal], name : String) -> PerValue? {
  for i = 0; i < fields.length(); i = i + 1 {
    if fields[i].name == name {
      return Some(fields[i].val)
    }
  }
  None
}

///|
/// Coerce a `PerValue` (from API or JSON) into a `Double` for an ASN.1 `REAL` type.
fn coerce_real(
  val : PerValue,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Double raise {
  match val {
    RealVal(d) => d
    IntVal(i) => i.to_double()
    StrVal(s) => parse_real_string(s, stage, offset, path)
    _ =>
      raise make_error(
        stage,
        TypeMismatch,
        offset,
        path,
        "expected REAL value (number or special string 'INF'/'-INF'/'NaN'/'-0.0')",
      )
  }
}

///|
/// Coerce a `PerValue` into an `OBJECT IDENTIFIER` string and its encoded VLQ content octets.
fn coerce_oid(
  val : PerValue,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> (String, Array[Byte]) raise {
  match val {
    OidVal(s) | StrVal(s) => encode_oid_octets(s, stage, offset, path)
    _ =>
      raise make_error(
        stage,
        TypeMismatch,
        offset,
        path,
        "expected OBJECT IDENTIFIER string (e.g. '1.2.840.113549.1.1.11')",
      )
  }
}

///|
/// Coerce a `PerValue` into a `RELATIVE-OID` string and its encoded VLQ content octets.
fn coerce_relative_oid(
  val : PerValue,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> (String, Array[Byte]) raise {
  match val {
    OidVal(s) | StrVal(s) => encode_relative_oid_octets(s, stage, offset, path)
    _ =>
      raise make_error(
        stage,
        TypeMismatch,
        offset,
        path,
        "expected RELATIVE-OID string (e.g. '8571.3.2')",
      )
  }
}

///|
/// Coerce a `PerValue` (e.g. from JSON) into `(bytes, bit_len)` for a `BIT STRING` type.
fn coerce_bitstring(
  val : PerValue,
  path : String,
) -> (Array[Byte], Int32) raise {
  match val {
    BitVal(bytes, bit_len) => (bytes, bit_len)
    StrVal(s) => bin_string_to_bitstring_inner(s, path)
    SeqVal(fields) => {
      // Support `{"hex": "a8", "bit_len": 5}` representation for large bitstrings
      let hex_v = find_named_val(fields, "hex")
      let len_v = find_named_val(fields, "bit_len")
      match (hex_v, len_v) {
        (Some(StrVal(hex_s)), Some(IntVal(bl))) => {
          if bl < 0L || bl > 2147483647L {
            raise make_error(
              ValueValidate,
              OutOfRange,
              0,
              path,
              "invalid bit_len \{bl}",
            )
          }
          let bytes = hex_to_bytes_inner(hex_s)
          let bit_len = bl.to_int()
          let needed = (bit_len + 7) / 8
          if bytes.length() < needed {
            raise make_error(
              ValueValidate,
              OutOfRange,
              0,
              path,
              "hex backing buffer too short for bit_len \{bit_len}",
            )
          }
          (bytes, bit_len)
        }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected BIT STRING ('0101...' or {hex, bit_len})",
          )
      }
    }
    _ =>
      raise make_error(
        ValueValidate,
        TypeMismatch,
        0,
        path,
        "expected BIT STRING value",
      )
  }
}

///|
/// Coerce a `PerValue` for a named-bit `BIT STRING` (accepting bitstrings OR an array of flag names
/// such as `["read", "exec"]`) and apply X.691 §16.2–§16.3 trailing-zero normalization.
fn coerce_named_bitstring(
  val : PerValue,
  named_bits : Array[EnumItem],
  sc : SizeConstraint,
  path : String,
) -> (Array[Byte], Int32) raise {
  let (raw_bytes, raw_len) = match val {
    SeqOfVal(items) => {
      let positions : Array[Int32] = []
      let mut max_pos = -1
      for i = 0; i < items.length(); i = i + 1 {
        let name = match items[i] {
          StrVal(s) | EnumVal(s) => s
          _ =>
            raise make_error(
              ValueValidate,
              TypeMismatch,
              0,
              path,
              "expected named-bit flag identifier string at index \{i}",
            )
        }
        let mut found_pos = -1
        for j = 0; j < named_bits.length(); j = j + 1 {
          if named_bits[j].name == name {
            found_pos = named_bits[j].value.to_int()
            break
          }
        }
        if found_pos < 0 {
          raise make_error(
            ValueValidate,
            UnknownAlternative,
            0,
            path,
            "unknown BIT STRING named bit '\{name}'",
          )
        }
        positions.push(found_pos)
        if found_pos > max_pos {
          max_pos = found_pos
        }
      }
      let len = if max_pos < 0 { 0 } else { max_pos + 1 }
      let byte_len = (len + 7) / 8
      let buf : Array[Byte] = []
      for _i = 0; _i < byte_len; _i = _i + 1 {
        buf.push(b'\x00')
      }
      for i = 0; i < positions.length(); i = i + 1 {
        let pos = positions[i]
        let b_idx = pos / 8
        let mask = 1 << (7 - pos % 8)
        buf[b_idx] = (buf[b_idx].to_int() | mask).to_byte()
      }
      (buf, len)
    }
    _ => coerce_bitstring(val, path)
  }
  normalize_named_bitstring(raw_bytes, raw_len, sc)
}

///|
/// Coerce a `PerValue` (e.g. from JSON) into raw bytes for an `OCTET STRING` or `OpenType`.
fn coerce_octetstring(val : PerValue, path : String) -> Array[Byte] raise {
  match val {
    OctetVal(bytes) => bytes
    StrVal(hex_s) => hex_to_bytes_inner(hex_s)
    _ =>
      raise make_error(
        ValueValidate,
        TypeMismatch,
        0,
        path,
        "expected OCTET STRING value (bytes or hex string)",
      )
  }
}

///|
/// Coerce a `PerValue` into `(alt_name, inner_val)` for a `CHOICE` type.
fn coerce_choice(val : PerValue, path : String) -> (String, PerValue) raise {
  match val {
    ChoiceVal(name, inner) => (name, inner)
    SeqVal(fields) =>
      if fields.length() == 1 {
        (fields[0].name, fields[0].val)
      } else {
        raise make_error(
          ValueValidate,
          TypeMismatch,
          0,
          path,
          "CHOICE JSON object must have exactly 1 key, got \{fields.length()}",
        )
      }
    _ =>
      raise make_error(
        ValueValidate,
        TypeMismatch,
        0,
        path,
        "expected CHOICE value",
      )
  }
}

///|
/// Strip `Tagged` and `TypeRef` wrappers to inspect the underlying concrete `AsnType`.
fn resolve_underlying_type(
  schema : Schema,
  ty : AsnType,
  depth : Int32,
) -> AsnType {
  if depth > 64 {
    return ty
  }
  match ty {
    Tagged(_, _, inner) => resolve_underlying_type(schema, inner, depth + 1)
    TypeRef(name) =>
      match schema.find_type(name) {
        Some(target) => resolve_underlying_type(schema, target, depth + 1)
        None => ty
      }
    _ => ty
  }
}

///|
/// Return true when `val` is a raw pre-encoded outer byte buffer passed for `OCTET STRING (CONTAINING Target)`
/// where `Target` itself is a non-string/non-octet structured type.
fn is_preencoded_containing_octets(
  schema : Schema,
  target_ty : AsnType,
  val : PerValue,
) -> Bool {
  let concrete = resolve_underlying_type(schema, target_ty, 0)
  let target_accepts_str_or_octets = match concrete {
    OctetString(_)
    | OctetStringContaining(_, _)
    | OpenType
    | RestrictedString(_, _, _)
    | ObjectIdentifier
    | RelativeOid
    | OidIri
    | RelativeOidIri
    | Enumerated(_, _, _)
    | Real(_)
    | BitString(_)
    | BitStringNamed(_, _)
    | Time
    | Date
    | TimeOfDay
    | DateTime
    | Duration => true
    _ => false
  }
  if target_accepts_str_or_octets {
    false
  } else {
    match val {
      OctetVal(_) | StrVal(_) => true
      _ => false
    }
  }
}

///|
/// Validate a `PerValue` against a named root type in `Schema` under `CodecBudget`.
pub fn validate_value(
  schema : Schema,
  root_name : String,
  val : PerValue,
  budget : CodecBudget,
) -> Result[Unit, PerError] {
  try {
    validate_budget(budget)
    validate_schema_inner(schema)
    match schema.find_type(root_name) {
      Some(ty) => validate_val_inner(schema, ty, val, budget, 0, root_name)
      None =>
        raise make_error(
          ValueValidate,
          UnknownTypeRef,
          0,
          root_name,
          "root type '\{root_name}' not found in schema",
        )
    }
    Ok(())
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn check_size_value(
  len : Int32,
  sc : SizeConstraint,
  budget : CodecBudget,
  path : String,
) -> Unit raise {
  if len < 0 || len > budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      path,
      "length \{len} exceeds max_items budget (\{budget.max_items})",
    )
  }
  match sc {
    Unbounded => ()
    Bounded(min, max, ext) =>
      if !ext && (len < min || len > max) {
        raise make_error(
          ValueValidate,
          OutOfRange,
          0,
          path,
          "length \{len} outside SIZE (\{min}..\{max})",
        )
      }
    SemiConstrained(min, ext) =>
      if !ext && len < min {
        raise make_error(
          ValueValidate,
          OutOfRange,
          0,
          path,
          "length \{len} below SIZE (\{min}..MAX)",
        )
      }
  }
}

///|
fn validate_seq_or_set_fields(
  schema : Schema,
  root : Array[SeqField],
  exts : Array[SeqExtension],
  val : PerValue,
  budget : CodecBudget,
  depth : Int32,
  path : String,
  kind_label : String,
) -> Unit raise {
  let fields = match val {
    SeqVal(fs) => fs
    _ =>
      raise make_error(
        ValueValidate,
        TypeMismatch,
        0,
        path,
        "expected \{kind_label} object",
      )
  }
  let known : Array[String] = []
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    known.push(f.name)
    match find_named_val(fields, f.name) {
      Some(fv) =>
        validate_val_inner(
          schema,
          f.field_type,
          fv,
          budget,
          depth + 1,
          "\{path}.\{f.name}",
        )
      None =>
        if !f.has_presence_bit() {
          raise make_error(
            ValueValidate,
            MissingField,
            0,
            "\{path}.\{f.name}",
            "missing required \{kind_label} field '\{f.name}'",
          )
        }
    }
  }
  for i = 0; i < exts.length(); i = i + 1 {
    match exts[i] {
      Single(f) => {
        known.push(f.name)
        match find_named_val(fields, f.name) {
          Some(fv) =>
            validate_val_inner(
              schema,
              f.field_type,
              fv,
              budget,
              depth + 1,
              "\{path}.\{f.name}",
            )
          None => ()
        }
      }
      Group(group) => {
        let mut any_present = false
        for j = 0; j < group.length(); j = j + 1 {
          known.push(group[j].name)
          match find_named_val(fields, group[j].name) {
            Some(_) => any_present = true
            None => ()
          }
        }
        if any_present {
          for j = 0; j < group.length(); j = j + 1 {
            let gf = group[j]
            match find_named_val(fields, gf.name) {
              Some(fv) =>
                validate_val_inner(
                  schema,
                  gf.field_type,
                  fv,
                  budget,
                  depth + 1,
                  "\{path}.\{gf.name}",
                )
              None =>
                if !gf.has_presence_bit() {
                  raise make_error(
                    ValueValidate,
                    MissingField,
                    0,
                    "\{path}.\{gf.name}",
                    "extension group present, but required field '\{gf.name}' is missing",
                  )
                }
            }
          }
        }
      }
    }
  }
  for i = 0; i < fields.length(); i = i + 1 {
    if !contains_string(known, fields[i].name) {
      raise make_error(
        ValueValidate,
        UnknownField,
        0,
        "\{path}.\{fields[i].name}",
        "unknown \{kind_label} field '\{fields[i].name}'",
      )
    }
  }
}

///|
fn validate_val_inner(
  schema : Schema,
  ty : AsnType,
  val : PerValue,
  budget : CodecBudget,
  depth : Int32,
  path : String,
) -> Unit raise {
  if depth > budget.max_depth {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      path,
      "value nesting exceeds max_depth (\{budget.max_depth})",
    )
  }
  match ty {
    Tagged(_, _, inner) =>
      validate_val_inner(schema, inner, val, budget, depth + 1, path)
    TypeRef(name) =>
      match schema.find_type(name) {
        Some(resolved) =>
          validate_val_inner(schema, resolved, val, budget, depth + 1, path)
        None =>
          raise make_error(
            ValueValidate,
            UnknownTypeRef,
            0,
            path,
            "unknown type '\{name}'",
          )
      }
    Boolean =>
      match val {
        BoolVal(_) => ()
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected BOOLEAN",
          )
      }
    Null =>
      match val {
        NullVal => ()
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected NULL",
          )
      }
    Integer(ic) =>
      match val {
        IntVal(v) =>
          match ic {
            Unconstrained => ()
            SemiConstrained(lb, ext) =>
              if !ext && v < lb {
                raise make_error(
                  ValueValidate,
                  OutOfRange,
                  0,
                  path,
                  "integer \{v} < \{lb}",
                )
              }
            Constrained(lb, ub, ext) =>
              if !ext && (v < lb || v > ub) {
                raise make_error(
                  ValueValidate,
                  OutOfRange,
                  0,
                  path,
                  "integer \{v} outside \{lb}..\{ub}",
                )
              }
          }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected INTEGER",
          )
      }
    Real(_) => {
      let _ = coerce_real(val, ValueValidate, 0, path)
    }
    Enumerated(root, _, exts) => {
      let name = match val {
        EnumVal(s) => s
        StrVal(s) => s
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected ENUMERATED string identifier",
          )
      }
      let mut found = false
      for i = 0; i < root.length(); i = i + 1 {
        if root[i].name == name {
          found = true
          break
        }
      }
      if !found {
        for i = 0; i < exts.length(); i = i + 1 {
          if exts[i].name == name {
            found = true
            break
          }
        }
      }
      if !found {
        raise make_error(
          ValueValidate,
          UnknownAlternative,
          0,
          path,
          "unknown ENUMERATED member '\{name}'",
        )
      }
    }
    BitString(sc) => {
      let (_, bit_len) = coerce_bitstring(val, path)
      check_size_value(bit_len, sc, budget, path)
    }
    BitStringNamed(named_bits, sc) => {
      let (_, bit_len) = coerce_named_bitstring(val, named_bits, sc, path)
      check_size_value(bit_len, sc, budget, path)
    }
    BitStringContaining(target, sc) =>
      match val {
        BitVal(_, bit_len) => check_size_value(bit_len, sc, budget, path)
        _ => validate_val_inner(schema, target, val, budget, depth + 1, path)
      }
    OctetString(sc) => {
      let bytes = coerce_octetstring(val, path)
      check_size_value(bytes.length(), sc, budget, path)
    }
    OctetStringContaining(target, sc) =>
      if is_preencoded_containing_octets(schema, target, val) {
        let bytes = coerce_octetstring(val, path)
        check_size_value(bytes.length(), sc, budget, path)
      } else {
        validate_val_inner(schema, target, val, budget, depth + 1, path)
      }
    OpenType => {
      let bytes = coerce_octetstring(val, path)
      if bytes.length() == 0 {
        raise make_error(
          ValueValidate,
          InvalidLengthDeterminant,
          0,
          path,
          "OPEN_TYPE payload must contain at least 1 octet",
        )
      }
      check_size_value(bytes.length(), Unbounded, budget, path)
    }
    ObjectIdentifier => {
      let (_, octets) = coerce_oid(val, ValueValidate, 0, path)
      check_size_value(octets.length(), Unbounded, budget, path)
    }
    RelativeOid => {
      let (_, octets) = coerce_relative_oid(val, ValueValidate, 0, path)
      check_size_value(octets.length(), Unbounded, budget, path)
    }
    OidIri =>
      match val {
        StrVal(s) | OidVal(s) => {
          validate_iri_syntax(s, true, ValueValidate, 0, path)
          let bytes = @utf8.encode(s).to_array()
          if bytes.length() > budget.max_string_len {
            raise make_error(
              Budget,
              BudgetExceeded,
              0,
              path,
              "OID-IRI exceeds max_string_len (\{budget.max_string_len})",
            )
          }
        }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected OID-IRI string",
          )
      }
    RelativeOidIri =>
      match val {
        StrVal(s) | OidVal(s) => {
          validate_iri_syntax(s, false, ValueValidate, 0, path)
          let bytes = @utf8.encode(s).to_array()
          if bytes.length() > budget.max_string_len {
            raise make_error(
              Budget,
              BudgetExceeded,
              0,
              path,
              "RELATIVE-OID-IRI exceeds max_string_len (\{budget.max_string_len})",
            )
          }
        }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected RELATIVE-OID-IRI string",
          )
      }
    RestrictedString(kind, sc, permitted) => {
      let s = match val {
        StrVal(str) => str
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected \{kind.to_string()}",
          )
      }
      if s.length() > budget.max_string_len {
        raise make_error(
          Budget,
          BudgetExceeded,
          0,
          path,
          "string length exceeds max_string_len (\{budget.max_string_len})",
        )
      }
      if kind.is_known_multiplier() || kind.is_visible_time() {
        let eff = compute_effective_alphabet(kind, permitted, path)
        let mut char_count = 0
        for ch in s {
          if !eff.contains(ch.to_int()) {
            raise make_error(
              ValueValidate,
              InvalidAlphabetChar,
              char_count,
              path,
              "character '\{ch}' not permitted in \{kind.to_string()}",
            )
          }
          char_count = char_count + 1
        }
        if kind.is_visible_time() && char_count == 0 {
          raise make_error(
            ValueValidate,
            InvalidConstraint,
            0,
            path,
            "\{kind.to_string()} cannot be empty",
          )
        }
        check_size_value(char_count, sc, budget, path)
      } else {
        let mut char_count = 0
        for _ch in s {
          char_count = char_count + 1
        }
        check_size_value(char_count, sc, budget, path)
        let bytes = @utf8.encode(s).to_array()
        if bytes.length() > budget.max_string_len {
          raise make_error(
            Budget,
            BudgetExceeded,
            0,
            path,
            "\{kind.to_string()} byte length exceeds max_string_len (\{budget.max_string_len})",
          )
        }
      }
    }
    Time | Duration =>
      match val {
        StrVal(s) =>
          if s.trim().length() == 0 {
            raise make_error(
              ValueValidate,
              SyntaxError,
              0,
              path,
              "TIME/DURATION string cannot be empty",
            )
          }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected ISO 8601 TIME/DURATION string",
          )
      }
    Date =>
      match val {
        StrVal(s) => {
          let _ = parse_asn1_date(s, ValueValidate, 0, path)
        }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected DATE string 'YYYY-MM-DD'",
          )
      }
    TimeOfDay =>
      match val {
        StrVal(s) => {
          let _ = parse_asn1_time_of_day(s, ValueValidate, 0, path)
        }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected TIME-OF-DAY string 'HH:MM:SS'",
          )
      }
    DateTime =>
      match val {
        StrVal(s) => {
          let _ = parse_asn1_date_time(s, ValueValidate, 0, path)
        }
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected DATE-TIME string 'YYYY-MM-DDTHH:MM:SS'",
          )
      }
    External =>
      validate_val_inner(
        schema,
        associated_external_type(),
        val,
        budget,
        depth + 1,
        path,
      )
    EmbeddedPdv =>
      validate_val_inner(
        schema,
        associated_embedded_pdv_type(),
        val,
        budget,
        depth + 1,
        path,
      )
    CharacterString =>
      validate_val_inner(
        schema,
        associated_character_string_type(),
        val,
        budget,
        depth + 1,
        path,
      )
    Sequence(root, _, exts) =>
      validate_seq_or_set_fields(
        schema, root, exts, val, budget, depth, path, "SEQUENCE",
      )
    Set(root, _, exts) =>
      validate_seq_or_set_fields(
        schema, root, exts, val, budget, depth, path, "SET",
      )
    SequenceOf(elem, sc) | SetOf(elem, sc) => {
      let items = match val {
        SeqOfVal(xs) => xs
        _ =>
          raise make_error(
            ValueValidate,
            TypeMismatch,
            0,
            path,
            "expected SEQUENCE OF / SET OF array",
          )
      }
      check_size_value(items.length(), sc, budget, path)
      for i = 0; i < items.length(); i = i + 1 {
        validate_val_inner(
          schema,
          elem,
          items[i],
          budget,
          depth + 1,
          "\{path}[\{i}]",
        )
      }
    }
    Choice(root, _, exts) => {
      let (alt_name, inner) = coerce_choice(val, path)
      for i = 0; i < root.length(); i = i + 1 {
        if root[i].name == alt_name {
          validate_val_inner(
            schema,
            root[i].alt_type,
            inner,
            budget,
            depth + 1,
            "\{path}.\{alt_name}",
          )
          return
        }
      }
      for i = 0; i < exts.length(); i = i + 1 {
        if exts[i].name == alt_name {
          validate_val_inner(
            schema,
            exts[i].alt_type,
            inner,
            budget,
            depth + 1,
            "\{path}.\{alt_name}",
          )
          return
        }
      }
      raise make_error(
        ValueValidate,
        UnknownAlternative,
        0,
        path,
        "unknown CHOICE alternative '\{alt_name}'",
      )
    }
  }
}
