///|
/// Validate a `Schema` for duplicate type names, duplicate field/alternative/enum names,
/// duplicate canonical tags in `SET` / `CHOICE` roots, invalid bounds (`lb > ub`),
/// unknown `TypeRef` targets, invalid `FROM(...)` alphabets, and direct/indirect
/// non-guarded infinite recursion cycles.
pub fn validate_schema(schema : Schema) -> Result[Unit, PerError] {
  try {
    validate_schema_inner(schema)
    Ok(())
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn validate_schema_inner(schema : Schema) -> Unit raise {
  if schema.module_name.length() == 0 {
    raise make_error(
      SchemaValidate,
      SyntaxError,
      0,
      "",
      "module name cannot be empty",
    )
  }
  if schema.types.length() == 0 {
    raise make_error(
      SchemaValidate,
      SyntaxError,
      0,
      schema.module_name,
      "schema must declare at least one type",
    )
  }
  // Check duplicate type names
  for i = 0; i < schema.types.length(); i = i + 1 {
    let name_i = schema.types[i].name
    if name_i.length() == 0 {
      raise make_error(
        SchemaValidate,
        SyntaxError,
        0,
        schema.module_name,
        "empty type name in module",
      )
    }
    for j = i + 1; j < schema.types.length(); j = j + 1 {
      if schema.types[j].name == name_i {
        raise make_error(
          SchemaValidate,
          DuplicateDefinition,
          0,
          name_i,
          "duplicate type definition '\{name_i}'",
        )
      }
    }
  }
  // Check direct/unguarded recursive type cycles first before deep tag resolution
  for i = 0; i < schema.types.length(); i = i + 1 {
    let td = schema.types[i]
    let visiting : Array[String] = [td.name]
    check_unguarded_cycle(schema, td.body, visiting, td.name)
  }
  // Validate each type AST (including canonical tag distinctness on SET and CHOICE)
  for i = 0; i < schema.types.length(); i = i + 1 {
    let td = schema.types[i]
    validate_type(schema, td.body, td.name, 0)
  }
}

///|
fn validate_size_constraint(sc : SizeConstraint, path : String) -> Unit raise {
  match sc {
    Unbounded => ()
    Bounded(min, max, _) =>
      if min < 0 || max < 0 || min > max {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "invalid SIZE bounds (\{min}..\{max})",
        )
      }
    SemiConstrained(min, _) =>
      if min < 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "invalid semi-constrained SIZE lower bound (\{min})",
        )
      }
  }
}

///|
fn validate_seq_like_structure(
  schema : Schema,
  root : Array[SeqField],
  extensible : Bool,
  exts : Array[SeqExtension],
  path : String,
  depth : Int32,
  label : String,
) -> Unit raise {
  if !extensible && exts.length() > 0 {
    raise make_error(
      SchemaValidate,
      InvalidConstraint,
      0,
      path,
      "\{label} has extension additions without extension marker '...'",
    )
  }
  let seen : Array[String] = []
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    check_unique_name(seen, f.name, path, "\{label} field")
    validate_type(schema, f.field_type, "\{path}.\{f.name}", depth + 1)
  }
  for i = 0; i < exts.length(); i = i + 1 {
    match exts[i] {
      Single(f) => {
        check_unique_name(seen, f.name, path, "\{label} extension field")
        validate_type(schema, f.field_type, "\{path}.\{f.name}", depth + 1)
      }
      Group(group) => {
        if group.length() == 0 {
          raise make_error(
            SchemaValidate,
            InvalidConstraint,
            0,
            path,
            "empty \{label} extension group '[[ ]]'",
          )
        }
        for j = 0; j < group.length(); j = j + 1 {
          let f = group[j]
          check_unique_name(seen, f.name, path, "\{label} group field")
          validate_type(schema, f.field_type, "\{path}.\{f.name}", depth + 1)
        }
      }
    }
  }
}

///|
fn validate_type(
  schema : Schema,
  ty : AsnType,
  path : String,
  depth : Int32,
) -> Unit raise {
  if depth > 64 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      path,
      "type nesting exceeds schema validation limit (64)",
    )
  }
  match ty {
    Boolean
    | Null
    | Real(_)
    | ObjectIdentifier
    | RelativeOid
    | OidIri
    | RelativeOidIri
    | External
    | EmbeddedPdv
    | CharacterString
    | Time
    | Date
    | TimeOfDay
    | DateTime
    | Duration
    | OpenType => ()
    Tagged(tag, _, inner) => {
      if tag.number < 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "ASN.1 tag number cannot be negative (\{tag.number})",
        )
      }
      validate_type(schema, inner, path, depth + 1)
    }
    Integer(ic) =>
      match ic {
        Unconstrained | SemiConstrained(_, _) => ()
        Constrained(lb, ub, _) =>
          if lb > ub {
            raise make_error(
              SchemaValidate,
              InvalidConstraint,
              0,
              path,
              "invalid INTEGER bounds: lb (\{lb}) > ub (\{ub})",
            )
          }
      }
    Enumerated(root, extensible, exts) => {
      if root.length() == 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "ENUMERATED must have at least one root item",
        )
      }
      if !extensible && exts.length() > 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "ENUMERATED has extension items without extension marker '...'",
        )
      }
      let seen_names : Array[String] = []
      let seen_vals : Array[Int64] = []
      let all_items : Array[EnumItem] = []
      for i = 0; i < root.length(); i = i + 1 {
        all_items.push(root[i])
      }
      for i = 0; i < exts.length(); i = i + 1 {
        all_items.push(exts[i])
      }
      for i = 0; i < all_items.length(); i = i + 1 {
        let item = all_items[i]
        for j = 0; j < seen_names.length(); j = j + 1 {
          if seen_names[j] == item.name {
            raise make_error(
              SchemaValidate,
              DuplicateField,
              0,
              path,
              "duplicate ENUMERATED identifier '\{item.name}'",
            )
          }
          if seen_vals[j] == item.value {
            raise make_error(
              SchemaValidate,
              DuplicateField,
              0,
              path,
              "duplicate ENUMERATED numeric value \{item.value}",
            )
          }
        }
        seen_names.push(item.name)
        seen_vals.push(item.value)
      }
    }
    BitString(sc) => validate_size_constraint(sc, path)
    BitStringNamed(named_bits, sc) => {
      validate_size_constraint(sc, path)
      let seen_names : Array[String] = []
      let seen_pos : Array[Int64] = []
      for i = 0; i < named_bits.length(); i = i + 1 {
        let it = named_bits[i]
        if it.value < 0L || it.value > 65535L {
          raise make_error(
            SchemaValidate,
            InvalidConstraint,
            0,
            path,
            "named bit '\{it.name}' position \{it.value} outside 0..65535",
          )
        }
        for j = 0; j < seen_names.length(); j = j + 1 {
          if seen_names[j] == it.name {
            raise make_error(
              SchemaValidate,
              DuplicateField,
              0,
              path,
              "duplicate BIT STRING named bit '\{it.name}'",
            )
          }
          if seen_pos[j] == it.value {
            raise make_error(
              SchemaValidate,
              DuplicateField,
              0,
              path,
              "duplicate BIT STRING bit position \{it.value}",
            )
          }
        }
        seen_names.push(it.name)
        seen_pos.push(it.value)
      }
    }
    BitStringContaining(target, sc) => {
      validate_size_constraint(sc, path)
      validate_type(schema, target, "\{path}.<containing>", depth + 1)
    }
    OctetString(sc) => validate_size_constraint(sc, path)
    OctetStringContaining(target, sc) => {
      validate_size_constraint(sc, path)
      validate_type(schema, target, "\{path}.<containing>", depth + 1)
    }
    RestrictedString(kind, sc, permitted) => {
      validate_size_constraint(sc, path)
      if !kind.is_known_multiplier() {
        match permitted {
          Some(_) =>
            raise make_error(
              SchemaValidate,
              InvalidConstraint,
              0,
              path,
              "FROM(...) permitted alphabet is not supported on \{kind.to_string()}",
            )
          None => ()
        }
      } else {
        let _ = compute_effective_alphabet(kind, permitted, path)
      }
    }
    Sequence(root, extensible, exts) =>
      validate_seq_like_structure(
        schema, root, extensible, exts, path, depth, "SEQUENCE",
      )
    Set(root, extensible, exts) => {
      validate_seq_like_structure(
        schema, root, extensible, exts, path, depth, "SET",
      )
      let _ = sorted_set_root(schema, root, exts, path)
    }
    SequenceOf(elem, sc) | SetOf(elem, sc) => {
      validate_size_constraint(sc, path)
      validate_type(schema, elem, "\{path}[]", depth + 1)
    }
    Choice(root, extensible, exts) => {
      if root.length() == 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "CHOICE must have at least one root alternative",
        )
      }
      if !extensible && exts.length() > 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "CHOICE has extension alternatives without extension marker '...'",
        )
      }
      let seen : Array[String] = []
      for i = 0; i < root.length(); i = i + 1 {
        let a = root[i]
        check_unique_name(seen, a.name, path, "CHOICE alternative")
        validate_type(schema, a.alt_type, "\{path}.\{a.name}", depth + 1)
      }
      for i = 0; i < exts.length(); i = i + 1 {
        let a = exts[i]
        check_unique_name(seen, a.name, path, "CHOICE extension alternative")
        validate_type(schema, a.alt_type, "\{path}.\{a.name}", depth + 1)
      }
      let _ = sorted_choice_root(schema, root, exts, path)
    }
    TypeRef(target) =>
      match schema.find_type(target) {
        Some(_) => ()
        None =>
          raise make_error(
            SchemaValidate,
            UnknownTypeRef,
            0,
            path,
            "reference to undefined type '\{target}'",
          )
      }
  }
}

///|
fn check_unique_name(
  seen : Array[String],
  name : String,
  path : String,
  label : String,
) -> Unit raise {
  for i = 0; i < seen.length(); i = i + 1 {
    if seen[i] == name {
      raise make_error(
        SchemaValidate,
        DuplicateField,
        0,
        path,
        "duplicate \{label} '\{name}'",
      )
    }
  }
  seen.push(name)
}

///|
fn contains_string(arr : Array[String], target : String) -> Bool {
  for i = 0; i < arr.length(); i = i + 1 {
    if arr[i] == target {
      return true
    }
  }
  false
}

///|
/// Detect unconditional infinite recursion cycles (e.g. `A ::= B`, `B ::= A`,
/// or `Node ::= SEQUENCE { next Node }` without OPTIONAL).
/// Guarded recursion (via OPTIONAL field, SEQUENCE OF with min 0, or CHOICE with a non-recursive alt)
/// is permitted and bounded at runtime by `CodecBudget.max_depth`.
fn check_unguarded_cycle(
  schema : Schema,
  ty : AsnType,
  visiting : Array[String],
  path : String,
) -> Unit raise {
  match ty {
    Tagged(_, _, inner)
    | BitStringContaining(inner, _)
    | OctetStringContaining(inner, _) =>
      check_unguarded_cycle(schema, inner, visiting, path)
    TypeRef(target) => {
      if contains_string(visiting, target) {
        raise make_error(
          SchemaValidate,
          RecursiveType,
          0,
          path,
          "unguarded recursive cycle through type '\{target}'",
        )
      }
      match schema.find_type(target) {
        Some(resolved) => {
          let next_visiting : Array[String] = []
          for i = 0; i < visiting.length(); i = i + 1 {
            next_visiting.push(visiting[i])
          }
          next_visiting.push(target)
          check_unguarded_cycle(schema, resolved, next_visiting, path)
        }
        None => ()
      }
    }
    Sequence(root, _, _) | Set(root, _, _) =>
      for i = 0; i < root.length(); i = i + 1 {
        let f = root[i]
        if !f.has_presence_bit() {
          check_unguarded_cycle(
            schema,
            f.field_type,
            visiting,
            "\{path}.\{f.name}",
          )
        }
      }
    SequenceOf(elem, sc) | SetOf(elem, sc) => {
      let min_items = match sc {
        Unbounded => 0
        Bounded(min, _, _) => min
        SemiConstrained(min, _) => min
      }
      if min_items > 0 {
        check_unguarded_cycle(schema, elem, visiting, "\{path}[]")
      }
    }
    _ => ()
  }
}

///|
/// Format a `SizeConstraint` in canonical ASN.1 notation.
fn format_size_constraint(sc : SizeConstraint) -> String {
  match sc {
    Unbounded => ""
    Bounded(min, max, ext) => {
      let ext_s = if ext { ", ..." } else { "" }
      if min == max {
        " (SIZE (\{min}\{ext_s}))"
      } else {
        " (SIZE (\{min}..\{max}\{ext_s}))"
      }
    }
    SemiConstrained(min, ext) => {
      let ext_s = if ext { ", ..." } else { "" }
      " (SIZE (\{min}..MAX\{ext_s}))"
    }
  }
}

///|
/// Format a `DefaultVal` literal.
fn format_default_val(dv : DefaultVal) -> String {
  match dv {
    DefBool(b) => if b { "TRUE" } else { "FALSE" }
    DefInt(v) => v.to_string()
    DefReal(r) =>
      if r.is_pos_inf() {
        "PLUS-INFINITY"
      } else if r.is_neg_inf() {
        "MINUS-INFINITY"
      } else if r.is_nan() {
        "NOT-A-NUMBER"
      } else if is_negative_zero(r) {
        "-0.0"
      } else {
        let s = r.to_string()
        if !s.contains(".") && !s.contains("e") && !s.contains("E") {
          "\{s}.0"
        } else {
          s
        }
      }
    DefString(s) => "\"\{s}\""
    DefIdent(id) => id
    DefOid(oid) => {
      let sb = StringBuilder()
      sb.write_string("{ ")
      for ch in oid {
        if ch == '.' {
          sb.write_char(' ')
        } else {
          sb.write_char(ch)
        }
      }
      sb.write_string(" }")
      sb.to_string()
    }
    DefBitString(bytes, bit_len) =>
      "'\{bitstring_to_bin_string(bytes, bit_len)}'B"
    DefOctetHex(bytes) => "'\{bytes_to_hex(bytes)}'H"
    DefNull => "NULL"
  }
}

///|
fn format_seq_or_set(
  kw : String,
  root : Array[SeqField],
  ext : Bool,
  exts : Array[SeqExtension],
  indent : Int32,
) -> String {
  let pad = repeat_spaces(indent)
  let inner_pad = repeat_spaces(indent + 2)
  let sb = StringBuilder()
  sb.write_string("\{kw} {\n")
  let parts : Array[String] = []
  for i = 0; i < root.length(); i = i + 1 {
    parts.push(format_seq_field(root[i], indent + 2))
  }
  if ext {
    parts.push("\{inner_pad}...")
    for i = 0; i < exts.length(); i = i + 1 {
      match exts[i] {
        Single(f) => parts.push(format_seq_field(f, indent + 2))
        Group(group) => {
          let gsb = StringBuilder()
          gsb.write_string("\{inner_pad}[[\n")
          for j = 0; j < group.length(); j = j + 1 {
            gsb.write_string(format_seq_field(group[j], indent + 4))
            if j + 1 < group.length() {
              gsb.write_string(",")
            }
            gsb.write_string("\n")
          }
          gsb.write_string("\{inner_pad}]]")
          parts.push(gsb.to_string())
        }
      }
    }
  }
  for i = 0; i < parts.length(); i = i + 1 {
    sb.write_string(parts[i])
    if i + 1 < parts.length() {
      sb.write_string(",")
    }
    sb.write_string("\n")
  }
  sb.write_string("\{pad}}")
  sb.to_string()
}

///|
/// Render an `AsnType` into canonical ASN.1 syntax.
pub fn format_asn_type(ty : AsnType, indent~ : Int32 = 0) -> String {
  let pad = repeat_spaces(indent)
  let inner_pad = repeat_spaces(indent + 2)
  match ty {
    Boolean => "BOOLEAN"
    Null => "NULL"
    Real(base10) =>
      if base10 {
        "REAL (WITH COMPONENTS { ..., base (10) })"
      } else {
        "REAL"
      }
    ObjectIdentifier => "OBJECT IDENTIFIER"
    RelativeOid => "RELATIVE-OID"
    OidIri => "OID-IRI"
    RelativeOidIri => "RELATIVE-OID-IRI"
    External => "EXTERNAL"
    EmbeddedPdv => "EMBEDDED PDV"
    CharacterString => "CHARACTER STRING"
    Time => "TIME"
    Date => "DATE"
    TimeOfDay => "TIME-OF-DAY"
    DateTime => "DATE-TIME"
    Duration => "DURATION"
    OpenType => "OPEN_TYPE"
    Tagged(tag, mode, inner) => {
      let mode_s = match mode {
        Some(ImplicitTags) => " IMPLICIT "
        Some(ExplicitTags) => " EXPLICIT "
        _ => " "
      }
      "\{tag.to_string()}\{mode_s}\{format_asn_type(inner, indent~)}"
    }
    Integer(ic) =>
      match ic {
        Unconstrained => "INTEGER"
        SemiConstrained(lb, ext) =>
          if ext {
            "INTEGER (\{lb}..MAX, ...)"
          } else {
            "INTEGER (\{lb}..MAX)"
          }
        Constrained(lb, ub, ext) =>
          if ext {
            "INTEGER (\{lb}..\{ub}, ...)"
          } else {
            "INTEGER (\{lb}..\{ub})"
          }
      }
    Enumerated(root, ext, exts) => {
      let sb = StringBuilder()
      sb.write_string("ENUMERATED { ")
      for i = 0; i < root.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        let item = root[i]
        sb.write_string("\{item.name}(\{item.value})")
      }
      if ext {
        sb.write_string(", ...")
        for i = 0; i < exts.length(); i = i + 1 {
          let item = exts[i]
          sb.write_string(", \{item.name}(\{item.value})")
        }
      }
      sb.write_string(" }")
      sb.to_string()
    }
    BitString(sc) => "BIT STRING\{format_size_constraint(sc)}"
    BitStringNamed(named_bits, sc) => {
      let sb = StringBuilder()
      sb.write_string("BIT STRING { ")
      for i = 0; i < named_bits.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        sb.write_string("\{named_bits[i].name}(\{named_bits[i].value})")
      }
      sb.write_string(" }")
      sb.write_string(format_size_constraint(sc))
      sb.to_string()
    }
    BitStringContaining(target, sc) =>
      "BIT STRING\{format_size_constraint(sc)} (CONTAINING \{format_asn_type(target, indent~)})"
    OctetString(sc) => "OCTET STRING\{format_size_constraint(sc)}"
    OctetStringContaining(target, sc) =>
      "OCTET STRING\{format_size_constraint(sc)} (CONTAINING \{format_asn_type(target, indent~)})"
    RestrictedString(kind, sc, permitted) => {
      let sb = StringBuilder()
      sb.write_string(kind.to_string())
      match permitted {
        Some(alpha) => {
          sb.write_string(" (FROM (\"")
          for ch in alpha {
            if ch == '"' {
              sb.write_string("\"\"")
            } else {
              sb.write_char(ch)
            }
          }
          sb.write_string("\"))")
        }
        None => ()
      }
      sb.write_string(format_size_constraint(sc))
      sb.to_string()
    }
    Sequence(root, ext, exts) =>
      format_seq_or_set("SEQUENCE", root, ext, exts, indent)
    Set(root, ext, exts) => format_seq_or_set("SET", root, ext, exts, indent)
    SequenceOf(elem, sc) => {
      let elem_s = format_asn_type(elem, indent~)
      match sc {
        Unbounded => "SEQUENCE OF \{elem_s}"
        _ => "SEQUENCE\{format_size_constraint(sc)} OF \{elem_s}"
      }
    }
    SetOf(elem, sc) => {
      let elem_s = format_asn_type(elem, indent~)
      match sc {
        Unbounded => "SET OF \{elem_s}"
        _ => "SET\{format_size_constraint(sc)} OF \{elem_s}"
      }
    }
    Choice(root, ext, exts) => {
      let sb = StringBuilder()
      sb.write_string("CHOICE {\n")
      let parts : Array[String] = []
      for i = 0; i < root.length(); i = i + 1 {
        let a = root[i]
        let ts = format_asn_type(a.alt_type, indent=indent + 2)
        parts.push("\{inner_pad}\{a.name} \{ts}")
      }
      if ext {
        parts.push("\{inner_pad}...")
        for i = 0; i < exts.length(); i = i + 1 {
          let a = exts[i]
          let ts = format_asn_type(a.alt_type, indent=indent + 2)
          parts.push("\{inner_pad}\{a.name} \{ts}")
        }
      }
      for i = 0; i < parts.length(); i = i + 1 {
        sb.write_string(parts[i])
        if i + 1 < parts.length() {
          sb.write_string(",")
        }
        sb.write_string("\n")
      }
      sb.write_string("\{pad}}")
      sb.to_string()
    }
    TypeRef(name) => name
  }
}

///|
fn format_seq_field(f : SeqField, indent : Int32) -> String {
  let pad = repeat_spaces(indent)
  let ts = format_asn_type(f.field_type, indent~)
  let suffix = if f.optional {
    " OPTIONAL"
  } else {
    match f.default_val {
      Some(dv) => " DEFAULT \{format_default_val(dv)}"
      None => ""
    }
  }
  "\{pad}\{f.name} \{ts}\{suffix}"
}

///|
fn repeat_spaces(n : Int32) -> String {
  let sb = StringBuilder()
  for _i = 0; _i < n; _i = _i + 1 {
    sb.write_char(' ')
  }
  sb.to_string()
}

///|
/// Render an entire `Schema` into canonical ASN.1 module text.
pub fn format_schema(schema : Schema) -> String {
  let sb = StringBuilder()
  let tags = match schema.tagging_mode {
    AutomaticTags => " AUTOMATIC TAGS"
    ImplicitTags => " IMPLICIT TAGS"
    ExplicitTags => ""
  }
  sb.write_string("\{schema.module_name} DEFINITIONS\{tags} ::= BEGIN\n\n")
  for i = 0; i < schema.types.length(); i = i + 1 {
    let td = schema.types[i]
    let body = format_asn_type(td.body, indent=0)
    sb.write_string("\{td.name} ::= \{body}\n\n")
  }
  sb.write_string("END\n")
  sb.to_string()
}

///|
/// Format bit-offset trace entries as a human-readable ASCII table.
pub fn format_trace_table(entries : Array[BitTraceEntry]) -> String {
  let sb = StringBuilder()
  sb.write_string(
    "BIT_RANGE     | BITS | RULE                 | PATH | SUMMARY\n",
  )
  sb.write_string(
    "--------------+------+----------------------+------+--------\n",
  )
  for i = 0; i < entries.length(); i = i + 1 {
    let e = entries[i]
    let end_bit = e.start_bit + e.bit_len
    let range_s = pad_right("[\{e.start_bit}..\{end_bit})", 13)
    let len_s = pad_right(e.bit_len.to_string(), 4)
    let rule_s = pad_right(e.rule, 20)
    sb.write_string(
      "\{range_s} | \{len_s} | \{rule_s} | \{e.path} | \{e.summary}\n",
    )
  }
  sb.to_string()
}

///|
fn pad_right(s : String, width : Int32) -> String {
  if s.length() >= width {
    return s
  }
  let sb = StringBuilder()
  sb.write_string(s)
  for _i = s.length(); _i < width; _i = _i + 1 {
    sb.write_char(' ')
  }
  sb.to_string()
}

///|
/// Format bit-offset trace entries as a JSON array string.
pub fn format_trace_json(entries : Array[BitTraceEntry]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < entries.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let e = entries[i]
    sb.write_string("{\"path\":")
    sb.write_string(json_escape_string(e.path))
    sb.write_string(
      ",\"start_bit\":\{e.start_bit},\"bit_len\":\{e.bit_len},\"rule\":",
    )
    sb.write_string(json_escape_string(e.rule))
    sb.write_string(",\"summary\":")
    sb.write_string(json_escape_string(e.summary))
    sb.write_char('}')
  }
  sb.write_char(']')
  sb.to_string()
}

///|
/// Escape a string as a JSON string literal with surrounding double quotes.
pub fn json_escape_string(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    let code = ch.to_int()
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else if code < 0x20 {
      let digits = "0123456789abcdef"
      let hi = (code >> 4) & 0xF
      let lo = code & 0xF
      sb.write_string("\\u00")
      sb.write_char(digits[hi].to_int().to_char().unwrap())
      sb.write_char(digits[lo].to_int().to_char().unwrap())
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}
