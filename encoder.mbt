///|
/// Result of a traced PER encode operation.
pub struct EncodeResult {
  bytes : Array[Byte]
  total_bits : Int32
  trace : Array[BitTraceEntry]
}

///|
priv struct EncodeCtx {
  schema : Schema
  variant : PerVariant
  budget : CodecBudget
  record_trace : Bool
  trace : Array[BitTraceEntry]
}

///|
fn EncodeCtx::push_trace(
  self : EncodeCtx,
  path : String,
  start_bit : Int32,
  end_bit : Int32,
  rule : String,
  summary : String,
) -> Unit {
  if self.record_trace {
    self.trace.push(
      BitTraceEntry::new(path, start_bit, end_bit - start_bit, rule, summary),
    )
  }
}

///|
/// Sort root `ENUMERATED` items by ascending numeric value per X.691 §14.2.
fn sorted_enum_root(root : Array[EnumItem]) -> Array[EnumItem] {
  let out : Array[EnumItem] = []
  for i = 0; i < root.length(); i = i + 1 {
    out.push(root[i])
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && out[j].value > key.value {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
/// Convert a `DefaultVal` literal into a `PerValue` for comparison/restoration.
fn default_val_to_per_value(dv : DefaultVal, field_type : AsnType) -> PerValue {
  match dv {
    DefBool(b) => BoolVal(b)
    DefInt(v) => IntVal(v)
    DefReal(r) => RealVal(r)
    DefString(s) => StrVal(s)
    DefOid(oid) => OidVal(oid)
    DefBitString(bytes, bit_len) => BitVal(bytes, bit_len)
    DefOctetHex(bytes) => OctetVal(bytes)
    DefNull => NullVal
    DefIdent(id) =>
      match field_type {
        Enumerated(_, _, _) => EnumVal(id)
        _ => EnumVal(id)
      }
  }
}

///|
/// Check whether a candidate field value matches a `DefaultVal`.
fn matches_default_val(
  schema : Schema,
  val : PerValue,
  dv : DefaultVal,
  field_type : AsnType,
) -> Bool {
  let concrete = resolve_underlying_type(schema, field_type, 0)
  let def_v = default_val_to_per_value(dv, concrete)
  match (concrete, def_v) {
    (BitStringNamed(named_bits, sc), BitVal(db, dbl)) =>
      try {
        let (vb, vbl) = coerce_named_bitstring(val, named_bits, sc, "")
        return vbl == dbl && same_bitstrings(vb, db, dbl)
      } catch {
        _ => ()
      }
    _ => ()
  }
  match (val, def_v) {
    (StrVal(a), EnumVal(b)) | (EnumVal(a), StrVal(b)) => a == b
    (IntVal(i), RealVal(r)) | (RealVal(r), IntVal(i)) =>
      real_values_equal(i.to_double(), r)
    (StrVal(s), RealVal(r)) =>
      try {
        let parsed = parse_real_string(s, ValueValidate, 0, "")
        real_values_equal(parsed, r)
      } catch {
        _ => false
      }
    (StrVal(s), OctetVal(b)) =>
      same_bytes(hex_to_bytes_inner(s), b) catch {
        _ => false
      }
    (StrVal(s), BitVal(b, bl)) =>
      try {
        let (sb, sbl) = bin_string_to_bitstring_inner(s, "")
        sbl == bl && same_bitstrings(sb, b, bl)
      } catch {
        _ => false
      }
    (StrVal(s), OidVal(o)) =>
      try {
        let (norm, _) = encode_oid_octets(s, ValueValidate, 0, "")
        norm == o
      } catch {
        _ => s == o
      }
    _ => per_value_equal(val, def_v)
  }
}

///|
/// Encode `val` against root type `root_name` in `schema` using any `PerVariant`
/// (`Uper`, `Aper`, `CanonicalUper`, or `CanonicalAper`).
pub fn encode_per(
  schema : Schema,
  root_name : String,
  val : PerValue,
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[Array[Byte], PerError] {
  try {
    let res = encode_per_inner(schema, root_name, val, variant, budget, false)
    Ok(res.bytes)
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
/// Encode `val` and return encoded bytes, exact bit count, and field-level bit-offset trace.
pub fn encode_per_with_trace(
  schema : Schema,
  root_name : String,
  val : PerValue,
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[EncodeResult, PerError] {
  Ok(encode_per_inner(schema, root_name, val, variant, budget, true)) catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
/// Parse a JSON string and encode it directly using the selected `PerVariant` with trace.
pub fn encode_json_per(
  schema : Schema,
  root_name : String,
  json : String,
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[EncodeResult, PerError] {
  match parse_json_value(json) {
    Err(e) => Err(e)
    Ok(val) => encode_per_with_trace(schema, root_name, val, variant, budget)
  }
}

///|
/// Encode a typed `PerValue` as `type_name` and wrap its complete PER encoding
/// into an `OctetVal` suitable for an `OpenType` / Information Object Class `&Type` field.
pub fn encode_open_type_value(
  schema : Schema,
  type_name : String,
  val : PerValue,
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[PerValue, PerError] {
  match encode_per(schema, type_name, val, variant, budget) {
    Ok(bytes) => Ok(OctetVal(bytes))
    Err(e) => Err(e)
  }
}

///|
fn encode_per_inner(
  schema : Schema,
  root_name : String,
  val : PerValue,
  variant : PerVariant,
  budget : CodecBudget,
  record_trace : Bool,
) -> EncodeResult raise {
  validate_budget(budget)
  validate_schema_inner(schema)
  let root_ty = match schema.find_type(root_name) {
    Some(ty) => ty
    None =>
      raise make_error(
        Encode,
        UnknownTypeRef,
        0,
        root_name,
        "root type '\{root_name}' not found in schema",
      )
  }
  let ctx : EncodeCtx = { schema, variant, budget, record_trace, trace: [], }
  let w = BitWriter::new(budget)
  encode_type(ctx, w, root_ty, val, 0, root_name)
  let total_bits = w.bit_length()
  let bytes = w.to_bytes()
  let pad_bits = bytes.length() * 8 - total_bits
  if record_trace && pad_bits > 0 {
    ctx.push_trace(
      root_name,
      total_bits,
      total_bits + pad_bits,
      "TRAILING_PAD",
      "\{pad_bits} zero bit(s)",
    )
  }
  { bytes, total_bits, trace: ctx.trace, }
}

///|
fn encode_type(
  ctx : EncodeCtx,
  w : BitWriter,
  ty : AsnType,
  val : PerValue,
  depth : Int32,
  path : String,
) -> Unit raise {
  if depth > ctx.budget.max_depth {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "encode nesting exceeds max_depth (\{ctx.budget.max_depth})",
    )
  }
  match ty {
    Tagged(_, _, inner) => encode_type(ctx, w, inner, val, depth + 1, path)
    TypeRef(name) =>
      match ctx.schema.find_type(name) {
        Some(resolved) => encode_type(ctx, w, resolved, val, depth + 1, path)
        None =>
          raise make_error(
            Encode,
            UnknownTypeRef,
            w.bit_length(),
            path,
            "unknown type '\{name}'",
          )
      }
    Boolean => {
      let b = match val {
        BoolVal(x) => x
        _ =>
          raise make_error(
            Encode,
            TypeMismatch,
            w.bit_length(),
            path,
            "expected BOOLEAN",
          )
      }
      let start = w.bit_length()
      w.write_bit(b, path~)
      ctx.push_trace(
        path,
        start,
        w.bit_length(),
        "BOOLEAN",
        if b {
          "true"
        } else {
          "false"
        },
      )
    }
    Null =>
      match val {
        NullVal => {
          let start = w.bit_length()
          ctx.push_trace(path, start, start, "NULL", "null")
        }
        _ =>
          raise make_error(
            Encode,
            TypeMismatch,
            w.bit_length(),
            path,
            "expected NULL",
          )
      }
    Integer(ic) => encode_integer(ctx, w, ic, val, path)
    Real(base10) => encode_real(ctx, w, base10, val, path)
    Enumerated(root, ext, exts) =>
      encode_enumerated(ctx, w, root, ext, exts, val, path)
    BitString(sc) => {
      let (bytes, bit_len) = coerce_bitstring(val, path)
      encode_bitstring_raw(ctx, w, sc, bytes, bit_len, "BIT_STRING", path)
    }
    BitStringNamed(named_bits, sc) => {
      let (bytes, bit_len) = coerce_named_bitstring(val, named_bits, sc, path)
      encode_bitstring_raw(ctx, w, sc, bytes, bit_len, "NAMED_BIT_STRING", path)
    }
    BitStringContaining(target, sc) =>
      encode_bitstring_containing(ctx, w, target, sc, val, depth, path)
    OctetString(sc) => {
      let bytes = coerce_octetstring(val, path)
      encode_octetstring_raw(ctx, w, sc, bytes, "OCTET_STRING", path)
    }
    OctetStringContaining(target, sc) =>
      encode_octetstring_containing(ctx, w, target, sc, val, depth, path)
    OpenType => encode_open_type_field(ctx, w, val, path)
    ObjectIdentifier => encode_oid(ctx, w, val, path)
    RelativeOid => encode_relative_oid(ctx, w, val, path)
    OidIri => encode_iri(ctx, w, true, val, path)
    RelativeOidIri => encode_iri(ctx, w, false, val, path)
    RestrictedString(kind, sc, permitted) =>
      encode_restricted_string(ctx, w, kind, sc, permitted, val, path)
    Time => encode_time_utf8(ctx, w, "TIME", val, path)
    Duration => encode_time_utf8(ctx, w, "DURATION", val, path)
    Date => encode_date(ctx, w, val, path)
    TimeOfDay => encode_time_of_day(ctx, w, val, path)
    DateTime => encode_date_time(ctx, w, val, path)
    External =>
      encode_type(ctx, w, associated_external_type(), val, depth + 1, path)
    EmbeddedPdv =>
      encode_type(ctx, w, associated_embedded_pdv_type(), val, depth + 1, path)
    CharacterString =>
      encode_type(
        ctx,
        w,
        associated_character_string_type(),
        val,
        depth + 1,
        path,
      )
    Sequence(root, ext, exts) =>
      encode_seq_like(ctx, w, root, ext, exts, val, depth, path, "SEQUENCE")
    Set(root, ext, exts) => {
      let sorted_root = sorted_set_root(ctx.schema, root, exts, path)
      encode_seq_like(ctx, w, sorted_root, ext, exts, val, depth, path, "SET")
    }
    SequenceOf(elem, sc) =>
      encode_sequence_of_like(ctx, w, elem, sc, val, depth, path, false)
    SetOf(elem, sc) =>
      encode_sequence_of_like(ctx, w, elem, sc, val, depth, path, true)
    Choice(root, ext, exts) =>
      encode_choice(ctx, w, root, ext, exts, val, depth, path)
  }
}

///|
fn encode_real(
  ctx : EncodeCtx,
  w : BitWriter,
  base10 : Bool,
  val : PerValue,
  path : String,
) -> Unit raise {
  let d = coerce_real(val, Encode, w.bit_length(), path)
  let start = w.bit_length()
  let octets = if base10 {
    encode_real_decimal_octets(d)
  } else {
    encode_real_binary_octets(d)
  }
  write_fragmented_bytes(w, octets, ctx.variant, path)
  let rule = if base10 { "REAL_BASE10" } else { "REAL" }
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    rule,
    "\{octets.length()} content octet(s)",
  )
}

///|
fn encode_oid(
  ctx : EncodeCtx,
  w : BitWriter,
  val : PerValue,
  path : String,
) -> Unit raise {
  let (canonical, octets) = coerce_oid(val, Encode, w.bit_length(), path)
  if octets.length() > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "OBJECT IDENTIFIER octet length exceeds max_items (\{ctx.budget.max_items})",
    )
  }
  let start = w.bit_length()
  write_fragmented_bytes(w, octets, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    "OBJECT_IDENTIFIER",
    "\{canonical} (\{octets.length()}B)",
  )
}

///|
fn encode_relative_oid(
  ctx : EncodeCtx,
  w : BitWriter,
  val : PerValue,
  path : String,
) -> Unit raise {
  let (canonical, octets) = coerce_relative_oid(
    val,
    Encode,
    w.bit_length(),
    path,
  )
  if octets.length() > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "RELATIVE-OID octet length exceeds max_items (\{ctx.budget.max_items})",
    )
  }
  let start = w.bit_length()
  write_fragmented_bytes(w, octets, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    "RELATIVE_OID",
    "\{canonical} (\{octets.length()}B)",
  )
}

///|
fn encode_iri(
  ctx : EncodeCtx,
  w : BitWriter,
  is_absolute : Bool,
  val : PerValue,
  path : String,
) -> Unit raise {
  let s = match val {
    StrVal(x) | OidVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected IRI string",
      )
  }
  validate_iri_syntax(s, is_absolute, Encode, w.bit_length(), path)
  let bytes = @utf8.encode(s).to_array()
  if bytes.length() > ctx.budget.max_string_len {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "IRI byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
    )
  }
  let start = w.bit_length()
  write_fragmented_bytes(w, bytes, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    if is_absolute {
      "OID_IRI"
    } else {
      "RELATIVE_OID_IRI"
    },
    "\{bytes.length()} UTF-8 byte(s)",
  )
}

///|
fn encode_time_utf8(
  ctx : EncodeCtx,
  w : BitWriter,
  rule : String,
  val : PerValue,
  path : String,
) -> Unit raise {
  let s = match val {
    StrVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected \{rule} string",
      )
  }
  // X.691 §31.2.1: remove any ASCII space characters before UTF-8 octet encoding
  let sb = StringBuilder()
  for ch in s {
    if ch != ' ' {
      sb.write_char(ch)
    }
  }
  let clean = sb.to_string()
  if clean.length() == 0 {
    raise make_error(
      Encode,
      SyntaxError,
      w.bit_length(),
      path,
      "\{rule} string cannot be empty",
    )
  }
  if rule == "DURATION" {
    validate_duration_syntax(clean, Encode, w.bit_length(), path)
  } else if rule == "TIME" {
    validate_time_syntax(clean, Encode, w.bit_length(), path)
  }
  let bytes = @utf8.encode(clean).to_array()
  if bytes.length() > ctx.budget.max_string_len {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "\{rule} byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
    )
  }
  let start = w.bit_length()
  write_fragmented_bytes(w, bytes, ctx.variant, path)
  ctx.push_trace(path, start, w.bit_length(), rule, clean)
}

///|
fn write_date_encoding_bits(
  w : BitWriter,
  year : Int64,
  month : Int32,
  day : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  // ITU-T X.691 §31.3.1 DATE-ENCODING:
  // year CHOICE { immediate (2005..2020), near-future (2021..2276), near-past (1749..2004), remainder (unconstrained) }
  if year >= 2005L && year <= 2020L {
    write_constrained_whole(w, 0L, 0L, 3L, variant, path)
    write_constrained_whole(w, year, 2005L, 2020L, variant, path)
  } else if year >= 2021L && year <= 2276L {
    write_constrained_whole(w, 1L, 0L, 3L, variant, path)
    write_constrained_whole(w, year, 2021L, 2276L, variant, path)
  } else if year >= 1749L && year <= 2004L {
    write_constrained_whole(w, 2L, 0L, 3L, variant, path)
    write_constrained_whole(w, year, 1749L, 2004L, variant, path)
  } else {
    write_constrained_whole(w, 3L, 0L, 3L, variant, path)
    write_unconstrained_whole(w, year, variant, path)
  }
  write_constrained_whole(w, month.to_int64(), 1L, 12L, variant, path)
  write_constrained_whole(w, day.to_int64(), 1L, 31L, variant, path)
}

///|
fn write_time_of_day_encoding_bits(
  w : BitWriter,
  hh : Int32,
  mm : Int32,
  ss : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  write_constrained_whole(w, hh.to_int64(), 0L, 24L, variant, path)
  write_constrained_whole(w, mm.to_int64(), 0L, 59L, variant, path)
  write_constrained_whole(w, ss.to_int64(), 0L, 60L, variant, path)
}

///|
fn encode_date(
  ctx : EncodeCtx,
  w : BitWriter,
  val : PerValue,
  path : String,
) -> Unit raise {
  let s = match val {
    StrVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected DATE string 'YYYY-MM-DD'",
      )
  }
  let (year, month, day) = parse_asn1_date(s, Encode, w.bit_length(), path)
  let start = w.bit_length()
  write_date_encoding_bits(w, year, month, day, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    "DATE",
    format_asn1_date(year, month, day),
  )
}

///|
fn encode_time_of_day(
  ctx : EncodeCtx,
  w : BitWriter,
  val : PerValue,
  path : String,
) -> Unit raise {
  let s = match val {
    StrVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected TIME-OF-DAY string 'HH:MM:SS'",
      )
  }
  let (hh, mm, ss) = parse_asn1_time_of_day(s, Encode, w.bit_length(), path)
  let start = w.bit_length()
  write_time_of_day_encoding_bits(w, hh, mm, ss, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    "TIME_OF_DAY",
    format_asn1_time_of_day(hh, mm, ss),
  )
}

///|
fn encode_date_time(
  ctx : EncodeCtx,
  w : BitWriter,
  val : PerValue,
  path : String,
) -> Unit raise {
  let s = match val {
    StrVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected DATE-TIME string 'YYYY-MM-DDTHH:MM:SS'",
      )
  }
  let ((year, month, day), (hh, mm, ss)) = parse_asn1_date_time(
    s,
    Encode,
    w.bit_length(),
    path,
  )
  let start = w.bit_length()
  write_date_encoding_bits(w, year, month, day, ctx.variant, path)
  write_time_of_day_encoding_bits(w, hh, mm, ss, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    "DATE_TIME",
    "\{format_asn1_date(year, month, day)}T\{format_asn1_time_of_day(hh, mm, ss)}",
  )
}

///|
fn encode_open_type_field(
  ctx : EncodeCtx,
  w : BitWriter,
  val : PerValue,
  path : String,
) -> Unit raise {
  let bytes = coerce_octetstring(val, path)
  if bytes.length() == 0 {
    raise make_error(
      Encode,
      InvalidLengthDeterminant,
      w.bit_length(),
      path,
      "OPEN_TYPE payload must contain at least 1 octet",
    )
  }
  if bytes.length() > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "OPEN_TYPE length \{bytes.length()} exceeds max_items (\{ctx.budget.max_items})",
    )
  }
  let start = w.bit_length()
  write_open_type_bytes(w, bytes, ctx.variant, path)
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    "OPEN_TYPE",
    "\{bytes.length()} octet(s)",
  )
}

///|
fn encode_bitstring_containing(
  ctx : EncodeCtx,
  w : BitWriter,
  target : AsnType,
  sc : SizeConstraint,
  val : PerValue,
  depth : Int32,
  path : String,
) -> Unit raise {
  let (bytes, bit_len) = match val {
    BitVal(b, bl) => (b, bl)
    _ => {
      let tmp_w = BitWriter::new(ctx.budget)
      let inner_ctx : EncodeCtx = {
        schema: ctx.schema,
        variant: ctx.variant,
        budget: ctx.budget,
        record_trace: false,
        trace: [],
      }
      encode_type(inner_ctx, tmp_w, target, val, depth + 1, path)
      let complete = tmp_w.to_bytes()
      (complete, complete.length() * 8)
    }
  }
  encode_bitstring_raw(
    ctx, w, sc, bytes, bit_len, "BIT_STRING_CONTAINING", path,
  )
}

///|
fn encode_octetstring_containing(
  ctx : EncodeCtx,
  w : BitWriter,
  target : AsnType,
  sc : SizeConstraint,
  val : PerValue,
  depth : Int32,
  path : String,
) -> Unit raise {
  let bytes = if is_preencoded_containing_octets(ctx.schema, target, val) {
    coerce_octetstring(val, path)
  } else {
    let tmp_w = BitWriter::new(ctx.budget)
    let inner_ctx : EncodeCtx = {
      schema: ctx.schema,
      variant: ctx.variant,
      budget: ctx.budget,
      record_trace: false,
      trace: [],
    }
    encode_type(inner_ctx, tmp_w, target, val, depth + 1, path)
    tmp_w.to_bytes()
  }
  encode_octetstring_raw(ctx, w, sc, bytes, "OCTET_STRING_CONTAINING", path)
}

///|
fn encode_integer(
  ctx : EncodeCtx,
  w : BitWriter,
  ic : IntConstraint,
  val : PerValue,
  path : String,
) -> Unit raise {
  let v = match val {
    IntVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected INTEGER",
      )
  }
  let start = w.bit_length()
  match ic {
    Unconstrained => {
      write_unconstrained_whole(w, v, ctx.variant, path)
      ctx.push_trace(path, start, w.bit_length(), "UNCONSTRAINED_INT", "\{v}")
    }
    SemiConstrained(lb, ext) =>
      if ext {
        let in_root = v >= lb
        w.write_bit(!in_root, path~)
        if in_root {
          write_semi_constrained_whole(w, v, lb, ctx.variant, path)
          ctx.push_trace(
            path,
            start,
            w.bit_length(),
            "SEMI_INT_ROOT",
            "\{v} (>= \{lb})",
          )
        } else {
          write_unconstrained_whole(w, v, ctx.variant, path)
          ctx.push_trace(path, start, w.bit_length(), "SEMI_INT_EXT", "\{v}")
        }
      } else {
        write_semi_constrained_whole(w, v, lb, ctx.variant, path)
        ctx.push_trace(
          path,
          start,
          w.bit_length(),
          "SEMI_INT",
          "\{v} (>= \{lb})",
        )
      }
    Constrained(lb, ub, ext) =>
      if ext {
        let in_root = v >= lb && v <= ub
        w.write_bit(!in_root, path~)
        if in_root {
          write_constrained_whole(w, v, lb, ub, ctx.variant, path)
          ctx.push_trace(
            path,
            start,
            w.bit_length(),
            "CONSTRAINED_INT_ROOT",
            "\{v} in \{lb}..\{ub}",
          )
        } else {
          write_unconstrained_whole(w, v, ctx.variant, path)
          ctx.push_trace(
            path,
            start,
            w.bit_length(),
            "CONSTRAINED_INT_EXT",
            "\{v}",
          )
        }
      } else {
        write_constrained_whole(w, v, lb, ub, ctx.variant, path)
        ctx.push_trace(
          path,
          start,
          w.bit_length(),
          "CONSTRAINED_INT",
          "\{v} in \{lb}..\{ub}",
        )
      }
  }
}

///|
fn encode_enumerated(
  ctx : EncodeCtx,
  w : BitWriter,
  root : Array[EnumItem],
  extensible : Bool,
  exts : Array[EnumItem],
  val : PerValue,
  path : String,
) -> Unit raise {
  let name = match val {
    EnumVal(s) => s
    StrVal(s) => s
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected ENUMERATED identifier",
      )
  }
  let sorted_root = sorted_enum_root(root)
  let start = w.bit_length()
  for i = 0; i < sorted_root.length(); i = i + 1 {
    if sorted_root[i].name == name {
      if extensible {
        w.write_bit(false, path~)
      }
      write_constrained_whole(
        w,
        i.to_int64(),
        0L,
        (sorted_root.length() - 1).to_int64(),
        ctx.variant,
        path,
      )
      ctx.push_trace(
        path,
        start,
        w.bit_length(),
        "ENUMERATED_ROOT",
        "\{name} (idx=\{i})",
      )
      return
    }
  }
  if extensible {
    for i = 0; i < exts.length(); i = i + 1 {
      if exts[i].name == name {
        w.write_bit(true, path~)
        write_normally_small_nonneg(w, i, ctx.variant, path)
        ctx.push_trace(
          path,
          start,
          w.bit_length(),
          "ENUMERATED_EXT",
          "\{name} (ext_idx=\{i})",
        )
        return
      }
    }
  }
  raise make_error(
    Encode,
    UnknownAlternative,
    w.bit_length(),
    path,
    "unknown ENUMERATED member '\{name}'",
  )
}

///|
fn write_fragmented_bitstring_bits(
  w : BitWriter,
  data : Array[Byte],
  bit_len : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  let mut bit_off = 0
  while bit_len - bit_off >= 16384 {
    let rem = bit_len - bit_off
    let mult = if rem >= 65536 {
      4
    } else if rem >= 49152 {
      3
    } else if rem >= 32768 {
      2
    } else {
      1
    }
    let chunk_bits = mult * 16384
    write_fragment_header(w, mult, variant, path)
    let byte_off = bit_off / 8
    let chunk_bytes = chunk_bits / 8
    for i = 0; i < chunk_bytes; i = i + 1 {
      w.write_byte(data[byte_off + i], path~)
    }
    bit_off = bit_off + chunk_bits
  }
  let tail_bits = bit_len - bit_off
  write_length_determinant_small(w, tail_bits, variant, path)
  if tail_bits > 0 {
    let byte_off = bit_off / 8
    let full = tail_bits / 8
    let rem = tail_bits % 8
    for i = 0; i < full; i = i + 1 {
      w.write_byte(data[byte_off + i], path~)
    }
    if rem > 0 {
      let last = data[byte_off + full].to_int()
      for j = 0; j < rem; j = j + 1 {
        w.write_bit(((last >> (7 - j)) & 1) == 1, path~)
      }
    }
  }
}

///|
fn encode_bitstring_raw(
  ctx : EncodeCtx,
  w : BitWriter,
  sc : SizeConstraint,
  bytes : Array[Byte],
  bit_len : Int32,
  rule : String,
  path : String,
) -> Unit raise {
  if bit_len > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "BIT STRING length \{bit_len} exceeds max_items (\{ctx.budget.max_items})",
    )
  }
  let start = w.bit_length()
  match sc {
    Bounded(min, max, ext) => {
      let in_root = bit_len >= min && bit_len <= max
      if ext {
        w.write_bit(!in_root, path~)
      } else if !in_root {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "BIT STRING length \{bit_len} outside SIZE (\{min}..\{max})",
        )
      }
      if !in_root || max >= 65536 {
        write_fragmented_bitstring_bits(w, bytes, bit_len, ctx.variant, path)
      } else if min == max {
        if max > 0 {
          if ctx.variant.is_aligned() && max > 16 {
            let _ = w.align_to_octet(path~)
          }
          w.write_bit_bytes(bytes, bit_len, path~)
        }
      } else {
        write_constrained_whole(
          w,
          bit_len.to_int64(),
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          path,
        )
        if bit_len > 0 {
          if ctx.variant.is_aligned() {
            let _ = w.align_to_octet(path~)
          }
          w.write_bit_bytes(bytes, bit_len, path~)
        }
      }
    }
    SemiConstrained(min, ext) => {
      if ext {
        let in_root = bit_len >= min
        w.write_bit(!in_root, path~)
      } else if bit_len < min {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "BIT STRING length \{bit_len} below SIZE (\{min}..MAX)",
        )
      }
      write_fragmented_bitstring_bits(w, bytes, bit_len, ctx.variant, path)
    }
    Unbounded =>
      write_fragmented_bitstring_bits(w, bytes, bit_len, ctx.variant, path)
  }
  ctx.push_trace(path, start, w.bit_length(), rule, "\{bit_len} bit(s)")
}

///|
fn encode_octetstring_raw(
  ctx : EncodeCtx,
  w : BitWriter,
  sc : SizeConstraint,
  bytes : Array[Byte],
  rule : String,
  path : String,
) -> Unit raise {
  let n = bytes.length()
  if n > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "OCTET STRING length \{n} exceeds max_items (\{ctx.budget.max_items})",
    )
  }
  let start = w.bit_length()
  match sc {
    Bounded(min, max, ext) => {
      let in_root = n >= min && n <= max
      if ext {
        w.write_bit(!in_root, path~)
      } else if !in_root {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "OCTET STRING length \{n} outside SIZE (\{min}..\{max})",
        )
      }
      if !in_root || max >= 65536 {
        write_fragmented_bytes(w, bytes, ctx.variant, path)
      } else if min == max {
        if max > 0 {
          if ctx.variant.is_aligned() && max > 2 {
            let _ = w.align_to_octet(path~)
          }
          w.write_bytes(bytes, path~)
        }
      } else {
        write_constrained_whole(
          w,
          n.to_int64(),
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          path,
        )
        if n > 0 {
          if ctx.variant.is_aligned() {
            let _ = w.align_to_octet(path~)
          }
          w.write_bytes(bytes, path~)
        }
      }
    }
    SemiConstrained(min, ext) => {
      if ext {
        let in_root = n >= min
        w.write_bit(!in_root, path~)
      } else if n < min {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "OCTET STRING length \{n} below SIZE (\{min}..MAX)",
        )
      }
      write_fragmented_bytes(w, bytes, ctx.variant, path)
    }
    Unbounded => write_fragmented_bytes(w, bytes, ctx.variant, path)
  }
  ctx.push_trace(path, start, w.bit_length(), rule, "\{n} byte(s)")
}

///|
fn write_known_mult_chars(
  w : BitWriter,
  codes : Array[Int32],
  offset : Int32,
  count : Int32,
  eff : EffectiveAlphabet,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  let b = if variant.is_aligned() { eff.bits_aper } else { eff.bits_uper }
  let use_raw = if variant.is_aligned() {
    eff.use_raw_code_aper
  } else {
    eff.use_raw_code_uper
  }
  if b == 0 {
    return
  }
  for i = 0; i < count; i = i + 1 {
    let code = codes[offset + i]
    let encoded = if use_raw {
      code
    } else {
      sorted_codes_index(eff.codes, code)
    }
    let u = encoded.to_int64().reinterpret_as_uint64() & 0xFFFFFFFFUL
    w.write_bits_u64(u, b, path~)
  }
}

///|
fn write_fragmented_chars(
  w : BitWriter,
  codes : Array[Int32],
  eff : EffectiveAlphabet,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  let total = codes.length()
  let mut offset = 0
  while total - offset >= 16384 {
    let rem = total - offset
    let mult = if rem >= 65536 {
      4
    } else if rem >= 49152 {
      3
    } else if rem >= 32768 {
      2
    } else {
      1
    }
    let chunk = mult * 16384
    write_fragment_header(w, mult, variant, path)
    write_known_mult_chars(w, codes, offset, chunk, eff, variant, path)
    offset = offset + chunk
  }
  let tail = total - offset
  write_length_determinant_small(w, tail, variant, path)
  write_known_mult_chars(w, codes, offset, tail, eff, variant, path)
}

///|
fn encode_restricted_string(
  ctx : EncodeCtx,
  w : BitWriter,
  kind : StringKind,
  sc : SizeConstraint,
  permitted : String?,
  val : PerValue,
  path : String,
) -> Unit raise {
  let s = match val {
    StrVal(x) => x
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected \{kind.to_string()}",
      )
  }
  if s.length() > ctx.budget.max_string_len {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "string length exceeds max_string_len (\{ctx.budget.max_string_len})",
    )
  }
  let start = w.bit_length()
  if !kind.is_known_multiplier() && !kind.is_visible_time() {
    // X.691 §30.6: non-known-multiplier character strings (UTF8String, GeneralString,
    // GraphicString, TeletexString, VideotexString, ObjectDescriptor)
    let mut char_count = 0
    for _ch in s {
      char_count = char_count + 1
    }
    match sc {
      Bounded(min, max, ext) =>
        if !ext && (char_count < min || char_count > max) {
          raise make_error(
            Encode,
            OutOfRange,
            w.bit_length(),
            path,
            "\{kind.to_string()} length \{char_count} outside SIZE (\{min}..\{max})",
          )
        }
      SemiConstrained(min, ext) =>
        if !ext && char_count < min {
          raise make_error(
            Encode,
            OutOfRange,
            w.bit_length(),
            path,
            "\{kind.to_string()} length \{char_count} below SIZE (\{min}..MAX)",
          )
        }
      Unbounded => ()
    }
    let bytes = @utf8.encode(s).to_array()
    if bytes.length() > ctx.budget.max_string_len {
      raise make_error(
        Budget,
        BudgetExceeded,
        w.bit_length(),
        path,
        "\{kind.to_string()} byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
      )
    }
    write_fragmented_bytes(w, bytes, ctx.variant, path)
    let rule = match kind {
      UTF8String => "UTF8_STRING"
      _ => kind.to_string()
    }
    ctx.push_trace(
      path,
      start,
      w.bit_length(),
      rule,
      "\{bytes.length()} octet(s)",
    )
    return
  }
  let wire_permitted = if kind.is_visible_time() { None } else { permitted }
  let wire_sc = if kind.is_visible_time() { Unbounded } else { sc }
  let eff = compute_effective_alphabet(kind, wire_permitted, path)
  let codes : Array[Int32] = []
  for ch in s {
    let c = ch.to_int()
    if !eff.contains(c) {
      raise make_error(
        Encode,
        InvalidAlphabetChar,
        w.bit_length(),
        path,
        "character '\{ch}' not permitted in \{kind.to_string()}",
      )
    }
    codes.push(c)
  }
  let n = codes.length()
  if kind.is_visible_time() && n == 0 {
    raise make_error(
      Encode,
      InvalidConstraint,
      w.bit_length(),
      path,
      "\{kind.to_string()} cannot be empty",
    )
  }
  match kind {
    GeneralizedTime =>
      validate_generalized_time(
        s,
        ctx.variant.is_canonical(),
        Encode,
        w.bit_length(),
        path,
      )
    UTCTime =>
      validate_utc_time(
        s,
        ctx.variant.is_canonical(),
        Encode,
        w.bit_length(),
        path,
      )
    _ => ()
  }
  let b = if ctx.variant.is_aligned() { eff.bits_aper } else { eff.bits_uper }
  let b64 = b.to_int64()
  match wire_sc {
    Bounded(min, max, ext) => {
      let in_root = n >= min && n <= max
      if ext {
        w.write_bit(!in_root, path~)
      } else if !in_root {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "\{kind.to_string()} length \{n} outside SIZE (\{min}..\{max})",
        )
      }
      if !in_root || max >= 65536 {
        write_fragmented_chars(w, codes, eff, ctx.variant, path)
      } else if min == max {
        if max > 0 {
          if ctx.variant.is_aligned() && max.to_int64() * b64 > 16L {
            let _ = w.align_to_octet(path~)
          }
          write_known_mult_chars(w, codes, 0, n, eff, ctx.variant, path)
        }
      } else {
        write_constrained_whole(
          w,
          n.to_int64(),
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          path,
        )
        if n > 0 {
          if ctx.variant.is_aligned() && max.to_int64() * b64 >= 16L {
            let _ = w.align_to_octet(path~)
          }
          write_known_mult_chars(w, codes, 0, n, eff, ctx.variant, path)
        }
      }
    }
    SemiConstrained(min, ext) => {
      if ext {
        let in_root = n >= min
        w.write_bit(!in_root, path~)
      } else if n < min {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "\{kind.to_string()} length \{n} below SIZE (\{min}..MAX)",
        )
      }
      write_fragmented_chars(w, codes, eff, ctx.variant, path)
    }
    Unbounded => write_fragmented_chars(w, codes, eff, ctx.variant, path)
  }
  ctx.push_trace(
    path,
    start,
    w.bit_length(),
    kind.to_string(),
    "\{n} char(s) @ \{b} bit/char",
  )
}

///|
/// Determine whether a `SeqField` should be encoded on the wire and return its value if present.
fn resolve_seq_field_encode(
  schema : Schema,
  fields : Array[NamedVal],
  f : SeqField,
  path : String,
  bit_offset : Int32,
  kind_label : String,
) -> PerValue? raise {
  match find_named_val(fields, f.name) {
    Some(fv) =>
      match f.default_val {
        Some(dv) =>
          if matches_default_val(schema, fv, dv, f.field_type) {
            None
          } else {
            Some(fv)
          }
        None => Some(fv)
      }
    None =>
      if f.has_presence_bit() {
        None
      } else {
        raise make_error(
          Encode,
          MissingField,
          bit_offset,
          "\{path}.\{f.name}",
          "missing required \{kind_label} field '\{f.name}'",
        )
      }
  }
}

///|
fn encode_seq_like(
  ctx : EncodeCtx,
  w : BitWriter,
  root : Array[SeqField],
  extensible : Bool,
  exts : Array[SeqExtension],
  val : PerValue,
  depth : Int32,
  path : String,
  kind_label : String,
) -> Unit raise {
  let fields = match val {
    SeqVal(fs) => fs
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected \{kind_label} object",
      )
  }
  let known : Array[String] = []
  for i = 0; i < root.length(); i = i + 1 {
    known.push(root[i].name)
  }
  for i = 0; i < exts.length(); i = i + 1 {
    match exts[i] {
      Single(f) => known.push(f.name)
      Group(g) =>
        for j = 0; j < g.length(); j = j + 1 {
          known.push(g[j].name)
        }
    }
  }
  for i = 0; i < fields.length(); i = i + 1 {
    if !contains_string(known, fields[i].name) {
      raise make_error(
        Encode,
        UnknownField,
        w.bit_length(),
        "\{path}.\{fields[i].name}",
        "unknown \{kind_label} field '\{fields[i].name}'",
      )
    }
  }
  let ext_presence : Array[Bool] = []
  let mut any_ext = false
  for i = 0; i < exts.length(); i = i + 1 {
    let present = match exts[i] {
      Single(f) =>
        match find_named_val(fields, f.name) {
          Some(fv) =>
            match f.default_val {
              Some(dv) => !matches_default_val(ctx.schema, fv, dv, f.field_type)
              None => true
            }
          None => false
        }
      Group(g) => {
        let mut group_any = false
        for j = 0; j < g.length(); j = j + 1 {
          match find_named_val(fields, g[j].name) {
            Some(_) => {
              group_any = true
              break
            }
            None => ()
          }
        }
        group_any
      }
    }
    if present {
      any_ext = true
    }
    ext_presence.push(present)
  }
  let prefix = if kind_label == "SET" { "SET" } else { "SEQ" }
  if extensible {
    let s = w.bit_length()
    w.write_bit(any_ext, path~)
    ctx.push_trace(
      path,
      s,
      w.bit_length(),
      "\{prefix}_EXT_BIT",
      if any_ext {
        "extensions present"
      } else {
        "no extensions"
      },
    )
  }
  let root_vals : Array[PerValue?] = []
  let opt_start = w.bit_length()
  let mut opt_count = 0
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    let resolved = resolve_seq_field_encode(
      ctx.schema,
      fields,
      f,
      path,
      w.bit_length(),
      kind_label,
    )
    root_vals.push(resolved)
    if f.has_presence_bit() {
      let present = match resolved {
        Some(_) => true
        None => false
      }
      w.write_bit(present, path~)
      opt_count = opt_count + 1
    }
  }
  if opt_count > 0 {
    ctx.push_trace(
      path,
      opt_start,
      w.bit_length(),
      "\{prefix}_OPT_BITMAP",
      "\{opt_count} optional/default flag(s)",
    )
  }
  for i = 0; i < root.length(); i = i + 1 {
    match root_vals[i] {
      Some(fv) =>
        encode_type(
          ctx,
          w,
          root[i].field_type,
          fv,
          depth + 1,
          "\{path}.\{root[i].name}",
        )
      None => ()
    }
  }
  if extensible && any_ext {
    let bm_start = w.bit_length()
    write_normally_small_length(w, exts.length(), ctx.variant, path)
    for i = 0; i < ext_presence.length(); i = i + 1 {
      w.write_bit(ext_presence[i], path~)
    }
    ctx.push_trace(
      path,
      bm_start,
      w.bit_length(),
      "\{prefix}_EXT_BITMAP",
      "\{exts.length()} extension slot(s)",
    )
    for i = 0; i < exts.length(); i = i + 1 {
      if !ext_presence[i] {
        continue
      }
      let open_start = w.bit_length()
      let tmp_w = BitWriter::new(ctx.budget)
      let inner_ctx : EncodeCtx = {
        schema: ctx.schema,
        variant: ctx.variant,
        budget: ctx.budget,
        record_trace: false,
        trace: [],
      }
      let ext_label = match exts[i] {
        Single(f) => {
          let fv = match find_named_val(fields, f.name) {
            Some(v) => v
            None =>
              raise make_error(
                Encode,
                MissingField,
                w.bit_length(),
                "\{path}.\{f.name}",
                "missing extension field '\{f.name}'",
              )
          }
          encode_type(
            inner_ctx,
            tmp_w,
            f.field_type,
            fv,
            depth + 1,
            "\{path}.\{f.name}",
          )
          "\{path}.\{f.name}"
        }
        Group(g) => {
          let g_vals : Array[PerValue?] = []
          for j = 0; j < g.length(); j = j + 1 {
            let gf = g[j]
            let resolved = resolve_seq_field_encode(
              ctx.schema,
              fields,
              gf,
              path,
              w.bit_length(),
              kind_label,
            )
            g_vals.push(resolved)
            if gf.has_presence_bit() {
              let p = match resolved {
                Some(_) => true
                None => false
              }
              tmp_w.write_bit(p, path~)
            }
          }
          for j = 0; j < g.length(); j = j + 1 {
            match g_vals[j] {
              Some(fv) =>
                encode_type(
                  inner_ctx,
                  tmp_w,
                  g[j].field_type,
                  fv,
                  depth + 1,
                  "\{path}.\{g[j].name}",
                )
              None => ()
            }
          }
          "\{path}.[[ext_group_\{i}]]"
        }
      }
      let open_bytes = tmp_w.to_bytes()
      write_open_type_bytes(w, open_bytes, ctx.variant, ext_label)
      ctx.push_trace(
        ext_label,
        open_start,
        w.bit_length(),
        "OPEN_TYPE_EXT",
        "\{open_bytes.length()} octet(s)",
      )
    }
  }
}

///|
fn compare_padded_octets(a : Array[Byte], b : Array[Byte]) -> Int32 {
  let min_len = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < min_len; i = i + 1 {
    let av = a[i].to_int()
    let bv = b[i].to_int()
    if av != bv {
      return av - bv
    }
  }
  a.length() - b.length()
}

///|
/// Sort `SET OF` items per ITU-T X.691 §22.1 when `ctx.variant.is_canonical()` is true:
/// each component encoding is padded with 0..7 trailing zero bits to an octet multiple and
/// compared in ascending unsigned-octet lexicographical order.
fn canonical_sort_set_of_items(
  ctx : EncodeCtx,
  elem : AsnType,
  items : Array[PerValue],
  depth : Int32,
  path : String,
) -> Array[PerValue] raise {
  let out : Array[PerValue] = []
  for i = 0; i < items.length(); i = i + 1 {
    out.push(items[i])
  }
  if !ctx.variant.is_canonical() || out.length() <= 1 {
    return out
  }
  let keys : Array[Array[Byte]] = []
  let inner_ctx : EncodeCtx = {
    schema: ctx.schema,
    variant: ctx.variant,
    budget: ctx.budget,
    record_trace: false,
    trace: [],
  }
  for i = 0; i < out.length(); i = i + 1 {
    let tmp_w = BitWriter::new(ctx.budget)
    encode_type(inner_ctx, tmp_w, elem, out[i], depth + 1, "\{path}[\{i}]")
    keys.push(tmp_w.to_raw_bytes())
  }
  for i = 1; i < out.length(); i = i + 1 {
    let kv = out[i]
    let kb = keys[i]
    let mut j = i - 1
    while j >= 0 && compare_padded_octets(keys[j], kb) > 0 {
      out[j + 1] = out[j]
      keys[j + 1] = keys[j]
      j = j - 1
    }
    out[j + 1] = kv
    keys[j + 1] = kb
  }
  out
}

///|
fn encode_sequence_of_like(
  ctx : EncodeCtx,
  w : BitWriter,
  elem : AsnType,
  sc : SizeConstraint,
  val : PerValue,
  depth : Int32,
  path : String,
  is_set_of : Bool,
) -> Unit raise {
  let label = if is_set_of { "SET OF" } else { "SEQUENCE OF" }
  let prefix = if is_set_of { "SET_OF" } else { "SEQ_OF" }
  let raw_items = match val {
    SeqOfVal(xs) => xs
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected \{label} array",
      )
  }
  let n = raw_items.length()
  if n > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "\{label} length \{n} exceeds max_items (\{ctx.budget.max_items})",
    )
  }
  let items = if is_set_of {
    canonical_sort_set_of_items(ctx, elem, raw_items, depth, path)
  } else {
    raw_items
  }
  let mut use_fragmented = false
  let len_start = w.bit_length()
  match sc {
    Bounded(min, max, ext) => {
      let in_root = n >= min && n <= max
      if ext {
        w.write_bit(!in_root, path~)
      } else if !in_root {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "\{label} length \{n} outside SIZE (\{min}..\{max})",
        )
      }
      if !in_root || max >= 65536 {
        use_fragmented = true
      } else if min < max {
        write_constrained_whole(
          w,
          n.to_int64(),
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          path,
        )
      }
    }
    SemiConstrained(min, ext) => {
      if ext {
        w.write_bit(!(n >= min), path~)
      } else if n < min {
        raise make_error(
          Encode,
          OutOfRange,
          w.bit_length(),
          path,
          "\{label} length \{n} below SIZE (\{min}..MAX)",
        )
      }
      use_fragmented = true
    }
    Unbounded => use_fragmented = true
  }
  if !use_fragmented {
    if w.bit_length() > len_start {
      ctx.push_trace(
        path,
        len_start,
        w.bit_length(),
        "\{prefix}_LEN",
        "\{n} item(s)",
      )
    }
    for i = 0; i < n; i = i + 1 {
      encode_type(ctx, w, elem, items[i], depth + 1, "\{path}[\{i}]")
    }
  } else {
    let mut offset = 0
    while n - offset >= 16384 {
      let rem = n - offset
      let mult = if rem >= 65536 {
        4
      } else if rem >= 49152 {
        3
      } else if rem >= 32768 {
        2
      } else {
        1
      }
      let chunk = mult * 16384
      let fs = w.bit_length()
      write_fragment_header(w, mult, ctx.variant, path)
      ctx.push_trace(
        path,
        fs,
        w.bit_length(),
        "\{prefix}_FRAG_HDR",
        "\{chunk} item(s)",
      )
      for i = 0; i < chunk; i = i + 1 {
        encode_type(
          ctx,
          w,
          elem,
          items[offset + i],
          depth + 1,
          "\{path}[\{offset + i}]",
        )
      }
      offset = offset + chunk
    }
    let tail = n - offset
    let ts = w.bit_length()
    write_length_determinant_small(w, tail, ctx.variant, path)
    ctx.push_trace(path, ts, w.bit_length(), "\{prefix}_LEN", "\{tail} item(s)")
    for i = 0; i < tail; i = i + 1 {
      encode_type(
        ctx,
        w,
        elem,
        items[offset + i],
        depth + 1,
        "\{path}[\{offset + i}]",
      )
    }
  }
}

///|
fn encode_choice(
  ctx : EncodeCtx,
  w : BitWriter,
  root : Array[ChoiceAlt],
  extensible : Bool,
  exts : Array[ChoiceAlt],
  val : PerValue,
  depth : Int32,
  path : String,
) -> Unit raise {
  let (alt_name, inner) = coerce_choice(val, path)
  let sorted_root = sorted_choice_root(ctx.schema, root, exts, path)
  let start = w.bit_length()
  for i = 0; i < sorted_root.length(); i = i + 1 {
    if sorted_root[i].name == alt_name {
      if extensible {
        w.write_bit(false, path~)
      }
      if sorted_root.length() > 1 {
        write_constrained_whole(
          w,
          i.to_int64(),
          0L,
          (sorted_root.length() - 1).to_int64(),
          ctx.variant,
          path,
        )
      }
      ctx.push_trace(
        path,
        start,
        w.bit_length(),
        "CHOICE_INDEX",
        "\{alt_name} (root #\{i})",
      )
      encode_type(
        ctx,
        w,
        sorted_root[i].alt_type,
        inner,
        depth + 1,
        "\{path}.\{alt_name}",
      )
      return
    }
  }
  if extensible {
    for i = 0; i < exts.length(); i = i + 1 {
      if exts[i].name == alt_name {
        w.write_bit(true, path~)
        write_normally_small_nonneg(w, i, ctx.variant, path)
        ctx.push_trace(
          path,
          start,
          w.bit_length(),
          "CHOICE_EXT_INDEX",
          "\{alt_name} (ext #\{i})",
        )
        let open_start = w.bit_length()
        let tmp_w = BitWriter::new(ctx.budget)
        let inner_ctx : EncodeCtx = {
          schema: ctx.schema,
          variant: ctx.variant,
          budget: ctx.budget,
          record_trace: false,
          trace: [],
        }
        encode_type(
          inner_ctx,
          tmp_w,
          exts[i].alt_type,
          inner,
          depth + 1,
          "\{path}.\{alt_name}",
        )
        let open_bytes = tmp_w.to_bytes()
        write_open_type_bytes(w, open_bytes, ctx.variant, "\{path}.\{alt_name}")
        ctx.push_trace(
          "\{path}.\{alt_name}",
          open_start,
          w.bit_length(),
          "CHOICE_EXT_OPEN_TYPE",
          "\{open_bytes.length()} octet(s)",
        )
        return
      }
    }
  }
  raise make_error(
    Encode,
    UnknownAlternative,
    w.bit_length(),
    path,
    "unknown CHOICE alternative '\{alt_name}'",
  )
}
