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
/// Decode PER bytes against root type `root_name` in `schema` using UPER or APER.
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
    Enumerated(root, ext, exts) =>
      decode_enumerated(ctx, r, root, ext, exts, path)
    BitString(sc) => decode_bitstring(ctx, r, sc, path)
    OctetString(sc) => decode_octetstring(ctx, r, sc, path)
    RestrictedString(kind, sc, permitted) =>
      decode_restricted_string(ctx, r, kind, sc, permitted, path)
    Sequence(root, ext, exts) =>
      decode_sequence(ctx, r, root, ext, exts, depth, path)
    SequenceOf(elem, sc) => decode_sequence_of(ctx, r, elem, sc, depth, path)
    Choice(root, ext, exts) =>
      decode_choice(ctx, r, root, ext, exts, depth, path)
  }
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
      // Fragmented bit chunks are multiples of 16384 bits (2048 bytes)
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
      // Final chunk: total_bits so far is always a multiple of 8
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
fn decode_bitstring(
  ctx : DecodeCtx,
  r : BitReader,
  sc : SizeConstraint,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let (bytes, bit_len) = match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        read_fragmented_bitstring_bits(r, ctx.variant, ctx.budget, path)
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
          match ctx.variant {
            Aper => if max > 16 { let _ = r.align_to_octet(strict, path~) }
            Uper => ()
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
          match ctx.variant {
            Aper => {
              let _ = r.align_to_octet(strict, path~)
            }
            Uper => ()
          }
          (r.read_bit_bytes(len, path~), len)
        }
      }
    }
    SemiConstrained(_, ext) => {
      if ext {
        let _ = r.read_bit(path~)
      }
      read_fragmented_bitstring_bits(r, ctx.variant, ctx.budget, path)
    }
    Unbounded =>
      read_fragmented_bitstring_bits(r, ctx.variant, ctx.budget, path)
  }
  ctx.push_trace(path, start, r.bit_offset(), "BIT_STRING", "\{bit_len} bit(s)")
  BitVal(bytes, bit_len)
}

///|
fn decode_octetstring(
  ctx : DecodeCtx,
  r : BitReader,
  sc : SizeConstraint,
  path : String,
) -> PerValue raise {
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let bytes : Array[Byte] = match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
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
          match ctx.variant {
            Aper => if max > 2 { let _ = r.align_to_octet(strict, path~) }
            Uper => ()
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
          match ctx.variant {
            Aper => {
              let _ = r.align_to_octet(strict, path~)
            }
            Uper => ()
          }
          r.read_bytes(len, path~)
        }
      }
    }
    SemiConstrained(_, ext) => {
      if ext {
        let _ = r.read_bit(path~)
      }
      read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
    }
    Unbounded => read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
  }
  ctx.push_trace(
    path,
    start,
    r.bit_offset(),
    "OCTET_STRING",
    "\{bytes.length()} byte(s)",
  )
  OctetVal(bytes)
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
  let b = match variant {
    Uper => eff.bits_uper
    Aper => eff.bits_aper
  }
  let use_raw = match variant {
    Uper => eff.use_raw_code_uper
    Aper => eff.use_raw_code_aper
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
    let raw = r.read_bits_int(b, path~)
    if use_raw {
      if !sorted_codes_contains(eff.codes, raw) {
        raise make_error(
          Decode,
          InvalidAlphabetChar,
          bit_off,
          path,
          "decoded character code \{raw} is outside permitted alphabet",
        )
      }
      sb.write_char(raw.to_char().unwrap())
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
      sb.write_char(eff.codes[raw].to_char().unwrap())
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
  match kind {
    UTF8String => {
      let bytes = read_fragmented_bytes(r, ctx.variant, ctx.budget, path)
      if bytes.length() > ctx.budget.max_string_len {
        raise make_error(
          Budget,
          BudgetExceeded,
          start,
          path,
          "UTF8String byte length exceeds max_string_len (\{ctx.budget.max_string_len})",
        )
      }
      let decoded = @utf8.decode(Bytes::from_array(bytes)) catch {
        _ =>
          raise make_error(
            Decode,
            InvalidAlphabetChar,
            start,
            path,
            "invalid UTF-8 byte sequence",
          )
      }
      ctx.push_trace(
        path,
        start,
        r.bit_offset(),
        "UTF8_STRING",
        "\{bytes.length()} UTF-8 byte(s)",
      )
      return StrVal(decoded)
    }
    _ => ()
  }
  let eff = compute_effective_alphabet(kind, permitted, path)
  let b = match ctx.variant {
    Uper => eff.bits_uper
    Aper => eff.bits_aper
  }
  let s = match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        read_fragmented_chars(r, eff, ctx.variant, ctx.budget, path)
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
          match ctx.variant {
            Aper => if max * b > 16 { let _ = r.align_to_octet(strict, path~) }
            Uper => ()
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
          match ctx.variant {
            Aper => if max * b >= 16 { let _ = r.align_to_octet(strict, path~) }
            Uper => ()
          }
          let sb = StringBuilder()
          read_known_mult_chars(r, len, eff, ctx.variant, sb, path)
          sb.to_string()
        }
      }
    }
    SemiConstrained(_, ext) => {
      if ext {
        let _ = r.read_bit(path~)
      }
      read_fragmented_chars(r, eff, ctx.variant, ctx.budget, path)
    }
    Unbounded => read_fragmented_chars(r, eff, ctx.variant, ctx.budget, path)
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
fn decode_sequence(
  ctx : DecodeCtx,
  r : BitReader,
  root : Array[SeqField],
  extensible : Bool,
  exts : Array[SeqExtension],
  depth : Int32,
  path : String,
) -> PerValue raise {
  let strict = ctx.budget.strict_trailing_zero_bits
  // Step 1: extension presence bit
  let has_ext = if extensible {
    let s = r.bit_offset()
    let b = r.read_bit(path~)
    ctx.push_trace(
      path,
      s,
      r.bit_offset(),
      "SEQ_EXT_BIT",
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
  // Step 2: root optional/default bitmap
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
      "SEQ_OPT_BITMAP",
      "\{opt_count} optional/default flag(s)",
    )
  }
  // Step 3: decode root fields (and populate defaults when omitted)
  let out : Array[NamedVal] = []
  for i = 0; i < root.length(); i = i + 1 {
    let f = root[i]
    if root_present[i] {
      let fv = decode_type(ctx, r, f.field_type, depth + 1, "\{path}.\{f.name}")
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
  // Step 4: decode extensions (and skip unknown future extensions cleanly)
  if has_ext {
    let bm_start = r.bit_offset()
    let ext_count = read_normally_small_length(r, ctx.variant, strict, path)
    if ext_count > ctx.budget.max_items {
      raise make_error(
        Budget,
        BudgetExceeded,
        bm_start,
        path,
        "SEQUENCE extension count \{ext_count} exceeds max_items (\{ctx.budget.max_items})",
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
      "SEQ_EXT_BITMAP",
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
        // Forward compatibility: unknown future extension cleanly skipped!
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
fn decode_sequence_of(
  ctx : DecodeCtx,
  r : BitReader,
  elem : AsnType,
  sc : SizeConstraint,
  depth : Int32,
  path : String,
) -> PerValue raise {
  let strict = ctx.budget.strict_trailing_zero_bits
  let mut use_fragmented = false
  let mut fixed_len = 0
  let len_start = r.bit_offset()
  match sc {
    Bounded(min, max, ext) => {
      let is_ext = if ext { r.read_bit(path~) } else { false }
      if is_ext || max >= 65536 {
        use_fragmented = true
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
    SemiConstrained(_, ext) => {
      if ext {
        let _ = r.read_bit(path~)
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
        "SEQUENCE OF length \{fixed_len} exceeds max_items (\{ctx.budget.max_items})",
      )
    }
    if r.bit_offset() > len_start {
      ctx.push_trace(
        path,
        len_start,
        r.bit_offset(),
        "SEQ_OF_LEN",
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
          "SEQUENCE OF total items exceeds max_items (\{ctx.budget.max_items})",
        )
      }
      ctx.push_trace(
        path,
        cs,
        r.bit_offset(),
        if chunk.fragmented {
          "SEQ_OF_FRAG_HDR"
        } else {
          "SEQ_OF_LEN"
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
          "SEQUENCE OF fragment count exceeds max_fragments (\{ctx.budget.max_fragments})",
        )
      }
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
  let start = r.bit_offset()
  let strict = ctx.budget.strict_trailing_zero_bits
  let is_ext = if extensible { r.read_bit(path~) } else { false }
  if !is_ext {
    let idx = if root.length() > 1 {
      read_constrained_whole(
        r,
        0L,
        (root.length() - 1).to_int64(),
        ctx.variant,
        strict,
        path,
      ).to_int()
    } else {
      0
    }
    let alt = root[idx]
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
