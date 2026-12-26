///|
/// Token kinds for the ASN.1 lexer.
priv enum AsnTokKind {
  Ident(String)
  AmpIdent(String) // &id, &Type
  Number(Int64)
  FloatLit(Double)
  StrLit(String)
  BitHexLit(String, Bool) // ('0101'B -> false, 'CAFE'H -> true)
  Assign // ::=
  Ellipsis // ...
  DotDot // ..
  Dot // .
  Colon // :
  Semi // ;
  At // @
  LBrace // {
  RBrace // }
  LParen // (
  RParen // )
  LBracket2 // [[
  RBracket2 // ]]
  LBracket // [
  RBracket // ]
  Comma // ,
  Pipe // |
  Eof
}

///|
priv struct AsnTok {
  kind : AsnTokKind
  offset : Int32
}

///|
/// Lex an ASN.1 source string into tokens, stripping `--` line comments
/// (and inline `-- ... --` comments) as well as `/* ... */` block comments.
fn lex_asn1(src : String) -> Array[AsnTok] raise {
  let chars : Array[Char] = []
  for ch in src {
    chars.push(ch)
  }
  let n = chars.length()
  let mut i = 0
  let tokens : Array[AsnTok] = []
  while i < n {
    let ch = chars[i]
    // Whitespace
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      i = i + 1
      continue
    }
    // `--` comment (to end of line or closing `--`)
    if ch == '-' && i + 1 < n && chars[i + 1] == '-' {
      i = i + 2
      while i < n {
        if chars[i] == '\n' {
          i = i + 1
          break
        }
        if chars[i] == '-' && i + 1 < n && chars[i + 1] == '-' {
          i = i + 2
          break
        }
        i = i + 1
      }
      continue
    }
    // `/* ... */` block comment
    if ch == '/' && i + 1 < n && chars[i + 1] == '*' {
      let start = i
      i = i + 2
      let mut closed = false
      while i + 1 < n {
        if chars[i] == '*' && chars[i + 1] == '/' {
          i = i + 2
          closed = true
          break
        }
        i = i + 1
      }
      if !closed {
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          "",
          "unterminated block comment /* ... */",
        )
      }
      continue
    }
    // `::=` or `:`
    if ch == ':' {
      if i + 2 < n && chars[i + 1] == ':' && chars[i + 2] == '=' {
        tokens.push({ kind: Assign, offset: i, })
        i = i + 3
      } else {
        tokens.push({ kind: Colon, offset: i, })
        i = i + 1
      }
      continue
    }
    // `...`, `..`, or `.`
    if ch == '.' {
      if i + 2 < n && chars[i + 1] == '.' && chars[i + 2] == '.' {
        tokens.push({ kind: Ellipsis, offset: i, })
        i = i + 3
      } else if i + 1 < n && chars[i + 1] == '.' {
        tokens.push({ kind: DotDot, offset: i, })
        i = i + 2
      } else {
        tokens.push({ kind: Dot, offset: i, })
        i = i + 1
      }
      continue
    }
    // `[[` or `[`
    if ch == '[' {
      if i + 1 < n && chars[i + 1] == '[' {
        tokens.push({ kind: LBracket2, offset: i, })
        i = i + 2
      } else {
        tokens.push({ kind: LBracket, offset: i, })
        i = i + 1
      }
      continue
    }
    // `]]` or `]`
    if ch == ']' {
      if i + 1 < n && chars[i + 1] == ']' {
        tokens.push({ kind: RBracket2, offset: i, })
        i = i + 2
      } else {
        tokens.push({ kind: RBracket, offset: i, })
        i = i + 1
      }
      continue
    }
    if ch == '{' {
      tokens.push({ kind: LBrace, offset: i, })
      i = i + 1
      continue
    }
    if ch == '}' {
      tokens.push({ kind: RBrace, offset: i, })
      i = i + 1
      continue
    }
    if ch == '(' {
      tokens.push({ kind: LParen, offset: i, })
      i = i + 1
      continue
    }
    if ch == ')' {
      tokens.push({ kind: RParen, offset: i, })
      i = i + 1
      continue
    }
    if ch == ',' {
      tokens.push({ kind: Comma, offset: i, })
      i = i + 1
      continue
    }
    if ch == ';' {
      tokens.push({ kind: Semi, offset: i, })
      i = i + 1
      continue
    }
    if ch == '@' {
      tokens.push({ kind: At, offset: i, })
      i = i + 1
      continue
    }
    if ch == '|' {
      tokens.push({ kind: Pipe, offset: i, })
      i = i + 1
      continue
    }
    // `&ident` (IOC field name)
    if ch == '&' {
      let start = i
      i = i + 1
      if i >= n || !is_ident_start(chars[i]) {
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          "",
          "expected field identifier after '&'",
        )
      }
      let sb = StringBuilder()
      while i < n {
        let c = chars[i]
        if c == '-' && i + 1 < n && chars[i + 1] == '-' {
          break
        }
        if is_ident_continue(c) {
          sb.write_char(c)
          i = i + 1
        } else {
          break
        }
      }
      tokens.push({ kind: AmpIdent(sb.to_string()), offset: start, })
      continue
    }
    // ASN.1 bitstring `'0101'B` or hexstring `'CAFE'H`
    if ch == '\'' {
      let start = i
      i = i + 1
      let sb = StringBuilder()
      let mut closed = false
      while i < n {
        if chars[i] == '\'' {
          i = i + 1
          closed = true
          break
        }
        if chars[i] != ' ' &&
          chars[i] != '\t' &&
          chars[i] != '\r' &&
          chars[i] != '\n' {
          sb.write_char(chars[i])
        }
        i = i + 1
      }
      if !closed || i >= n || (chars[i] != 'B' && chars[i] != 'H') {
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          "",
          "expected trailing 'B' or 'H' on ASN.1 '...'B / '...'H literal",
        )
      }
      let is_hex = chars[i] == 'H'
      i = i + 1
      tokens.push({ kind: BitHexLit(sb.to_string(), is_hex), offset: start, })
      continue
    }
    // String literal `"..."` (ASN.1 uses `""` for escaped double-quote)
    if ch == '"' {
      let start = i
      i = i + 1
      let sb = StringBuilder()
      let mut closed = false
      while i < n {
        if chars[i] == '"' {
          if i + 1 < n && chars[i + 1] == '"' {
            sb.write_char('"')
            i = i + 2
          } else {
            i = i + 1
            closed = true
            break
          }
        } else {
          sb.write_char(chars[i])
          i = i + 1
        }
      }
      if !closed {
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          "",
          "unterminated ASN.1 string literal",
        )
      }
      tokens.push({ kind: StrLit(sb.to_string()), offset: start, })
      continue
    }
    // Signed or unsigned integer / real literal
    if is_ascii_digit(ch) ||
      (ch == '-' && i + 1 < n && is_ascii_digit(chars[i + 1])) {
      let start = i
      let negative = ch == '-'
      let sb = StringBuilder()
      if negative {
        sb.write_char('-')
        i = i + 1
      }
      let int_start = i
      while i < n && is_ascii_digit(chars[i]) {
        sb.write_char(chars[i])
        i = i + 1
      }
      let int_end = i
      let mut is_float = false
      // Only treat `.` as decimal point if NOT `..` (range operator!)
      if i + 1 < n && chars[i] == '.' && is_ascii_digit(chars[i + 1]) {
        is_float = true
        sb.write_char('.')
        i = i + 1
        while i < n && is_ascii_digit(chars[i]) {
          sb.write_char(chars[i])
          i = i + 1
        }
      }
      if i < n && (chars[i] == 'e' || chars[i] == 'E') {
        let mut e_idx = i + 1
        if e_idx < n && (chars[e_idx] == '+' || chars[e_idx] == '-') {
          e_idx = e_idx + 1
        }
        if e_idx < n && is_ascii_digit(chars[e_idx]) {
          is_float = true
          sb.write_char(chars[i])
          i = i + 1
          if chars[i] == '+' || chars[i] == '-' {
            sb.write_char(chars[i])
            i = i + 1
          }
          while i < n && is_ascii_digit(chars[i]) {
            sb.write_char(chars[i])
            i = i + 1
          }
        }
      }
      if is_float {
        let raw = sb.to_string()
        let d = @string.parse_double(raw) catch {
          _ =>
            raise make_error(
              SchemaParse,
              SyntaxError,
              start,
              "",
              "invalid ASN.1 REAL literal '\{raw}'",
            )
        }
        let val = if d == 0.0 && negative { real_neg_zero() } else { d }
        tokens.push({ kind: FloatLit(val), offset: start, })
        continue
      }
      let mut acc : UInt64 = 0UL
      for k = int_start; k < int_end; k = k + 1 {
        let d = (chars[k].to_int() - '0'.to_int()).to_uint64()
        if acc > (0x8000000000000000UL - d) / 10UL {
          raise make_error(
            SchemaParse,
            IntegerOverflow,
            start,
            "",
            "integer literal overflows Int64",
          )
        }
        acc = acc * 10UL + d
      }
      let val : Int64 = if negative {
        if acc == 0x8000000000000000UL {
          0x8000000000000000UL.reinterpret_as_int64()
        } else if acc > 0x7FFFFFFFFFFFFFFFUL {
          raise make_error(
            SchemaParse,
            IntegerOverflow,
            start,
            "",
            "negative integer literal overflows Int64",
          )
        } else {
          0L - acc.reinterpret_as_int64()
        }
      } else if acc > 0x7FFFFFFFFFFFFFFFUL {
        raise make_error(
          SchemaParse,
          IntegerOverflow,
          start,
          "",
          "positive integer literal overflows Int64",
        )
      } else {
        acc.reinterpret_as_int64()
      }
      tokens.push({ kind: Number(val), offset: start, })
      continue
    }
    // Identifier / keyword
    if is_ident_start(ch) {
      let start = i
      let sb = StringBuilder()
      while i < n {
        let c = chars[i]
        if c == '-' && i + 1 < n && chars[i + 1] == '-' {
          break
        }
        if is_ident_continue(c) {
          sb.write_char(c)
          i = i + 1
        } else {
          break
        }
      }
      tokens.push({ kind: Ident(sb.to_string()), offset: start, })
      continue
    }
    raise make_error(
      SchemaParse,
      SyntaxError,
      i,
      "",
      "unexpected character '\{ch}' in ASN.1 input",
    )
  }
  tokens.push({ kind: Eof, offset: n, })
  tokens
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  let c = ch.to_int()
  c >= '0'.to_int() && c <= '9'.to_int()
}

///|
fn is_ident_start(ch : Char) -> Bool {
  let c = ch.to_int()
  (c >= 'A'.to_int() && c <= 'Z'.to_int()) ||
  (c >= 'a'.to_int() && c <= 'z'.to_int()) ||
  c == '_'.to_int()
}

///|
fn is_ident_continue(ch : Char) -> Bool {
  is_ident_start(ch) || is_ascii_digit(ch) || ch == '-'
}

///|
priv struct ParamTemplate {
  name : String
  params : Array[String]
  body : AsnType
}

///|
priv struct IocField {
  name : String
  field_type : AsnType // Fixed type for `&id`, or `OpenType` for `&Type`
}

///|
priv struct IocClass {
  name : String
  fields : Array[IocField]
}

///|
priv struct ParamApplication {
  placeholder : String
  template_name : String
  args : Array[AsnType]
  offset : Int32
  path : String
}

///|
priv struct AsnParser {
  tokens : Array[AsnTok]
  mut pos : Int32
  parsed_types : Array[TypeDef]
  templates : Array[ParamTemplate]
  ioc_classes : Array[IocClass]
  param_apps : Array[ParamApplication]
  int_constants : Array[(String, Int64)]
  mut next_placeholder_id : Int32
}

///|
fn AsnParser::new(tokens : Array[AsnTok]) -> AsnParser {
  {
    tokens,
    pos: 0,
    parsed_types: [],
    templates: [],
    ioc_classes: [],
    param_apps: [],
    int_constants: [],
    next_placeholder_id: 0,
  }
}

///|
fn AsnParser::find_int_constant(self : AsnParser, name : String) -> Int64? {
  for i = 0; i < self.int_constants.length(); i = i + 1 {
    if self.int_constants[i].0 == name {
      return Some(self.int_constants[i].1)
    }
  }
  None
}

///|
fn AsnParser::expect_int_value(self : AsnParser, path : String) -> Int64 raise {
  let tok = self.advance()
  match tok.kind {
    Number(v) => v
    Ident(name) =>
      match self.find_int_constant(name) {
        Some(v) => v
        None =>
          raise make_error(
            SchemaParse,
            UnknownTypeRef,
            tok.offset,
            path,
            "undefined integer value reference '\{name}'",
          )
      }
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected integer literal or defined integer constant",
      )
  }
}

///|
fn AsnParser::resolve_parsed_type(
  self : AsnParser,
  ty : AsnType,
  depth : Int32,
) -> AsnType {
  if depth > 64 {
    return ty
  }
  match ty {
    Tagged(_, _, inner) => self.resolve_parsed_type(inner, depth + 1)
    TypeRef(name) => {
      for i = 0; i < self.parsed_types.length(); i = i + 1 {
        if self.parsed_types[i].name == name {
          return self.resolve_parsed_type(self.parsed_types[i].body, depth + 1)
        }
      }
      ty
    }
    _ => ty
  }
}

///|
fn AsnParser::peek(self : AsnParser) -> AsnTok {
  self.tokens[self.pos]
}

///|
fn AsnParser::peek_at(self : AsnParser, delta : Int32) -> AsnTok {
  let idx = self.pos + delta
  if idx < self.tokens.length() {
    self.tokens[idx]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn AsnParser::advance(self : AsnParser) -> AsnTok {
  let tok = self.tokens[self.pos]
  if self.pos + 1 < self.tokens.length() {
    self.pos = self.pos + 1
  }
  tok
}

///|
fn AsnParser::is_keyword(self : AsnParser, kw : String) -> Bool {
  match self.peek().kind {
    Ident(s) => s == kw
    _ => false
  }
}

///|
fn AsnParser::expect_keyword(
  self : AsnParser,
  kw : String,
  path : String,
) -> Unit raise {
  let tok = self.advance()
  match tok.kind {
    Ident(s) =>
      if s != kw {
        raise make_error(
          SchemaParse,
          SyntaxError,
          tok.offset,
          path,
          "expected keyword '\{kw}', found '\{s}'",
        )
      }
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected keyword '\{kw}'",
      )
  }
}

///|
fn AsnParser::expect_ident(self : AsnParser, path : String) -> String raise {
  let tok = self.advance()
  match tok.kind {
    Ident(s) => s
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected identifier",
      )
  }
}

///|
fn AsnParser::expect_number(self : AsnParser, path : String) -> Int64 raise {
  let tok = self.advance()
  match tok.kind {
    Number(v) => v
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected integer literal",
      )
  }
}

///|
fn AsnParser::expect_assign(self : AsnParser, path : String) -> Unit raise {
  let tok = self.advance()
  match tok.kind {
    Assign => ()
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected '::='",
      )
  }
}

///|
fn AsnParser::expect_lparen(self : AsnParser, path : String) -> Unit raise {
  let tok = self.advance()
  match tok.kind {
    LParen => ()
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected '('",
      )
  }
}

///|
fn AsnParser::expect_rparen(self : AsnParser, path : String) -> Unit raise {
  let tok = self.advance()
  match tok.kind {
    RParen => ()
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected ')'",
      )
  }
}

///|
fn AsnParser::expect_lbrace(self : AsnParser, path : String) -> Unit raise {
  let tok = self.advance()
  match tok.kind {
    LBrace => ()
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected '{'",
      )
  }
}

///|
fn AsnParser::consume_comma(self : AsnParser) -> Bool {
  match self.peek().kind {
    Comma => {
      let _ = self.advance()
      true
    }
    _ => false
  }
}

///|
/// Parse an ASN.1 module source string into a validated `Schema`.
pub fn parse_asn1_module(source : String) -> Result[Schema, PerError] {
  try {
    let tokens = lex_asn1(source)
    let p = AsnParser::new(tokens)
    let schema = p.parse_module()
    validate_schema_inner(schema)
    Ok(schema)
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
/// Parse an ASN.1 module without running full static validation (useful for inspecting malformed ASTs).
pub fn parse_asn1_module_unchecked(source : String) -> Result[Schema, PerError] {
  try {
    let tokens = lex_asn1(source)
    let p = AsnParser::new(tokens)
    Ok(p.parse_module())
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn AsnParser::skip_until_semi(self : AsnParser, path : String) -> Unit raise {
  let start = self.peek().offset
  while true {
    let tok = self.advance()
    match tok.kind {
      Semi => break
      Eof =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          path,
          "unterminated EXPORTS/IMPORTS header (missing ';')",
        )
      _ => ()
    }
  }
}

///|
fn AsnParser::find_ioc_field(
  self : AsnParser,
  class_name : String,
  field_name : String,
) -> AsnType? {
  for i = 0; i < self.ioc_classes.length(); i = i + 1 {
    if self.ioc_classes[i].name == class_name {
      let fs = self.ioc_classes[i].fields
      for j = 0; j < fs.length(); j = j + 1 {
        if fs[j].name == field_name {
          return Some(fs[j].field_type)
        }
      }
    }
  }
  None
}

///|
fn AsnParser::find_template(self : AsnParser, name : String) -> ParamTemplate? {
  for i = 0; i < self.templates.length(); i = i + 1 {
    if self.templates[i].name == name {
      return Some(self.templates[i])
    }
  }
  None
}

///|
fn AsnParser::parse_module(self : AsnParser) -> Schema raise {
  let module_name = self.expect_ident("")
  // Optional OID `{ ... }` after module name
  match self.peek().kind {
    LBrace => self.skip_braced_block(module_name)
    _ => ()
  }
  self.expect_keyword("DEFINITIONS", module_name)
  let mut tagging_mode = ExplicitTags
  if self.is_keyword("AUTOMATIC") {
    let _ = self.advance()
    self.expect_keyword("TAGS", module_name)
    tagging_mode = AutomaticTags
  } else if self.is_keyword("IMPLICIT") {
    let _ = self.advance()
    self.expect_keyword("TAGS", module_name)
    tagging_mode = ImplicitTags
  } else if self.is_keyword("EXPLICIT") {
    let _ = self.advance()
    self.expect_keyword("TAGS", module_name)
    tagging_mode = ExplicitTags
  }
  if self.is_keyword("EXTENSIBILITY") {
    let _ = self.advance()
    self.expect_keyword("IMPLIED", module_name)
  }
  self.expect_assign(module_name)
  self.expect_keyword("BEGIN", module_name)
  if self.is_keyword("EXPORTS") {
    let _ = self.advance()
    self.skip_until_semi(module_name)
  }
  if self.is_keyword("IMPORTS") {
    let _ = self.advance()
    self.skip_until_semi(module_name)
  }
  let raw_types : Array[TypeDef] = []
  while !self.is_keyword("END") {
    match self.peek().kind {
      Eof =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          self.peek().offset,
          module_name,
          "expected 'END' before end of input",
        )
      _ => ()
    }
    let lhs_name = self.expect_ident(module_name)
    // Case 1: Parameterized type definition `Name { Param1, Param2 } ::= Type`
    match self.peek().kind {
      LBrace => {
        let params = self.parse_template_param_list(lhs_name)
        self.expect_assign(lhs_name)
        let body = self.parse_type(lhs_name, 0)
        self.templates.push({ name: lhs_name, params, body, })
        continue
      }
      _ => ()
    }
    // Case 2: Information Object Set or Value assignment `MySet MY-CLASS ::= { ... }`
    // or `myOid OBJECT IDENTIFIER ::= { ... }`
    match self.peek().kind {
      Assign => ()
      _ => {
        // Consume governing class/type up to `::=` and skip `{ ... }` or literal value
        while true {
          match self.peek().kind {
            Assign => {
              let _ = self.advance()
              break
            }
            Eof =>
              raise make_error(
                SchemaParse,
                SyntaxError,
                self.peek().offset,
                lhs_name,
                "expected '::=' in value or object-set assignment",
              )
            _ => {
              let _ = self.advance()
            }
          }
        }
        match self.peek().kind {
          LBrace => self.skip_braced_block(lhs_name)
          Number(v) => {
            if self.find_int_constant(lhs_name) is Some(_) {
              raise make_error(
                SchemaParse,
                DuplicateDefinition,
                self.peek().offset,
                lhs_name,
                "duplicate integer value assignment '\{lhs_name}'",
              )
            }
            let _ = self.advance()
            self.int_constants.push((lhs_name, v))
          }
          Ident(ref_name) => {
            let _ = self.advance()
            match self.find_int_constant(ref_name) {
              Some(v) => {
                if self.find_int_constant(lhs_name) is Some(_) {
                  raise make_error(
                    SchemaParse,
                    DuplicateDefinition,
                    self.peek().offset,
                    lhs_name,
                    "duplicate integer value assignment '\{lhs_name}'",
                  )
                }
                self.int_constants.push((lhs_name, v))
              }
              None => ()
            }
          }
          _ => {
            let _ = self.advance()
          }
        }
        continue
      }
    }
    self.expect_assign(lhs_name)
    // Case 3: Information Object Class `MY-CLASS ::= CLASS { ... } [WITH SYNTAX { ... }]`
    if self.is_keyword("CLASS") {
      let _ = self.advance()
      let cls = self.parse_ioc_class(lhs_name)
      self.ioc_classes.push(cls)
      continue
    }
    let body = self.parse_type(lhs_name, 0)
    let td = TypeDef::new(lhs_name, body)
    self.parsed_types.push(td)
    raw_types.push(td)
  }
  self.expect_keyword("END", module_name)
  match self.peek().kind {
    Eof => ()
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        module_name,
        "unexpected trailing tokens after 'END'",
      )
  }
  // Expand any parameterized type instantiations across `raw_types`
  let types : Array[TypeDef] = []
  for i = 0; i < raw_types.length(); i = i + 1 {
    let expanded = self.expand_param_placeholders(raw_types[i].body, 0)
    types.push(TypeDef::new(raw_types[i].name, expanded))
  }
  Schema::new(module_name, types, tagging_mode=Some(tagging_mode))
}

///|
fn AsnParser::parse_template_param_list(
  self : AsnParser,
  path : String,
) -> Array[String] raise {
  self.expect_lbrace(path)
  let params : Array[String] = []
  let mut expect_p = true
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !expect_p {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected ',' or '}' in template parameter list",
      )
    }
    let first = self.expect_ident(path)
    // Support optional governor `{ INTEGER : maxLen }` or plain `{ Payload }`
    let param_name = match self.peek().kind {
      Colon => {
        let _ = self.advance()
        self.expect_ident(path)
      }
      _ => first
    }
    params.push(param_name)
    expect_p = self.consume_comma()
  }
  if params.length() == 0 {
    raise make_error(
      SchemaParse,
      InvalidConstraint,
      self.peek().offset,
      path,
      "parameterized type parameter list cannot be empty",
    )
  }
  params
}

///|
/// Parse `CLASS { &id INTEGER UNIQUE, &Type OPTIONAL, ... } [WITH SYNTAX { ... }]`.
fn AsnParser::parse_ioc_class(
  self : AsnParser,
  class_name : String,
) -> IocClass raise {
  self.expect_lbrace(class_name)
  let fields : Array[IocField] = []
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    let tok = self.advance()
    let fname = match tok.kind {
      AmpIdent(s) => s
      _ =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          tok.offset,
          class_name,
          "expected '&field' inside CLASS definition",
        )
    }
    // Determine whether `&field` is an open type field (capitalized `&Type` with no governing type,
    // or followed directly by `,`, `}`, `OPTIONAL`, `DEFAULT`) or a fixed-type value field (`&id INTEGER ...`).
    let is_open_type_field = match self.peek().kind {
      Comma | RBrace => true
      Ident(kw) => kw == "OPTIONAL" || kw == "DEFAULT"
      _ => false
    }
    let ftype = if is_open_type_field {
      OpenType
    } else {
      self.parse_type("\{class_name}.&\{fname}", 0)
    }
    // Skip trailing `UNIQUE`, `OPTIONAL`, `DEFAULT ...` up to `,` or `}`
    while true {
      match self.peek().kind {
        Comma => {
          let _ = self.advance()
          break
        }
        RBrace => break
        LBrace => self.skip_braced_block(class_name)
        _ => {
          let _ = self.advance()
        }
      }
    }
    fields.push({ name: fname, field_type: ftype, })
  }
  if self.is_keyword("WITH") {
    let _ = self.advance()
    self.expect_keyword("SYNTAX", class_name)
    self.skip_braced_block(class_name)
  }
  { name: class_name, fields, }
}

///|
fn AsnParser::expand_param_placeholders(
  self : AsnParser,
  ty : AsnType,
  depth : Int32,
) -> AsnType raise {
  if depth > 64 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      "",
      "parameterized type expansion exceeded max depth (64)",
    )
  }
  match ty {
    TypeRef(name) => {
      for i = 0; i < self.param_apps.length(); i = i + 1 {
        let app = self.param_apps[i]
        if app.placeholder == name {
          let tpl = match self.find_template(app.template_name) {
            Some(t) => t
            None =>
              raise make_error(
                SchemaValidate,
                UnknownTypeRef,
                app.offset,
                app.path,
                "reference to undefined parameterized type '\{app.template_name}'",
              )
          }
          if tpl.params.length() != app.args.length() {
            raise make_error(
              SchemaValidate,
              InvalidConstraint,
              app.offset,
              app.path,
              "parameterized type '\{tpl.name}' expects \{tpl.params.length()} argument(s), got \{app.args.length()}",
            )
          }
          let expanded_args : Array[AsnType] = []
          for j = 0; j < app.args.length(); j = j + 1 {
            expanded_args.push(
              self.expand_param_placeholders(app.args[j], depth + 1),
            )
          }
          let subst = substitute_type_params(
            tpl.body,
            tpl.params,
            expanded_args,
          )
          return self.expand_param_placeholders(subst, depth + 1)
        }
      }
      ty
    }
    Tagged(tag, mode, inner) =>
      Tagged(tag, mode, self.expand_param_placeholders(inner, depth + 1))
    BitStringContaining(inner, sc) =>
      BitStringContaining(self.expand_param_placeholders(inner, depth + 1), sc)
    OctetStringContaining(inner, sc) =>
      OctetStringContaining(
        self.expand_param_placeholders(inner, depth + 1),
        sc,
      )
    SequenceOf(elem, sc) =>
      SequenceOf(self.expand_param_placeholders(elem, depth + 1), sc)
    SetOf(elem, sc) =>
      SetOf(self.expand_param_placeholders(elem, depth + 1), sc)
    Sequence(root, ext, exts) => {
      let (r2, x2) = self.expand_fields_and_exts(root, exts, depth + 1)
      Sequence(r2, ext, x2)
    }
    Set(root, ext, exts) => {
      let (r2, x2) = self.expand_fields_and_exts(root, exts, depth + 1)
      Set(r2, ext, x2)
    }
    Choice(root, ext, exts) => {
      let r2 : Array[ChoiceAlt] = []
      for i = 0; i < root.length(); i = i + 1 {
        r2.push(
          ChoiceAlt::new(
            root[i].name,
            self.expand_param_placeholders(root[i].alt_type, depth + 1),
          ),
        )
      }
      let x2 : Array[ChoiceAlt] = []
      for i = 0; i < exts.length(); i = i + 1 {
        x2.push(
          ChoiceAlt::new(
            exts[i].name,
            self.expand_param_placeholders(exts[i].alt_type, depth + 1),
          ),
        )
      }
      Choice(r2, ext, x2)
    }
    _ => ty
  }
}

///|
fn AsnParser::expand_fields_and_exts(
  self : AsnParser,
  root : Array[SeqField],
  exts : Array[SeqExtension],
  depth : Int32,
) -> (Array[SeqField], Array[SeqExtension]) raise {
  let r2 : Array[SeqField] = []
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    r2.push({
      ..f,
      field_type: self.expand_param_placeholders(f.field_type, depth),
    })
  }
  let x2 : Array[SeqExtension] = []
  for i = 0; i < exts.length(); i = i + 1 {
    match exts[i] {
      Single(f) =>
        x2.push(
          Single({
            ..f,
            field_type: self.expand_param_placeholders(f.field_type, depth),
          }),
        )
      Group(g) => {
        let g2 : Array[SeqField] = []
        for j = 0; j < g.length(); j = j + 1 {
          let gf = g[j]
          g2.push({
            ..gf,
            field_type: self.expand_param_placeholders(gf.field_type, depth),
          })
        }
        x2.push(Group(g2))
      }
    }
  }
  (r2, x2)
}

///|
fn substitute_type_params(
  ty : AsnType,
  params : Array[String],
  args : Array[AsnType],
) -> AsnType {
  match ty {
    TypeRef(name) => {
      for i = 0; i < params.length(); i = i + 1 {
        if params[i] == name {
          return args[i]
        }
      }
      ty
    }
    Tagged(tag, mode, inner) =>
      Tagged(tag, mode, substitute_type_params(inner, params, args))
    BitStringContaining(inner, sc) =>
      BitStringContaining(substitute_type_params(inner, params, args), sc)
    OctetStringContaining(inner, sc) =>
      OctetStringContaining(substitute_type_params(inner, params, args), sc)
    SequenceOf(elem, sc) =>
      SequenceOf(substitute_type_params(elem, params, args), sc)
    SetOf(elem, sc) => SetOf(substitute_type_params(elem, params, args), sc)
    Sequence(root, ext, exts) => {
      let (r2, x2) = substitute_seq_fields(root, exts, params, args)
      Sequence(r2, ext, x2)
    }
    Set(root, ext, exts) => {
      let (r2, x2) = substitute_seq_fields(root, exts, params, args)
      Set(r2, ext, x2)
    }
    Choice(root, ext, exts) => {
      let r2 : Array[ChoiceAlt] = []
      for i = 0; i < root.length(); i = i + 1 {
        r2.push(
          ChoiceAlt::new(
            root[i].name,
            substitute_type_params(root[i].alt_type, params, args),
          ),
        )
      }
      let x2 : Array[ChoiceAlt] = []
      for i = 0; i < exts.length(); i = i + 1 {
        x2.push(
          ChoiceAlt::new(
            exts[i].name,
            substitute_type_params(exts[i].alt_type, params, args),
          ),
        )
      }
      Choice(r2, ext, x2)
    }
    _ => ty
  }
}

///|
fn substitute_seq_fields(
  root : Array[SeqField],
  exts : Array[SeqExtension],
  params : Array[String],
  args : Array[AsnType],
) -> (Array[SeqField], Array[SeqExtension]) {
  let r2 : Array[SeqField] = []
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    r2.push({
      ..f,
      field_type: substitute_type_params(f.field_type, params, args),
    })
  }
  let x2 : Array[SeqExtension] = []
  for i = 0; i < exts.length(); i = i + 1 {
    match exts[i] {
      Single(f) =>
        x2.push(
          Single({
            ..f,
            field_type: substitute_type_params(f.field_type, params, args),
          }),
        )
      Group(g) => {
        let g2 : Array[SeqField] = []
        for j = 0; j < g.length(); j = j + 1 {
          let gf = g[j]
          g2.push({
            ..gf,
            field_type: substitute_type_params(gf.field_type, params, args),
          })
        }
        x2.push(Group(g2))
      }
    }
  }
  (r2, x2)
}

///|
/// Parse an optional ASN.1 tag prefix `[0]`, `[APPLICATION 1] IMPLICIT`, `[UNIVERSAL 9]`, `[PRIVATE 2] EXPLICIT`.
fn AsnParser::parse_optional_tag(
  self : AsnParser,
  path : String,
) -> (AsnTag, TaggingMode?)? raise {
  match self.peek().kind {
    LBracket => ()
    _ => return None
  }
  let start = self.advance().offset // '['
  let mut tag_class = ContextSpecific
  match self.peek().kind {
    Ident(cls_kw) =>
      if cls_kw == "UNIVERSAL" {
        let _ = self.advance()
        tag_class = Universal
      } else if cls_kw == "APPLICATION" {
        let _ = self.advance()
        tag_class = Application
      } else if cls_kw == "PRIVATE" {
        let _ = self.advance()
        tag_class = Private
      }
    _ => ()
  }
  let num64 = self.expect_number(path)
  if num64 < 0L || num64 > 2147483647L {
    raise make_error(
      SchemaParse,
      InvalidConstraint,
      start,
      path,
      "invalid tag number \{num64}",
    )
  }
  let close_tok = self.advance()
  match close_tok.kind {
    RBracket => ()
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        start,
        path,
        "unterminated tag '[...]', expected ']'",
      )
  }
  let mut mode : TaggingMode? = None
  if self.is_keyword("IMPLICIT") {
    let _ = self.advance()
    mode = Some(ImplicitTags)
  } else if self.is_keyword("EXPLICIT") {
    let _ = self.advance()
    mode = Some(ExplicitTags)
  }
  Some((AsnTag::new(tag_class, num64.to_int()), mode))
}

///|
fn AsnParser::parse_type(
  self : AsnParser,
  path : String,
  depth : Int32,
) -> AsnType raise {
  if depth > 64 {
    raise make_error(
      Budget,
      BudgetExceeded,
      self.peek().offset,
      path,
      "ASN.1 type nesting exceeds parser limit (64)",
    )
  }
  match self.parse_optional_tag(path) {
    Some((tag, mode)) => {
      let inner = self.parse_type(path, depth + 1)
      return Tagged(tag, mode, inner)
    }
    None => ()
  }
  let tok = self.advance()
  let kw = match tok.kind {
    Ident(s) => s
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected ASN.1 type name",
      )
  }
  if kw == "BOOLEAN" {
    Boolean
  } else if kw == "NULL" {
    Null
  } else if kw == "INTEGER" {
    match self.peek().kind {
      LBrace => self.skip_braced_block(path)
      _ => ()
    }
    let ic = self.parse_optional_int_constraint(path)
    Integer(ic)
  } else if kw == "REAL" {
    let base10 = self.parse_optional_real_constraint(path)
    Real(base10)
  } else if kw == "ENUMERATED" {
    self.parse_enumerated(path)
  } else if kw == "BIT" {
    self.expect_keyword("STRING", path)
    let mut named_bits : Array[EnumItem]? = None
    match self.peek().kind {
      LBrace => named_bits = Some(self.parse_named_bit_list(path))
      _ => ()
    }
    let (sc, containing) = self.parse_size_and_containing(path, depth + 1)
    match containing {
      Some(target) => BitStringContaining(target, sc)
      None =>
        match named_bits {
          Some(nb) => BitStringNamed(nb, sc)
          None => BitString(sc)
        }
    }
  } else if kw == "OCTET" {
    self.expect_keyword("STRING", path)
    let (sc, containing) = self.parse_size_and_containing(path, depth + 1)
    match containing {
      Some(target) => OctetStringContaining(target, sc)
      None => OctetString(sc)
    }
  } else if kw == "OBJECT" {
    self.expect_keyword("IDENTIFIER", path)
    ObjectIdentifier
  } else if kw == "RELATIVE-OID" {
    RelativeOid
  } else if kw == "OID-IRI" {
    OidIri
  } else if kw == "RELATIVE-OID-IRI" {
    RelativeOidIri
  } else if kw == "EXTERNAL" {
    External
  } else if kw == "EMBEDDED" {
    self.expect_keyword("PDV", path)
    EmbeddedPdv
  } else if kw == "CHARACTER" {
    self.expect_keyword("STRING", path)
    CharacterString
  } else if kw == "TIME" {
    match self.peek().kind {
      LParen => self.skip_paren_block(path)
      _ => ()
    }
    Time
  } else if kw == "DATE" {
    Date
  } else if kw == "TIME-OF-DAY" {
    TimeOfDay
  } else if kw == "DATE-TIME" {
    DateTime
  } else if kw == "DURATION" {
    Duration
  } else if kw == "OPEN_TYPE" || kw == "ANY" {
    if self.is_keyword("DEFINED") {
      let _ = self.advance()
      self.expect_keyword("BY", path)
      let _ = self.expect_ident(path)
    }
    OpenType
  } else if kw == "IA5String" {
    self.parse_string_type(IA5String, path)
  } else if kw == "VisibleString" {
    self.parse_string_type(VisibleString, path)
  } else if kw == "ISO646String" {
    self.parse_string_type(ISO646String, path)
  } else if kw == "NumericString" {
    self.parse_string_type(NumericString, path)
  } else if kw == "PrintableString" {
    self.parse_string_type(PrintableString, path)
  } else if kw == "BMPString" {
    self.parse_string_type(BMPString, path)
  } else if kw == "UniversalString" {
    self.parse_string_type(UniversalString, path)
  } else if kw == "UTF8String" {
    self.parse_string_type(UTF8String, path)
  } else if kw == "GeneralString" {
    self.parse_string_type(GeneralString, path)
  } else if kw == "GraphicString" {
    self.parse_string_type(GraphicString, path)
  } else if kw == "TeletexString" || kw == "T61String" {
    self.parse_string_type(TeletexString, path)
  } else if kw == "VideotexString" {
    self.parse_string_type(VideotexString, path)
  } else if kw == "ObjectDescriptor" {
    self.parse_string_type(ObjectDescriptor, path)
  } else if kw == "GeneralizedTime" {
    self.parse_string_type(GeneralizedTime, path)
  } else if kw == "UTCTime" {
    self.parse_string_type(UTCTime, path)
  } else if kw == "SEQUENCE" {
    self.parse_seq_or_seq_of(path, depth + 1, false)
  } else if kw == "SET" {
    self.parse_seq_or_seq_of(path, depth + 1, true)
  } else if kw == "CHOICE" {
    self.parse_choice(path, depth + 1)
  } else {
    // Check for Information Object Class field reference `MY-CLASS.&field ({MySet}{@id})`
    match self.peek().kind {
      Dot => {
        let _ = self.advance()
        let ftok = self.advance()
        let fname = match ftok.kind {
          AmpIdent(s) => s
          _ =>
            raise make_error(
              SchemaParse,
              SyntaxError,
              ftok.offset,
              path,
              "expected '&field' after '\{kw}.'",
            )
        }
        // Optional table constraint `({MySet})` or `({MySet}{@id})`
        match self.peek().kind {
          LParen => self.skip_paren_block(path)
          _ => ()
        }
        match self.find_ioc_field(kw, fname) {
          Some(resolved) => resolved
          None =>
            raise make_error(
              SchemaValidate,
              UnknownTypeRef,
              tok.offset,
              path,
              "unknown Information Object Class field '\{kw}.&\{fname}'",
            )
        }
      }
      LBrace => {
        // Parameterized type instantiation `TemplateName { Arg1, Arg2 }`
        // Note: disambiguate from value block only if followed by type arguments;
        // inside a type position after an identifier, `{ ... }` is always template instantiation!
        let args = self.parse_template_type_args(path, depth + 1)
        let id = self.next_placeholder_id
        self.next_placeholder_id = id + 1
        let ph = "__param_inst_\{id}"
        self.param_apps.push({
          placeholder: ph,
          template_name: kw,
          args,
          offset: tok.offset,
          path,
        })
        TypeRef(ph)
      }
      _ => TypeRef(kw)
    }
  }
}

///|
fn AsnParser::parse_template_type_args(
  self : AsnParser,
  path : String,
  depth : Int32,
) -> Array[AsnType] raise {
  self.expect_lbrace(path)
  let args : Array[AsnType] = []
  let mut expect_a = true
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !expect_a {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected ',' or '}' in parameterized type arguments",
      )
    }
    args.push(self.parse_type(path, depth))
    expect_a = self.consume_comma()
  }
  args
}

///|
fn AsnParser::parse_seq_or_seq_of(
  self : AsnParser,
  path : String,
  depth : Int32,
  is_set : Bool,
) -> AsnType raise {
  let kw_name = if is_set { "SET" } else { "SEQUENCE" }
  match self.peek().kind {
    LBrace =>
      if is_set {
        let (root, ext, exts) = self.parse_sequence_body(path, depth, "SET")
        Set(root, ext, exts)
      } else {
        let (root, ext, exts) = self.parse_sequence_body(
          path, depth, "SEQUENCE",
        )
        Sequence(root, ext, exts)
      }
    LParen => {
      let sc = self.parse_optional_size_constraint(path)
      self.expect_keyword("OF", path)
      let elem = self.parse_type("\{path}[]", depth)
      if is_set {
        SetOf(elem, sc)
      } else {
        SequenceOf(elem, sc)
      }
    }
    Ident(s) =>
      if s == "OF" {
        let _ = self.advance()
        let elem = self.parse_type("\{path}[]", depth)
        if is_set {
          SetOf(elem, Unbounded)
        } else {
          SequenceOf(elem, Unbounded)
        }
      } else if s == "SIZE" {
        let _ = self.advance()
        let sc = self.parse_size_inner(path)
        self.expect_keyword("OF", path)
        let elem = self.parse_type("\{path}[]", depth)
        if is_set {
          SetOf(elem, sc)
        } else {
          SequenceOf(elem, sc)
        }
      } else {
        raise make_error(
          SchemaParse,
          SyntaxError,
          self.peek().offset,
          path,
          "unexpected token '\{s}' after \{kw_name}",
        )
      }
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected '{', 'OF', or '(SIZE ...)' after \{kw_name}",
      )
  }
}

///|
fn AsnParser::parse_optional_real_constraint(
  self : AsnParser,
  path : String,
) -> Bool raise {
  match self.peek().kind {
    LParen => ()
    _ => return false
  }
  let start = self.advance().offset // '('
  let mut depth = 1
  let mut base10 = false
  while depth > 0 {
    let tok = self.advance()
    match tok.kind {
      LParen => depth = depth + 1
      RParen => depth = depth - 1
      Ident(s) =>
        if s == "base" {
          match (self.peek().kind, self.peek_at(1).kind) {
            (LParen, Number(10L)) => base10 = true
            _ => ()
          }
        }
      Eof =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          path,
          "unterminated REAL constraint '(...)'",
        )
      _ => ()
    }
  }
  base10
}

///|
fn AsnParser::parse_named_bit_list(
  self : AsnParser,
  path : String,
) -> Array[EnumItem] raise {
  self.expect_lbrace(path)
  let out : Array[EnumItem] = []
  let mut expect_item = true
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !expect_item {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected ',' or '}' in BIT STRING named-bit list",
      )
    }
    let name = self.expect_ident(path)
    self.expect_lparen(path)
    let pos = self.expect_number(path)
    self.expect_rparen(path)
    out.push(EnumItem::new(name, pos))
    expect_item = self.consume_comma()
  }
  out
}

///|
/// Parse optional `(SIZE (...))` and/or `(CONTAINING TargetType)` constraints on `BIT STRING` or `OCTET STRING`.
fn AsnParser::parse_size_and_containing(
  self : AsnParser,
  path : String,
  depth : Int32,
) -> (SizeConstraint, AsnType?) raise {
  let mut sc : SizeConstraint = Unbounded
  let mut containing : AsnType? = None
  while true {
    match self.peek().kind {
      LParen => ()
      _ => break
    }
    let _ = self.advance() // '('
    if self.is_keyword("SIZE") {
      let _ = self.advance()
      sc = self.parse_size_inner(path)
      self.expect_rparen(path)
    } else if self.is_keyword("CONTAINING") {
      let _ = self.advance()
      let target = self.parse_type("\{path}.<containing>", depth)
      // Optional `ENCODED BY ...` inside `(CONTAINING Target ENCODED BY ...)`
      if self.is_keyword("ENCODED") {
        let _ = self.advance()
        self.expect_keyword("BY", path)
        match self.peek().kind {
          LBrace => self.skip_braced_block(path)
          _ => {
            let _ = self.advance()
          }
        }
      }
      self.expect_rparen(path)
      containing = Some(target)
    } else {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected 'SIZE' or 'CONTAINING' inside BIT/OCTET STRING constraint",
      )
    }
  }
  (sc, containing)
}

///|
fn AsnParser::skip_braced_block(self : AsnParser, path : String) -> Unit raise {
  let start = self.peek().offset
  self.expect_lbrace(path)
  let mut depth = 1
  while depth > 0 {
    let tok = self.advance()
    match tok.kind {
      LBrace => depth = depth + 1
      RBrace => depth = depth - 1
      Eof =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          path,
          "unterminated '{ ... }' block",
        )
      _ => ()
    }
  }
}

///|
fn AsnParser::skip_paren_block(self : AsnParser, path : String) -> Unit raise {
  let start = self.peek().offset
  self.expect_lparen(path)
  let mut depth = 1
  while depth > 0 {
    let tok = self.advance()
    match tok.kind {
      LParen => depth = depth + 1
      RParen => depth = depth - 1
      Eof =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          path,
          "unterminated '( ... )' block",
        )
      _ => ()
    }
  }
}

///|
fn AsnParser::parse_optional_int_constraint(
  self : AsnParser,
  path : String,
) -> IntConstraint raise {
  match self.peek().kind {
    LParen => ()
    _ => return Unconstrained
  }
  let _ = self.advance() // '('
  let mut is_min = false
  let lb = if self.is_keyword("MIN") {
    let _ = self.advance()
    is_min = true
    0L
  } else {
    self.expect_int_value(path)
  }
  let mut is_semi = false
  let mut ub = lb
  match self.peek().kind {
    DotDot => {
      let _ = self.advance()
      if self.is_keyword("MAX") {
        let _ = self.advance()
        is_semi = true
      } else {
        ub = self.expect_int_value(path)
      }
    }
    _ => ()
  }
  let mut extensible = false
  if self.consume_comma() {
    match self.peek().kind {
      Ellipsis => {
        let _ = self.advance()
        extensible = true
      }
      _ =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          self.peek().offset,
          path,
          "expected '...' after ',' in INTEGER constraint",
        )
    }
  }
  self.expect_rparen(path)
  if is_min {
    Unconstrained
  } else if is_semi {
    SemiConstrained(lb, extensible)
  } else {
    Constrained(lb, ub, extensible)
  }
}

///|
fn AsnParser::parse_optional_size_constraint(
  self : AsnParser,
  path : String,
) -> SizeConstraint raise {
  match self.peek().kind {
    LParen => ()
    _ => return Unbounded
  }
  let _ = self.advance() // '('
  self.expect_keyword("SIZE", path)
  let sc = self.parse_size_inner(path)
  self.expect_rparen(path)
  sc
}

///|
fn AsnParser::parse_size_inner(
  self : AsnParser,
  path : String,
) -> SizeConstraint raise {
  self.expect_lparen(path)
  let min64 = self.expect_int_value(path)
  if min64 < 0L || min64 > 2147483647L {
    raise make_error(
      SchemaParse,
      InvalidConstraint,
      self.peek().offset,
      path,
      "SIZE lower bound \{min64} outside valid Int range",
    )
  }
  let min = min64.to_int()
  let mut is_semi = false
  let mut max = min
  match self.peek().kind {
    DotDot => {
      let _ = self.advance()
      if self.is_keyword("MAX") {
        let _ = self.advance()
        is_semi = true
      } else {
        let max64 = self.expect_int_value(path)
        if max64 < 0L || max64 > 2147483647L {
          raise make_error(
            SchemaParse,
            InvalidConstraint,
            self.peek().offset,
            path,
            "SIZE upper bound \{max64} outside valid Int range",
          )
        }
        max = max64.to_int()
      }
    }
    _ => ()
  }
  let mut extensible = false
  if self.consume_comma() {
    match self.peek().kind {
      Ellipsis => {
        let _ = self.advance()
        extensible = true
      }
      _ =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          self.peek().offset,
          path,
          "expected '...' after ',' in SIZE constraint",
        )
    }
  }
  self.expect_rparen(path)
  if is_semi {
    SemiConstrained(min, extensible)
  } else {
    Bounded(min, max, extensible)
  }
}

///|
/// Parse string constraints `(FROM (...))` and `(SIZE (...))` in any order.
fn AsnParser::parse_string_type(
  self : AsnParser,
  kind : StringKind,
  path : String,
) -> AsnType raise {
  let mut size : SizeConstraint = Unbounded
  let mut permitted : String? = None
  while true {
    match self.peek().kind {
      LParen => ()
      _ => break
    }
    let _ = self.advance() // '('
    if self.is_keyword("SIZE") {
      let _ = self.advance()
      size = self.parse_size_inner(path)
      self.expect_rparen(path)
    } else if self.is_keyword("FROM") {
      let _ = self.advance()
      let alpha = self.parse_from_alphabet(path)
      permitted = Some(alpha)
      self.expect_rparen(path)
    } else {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected 'SIZE' or 'FROM' inside string constraint",
      )
    }
  }
  RestrictedString(kind, size, permitted)
}

///|
/// Parse `("A".."Z" | "0".."9" | "-")` or `("0123456789ABCDEF")` inside `FROM(...)`.
fn AsnParser::parse_from_alphabet(
  self : AsnParser,
  path : String,
) -> String raise {
  self.expect_lparen(path)
  let sb = StringBuilder()
  while true {
    let tok = self.advance()
    let s = match tok.kind {
      StrLit(lit) => lit
      _ =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          tok.offset,
          path,
          "expected string literal in FROM(...) alphabet",
        )
    }
    match self.peek().kind {
      DotDot => {
        let _ = self.advance()
        let tok2 = self.advance()
        let s2 = match tok2.kind {
          StrLit(lit) => lit
          _ =>
            raise make_error(
              SchemaParse,
              SyntaxError,
              tok2.offset,
              path,
              "expected upper bound string literal after '..' in FROM(...)",
            )
        }
        let c1 = single_char_code(s, tok.offset, path)
        let c2 = single_char_code(s2, tok2.offset, path)
        if c1 > c2 {
          raise make_error(
            SchemaParse,
            InvalidConstraint,
            tok.offset,
            path,
            "invalid FROM character range: start > end",
          )
        }
        for c = c1; c <= c2; c = c + 1 {
          match c.to_char() {
            Some(ch) => sb.write_char(ch)
            None => ()
          }
        }
      }
      _ => sb.write_string(s)
    }
    match self.peek().kind {
      Pipe => {
        let _ = self.advance()
        continue
      }
      _ => break
    }
  }
  self.expect_rparen(path)
  sb.to_string()
}

///|
fn single_char_code(s : String, offset : Int32, path : String) -> Int32 raise {
  let mut count = 0
  let mut code = 0
  for ch in s {
    code = ch.to_int()
    count = count + 1
  }
  if count != 1 {
    raise make_error(
      SchemaParse,
      InvalidConstraint,
      offset,
      path,
      "FROM range endpoint must be a single character, got '\{s}'",
    )
  }
  code
}

///|
fn AsnParser::parse_enumerated(
  self : AsnParser,
  path : String,
) -> AsnType raise {
  self.expect_lbrace(path)
  let root : Array[EnumItem] = []
  let exts : Array[EnumItem] = []
  let mut extensible = false
  let mut next_val : Int64 = 0L
  let mut expect_item = true
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !expect_item {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected ',' or '}' in ENUMERATED",
      )
    }
    match self.peek().kind {
      Ellipsis => {
        let _ = self.advance()
        extensible = true
      }
      _ => {
        let name = self.expect_ident(path)
        let val : Int64 = match self.peek().kind {
          LParen => {
            let _ = self.advance()
            let v = self.expect_number(path)
            self.expect_rparen(path)
            v
          }
          _ => next_val
        }
        next_val = val + 1L
        let item = EnumItem::new(name, val)
        if extensible {
          exts.push(item)
        } else {
          root.push(item)
        }
      }
    }
    expect_item = self.consume_comma()
  }
  Enumerated(root, extensible, exts)
}

///|
fn AsnParser::parse_sequence_body(
  self : AsnParser,
  path : String,
  depth : Int32,
  kw_label : String,
) -> (Array[SeqField], Bool, Array[SeqExtension]) raise {
  self.expect_lbrace(path)
  let root : Array[SeqField] = []
  let exts : Array[SeqExtension] = []
  let mut extensible = false
  let mut saw_end_ellipsis = false
  let mut expect_item = true
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !expect_item {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected ',' or '}' in \{kw_label}",
      )
    }
    match self.peek().kind {
      Ellipsis => {
        let _ = self.advance()
        if !extensible {
          extensible = true
        } else {
          saw_end_ellipsis = true
        }
      }
      LBracket2 => {
        if !extensible || saw_end_ellipsis {
          raise make_error(
            SchemaParse,
            SyntaxError,
            self.peek().offset,
            path,
            "extension group '[[ ... ]]' is only valid after '...'",
          )
        }
        let _ = self.advance()
        let group : Array[SeqField] = []
        let mut expect_g = true
        while true {
          match self.peek().kind {
            RBracket2 => {
              let _ = self.advance()
              break
            }
            _ => ()
          }
          if !expect_g {
            raise make_error(
              SchemaParse,
              SyntaxError,
              self.peek().offset,
              path,
              "expected ',' or ']]' in extension group",
            )
          }
          group.push(self.parse_seq_field(path, depth))
          expect_g = self.consume_comma()
        }
        exts.push(Group(group))
      }
      _ => {
        let field = self.parse_seq_field(path, depth)
        if extensible && !saw_end_ellipsis {
          exts.push(Single(field))
        } else {
          root.push(field)
        }
      }
    }
    expect_item = self.consume_comma()
  }
  (root, extensible, exts)
}

///|
fn AsnParser::parse_seq_field(
  self : AsnParser,
  path : String,
  depth : Int32,
) -> SeqField raise {
  let name = self.expect_ident(path)
  let field_path = "\{path}.\{name}"
  let field_type = self.parse_type(field_path, depth)
  let mut optional = false
  let mut default_val : DefaultVal? = None
  if self.is_keyword("OPTIONAL") {
    let _ = self.advance()
    optional = true
  } else if self.is_keyword("DEFAULT") {
    let _ = self.advance()
    default_val = Some(self.parse_default_val(field_type, field_path))
  }
  { name, field_type, optional, default_val, }
}

///|
fn AsnParser::parse_default_val(
  self : AsnParser,
  field_type : AsnType,
  path : String,
) -> DefaultVal raise {
  let tok = self.advance()
  match tok.kind {
    Number(v) => DefInt(v)
    FloatLit(d) => DefReal(d)
    StrLit(s) => DefString(s)
    BitHexLit(raw, is_hex) =>
      if is_hex {
        DefOctetHex(hex_to_bytes_inner(raw))
      } else {
        let (bytes, bit_len) = bin_string_to_bitstring_inner(raw, path)
        DefBitString(bytes, bit_len)
      }
    LBrace => {
      // Could be OID default `{ iso(1) member-body(2) 840 }` or named-bit set `{ read, exec }`
      let stripped = self.resolve_parsed_type(field_type, 0)
      match stripped {
        BitStringNamed(named_bits, sc) => {
          let names : Array[PerValue] = []
          while true {
            match self.peek().kind {
              RBrace => {
                let _ = self.advance()
                break
              }
              _ => ()
            }
            let id = self.expect_ident(path)
            names.push(StrVal(id))
            let _ = self.consume_comma()
          }
          let (bytes, bit_len) = coerce_named_bitstring(
            SeqOfVal(names),
            named_bits,
            sc,
            path,
          )
          DefBitString(bytes, bit_len)
        }
        _ => {
          // Reconstruct OID curly literal `{ ... }`
          let sb = StringBuilder()
          sb.write_string("{ ")
          while true {
            let t = self.advance()
            match t.kind {
              RBrace => break
              Number(n) => sb.write_string("\{n} ")
              Ident(id) => {
                sb.write_string(id)
                match self.peek().kind {
                  LParen => {
                    let _ = self.advance()
                    let num = self.expect_number(path)
                    self.expect_rparen(path)
                    sb.write_string("(\{num}) ")
                  }
                  _ => sb.write_char(' ')
                }
              }
              Eof =>
                raise make_error(
                  SchemaParse,
                  SyntaxError,
                  tok.offset,
                  path,
                  "unterminated DEFAULT '{ ... }' value",
                )
              _ => ()
            }
          }
          sb.write_char('}')
          let raw_oid = sb.to_string()
          let is_rel = match stripped {
            RelativeOid => true
            _ => false
          }
          if is_rel {
            let (norm, _) = encode_relative_oid_octets(
              raw_oid,
              SchemaParse,
              tok.offset,
              path,
            )
            DefOid(norm)
          } else {
            let (norm, _) = encode_oid_octets(
              raw_oid,
              SchemaParse,
              tok.offset,
              path,
            )
            DefOid(norm)
          }
        }
      }
    }
    Ident(s) =>
      if s == "TRUE" {
        DefBool(true)
      } else if s == "FALSE" {
        DefBool(false)
      } else if s == "NULL" {
        DefNull
      } else if s == "PLUS-INFINITY" {
        DefReal(real_pos_inf())
      } else if s == "MINUS-INFINITY" {
        DefReal(real_neg_inf())
      } else if s == "NOT-A-NUMBER" {
        DefReal(real_nan())
      } else {
        let stripped = self.resolve_parsed_type(field_type, 0)
        match (stripped, self.find_int_constant(s)) {
          (Integer(_), Some(v)) => DefInt(v)
          _ => DefIdent(s)
        }
      }
    _ =>
      raise make_error(
        SchemaParse,
        SyntaxError,
        tok.offset,
        path,
        "expected DEFAULT literal value",
      )
  }
}

///|
fn AsnParser::parse_choice(
  self : AsnParser,
  path : String,
  depth : Int32,
) -> AsnType raise {
  self.expect_lbrace(path)
  let root : Array[ChoiceAlt] = []
  let exts : Array[ChoiceAlt] = []
  let mut extensible = false
  let mut saw_end_ellipsis = false
  let mut expect_item = true
  while true {
    match self.peek().kind {
      RBrace => {
        let _ = self.advance()
        break
      }
      _ => ()
    }
    if !expect_item {
      raise make_error(
        SchemaParse,
        SyntaxError,
        self.peek().offset,
        path,
        "expected ',' or '}' in CHOICE",
      )
    }
    match self.peek().kind {
      Ellipsis => {
        let _ = self.advance()
        if !extensible {
          extensible = true
        } else {
          saw_end_ellipsis = true
        }
      }
      _ => {
        let name = self.expect_ident(path)
        let alt_type = self.parse_type("\{path}.\{name}", depth)
        let alt = ChoiceAlt::new(name, alt_type)
        if extensible && !saw_end_ellipsis {
          exts.push(alt)
        } else {
          root.push(alt)
        }
      }
    }
    expect_item = self.consume_comma()
  }
  Choice(root, extensible, exts)
}
