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
    DefString(s) => StrVal(s)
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
  val : PerValue,
  dv : DefaultVal,
  field_type : AsnType,
) -> Bool {
  let def_v = default_val_to_per_value(dv, field_type)
  match (val, def_v) {
    (StrVal(a), EnumVal(b)) => a == b
    (EnumVal(a), StrVal(b)) => a == b
    _ => per_value_equal(val, def_v)
  }
}

///|
/// Encode `val` against root type `root_name` in `schema` using UPER or APER.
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
/// Parse a JSON string and encode it directly using UPER or APER with trace.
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
    Enumerated(root, ext, exts) =>
      encode_enumerated(ctx, w, root, ext, exts, val, path)
    BitString(sc) => encode_bitstring(ctx, w, sc, val, path)
    OctetString(sc) => encode_octetstring(ctx, w, sc, val, path)
    RestrictedString(kind, sc, permitted) =>
      encode_restricted_string(ctx, w, kind, sc, permitted, val, path)
    Sequence(root, ext, exts) =>
      encode_sequence(ctx, w, root, ext, exts, val, depth, path)
    SequenceOf(elem, sc) =>
      encode_sequence_of(ctx, w, elem, sc, val, depth, path)
    Choice(root, ext, exts) =>
      encode_choice(ctx, w, root, ext, exts, val, depth, path)
  }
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
    // chunk_bits is always a multiple of 8, and bit_off is always a multiple of 8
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
fn encode_bitstring(
  ctx : EncodeCtx,
  w : BitWriter,
  sc : SizeConstraint,
  val : PerValue,
  path : String,
) -> Unit raise {
  let (bytes, bit_len) = coerce_bitstring(val, path)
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
        if max == 0 {
          ()
        } else {
          match ctx.variant {
            Aper => if max > 16 { let _ = w.align_to_octet(path~) }
            Uper => ()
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
          match ctx.variant {
            Aper => {
              let _ = w.align_to_octet(path~)
            }
            Uper => ()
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
  ctx.push_trace(path, start, w.bit_length(), "BIT_STRING", "\{bit_len} bit(s)")
}

///|
fn encode_octetstring(
  ctx : EncodeCtx,
  w : BitWriter,
  sc : SizeConstraint,
  val : PerValue,
  path : String,
) -> Unit raise {
  let bytes = coerce_octetstring(val, path)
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
        if max == 0 {
          ()
        } else {
          match ctx.variant {
            Aper => if max > 2 { let _ = w.align_to_octet(path~) }
            Uper => ()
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
          match ctx.variant {
            Aper => {
              let _ = w.align_to_octet(path~)
            }
            Uper => ()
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
  ctx.push_trace(path, start, w.bit_length(), "OCTET_STRING", "\{n} byte(s)")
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
  let b = match variant {
    Uper => eff.bits_uper
    Aper => eff.bits_aper
  }
  let use_raw = match variant {
    Uper => eff.use_raw_code_uper
    Aper => eff.use_raw_code_aper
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
    w.write_bits_int(encoded, b, path~)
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
  match kind {
    UTF8String => {
      // X.691 §30.3: UTF8String is NOT a known-multiplier string; size constraints are not PER-visible
      let bytes = @utf8.encode(s).to_array()
      write_fragmented_bytes(w, bytes, ctx.variant, path)
      ctx.push_trace(
        path,
        start,
        w.bit_length(),
        "UTF8_STRING",
        "\{bytes.length()} UTF-8 byte(s)",
      )
      return
    }
    _ => ()
  }
  let eff = compute_effective_alphabet(kind, permitted, path)
  let codes : Array[Int32] = []
  for ch in s {
    let c = ch.to_int()
    if !sorted_codes_contains(eff.codes, c) {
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
  let b = match ctx.variant {
    Uper => eff.bits_uper
    Aper => eff.bits_aper
  }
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
          "\{kind.to_string()} length \{n} outside SIZE (\{min}..\{max})",
        )
      }
      if !in_root || max >= 65536 {
        write_fragmented_chars(w, codes, eff, ctx.variant, path)
      } else if min == max {
        if max > 0 {
          match ctx.variant {
            Aper => if max * b > 16 { let _ = w.align_to_octet(path~) }
            Uper => ()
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
          match ctx.variant {
            Aper => if max * b >= 16 { let _ = w.align_to_octet(path~) }
            Uper => ()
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
  fields : Array[NamedVal],
  f : SeqField,
  path : String,
  bit_offset : Int32,
) -> PerValue? raise {
  match find_named_val(fields, f.name) {
    Some(fv) =>
      match f.default_val {
        Some(dv) =>
          if matches_default_val(fv, dv, f.field_type) {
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
          "missing required SEQUENCE field '\{f.name}'",
        )
      }
  }
}

///|
fn encode_sequence(
  ctx : EncodeCtx,
  w : BitWriter,
  root : Array[SeqField],
  extensible : Bool,
  exts : Array[SeqExtension],
  val : PerValue,
  depth : Int32,
  path : String,
) -> Unit raise {
  let fields = match val {
    SeqVal(fs) => fs
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected SEQUENCE object",
      )
  }
  // Reject unknown fields before writing bits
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
        "unknown SEQUENCE field '\{fields[i].name}'",
      )
    }
  }
  // Check which extensions are present
  let ext_presence : Array[Bool] = []
  let mut any_ext = false
  for i = 0; i < exts.length(); i = i + 1 {
    let present = match exts[i] {
      Single(f) =>
        match find_named_val(fields, f.name) {
          Some(fv) =>
            match f.default_val {
              Some(dv) => !matches_default_val(fv, dv, f.field_type)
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
  // Step 1: extension bit
  if extensible {
    let s = w.bit_length()
    w.write_bit(any_ext, path~)
    ctx.push_trace(
      path,
      s,
      w.bit_length(),
      "SEQ_EXT_BIT",
      if any_ext {
        "extensions present"
      } else {
        "no extensions"
      },
    )
  }
  // Step 2: root optional/default presence bitmap
  let root_vals : Array[PerValue?] = []
  let opt_start = w.bit_length()
  let mut opt_count = 0
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    let resolved = resolve_seq_field_encode(fields, f, path, w.bit_length())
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
      "SEQ_OPT_BITMAP",
      "\{opt_count} optional/default flag(s)",
    )
  }
  // Step 3: encode present root fields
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
  // Step 4: encode extensions if any_ext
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
      "SEQ_EXT_BITMAP",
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
          // Encode extension group as a mini-SEQUENCE (optional bitmap + present fields)
          let g_vals : Array[PerValue?] = []
          for j = 0; j < g.length(); j = j + 1 {
            let gf = g[j]
            let resolved = resolve_seq_field_encode(
              fields,
              gf,
              path,
              w.bit_length(),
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
fn encode_sequence_of(
  ctx : EncodeCtx,
  w : BitWriter,
  elem : AsnType,
  sc : SizeConstraint,
  val : PerValue,
  depth : Int32,
  path : String,
) -> Unit raise {
  let items = match val {
    SeqOfVal(xs) => xs
    _ =>
      raise make_error(
        Encode,
        TypeMismatch,
        w.bit_length(),
        path,
        "expected SEQUENCE OF array",
      )
  }
  let n = items.length()
  if n > ctx.budget.max_items {
    raise make_error(
      Budget,
      BudgetExceeded,
      w.bit_length(),
      path,
      "SEQUENCE OF length \{n} exceeds max_items (\{ctx.budget.max_items})",
    )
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
          "SEQUENCE OF length \{n} outside SIZE (\{min}..\{max})",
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
          "SEQUENCE OF length \{n} below SIZE (\{min}..MAX)",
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
        "SEQ_OF_LEN",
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
        "SEQ_OF_FRAG_HDR",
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
    ctx.push_trace(path, ts, w.bit_length(), "SEQ_OF_LEN", "\{tail} item(s)")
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
  let start = w.bit_length()
  for i = 0; i < root.length(); i = i + 1 {
    if root[i].name == alt_name {
      if extensible {
        w.write_bit(false, path~)
      }
      if root.length() > 1 {
        write_constrained_whole(
          w,
          i.to_int64(),
          0L,
          (root.length() - 1).to_int64(),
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
        root[i].alt_type,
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
