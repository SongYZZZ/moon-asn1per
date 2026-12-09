///|
/// Compute the minimum number of bits needed to represent unsigned integer `max_val`
/// (i.e. `ceil(log2(max_val + 1))`). Returns 0 when `max_val == 0UL`.
pub fn u64_bit_length(max_val : UInt64) -> Int32 {
  let mut v = max_val
  let mut bits = 0
  while v > 0UL {
    v = v >> 1
    bits = bits + 1
  }
  bits
}

///|
/// Minimum number of octets required to encode a non-negative `UInt64` (>= 1).
pub fn min_unsigned_octets(v : UInt64) -> Int32 {
  let mut x = v
  let mut octets = 1
  while x > 0xFFUL {
    x = x >> 8
    octets = octets + 1
  }
  octets
}

///|
/// Encode a signed 64-bit integer into minimal two's-complement big-endian octets (X.691 §11.4).
pub fn encode_twos_complement(v : Int64) -> Array[Byte] {
  let u = v.reinterpret_as_uint64()
  let mut len = 8
  if v >= 0L {
    while len > 1 {
      let top = ((u >> ((len - 1) * 8)) & 0xFFUL).to_int()
      let next = ((u >> ((len - 2) * 8)) & 0xFFUL).to_int()
      if top == 0 && (next & 0x80) == 0 {
        len = len - 1
      } else {
        break
      }
    }
  } else {
    while len > 1 {
      let top = ((u >> ((len - 1) * 8)) & 0xFFUL).to_int()
      let next = ((u >> ((len - 2) * 8)) & 0xFFUL).to_int()
      if top == 0xFF && (next & 0x80) != 0 {
        len = len - 1
      } else {
        break
      }
    }
  }
  let out : Array[Byte] = []
  for i = len - 1; i >= 0; i = i - 1 {
    let b = ((u >> (i * 8)) & 0xFFUL).to_int().to_byte()
    out.push(b)
  }
  out
}

///|
/// Decode minimal two's-complement big-endian octets (1..8 bytes) to `Int64`.
pub fn decode_twos_complement(
  octets : Array[Byte],
  bit_offset : Int32,
  path : String,
) -> Int64 raise {
  let len = octets.length()
  if len == 0 {
    raise make_error(
      Decode,
      InvalidLengthDeterminant,
      bit_offset,
      path,
      "two's complement integer cannot be 0 octets",
    )
  }
  if len > 8 {
    raise make_error(
      Decode,
      IntegerOverflow,
      bit_offset,
      path,
      "two's complement integer of \{len} octets exceeds Int64 range",
    )
  }
  let negative = (octets[0].to_int() & 0x80) != 0
  let mut acc : UInt64 = if negative { 0xFFFFFFFFFFFFFFFFUL } else { 0UL }
  for i = 0; i < len; i = i + 1 {
    acc = (acc << 8) | octets[i].to_int().to_uint64()
  }
  acc.reinterpret_as_int64()
}

///|
/// Write `delta` using exactly `octets` (1..8) big-endian unsigned bytes.
fn write_u64_octets(
  w : BitWriter,
  delta : UInt64,
  octets : Int32,
  path : String,
) -> Unit raise {
  for i = octets - 1; i >= 0; i = i - 1 {
    let b = ((delta >> (i * 8)) & 0xFFUL).to_int().to_byte()
    w.write_byte(b, path~)
  }
}

///|
/// Read `octets` (1..8) big-endian unsigned bytes as `UInt64`.
fn read_u64_octets(
  r : BitReader,
  octets : Int32,
  path : String,
) -> UInt64 raise {
  if octets <= 0 || octets > 8 {
    raise make_error(
      Decode,
      IntegerOverflow,
      r.bit_offset(),
      path,
      "unsigned integer octet length \{octets} outside 1..8",
    )
  }
  let mut acc = 0UL
  for _i = 0; _i < octets; _i = _i + 1 {
    let b = r.read_byte(path~).to_int().to_uint64()
    acc = (acc << 8) | b
  }
  acc
}

///|
/// Encode a constrained whole number `v` in `[lb, ub]` per ITU-T X.691 §11.5.
pub fn write_constrained_whole(
  w : BitWriter,
  v : Int64,
  lb : Int64,
  ub : Int64,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  if lb > ub {
    raise make_error(
      Encode,
      InvalidConstraint,
      w.bit_length(),
      path,
      "invalid integer bounds: lb (\{lb}) > ub (\{ub})",
    )
  }
  if v < lb || v > ub {
    raise make_error(
      Encode,
      OutOfRange,
      w.bit_length(),
      path,
      "integer \{v} outside constrained range \{lb}..\{ub}",
    )
  }
  let range_minus_1 = ub.reinterpret_as_uint64() - lb.reinterpret_as_uint64()
  if range_minus_1 == 0UL {
    return
  }
  let delta = v.reinterpret_as_uint64() - lb.reinterpret_as_uint64()
  match variant {
    Uper => {
      let bits = u64_bit_length(range_minus_1)
      w.write_bits_u64(delta, bits, path~)
    }
    Aper =>
      if range_minus_1 <= 254UL {
        let bits = u64_bit_length(range_minus_1)
        w.write_bits_u64(delta, bits, path~)
      } else if range_minus_1 == 255UL {
        let _ = w.align_to_octet(path~)
        w.write_bits_u64(delta, 8, path~)
      } else if range_minus_1 <= 65535UL {
        let _ = w.align_to_octet(path~)
        w.write_bits_u64(delta, 16, path~)
      } else {
        // X.691 §11.5.7.4: indefinite-length case
        let max_octets = min_unsigned_octets(range_minus_1)
        let octets = min_unsigned_octets(delta)
        write_constrained_whole(
          w,
          octets.to_int64(),
          1L,
          max_octets.to_int64(),
          Aper,
          path,
        )
        let _ = w.align_to_octet(path~)
        write_u64_octets(w, delta, octets, path)
      }
  }
}

///|
/// Decode a constrained whole number in `[lb, ub]` per ITU-T X.691 §11.5.
pub fn read_constrained_whole(
  r : BitReader,
  lb : Int64,
  ub : Int64,
  variant : PerVariant,
  strict_zero : Bool,
  path : String,
) -> Int64 raise {
  if lb > ub {
    raise make_error(
      Decode,
      InvalidConstraint,
      r.bit_offset(),
      path,
      "invalid integer bounds: lb (\{lb}) > ub (\{ub})",
    )
  }
  let range_minus_1 = ub.reinterpret_as_uint64() - lb.reinterpret_as_uint64()
  if range_minus_1 == 0UL {
    return lb
  }
  let start_off = r.bit_offset()
  let delta : UInt64 = match variant {
    Uper => {
      let bits = u64_bit_length(range_minus_1)
      r.read_bits_u64(bits, path~)
    }
    Aper =>
      if range_minus_1 <= 254UL {
        let bits = u64_bit_length(range_minus_1)
        r.read_bits_u64(bits, path~)
      } else if range_minus_1 == 255UL {
        let _ = r.align_to_octet(strict_zero, path~)
        r.read_bits_u64(8, path~)
      } else if range_minus_1 <= 65535UL {
        let _ = r.align_to_octet(strict_zero, path~)
        r.read_bits_u64(16, path~)
      } else {
        let max_octets = min_unsigned_octets(range_minus_1)
        let octets = read_constrained_whole(
          r,
          1L,
          max_octets.to_int64(),
          Aper,
          strict_zero,
          path,
        ).to_int()
        let _ = r.align_to_octet(strict_zero, path~)
        read_u64_octets(r, octets, path)
      }
  }
  if delta > range_minus_1 {
    raise make_error(
      Decode,
      OutOfRange,
      start_off,
      path,
      "decoded offset \{delta} exceeds constrained span \{range_minus_1}",
    )
  }
  (lb.reinterpret_as_uint64() + delta).reinterpret_as_int64()
}

///|
/// Encode a non-fragmented unconstrained length determinant `n` (`0..16383`) per X.691 §11.9.3.5–7.
pub fn write_length_determinant_small(
  w : BitWriter,
  n : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  if n < 0 || n > 16383 {
    raise make_error(
      Encode,
      InvalidLengthDeterminant,
      w.bit_length(),
      path,
      "single-chunk length determinant \{n} outside 0..16383",
    )
  }
  match variant {
    Aper => {
      let _ = w.align_to_octet(path~)
    }
    Uper => ()
  }
  if n <= 127 {
    w.write_bits_int(n, 8, path~)
  } else {
    w.write_bits_int(0x8000 | n, 16, path~)
  }
}

///|
/// Encode a fragmentation chunk header (`m` in 1..4 for 16K..64K) per X.691 §11.9.3.8.
pub fn write_fragment_header(
  w : BitWriter,
  multiplier : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  if multiplier < 1 || multiplier > 4 {
    raise make_error(
      Encode,
      InvalidLengthDeterminant,
      w.bit_length(),
      path,
      "fragment multiplier \{multiplier} outside 1..4",
    )
  }
  match variant {
    Aper => {
      let _ = w.align_to_octet(path~)
    }
    Uper => ()
  }
  w.write_bits_int(0xC0 | multiplier, 8, path~)
}

///|
/// Decoded single length determinant chunk: `(item_count, is_fragmented)`.
pub struct LengthChunk {
  count : Int32
  fragmented : Bool
}

///|
/// Decode one unconstrained length determinant chunk per X.691 §11.9.3.5–8.
pub fn read_length_determinant_chunk(
  r : BitReader,
  variant : PerVariant,
  strict_zero : Bool,
  path : String,
) -> LengthChunk raise {
  match variant {
    Aper => {
      let _ = r.align_to_octet(strict_zero, path~)
    }
    Uper => ()
  }
  let start_off = r.bit_offset()
  let first = r.read_bits_int(8, path~)
  if (first & 0x80) == 0 {
    { count: first, fragmented: false, }
  } else if (first & 0x40) == 0 {
    let second = r.read_bits_int(8, path~)
    let len = ((first & 0x3F) << 8) | second
    { count: len, fragmented: false, }
  } else {
    let m = first & 0x3F
    if m < 1 || m > 4 {
      raise make_error(
        Decode,
        InvalidLengthDeterminant,
        start_off,
        path,
        "invalid fragmented length multiplier \{m} (must be 1..4)",
      )
    }
    { count: m * 16384, fragmented: true, }
  }
}

///|
/// Encode a semi-constrained whole number `v >= lb` per X.691 §11.7.
pub fn write_semi_constrained_whole(
  w : BitWriter,
  v : Int64,
  lb : Int64,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  if v < lb {
    raise make_error(
      Encode,
      OutOfRange,
      w.bit_length(),
      path,
      "integer \{v} below semi-constrained lower bound \{lb}",
    )
  }
  let delta = v.reinterpret_as_uint64() - lb.reinterpret_as_uint64()
  let octets = min_unsigned_octets(delta)
  write_length_determinant_small(w, octets, variant, path)
  write_u64_octets(w, delta, octets, path)
}

///|
/// Decode a semi-constrained whole number `>= lb` per X.691 §11.7.
pub fn read_semi_constrained_whole(
  r : BitReader,
  lb : Int64,
  variant : PerVariant,
  strict_zero : Bool,
  path : String,
) -> Int64 raise {
  let start_off = r.bit_offset()
  let chunk = read_length_determinant_chunk(r, variant, strict_zero, path)
  if chunk.fragmented || chunk.count <= 0 || chunk.count > 8 {
    raise make_error(
      Decode,
      IntegerOverflow,
      start_off,
      path,
      "semi-constrained integer length \{chunk.count} octets outside 1..8",
    )
  }
  let delta = read_u64_octets(r, chunk.count, path)
  let max_delta = 0x7FFFFFFFFFFFFFFFUL - lb.reinterpret_as_uint64()
  if delta > max_delta {
    raise make_error(
      Decode,
      IntegerOverflow,
      start_off,
      path,
      "semi-constrained integer overflows Int64",
    )
  }
  (lb.reinterpret_as_uint64() + delta).reinterpret_as_int64()
}

///|
/// Encode an unconstrained whole number per X.691 §11.8.
pub fn write_unconstrained_whole(
  w : BitWriter,
  v : Int64,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  let octets = encode_twos_complement(v)
  write_length_determinant_small(w, octets.length(), variant, path)
  w.write_bytes(octets, path~)
}

///|
/// Decode an unconstrained whole number per X.691 §11.8.
pub fn read_unconstrained_whole(
  r : BitReader,
  variant : PerVariant,
  strict_zero : Bool,
  path : String,
) -> Int64 raise {
  let start_off = r.bit_offset()
  let chunk = read_length_determinant_chunk(r, variant, strict_zero, path)
  if chunk.fragmented || chunk.count <= 0 || chunk.count > 8 {
    raise make_error(
      Decode,
      IntegerOverflow,
      start_off,
      path,
      "unconstrained integer length \{chunk.count} octets outside 1..8",
    )
  }
  let octets = r.read_bytes(chunk.count, path~)
  decode_twos_complement(octets, start_off, path)
}

///|
/// Encode a normally-small non-negative whole number `n >= 0` per X.691 §11.6.
pub fn write_normally_small_nonneg(
  w : BitWriter,
  n : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  if n < 0 {
    raise make_error(
      Encode,
      OutOfRange,
      w.bit_length(),
      path,
      "normally-small non-negative integer cannot be negative (\{n})",
    )
  }
  if n <= 63 {
    w.write_bit(false, path~)
    w.write_bits_int(n, 6, path~)
  } else {
    w.write_bit(true, path~)
    write_semi_constrained_whole(w, n.to_int64(), 0L, variant, path)
  }
}

///|
/// Decode a normally-small non-negative whole number per X.691 §11.6.
pub fn read_normally_small_nonneg(
  r : BitReader,
  variant : PerVariant,
  strict_zero : Bool,
  path : String,
) -> Int32 raise {
  let start_off = r.bit_offset()
  let is_large = r.read_bit(path~)
  if !is_large {
    r.read_bits_int(6, path~)
  } else {
    let v = read_semi_constrained_whole(r, 0L, variant, strict_zero, path)
    if v > 2147483647L {
      raise make_error(
        Decode,
        IntegerOverflow,
        start_off,
        path,
        "normally-small non-negative integer \{v} exceeds Int range",
      )
    }
    v.to_int()
  }
}

///|
/// Encode a normally-small length `n >= 1` (used for SEQUENCE extension bitmaps) per X.691 §11.9.3.4.
pub fn write_normally_small_length(
  w : BitWriter,
  n : Int32,
  variant : PerVariant,
  path : String,
) -> Unit raise {
  if n <= 0 {
    raise make_error(
      Encode,
      InvalidLengthDeterminant,
      w.bit_length(),
      path,
      "normally-small length must be >= 1, got \{n}",
    )
  }
  if n <= 64 {
    w.write_bit(false, path~)
    w.write_bits_int(n - 1, 6, path~)
  } else {
    w.write_bit(true, path~)
    write_length_determinant_small(w, n, variant, path)
  }
}

///|
/// Decode a normally-small length `>= 1` per X.691 §11.9.3.4.
pub fn read_normally_small_length(
  r : BitReader,
  variant : PerVariant,
  strict_zero : Bool,
  path : String,
) -> Int32 raise {
  let start_off = r.bit_offset()
  let is_large = r.read_bit(path~)
  if !is_large {
    r.read_bits_int(6, path~) + 1
  } else {
    let chunk = read_length_determinant_chunk(r, variant, strict_zero, path)
    if chunk.fragmented || chunk.count <= 0 {
      raise make_error(
        Decode,
        InvalidLengthDeterminant,
        start_off,
        path,
        "invalid normally-small large length \{chunk.count}",
      )
    }
    chunk.count
  }
}

///|
/// Write an Open Type octet sequence (length determinant + raw octets, fragmented if >= 16384)
/// per X.691 §11.2.
pub fn write_open_type_bytes(
  w : BitWriter,
  payload : Array[Byte],
  variant : PerVariant,
  path : String,
) -> Unit raise {
  let actual = if payload.length() == 0 { [b'\x00'] } else { payload }
  write_fragmented_bytes(w, actual, variant, path)
}

///|
/// Write a byte slice using unconstrained length determinant with 16K–64K fragmentation when needed.
pub fn write_fragmented_bytes(
  w : BitWriter,
  data : Array[Byte],
  variant : PerVariant,
  path : String,
) -> Unit raise {
  let total = data.length()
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
    let chunk_len = mult * 16384
    write_fragment_header(w, mult, variant, path)
    for i = 0; i < chunk_len; i = i + 1 {
      w.write_byte(data[offset + i], path~)
    }
    offset = offset + chunk_len
  }
  let tail = total - offset
  write_length_determinant_small(w, tail, variant, path)
  for i = 0; i < tail; i = i + 1 {
    w.write_byte(data[offset + i], path~)
  }
}

///|
/// Read a fragmented or non-fragmented unconstrained octet sequence enforcing `budget`.
pub fn read_fragmented_bytes(
  r : BitReader,
  variant : PerVariant,
  budget : CodecBudget,
  path : String,
) -> Array[Byte] raise {
  let out : Array[Byte] = []
  let mut fragments = 0
  while true {
    let chunk = read_length_determinant_chunk(
      r,
      variant,
      budget.strict_trailing_zero_bits,
      path,
    )
    if chunk.count > budget.max_items - out.length() {
      raise make_error(
        Budget,
        BudgetExceeded,
        r.bit_offset(),
        path,
        "octet sequence length exceeds max_items budget (\{budget.max_items})",
      )
    }
    let part = r.read_bytes(chunk.count, path~)
    for i = 0; i < part.length(); i = i + 1 {
      out.push(part[i])
    }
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
        "fragment count exceeds max_fragments budget (\{budget.max_fragments})",
      )
    }
  }
  out
}
