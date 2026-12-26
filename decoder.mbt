///|
/// Result of a traced PER decode operation.
pub struct DecodeResult {
  value : PerValue
  total_bits : Int32
  trace : Array[BitTraceEntry]
}

///|
priv struct DecodeCtx {
  schema : Schema
  variant : PerVariant
  budget : CodecBudget
  record_trace : Bool
  trace : Array[BitTraceEntry]
}

///|
fn DecodeCtx::push_trace(
  self : DecodeCtx,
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
/// Decode PER bytes against root type `root_name` in `schema` using any `PerVariant`.
pub fn decode_per(
  schema : Schema,
  root_name : String,
  data : Array[Byte],
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[PerValue, PerError] {
  try {
    let res = decode_per_inner(schema, root_name, data, variant, budget, false)
    Ok(res.value)
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
/// Decode PER bytes and return the decoded `PerValue`, consumed bit count, and bit-offset trace.
pub fn decode_per_with_trace(
  schema : Schema,
  root_name : String,
  data : Array[Byte],
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[DecodeResult, PerError] {
  Ok(decode_per_inner(schema, root_name, data, variant, budget, true)) catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
/// Decode PER bytes directly into a canonical JER-style JSON string.
pub fn decode_per_to_json(
  schema : Schema,
  root_name : String,
  data : Array[Byte],
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[String, PerError] {
  match decode_per(schema, root_name, data, variant, budget) {
    Ok(v) => Ok(value_to_json(v))
    Err(e) => Err(e)
  }
}

///|
/// Decode an `OpenType` / Information Object Class `&Type` payload (`OctetVal` or hex `StrVal`)
/// against a known `type_name` in `schema`.
pub fn decode_open_type_value(
  schema : Schema,
  type_name : String,
  open_val : PerValue,
  variant : PerVariant,
  budget : CodecBudget,
) -> Result[PerValue, PerError] {
  try {
    let bytes = coerce_octetstring(open_val, type_name)
    decode_per(schema, type_name, bytes, variant, budget)
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn decode_per_inner(
  schema : Schema,
  root_name : String,
  data : Array[Byte],
  variant : PerVariant,
  budget : CodecBudget,
  record_trace : Bool,
) -> DecodeResult raise {
  validate_budget(budget)
  validate_schema_inner(schema)
  let root_ty = match schema.find_type(root_name) {
    Some(ty) => ty
    None =>
      raise make_error(
        Decode,
        UnknownTypeRef,
        0,
        root_name,
        "root type '\{root_name}' not found in schema",
      )
  }
  let ctx : DecodeCtx = { schema, variant, budget, record_trace, trace: [], }
  let r = BitReader::new(data, budget)
  let value = decode_type(ctx, r, root_ty, 0, root_name)
  let consumed_bits = r.bit_offset()
  r.verify_trailing_bits(budget.strict_trailing_zero_bits, path=root_name)
  let pad_bits = r.bit_offset() - consumed_bits
  if record_trace && pad_bits > 0 {
    ctx.push_trace(
      root_name,
      consumed_bits,
      r.bit_offset(),
      "TRAILING_PAD",
      "\{pad_bits} zero bit(s)",
    )
  }
  { value, total_bits: consumed_bits, trace: ctx.trace, }
}

///|
fn decode_type(
  ctx : DecodeCtx,
  r : BitReader,
  ty : AsnType,
  depth : Int32,
  path : String,
) -> PerValue raise {
  if depth > ctx.budget.max_depth {
    raise make_error(
      Budget,
      BudgetExceeded,
      r.bit_offset(),
      path,
      "decode nesting exceeds max_depth (\{ctx.budget.max_depth})",
    )
  }
  match ty {
    Tagged(_, _, inner) => decode_type(ctx, r, inner, depth + 1, path)
    TypeRef(name) =>
      match ctx.schema.find_type(name) {
        Some(resolved) => decode_type(ctx, r, resolved, depth + 1, path)
        None =>
          raise make_error(
            Decode,
            UnknownTypeRef,
            r.bit_offset(),
            path,
            "unknown type '\{name}'",
          )
      }
    Boolean => {
      let start = r.bit_offset()
      let b = r.read_bit(path~)
      ctx.push_trace(
        path,
        start,
        r.bit_offset(),
        "BOOLEAN",
        if b {
          "true"
        } else {
          "false"
        },
      )
      BoolVal(b)
    }
    Null => {
      let start = r.bit_offset()
      ctx.push_trace(path, start, start, "NULL", "null")
      NullVal
    }
    Integer(ic) => decode_integer(ctx, r, ic, path)
    Real(base10) => decode_real(ctx, r, base10, path)
    Enumerated(root, ext, exts) =>
      decode_enumerated(ctx, r, root, ext, exts, path)
    BitString(sc) => {
      let (bytes, bit_len) = decode_bitstring_raw(
        ctx, r, sc, "BIT_STRING", path,
      )
      BitVal(bytes, bit_len)
    }
    BitStringNamed(_, sc) => {
      let (bytes, bit_len) = decode_bitstring_raw(
        ctx, r, sc, "NAMED_BIT_STRING", path,
      )
      BitVal(bytes, bit_len)
    }
    BitStringContaining(target, sc) =>
      decode_bitstring_containing(ctx, r, target, sc, depth, path)
    OctetString(sc) => {
      let bytes = decode_octetstring_raw(ctx, r, sc, "OCTET_STRING", path)
      OctetVal(bytes)
    }
    OctetStringContaining(target, sc) =>
      decode_octetstring_containing(ctx, r, target, sc, depth, path)
    OpenType => decode_open_type_field(ctx, r, path)
    ObjectIdentifier => decode_oid(ctx, r, path)
    RelativeOid => decode_relative_oid(ctx, r, path)
    OidIri => decode_iri(ctx, r, true, path)
    RelativeOidIri => decode_iri(ctx, r, false, path)
    RestrictedString(kind, sc, permitted) =>
      decode_restricted_string(ctx, r, kind, sc, permitted, path)
    Time => decode_time_utf8(ctx, r, "TIME", path)
    Duration => decode_time_utf8(ctx, r, "DURATION", path)
    Date => decode_date(ctx, r, path)
    TimeOfDay => decode_time_of_day(ctx, r, path)
    DateTime => decode_date_time(ctx, r, path)
    External => decode_type(ctx, r, associated_external_type(), depth + 1, path)
    EmbeddedPdv =>
      decode_type(ctx, r, associated_embedded_pdv_type(), depth + 1, path)
    CharacterString =>
      decode_type(ctx, r, associated_character_string_type(), depth + 1, path)
    Sequence(root, ext, exts) =>
      decode_seq_like(ctx, r, root, ext, exts, depth, path, "SEQ")
    Set(root, ext, exts) => {
      let sorted_root = sorted_set_root(ctx.schema, root, exts, path)
      decode_seq_like(ctx, r, sorted_root, ext, exts, depth, path, "SET")
    }
    SequenceOf(elem, sc) =>
      decode_sequence_of_like(ctx, r, elem, sc, depth, path, "SEQ_OF", false)
    SetOf(elem, sc) =>
      decode_sequence_of_like(ctx, r, elem, sc, depth, path, "SET_OF", true)
    Choice(root, ext, exts) =>
      decode_choice(ctx, r, root, ext, exts, depth, path)
  }
}

///|
fn decode_real(
  ctx : DecodeCtx,
  r : BitReader,
  base10 : Bool,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let octets = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  if base10 &&
    octets.length() > 0 &&
    (octets[0].to_int() & 0x80) != 0 &&
    ctx.variant.is_canonical() {
    raise make_error(
      Decode,
      InvalidConstraint,
      start,
      path,
      "REAL constrained to base 10 cannot use binary REAL octets in CANONICAL-PER",
    )
  }
  let d = decode_real_octets(octets, ctx.variant.is_canonical(), start, path)
  let rule = if base10 { "REAL_BASE10" } else { "REAL" }
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    rule,
    "\{octets.length()} content octet(s)",
  )
  RealVal(d)
}

///|
fn decode_oid(ctx : DecodeCtx, r : BitReader, path : String) -> PerValue raise {
  let start = r.bit_offset()
  let octets = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  let dotted = decode_oid_octets(octets, start, path)
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    "OBJECT_IDENTIFIER",
    "\{dotted} (\{octets.length()}B)",
  )
  OidVal(dotted)
}

///|
fn decode_relative_oid(
  ctx : DecodeCtx,
  r : BitReader,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let octets = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  let dotted = decode_relative_oid_octets(octets, start, path)
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    "RELATIVE_OID",
    "\{dotted} (\{octets.length()}B)",
  )
  OidVal(dotted)
}

///|
fn decode_iri(
  ctx : DecodeCtx,
  r : BitReader,
  is_absolute : Bool,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  if bytes.length() > ctx.budget.max_string_len {
    raise make_error(
      Budget,
      BudgetExceeded,
      start,
      path,
      "IRI byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
    )
  }
  let s = @utf8.decode(Bytes::from_array(bytes)) catch {
    _ =>
      raise make_error(
        Decode,
        InvalidAlphabetChar,
        start,
        path,
        "invalid UTF-8 byte sequence in IRI",
      )
  }
  validate_iri_syntax(s, is_absolute, Decode, start, path)
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    if is_absolute {
      "OID_IRI"
    } else {
      "RELATIVE_OID_IRI"
    },
    s,
  )
  StrVal(s)
}

///|
fn decode_time_utf8(
  ctx : DecodeCtx,
  r : BitReader,
  rule : String,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  if bytes.length() == 0 {
    raise make_error(
      Decode,
      InvalidLengthDeterminant,
      start,
      path,
      "\{rule} cannot be 0 octets",
    )
  }
  if bytes.length() > ctx.budget.max_string_len {
    raise make_error(
      Budget,
      BudgetExceeded,
      start,
      path,
      "\{rule} byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
    )
  }
  let s = @utf8.decode(Bytes::from_array(bytes)) catch {
    _ =>
      raise make_error(
        Decode,
        InvalidAlphabetChar,
        start,
        path,
        "invalid UTF-8 byte sequence in \{rule}",
      )
  }
  if rule == "DURATION" {
    validate_duration_syntax(s, Decode, start, path)
  } else if rule == "TIME" {
    validate_time_syntax(s, Decode, start, path)
  }
  ctx.push_trace(path, start, r.bit_offset(), rule, s)
  StrVal(s)
}

///|
fn read_date_encoding_bits(
  r : BitReader,
  variant : PerVariant,
  strict : Bool,
  path : String,
) -> (Int64, Int32, Int32) raise {
  let start_off = r.bit_offset()
  let y_choice = read_constrained_whole(r, 0L, 3L, variant, strict, path).to_int()
  let year : Int64 = if y_choice == 0 {
    read_constrained_whole(r, 2005L, 2020L, variant, strict, path)
  } else if y_choice == 1 {
    read_constrained_whole(r, 2021L, 2276L, variant, strict, path)
  } else if y_choice == 2 {
    read_constrained_whole(r, 1749L, 2004L, variant, strict, path)
  } else {
    read_unconstrained_whole(r, variant, strict, path)
  }
  let month = read_constrained_whole(r, 1L, 12L, variant, strict, path).to_int()
  let day = read_constrained_whole(r, 1L, 31L, variant, strict, path).to_int()
  if !is_valid_calendar_date(year, month, day) {
    raise make_error(
      Decode,
      OutOfRange,
      start_off,
      path,
      "decoded invalid calendar DATE (\{year}-\{month}-\{day})",
    )
  }
  (year, month, day)
}

///|
fn read_time_of_day_encoding_bits(
  r : BitReader,
  variant : PerVariant,
  strict : Bool,
  path : String,
) -> (Int32, Int32, Int32) raise {
  let start_off = r.bit_offset()
  let hh = read_constrained_whole(r, 0L, 24L, variant, strict, path).to_int()
  let mm = read_constrained_whole(r, 0L, 59L, variant, strict, path).to_int()
  let ss = read_constrained_whole(r, 0L, 60L, variant, strict, path).to_int()
  if hh == 24 && (mm != 0 || ss != 0) {
    raise make_error(
      Decode,
      OutOfRange,
      start_off,
      path,
      "decoded invalid TIME-OF-DAY (\{hh}:\{mm}:\{ss})",
    )
  }
  (hh, mm, ss)
}

///|
fn decode_date(ctx : DecodeCtx, r : BitReader, path : String) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let (year, month, day) = read_date_encoding_bits(r, ctx.variant, strict, path)
  let s = format_asn1_date(year, month, day)
  ctx.push_trace(path, start, r.bit_offset(), "DATE", s)
  StrVal(s)
}

///|
fn decode_time_of_day(
  ctx : DecodeCtx,
  r : BitReader,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let (hh, mm, ss) = read_time_of_day_encoding_bits(
    r,
    ctx.variant,
    strict,
    path,
  )
  let s = format_asn1_time_of_day(hh, mm, ss)
  ctx.push_trace(path, start, r.bit_offset(), "TIME_OF_DAY", s)
  StrVal(s)
}

///|
fn decode_date_time(
  ctx : DecodeCtx,
  r : BitReader,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let (year, month, day) = read_date_encoding_bits(r, ctx.variant, strict, path)
  let (hh, mm, ss) = read_time_of_day_encoding_bits(
    r,
    ctx.variant,
    strict,
    path,
  )
  let s = "\{format_asn1_date(year, month, day)}T\{format_asn1_time_of_day(hh, mm, ss)}"
  ctx.push_trace(path, start, r.bit_offset(), "DATE_TIME", s)
  StrVal(s)
}

///|
fn decode_open_type_field(
  ctx : DecodeCtx,
  r : BitReader,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  if bytes.length() == 0 {
    raise make_error(
      Decode,
      InvalidLengthDeterminant,
      start,
      path,
      "OPEN_TYPE payload cannot be 0 octets",
    )
  }
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    "OPEN_TYPE",
    "\{bytes.length()} octet(s)",
  )
  OctetVal(bytes)
}

///|
fn decode_bitstring_containing(
  ctx : DecodeCtx,
  r : BitReader,
  target : AsnType,
  sc : SizeConstraint,
  depth : Int32,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let (bytes, bit_len) = decode_bitstring_raw(
    ctx, r, sc, "BIT_STRING_CONTAINING", path,
  )
  if bit_len % 8 != 0 {
    raise make_error(
      Decode,
      InvalidLengthDeterminant,
      start,
      path,
      "BIT STRING (CONTAINING ...) complete encoding must be octet-aligned, got \{bit_len} bits",
    )
  }
  let inner_r = BitReader::new(bytes, ctx.budget)
  let inner_ctx : DecodeCtx = {
    schema: ctx.schema,
    variant: ctx.variant,
    budget: ctx.budget,
    record_trace: false,
    trace: [],
  }
  let v = decode_type(inner_ctx, inner_r, target, depth + 1, path)
  inner_r.verify_trailing_bits(ctx.budget.strict_trailing_zero_bits, path~)
  v
}

///|
fn decode_octetstring_containing(
  ctx : DecodeCtx,
  r : BitReader,
  target : AsnType,
  sc : SizeConstraint,
  depth : Int32,
  path : String,
) -> PerValue raise {
  let bytes = decode_octetstring_raw(
    ctx, r, sc, "OCTET_STRING_CONTAINING", path,
  )
  let inner_r = BitReader::new(bytes, ctx.budget)
  let inner_ctx : DecodeCtx = {
    schema: ctx.schema,
    variant: ctx.variant,
    budget: ctx.budget,
    record_trace: false,
    trace: [],
  }
  let v = decode_type(inner_ctx, inner_r, target, depth + 1, path)
  inner_r.verify_trailing_bits(ctx.budget.strict_trailing_zero_bits, path~)
  v
}

///|
fn decode_integer(
  ctx : DecodeCtx,
  r : BitReader,
  ic : IntConstraint,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  match ic {
    Unconstrained => {
      let v = read_unconstrained_whole(r, ctx.variant, strict, path)
      ctx.push_trace(path, start, r.bit_offset(), "UNCONSTRAINED_INT", "\{v}")
      IntVal(v)
    }
    SemiConstrained(lb, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      let v = if is_ext {
        read_unconstrained_whole(r, ctx.variant, strict, path)
      } else {
        read_semi_constrained_whole(r, lb, ctx.variant, strict, path)
      }
      ctx.push_trace(
        path,
        start,
        r.bit_offset(),
        if is_ext {
          "SEMI_INT_EXT"
        } else {
          "SEMI_INT"
        },
        "\{v}",
      )
      IntVal(v)
    }
    Constrained(lb, ub, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      let v = if is_ext {
        read_unconstrained_whole(r, ctx.variant, strict, path)
      } else {
        read_constrained_whole(r, lb, ub, ctx.variant, strict, path)
      }
      ctx.push_trace(
        path,
        start,
        r.bit_offset(),
        if is_ext {
          "CONSTRAINED_INT_EXT"
        } else {
          "CONSTRAINED_INT"
        },
        "\{v}",
      )
      IntVal(v)
    }
  }
}

///|
fn decode_enumerated(
  ctx : DecodeCtx,
  r : BitReader,
  root : Array[EnumItem],
  extensible : Bool,
  exts : Array[EnumItem],
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let is_ext = if extensible { r.read_bit(path~) } else { false }
  if !is_ext {
    let sorted_root = sorted_enum_root(root)
    let idx = read_constrained_whole(
      r,
      0L,
      (sorted_root.length() - 1).to_int64(),
      ctx.variant,
      strict,
      path,
    ).to_int()
    let name = sorted_root[idx].name
    ctx.push_trace(
      path,
      start,
      r.bit_offset(),
      "ENUMERATED_ROOT",
      "\{name} (idx=\{idx})",
    )
    EnumVal(name)
  } else {
    let idx = read_normally_small_nonneg(r, ctx.variant, strict, path)
    if idx < exts.length() {
      let name = exts[idx].name
      ctx.push_trace(
        path,
        start,
        r.bit_offset(),
        "ENUMERATED_EXT",
        "\{name} (ext_idx=\{idx})",
      )
      EnumVal(name)
    } else {
      raise make_error(
        Decode,
        InvalidExtension,
        start,
        path,
        "unknown ENUMERATED extension index \{idx} (schema defines \{exts.length()})",
      )
    }
  }
}

///|
fn read_fragmented_bitstring_bits(
  r : BitReader,
  variant : PerVariant,
  budget : CodecBudget,
  path : String,
) -> (Array[Byte], Int32) raise {
  let out : Array[Byte] = []
  let mut total_bits = 0
  let mut fragments = 0
  while true {
    let chunk = read_length_determinant_chunk(
      r,
      variant,
      budget.strict_trailing_zero_bits,
      path,
    )
    if chunk.count > budget.max_items - total_bits {
      raise make_error(
        Budget,
        BudgetExceeded,
        r.bit_offset(),
        path,
        "BIT STRING length exceeds max_items budget (\{budget.max_items})",
      )
    }
    if chunk.fragmented {
      let bytes = r.read_bytes(chunk.count / 8, path~)
      for i = 0; i < bytes.length(); i = i + 1 {
        out.push(bytes[i])
      }
      total_bits = total_bits + chunk.count
      fragments = fragments + 1
      if fragments > budget.max_fragments {
        raise make_error(
          Budget,
          BudgetExceeded,
          r.bit_offset(),
          path,
          "BIT STRING fragment count exceeds max_fragments (\{budget.max_fragments})",
        )
      }
    } else {
      let tail = r.read_bit_bytes(chunk.count, path~)
      for i = 0; i < tail.length(); i = i + 1 {
        out.push(tail[i])
      }
      total_bits = total_bits + chunk.count
      break
    }
  }
  (out, total_bits)
}

///|
fn check_decoded_root_size(
  len : Int32,
  min : Int32,
  max_opt : Int32?,
  start_off : Int32,
  label : String,
  path : String,
) -> Unit raise {
  if len < min {
    raise make_error(
      Decode,
      OutOfRange,
      start_off,
      path,
      "decoded \{label} length \{len} below root SIZE lower bound \{min}",
    )
  }
  match max_opt {
    Some(max) =>
      if len > max {
        raise make_error(
          Decode,
          OutOfRange,
          start_off,
          path,
          "decoded \{label} length \{len} exceeds root SIZE upper bound \{max}",
        )
      }
    None => ()
  }
}

///|
fn decode_bitstring_raw(
  ctx : DecodeCtx,
  r : BitReader,
  sc : SizeConstraint,
  rule : String,
  path : String,
) -> (Array[Byte], Int32) raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let (bytes, bit_len) = match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        let (bs, bl) = read_fragmented_bitstring_bits(
          r,
          ctx.variant,
          ctx.budget,
          path,
        )
        if !is_ext {
          check_decoded_root_size(bl, min, Some(max), start, "BIT STRING", path)
        }
        (bs, bl)
      } else if min == max {
        if max == 0 {
          ([], 0)
        } else {
          if max > ctx.budget.max_items {
            raise make_error(
              Budget,
              BudgetExceeded,
              r.bit_offset(),
              path,
              "BIT STRING fixed size \{max} exceeds max_items (\{ctx.budget.max_items})",
            )
          }
          if ctx.variant.is_aligned() && max > 16 {
            let _ = r.align_to_octet(strict, path~)
          }
          (r.read_bit_bytes(max, path~), max)
        }
      } else {
        let len = read_constrained_whole(
          r,
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          strict,
          path,
        ).to_int()
        if len > ctx.budget.max_items {
          raise make_error(
            Budget,
            BudgetExceeded,
            r.bit_offset(),
            path,
            "BIT STRING length \{len} exceeds max_items (\{ctx.budget.max_items})",
          )
        }
        if len == 0 {
          ([], 0)
        } else {
          if ctx.variant.is_aligned() {
            let _ = r.align_to_octet(strict, path~)
          }
          (r.read_bit_bytes(len, path~), len)
        }
      }
    }
    SemiConstrained(min, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      let (bs, bl) = read_fragmented_bitstring_bits(
        r,
        ctx.variant,
        ctx.budget,
        path,
      )
      if !is_ext {
        check_decoded_root_size(bl, min, None, start, "BIT STRING", path)
      }
      (bs, bl)
    }
    Unbounded =>
      read_fragmented_bitstring_bits(r, ctx.variant, ctx.budget, path)
  }
  ctx.push_trace(path, start, r.bit_offset(), rule, "\{bit_len} bit(s)")
  (bytes, bit_len)
}

///|
fn decode_octetstring_raw(
  ctx : DecodeCtx,
  r : BitReader,
  sc : SizeConstraint,
  rule : String,
  path : String,
) -> Array[Byte] raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let bytes : Array[Byte] = match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        let bs = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
        if !is_ext {
          check_decoded_root_size(
            bs.length(),
            min,
            Some(max),
            start,
            "OCTET STRING",
            path,
          )
        }
        bs
      } else if min == max {
        if max == 0 {
          []
        } else {
          if max > ctx.budget.max_items {
            raise make_error(
              Budget,
              BudgetExceeded,
              r.bit_offset(),
              path,
              "OCTET STRING fixed size \{max} exceeds max_items (\{ctx.budget.max_items})",
            )
          }
          if ctx.variant.is_aligned() && max > 2 {
            let _ = r.align_to_octet(strict, path~)
          }
          r.read_bytes(max, path~)
        }
      } else {
        let len = read_constrained_whole(
          r,
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          strict,
          path,
        ).to_int()
        if len > ctx.budget.max_items {
          raise make_error(
            Budget,
            BudgetExceeded,
            r.bit_offset(),
            path,
            "OCTET STRING length \{len} exceeds max_items (\{ctx.budget.max_items})",
          )
        }
        if len == 0 {
          []
        } else {
          if ctx.variant.is_aligned() {
            let _ = r.align_to_octet(strict, path~)
          }
          r.read_bytes(len, path~)
        }
      }
    }
    SemiConstrained(min, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      let bs = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
      if !is_ext {
        check_decoded_root_size(
          bs.length(),
          min,
          None,
          start,
          "OCTET STRING",
          path,
        )
      }
      bs
    }
    Unbounded => read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  }
  ctx.push_trace(path, start, r.bit_offset(), rule, "\{bytes.length()} byte(s)")
  bytes
}

///|
fn read_known_mult_chars(
  r : BitReader,
  count : Int32,
  eff : EffectiveAlphabet,
  variant : PerVariant,
  sb : StringBuilder,
  path : String,
) -> Unit raise {
  let b = if variant.is_aligned() { eff.bits_aper } else { eff.bits_uper }
  let use_raw = if variant.is_aligned() {
    eff.use_raw_code_aper
  } else {
    eff.use_raw_code_uper
  }
  if b == 0 {
    let ch = eff.codes[0].to_char().unwrap()
    for _i = 0; _i < count; _i = _i + 1 {
      sb.write_char(ch)
    }
    return
  }
  for _i = 0; _i < count; _i = _i + 1 {
    let bit_off = r.bit_offset()
    let raw_u64 = r.read_bits_u64(b, path~)
    if raw_u64 > 0x10FFFFUL {
      raise make_error(
        Decode,
        InvalidAlphabetChar,
        bit_off,
        path,
        "decoded character code \{raw_u64} exceeds Unicode range",
      )
    }
    let raw = raw_u64.to_int()
    if use_raw {
      if !eff.contains(raw) {
        raise make_error(
          Decode,
          InvalidAlphabetChar,
          bit_off,
          path,
          "decoded character code \{raw} is outside permitted alphabet",
        )
      }
      match raw.to_char() {
        Some(ch) => sb.write_char(ch)
        None =>
          raise make_error(
            Decode,
            InvalidAlphabetChar,
            bit_off,
            path,
            "decoded character code \{raw} is not a valid Unicode scalar",
          )
      }
    } else {
      if raw < 0 || raw >= eff.codes.length() {
        raise make_error(
          Decode,
          InvalidAlphabetChar,
          bit_off,
          path,
          "decoded alphabet index \{raw} outside 0..\{eff.codes.length() - 1}",
        )
      }
      match eff.codes[raw].to_char() {
        Some(ch) => sb.write_char(ch)
        None =>
          raise make_error(
            Decode,
            InvalidAlphabetChar,
            bit_off,
            path,
            "invalid Unicode scalar in alphabet at index \{raw}",
          )
      }
    }
  }
}

///|
fn read_fragmented_chars(
  r : BitReader,
  eff : EffectiveAlphabet,
  variant : PerVariant,
  budget : CodecBudget,
  path : String,
) -> String raise {
  let sb = StringBuilder()
  let mut total = 0
  let mut fragments = 0
  while true {
    let chunk = read_length_determinant_chunk(
      r,
      variant,
      budget.strict_trailing_zero_bits,
      path,
    )
    if chunk.count > budget.max_string_len - total {
      raise make_error(
        Budget,
        BudgetExceeded,
        r.bit_offset(),
        path,
        "character string length exceeds max_string_len (\{budget.max_string_len})",
      )
    }
    read_known_mult_chars(r, chunk.count, eff, variant, sb, path)
    total = total + chunk.count
    if !chunk.fragmented {
      break
    }
    fragments = fragments + 1
    if fragments > budget.max_fragments {
      raise make_error(
        Budget,
        BudgetExceeded,
        r.bit_offset(),
        path,
        "character string fragment count exceeds max_fragments (\{budget.max_fragments})",
      )
    }
  }
  sb.to_string()
}

///|
fn decode_restricted_string(
  ctx : DecodeCtx,
  r : BitReader,
  kind : StringKind,
  sc : SizeConstraint,
  permitted : String?,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  if !kind.is_known_multiplier() && !kind.is_visible_time() {
    let bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
    if bytes.length() > ctx.budget.max_string_len {
      raise make_error(
        Budget,
        BudgetExceeded,
        start,
        path,
        "\{kind.to_string()} byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
      )
    }
    let decoded = @utf8.decode(Bytes::from_array(bytes)) catch {
      _ =>
        raise make_error(
          Decode,
          InvalidAlphabetChar,
          start,
          path,
          "invalid UTF-8 byte sequence in \{kind.to_string()}",
        )
    }
    let mut char_count = 0
    for _ch in decoded {
      char_count = char_count + 1
    }
    match sc {
      Bounded(min, max, ext) =>
        if !ext {
          check_decoded_root_size(
            char_count,
            min,
            Some(max),
            start,
            kind.to_string(),
            path,
          )
        }
      SemiConstrained(min, ext) =>
        if !ext {
          check_decoded_root_size(
            char_count,
            min,
            None,
            start,
            kind.to_string(),
            path,
          )
        }
      Unbounded => ()
    }
    let rule = match kind {
      UTF8String => "UTF8_STRING"
      _ => kind.to_string()
    }
    ctx.push_trace(
      path,
      start,
      r.bit_offset(),
      rule,
      "\{bytes.length()} octet(s)",
    )
    return StrVal(decoded)
  }
  let wire_permitted = if kind.is_visible_time() { None } else { permitted }
  let wire_sc = if kind.is_visible_time() { Unbounded } else { sc }
  let eff = compute_effective_alphabet(kind, wire_permitted, path)
  let b = if ctx.variant.is_aligned() { eff.bits_aper } else { eff.bits_uper }
  let b64 = b.to_int64()
  let s = match wire_sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        let str = read_fragmented_chars(r, eff, ctx.variant, ctx.budget, path)
        if !is_ext {
          let mut char_count = 0
          for _ch in str {
            char_count = char_count + 1
          }
          check_decoded_root_size(
            char_count,
            min,
            Some(max),
            start,
            kind.to_string(),
            path,
          )
        }
        str
      } else if min == max {
        if max == 0 {
          ""
        } else {
          if max > ctx.budget.max_string_len {
            raise make_error(
              Budget,
              BudgetExceeded,
              r.bit_offset(),
              path,
              "string fixed size \{max} exceeds max_string_len (\{ctx.budget.max_string_len})",
            )
          }
          if ctx.variant.is_aligned() && max.to_int64() * b64 > 16L {
            let _ = r.align_to_octet(strict, path~)
          }
          let sb = StringBuilder()
          read_known_mult_chars(r, max, eff, ctx.variant, sb, path)
          sb.to_string()
        }
      } else {
        let len = read_constrained_whole(
          r,
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          strict,
          path,
        ).to_int()
        if len > ctx.budget.max_string_len {
          raise make_error(
            Budget,
            BudgetExceeded,
            r.bit_offset(),
            path,
            "string length \{len} exceeds max_string_len (\{ctx.budget.max_string_len})",
          )
        }
        if len == 0 {
          ""
        } else {
          if ctx.variant.is_aligned() && max.to_int64() * b64 >= 16L {
            let _ = r.align_to_octet(strict, path~)
          }
          let sb = StringBuilder()
          read_known_mult_chars(r, len, eff, ctx.variant, sb, path)
          sb.to_string()
        }
      }
    }
    SemiConstrained(min, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      let str = read_fragmented_chars(r, eff, ctx.variant, ctx.budget, path)
      if !is_ext {
        let mut char_count = 0
        for _ch in str {
          char_count = char_count + 1
        }
        check_decoded_root_size(
          char_count,
          min,
          None,
          start,
          kind.to_string(),
          path,
        )
      }
      str
    }
    Unbounded => read_fragmented_chars(r, eff, ctx.variant, ctx.budget, path)
  }
  match kind {
    GeneralizedTime =>
      validate_generalized_time(
        s,
        ctx.variant.is_canonical(),
        Decode,
        start,
        path,
      )
    UTCTime =>
      validate_utc_time(s, ctx.variant.is_canonical(), Decode, start, path)
    _ => ()
  }
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    kind.to_string(),
    "\{s.length()} char(s)",
  )
  StrVal(s)
}

///|
fn decode_seq_like(
  ctx : DecodeCtx,
  r : BitReader,
  root : Array[SeqField],
  extensible : Bool,
  exts : Array[SeqExtension],
  depth : Int32,
  path : String,
  prefix : String,
) -> PerValue raise {
  let strict = ctx.budget.strict_trailing_zero_bits
  let has_ext = if extensible {
    let s = r.bit_offset()
    let b = r.read_bit(path~)
    ctx.push_trace(
      path,
      s,
      r.bit_offset(),
      "\{prefix}_EXT_BIT",
      if b {
        "extensions present"
      } else {
        "no extensions"
      },
    )
    b
  } else {
    false
  }
  let root_present : Array[Bool] = []
  let opt_start = r.bit_offset()
  let mut opt_count = 0
  for i = 0; i < root.length(); i = i + 1 {
    if root[i].has_presence_bit() {
      root_present.push(r.read_bit(path~))
      opt_count = opt_count + 1
    } else {
      root_present.push(true)
    }
  }
  if opt_count > 0 {
    ctx.push_trace(
      path,
      opt_start,
      r.bit_offset(),
      "\{prefix}_OPT_BITMAP",
      "\{opt_count} optional/default flag(s)",
    )
  }
  let out : Array[NamedVal] = []
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    if root_present[i] {
      let fv = decode_type(ctx, r, f.field_type, depth + 1, "\{path}.\{f.name}")
      if ctx.variant.is_canonical() {
        match f.default_val {
          Some(dv) =>
            if matches_default_val(ctx.schema, fv, dv, f.field_type) {
              raise make_error(
                Decode,
                InvalidConstraint,
                opt_start,
                "\{path}.\{f.name}",
                "field '\{f.name}' equal to DEFAULT must be omitted in CANONICAL-PER",
              )
            }
          None => ()
        }
      }
      out.push(NamedVal::new(f.name, fv))
    } else {
      match f.default_val {
        Some(dv) =>
          out.push(
            NamedVal::new(f.name, default_val_to_per_value(dv, f.field_type)),
          )
        None => ()
      }
    }
  }
  if has_ext {
    let bm_start = r.bit_offset()
    let ext_count = read_normally_small_length(r, ctx.variant, strict, path)
    if ext_count > ctx.budget.max_items {
      raise make_error(
        Budget,
        BudgetExceeded,
        bm_start,
        path,
        "\{prefix} extension count \{ext_count} exceeds max_items (\{ctx.budget.max_items})",
      )
    }
    let ext_bitmap : Array[Bool] = []
    for _i = 0; _i < ext_count; _i = _i + 1 {
      ext_bitmap.push(r.read_bit(path~))
    }
    ctx.push_trace(
      path,
      bm_start,
      r.bit_offset(),
      "\{prefix}_EXT_BITMAP",
      "\{ext_count} extension slot(s)",
    )
    for i = 0; i < ext_count; i = i + 1 {
      if !ext_bitmap[i] {
        continue
      }
      let open_start = r.bit_offset()
      let open_bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
      if i < exts.length() {
        let inner_r = BitReader::new(open_bytes, ctx.budget)
        let inner_ctx : DecodeCtx = {
          schema: ctx.schema,
          variant: ctx.variant,
          budget: ctx.budget,
          record_trace: false,
          trace: [],
        }
        match exts[i] {
          Single(f) => {
            let fv = decode_type(
              inner_ctx,
              inner_r,
              f.field_type,
              depth + 1,
              "\{path}.\{f.name}",
            )
            inner_r.verify_trailing_bits(strict, path="\{path}.\{f.name}")
            out.push(NamedVal::new(f.name, fv))
            ctx.push_trace(
              "\{path}.\{f.name}",
              open_start,
              r.bit_offset(),
              "OPEN_TYPE_EXT",
              "\{open_bytes.length()} octet(s)",
            )
          }
          Group(g) => {
            let g_present : Array[Bool] = []
            for j = 0; j < g.length(); j = j + 1 {
              if g[j].has_presence_bit() {
                g_present.push(inner_r.read_bit(path~))
              } else {
                g_present.push(true)
              }
            }
            for j = 0; j < g.length(); j = j + 1 {
              let gf = g[j]
              if g_present[j] {
                let fv = decode_type(
                  inner_ctx,
                  inner_r,
                  gf.field_type,
                  depth + 1,
                  "\{path}.\{gf.name}",
                )
                out.push(NamedVal::new(gf.name, fv))
              } else {
                match gf.default_val {
                  Some(dv) =>
                    out.push(
                      NamedVal::new(
                        gf.name,
                        default_val_to_per_value(dv, gf.field_type),
                      ),
                    )
                  None => ()
                }
              }
            }
            inner_r.verify_trailing_bits(
              strict,
              path="\{path}.[[ext_group_\{i}]]",
            )
            ctx.push_trace(
              "\{path}.[[ext_group_\{i}]]",
              open_start,
              r.bit_offset(),
              "OPEN_TYPE_GROUP",
              "\{open_bytes.length()} octet(s)",
            )
          }
        }
      } else {
        ctx.push_trace(
          "\{path}.<unknown_ext_\{i}>",
          open_start,
          r.bit_offset(),
          "OPEN_TYPE_SKIPPED",
          "skipped \{open_bytes.length()} octet(s)",
        )
      }
    }
  }
  SeqVal(out)
}

///|
fn decode_sequence_of_like(
  ctx : DecodeCtx,
  r : BitReader,
  elem : AsnType,
  sc : SizeConstraint,
  depth : Int32,
  path : String,
  prefix : String,
  is_set_of : Bool,
) -> PerValue raise {
  let strict = ctx.budget.strict_trailing_zero_bits
  let mut use_fragmented = false
  let mut fixed_len = 0
  let mut root_min_opt : Int32? = None
  let mut root_max_opt : Int32? = None
  let len_start = r.bit_offset()
  match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        use_fragmented = true
        if !is_ext {
          root_min_opt = Some(min)
          root_max_opt = Some(max)
        }
      } else if min == max {
        fixed_len = max
      } else {
        fixed_len = read_constrained_whole(
          r,
          min.to_int64(),
          max.to_int64(),
          ctx.variant,
          strict,
          path,
        ).to_int()
      }
    }
    SemiConstrained(min, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if !is_ext {
        root_min_opt = Some(min)
      }
      use_fragmented = true
    }
    Unbounded => use_fragmented = true
  }
  let items : Array[PerValue] = []
  if !use_fragmented {
    if fixed_len > ctx.budget.max_items {
      raise make_error(
        Budget,
        BudgetExceeded,
        len_start,
        path,
        "\{prefix} length \{fixed_len} exceeds max_items (\{ctx.budget.max_items})",
      )
    }
    if r.bit_offset() > len_start {
      ctx.push_trace(
        path,
        len_start,
        r.bit_offset(),
        "\{prefix}_LEN",
        "\{fixed_len} item(s)",
      )
    }
    for i = 0; i < fixed_len; i = i + 1 {
      items.push(decode_type(ctx, r, elem, depth + 1, "\{path}[\{i}]"))
    }
  } else {
    let mut fragments = 0
    while true {
      let cs = r.bit_offset()
      let chunk = read_length_determinant_chunk(r, ctx.variant, strict, path)
      if chunk.count > ctx.budget.max_items - items.length() {
        raise make_error(
          Budget,
          BudgetExceeded,
          cs,
          path,
          "\{prefix} total items exceeds max_items (\{ctx.budget.max_items})",
        )
      }
      ctx.push_trace(
        path,
        cs,
        r.bit_offset(),
        if chunk.fragmented {
          "\{prefix}_FRAG_HDR"
        } else {
          "\{prefix}_LEN"
        },
        "\{chunk.count} item(s)",
      )
      for _i = 0; _i < chunk.count; _i = _i + 1 {
        let idx = items.length()
        items.push(decode_type(ctx, r, elem, depth + 1, "\{path}[\{idx}]"))
      }
      if !chunk.fragmented {
        break
      }
      fragments = fragments + 1
      if fragments > ctx.budget.max_fragments {
        raise make_error(
          Budget,
          BudgetExceeded,
          r.bit_offset(),
          path,
          "\{prefix} fragment count exceeds max_fragments (\{ctx.budget.max_fragments})",
        )
      }
    }
    match root_min_opt {
      Some(min) =>
        check_decoded_root_size(
          items.length(),
          min,
          root_max_opt,
          len_start,
          if is_set_of {
            "SET OF"
          } else {
            "SEQUENCE OF"
          },
          path,
        )
      None => ()
    }
  }
  if is_set_of && ctx.variant.is_canonical() && items.length() > 1 {
    let enc_ctx : EncodeCtx = {
      schema: ctx.schema,
      variant: ctx.variant,
      budget: ctx.budget,
      record_trace: false,
      trace: [],
    }
    let mut prev_bytes : Array[Byte]? = None
    for i = 0; i < items.length(); i = i + 1 {
      let tmp_w = BitWriter::new(ctx.budget)
      encode_type(enc_ctx, tmp_w, elem, items[i], depth + 1, "\{path}[\{i}]")
      let cur_bytes = tmp_w.to_raw_bytes()
      match prev_bytes {
        Some(pb) =>
          if compare_padded_octets(pb, cur_bytes) > 0 {
            raise make_error(
              Decode,
              InvalidConstraint,
              len_start,
              path,
              "non-canonical SET OF element ordering in CANONICAL-PER",
            )
          }
        None => ()
      }
      prev_bytes = Some(cur_bytes)
    }
  }
  SeqOfVal(items)
}

///|
fn decode_choice(
  ctx : DecodeCtx,
  r : BitReader,
  root : Array[ChoiceAlt],
  extensible : Bool,
  exts : Array[ChoiceAlt],
  depth : Int32,
  path : String,
) -> PerValue raise {
  let sorted_root = sorted_choice_root(ctx.schema, root, exts, path)
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let is_ext = if extensible { r.read_bit(path~) } else { false }
  if !is_ext {
    let idx = if sorted_root.length() > 1 {
      read_constrained_whole(
        r,
        0L,
        (sorted_root.length() - 1).to_int64(),
        ctx.variant,
        strict,
        path,
      ).to_int()
    } else {
      0
    }
    let alt = sorted_root[idx]
    ctx.push_trace(
      path,
      start,
      r.bit_offset(),
      "CHOICE_INDEX",
      "\{alt.name} (root #\{idx})",
    )
    let inner = decode_type(
      ctx,
      r,
      alt.alt_type,
      depth + 1,
      "\{path}.\{alt.name}",
    )
    ChoiceVal(alt.name, inner)
  } else {
    let idx = read_normally_small_nonneg(r, ctx.variant, strict, path)
    ctx.push_trace(
      path,
      start,
      r.bit_offset(),
      "CHOICE_EXT_INDEX",
      "ext #\{idx}",
    )
    let open_start = r.bit_offset()
    let open_bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
    if idx >= exts.length() {
      raise make_error(
        Decode,
        InvalidExtension,
        start,
        path,
        "unknown CHOICE extension index \{idx} (schema defines \{exts.length()})",
      )
    }
    let alt = exts[idx]
    let inner_r = BitReader::new(open_bytes, ctx.budget)
    let inner_ctx : DecodeCtx = {
      schema: ctx.schema,
      variant: ctx.variant,
      budget: ctx.budget,
      record_trace: false,
      trace: [],
    }
    let inner = decode_type(
      inner_ctx,
      inner_r,
      alt.alt_type,
      depth + 1,
      "\{path}.\{alt.name}",
    )
    inner_r.verify_trailing_bits(strict, path="\{path}.\{alt.name}")
    ctx.push_trace(
      "\{path}.\{alt.name}",
      open_start,
      r.bit_offset(),
      "CHOICE_EXT_OPEN_TYPE",
      "\{open_bytes.length()} octet(s)",
    )
    ChoiceVal(alt.name, inner)
  }
}
