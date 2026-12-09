///|
/// Token kinds for the ASN.1 subset lexer.
priv enum AsnTokKind {
  Ident(String)
  Number(Int64)
  StrLit(String)
  Assign // ::=
  Ellipsis // ...
  DotDot // ..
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
    // `::=`
    if ch == ':' && i + 2 < n && chars[i + 1] == ':' && chars[i + 2] == '=' {
      tokens.push({ kind: Assign, offset: i, })
      i = i + 3
      continue
    }
    // `...` or `..`
    if ch == '.' {
      if i + 2 < n && chars[i + 1] == '.' && chars[i + 2] == '.' {
        tokens.push({ kind: Ellipsis, offset: i, })
        i = i + 3
        continue
      }
      if i + 1 < n && chars[i + 1] == '.' {
        tokens.push({ kind: DotDot, offset: i, })
        i = i + 2
        continue
      }
      raise make_error(
        SchemaParse,
        SyntaxError,
        i,
        "",
        "unexpected single '.' in ASN.1 input",
      )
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
    if ch == '|' {
      tokens.push({ kind: Pipe, offset: i, })
      i = i + 1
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
    // Signed or unsigned integer literal
    if is_ascii_digit(ch) ||
      (ch == '-' && i + 1 < n && is_ascii_digit(chars[i + 1])) {
      let start = i
      let negative = ch == '-'
      if negative {
        i = i + 1
      }
      let mut acc : UInt64 = 0UL
      let mut digits = 0
      while i < n && is_ascii_digit(chars[i]) {
        let d = (chars[i].to_int() - '0'.to_int()).to_uint64()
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
        digits = digits + 1
        i = i + 1
      }
      if digits == 0 {
        raise make_error(
          SchemaParse,
          SyntaxError,
          start,
          "",
          "expected digits after '-'",
        )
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
    // Identifier / keyword (letters, digits, hyphens, underscores; cannot end on double hyphen)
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
priv struct AsnParser {
  tokens : Array[AsnTok]
  mut pos : Int32
}

///|
fn AsnParser::peek(self : AsnParser) -> AsnTok {
  self.tokens[self.pos]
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
    let p : AsnParser = { tokens, pos: 0, }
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
    let p : AsnParser = { tokens, pos: 0, }
    Ok(p.parse_module())
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn AsnParser::parse_module(self : AsnParser) -> Schema raise {
  let module_name = self.expect_ident("")
  // Optional OID `{ ... }` after module name
  match self.peek().kind {
    LBrace => {
      let _ = self.advance()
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
              tok.offset,
              module_name,
              "unterminated module OID header",
            )
          _ => ()
        }
      }
    }
    _ => ()
  }
  self.expect_keyword("DEFINITIONS", module_name)
  let mut automatic_tags = false
  if self.is_keyword("AUTOMATIC") {
    let _ = self.advance()
    self.expect_keyword("TAGS", module_name)
    automatic_tags = true
  } else if self.is_keyword("IMPLICIT") || self.is_keyword("EXPLICIT") {
    let _ = self.advance()
    self.expect_keyword("TAGS", module_name)
  }
  if self.is_keyword("EXTENSIBILITY") {
    let _ = self.advance()
    self.expect_keyword("IMPLIED", module_name)
  }
  self.expect_assign(module_name)
  self.expect_keyword("BEGIN", module_name)
  let types : Array[TypeDef] = []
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
    let type_name = self.expect_ident(module_name)
    self.expect_assign(type_name)
    let body = self.parse_type(type_name, 0)
    types.push(TypeDef::new(type_name, body))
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
  Schema::new(module_name, types, automatic_tags~)
}

///|
/// Skip an optional ASN.1 tag prefix like `[0]` or `[APPLICATION 1] IMPLICIT`.
fn AsnParser::skip_optional_tag(self : AsnParser, path : String) -> Unit raise {
  match self.peek().kind {
    LBracket => {
      let start = self.advance().offset
      let mut closed = false
      while !closed {
        let tok = self.advance()
        match tok.kind {
          RBracket => closed = true
          Eof =>
            raise make_error(
              SchemaParse,
              SyntaxError,
              start,
              path,
              "unterminated tag '[...]'",
            )
          _ => ()
        }
      }
      if self.is_keyword("IMPLICIT") || self.is_keyword("EXPLICIT") {
        let _ = self.advance()
      }
    }
    _ => ()
  }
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
  self.skip_optional_tag(path)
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
    // Optional named numbers `{ zero(0), one(1) }` skipped
    match self.peek().kind {
      LBrace => self.skip_braced_block(path)
      _ => ()
    }
    let ic = self.parse_optional_int_constraint(path)
    Integer(ic)
  } else if kw == "ENUMERATED" {
    self.parse_enumerated(path)
  } else if kw == "BIT" {
    self.expect_keyword("STRING", path)
    // Optional named bits `{ flagA(0), flagB(1) }` skipped
    match self.peek().kind {
      LBrace => self.skip_braced_block(path)
      _ => ()
    }
    let sc = self.parse_optional_size_constraint(path)
    BitString(sc)
  } else if kw == "OCTET" {
    self.expect_keyword("STRING", path)
    let sc = self.parse_optional_size_constraint(path)
    OctetString(sc)
  } else if kw == "IA5String" {
    self.parse_string_type(IA5String, path)
  } else if kw == "VisibleString" {
    self.parse_string_type(VisibleString, path)
  } else if kw == "NumericString" {
    self.parse_string_type(NumericString, path)
  } else if kw == "PrintableString" {
    self.parse_string_type(PrintableString, path)
  } else if kw == "UTF8String" {
    self.parse_string_type(UTF8String, path)
  } else if kw == "SEQUENCE" {
    // Could be `SEQUENCE { ... }`, `SEQUENCE OF T`, `SEQUENCE (SIZE (...)) OF T`, or `SEQUENCE SIZE (...) OF T`
    match self.peek().kind {
      LBrace => self.parse_sequence(path, depth + 1)
      LParen => {
        let sc = self.parse_optional_size_constraint(path)
        self.expect_keyword("OF", path)
        let elem = self.parse_type("\{path}[]", depth + 1)
        SequenceOf(elem, sc)
      }
      Ident(s) =>
        if s == "OF" {
          let _ = self.advance()
          let elem = self.parse_type("\{path}[]", depth + 1)
          SequenceOf(elem, Unbounded)
        } else if s == "SIZE" {
          let _ = self.advance()
          let sc = self.parse_size_inner(path)
          self.expect_keyword("OF", path)
          let elem = self.parse_type("\{path}[]", depth + 1)
          SequenceOf(elem, sc)
        } else {
          raise make_error(
            SchemaParse,
            SyntaxError,
            self.peek().offset,
            path,
            "unexpected token '\{s}' after SEQUENCE",
          )
        }
      _ =>
        raise make_error(
          SchemaParse,
          SyntaxError,
          self.peek().offset,
          path,
          "expected '{', 'OF', or '(SIZE ...)' after SEQUENCE",
        )
    }
  } else if kw == "CHOICE" {
    self.parse_choice(path, depth + 1)
  } else {
    TypeRef(kw)
  }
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
fn AsnParser::parse_optional_int_constraint(
  self : AsnParser,
  path : String,
) -> IntConstraint raise {
  match self.peek().kind {
    LParen => ()
    _ => return Unconstrained
  }
  let _ = self.advance() // '('
  let lb = self.expect_number(path)
  let mut is_semi = false
  let mut ub = lb
  match self.peek().kind {
    DotDot => {
      let _ = self.advance()
      if self.is_keyword("MAX") {
        let _ = self.advance()
        is_semi = true
      } else {
        ub = self.expect_number(path)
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
  if is_semi {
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
  let min64 = self.expect_number(path)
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
        let max64 = self.expect_number(path)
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
          sb.write_char(c.to_char().unwrap())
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
fn AsnParser::parse_sequence(
  self : AsnParser,
  path : String,
  depth : Int32,
) -> AsnType raise {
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
        "expected ',' or '}' in SEQUENCE",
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
  Sequence(root, extensible, exts)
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
    default_val = Some(self.parse_default_val(field_path))
  }
  { name, field_type, optional, default_val, }
}

///|
fn AsnParser::parse_default_val(
  self : AsnParser,
  path : String,
) -> DefaultVal raise {
  let tok = self.advance()
  match tok.kind {
    Number(v) => DefInt(v)
    StrLit(s) => DefString(s)
    Ident(s) =>
      if s == "TRUE" {
        DefBool(true)
      } else if s == "FALSE" {
        DefBool(false)
      } else if s == "NULL" {
        DefNull
      } else {
        DefIdent(s)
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
        extensible = true
      }
      _ => {
        let name = self.expect_ident(path)
        let alt_type = self.parse_type("\{path}.\{name}", depth)
        let alt = ChoiceAlt::new(name, alt_type)
        if extensible {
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
