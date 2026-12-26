///|
/// IEEE-754 exact bit-pattern constants across `native`, `js`, and `wasm-gc`.
pub fn real_pos_zero() -> Double {
  0x0000000000000000UL.reinterpret_as_double()
}

///|
/// IEEE-754 negative zero (`-0.0`).
pub fn real_neg_zero() -> Double {
  0x8000000000000000UL.reinterpret_as_double()
}

///|
/// IEEE-754 `PLUS-INFINITY`.
pub fn real_pos_inf() -> Double {
  0x7FF0000000000000UL.reinterpret_as_double()
}

///|
/// IEEE-754 `MINUS-INFINITY`.
pub fn real_neg_inf() -> Double {
  0xFFF0000000000000UL.reinterpret_as_double()
}

///|
/// IEEE-754 quiet `NOT-A-NUMBER`.
pub fn real_nan() -> Double {
  0x7FF8000000000000UL.reinterpret_as_double()
}

///|
/// Return true when `v` is IEEE-754 negative zero (`-0.0`).
pub fn is_negative_zero(v : Double) -> Bool {
  v == 0.0 && v.reinterpret_as_uint64() >> 63 == 1UL
}

///|
/// Exact stepwise `ldexp` (`v * 2^exp`) without intermediate power-of-2 overflow/underflow.
pub fn scale_pow2(v : Double, exp : Int32) -> Double {
  if v == 0.0 || v.is_nan() || v.is_inf() || exp == 0 {
    return v
  }
  let mut cur = v
  let mut rem = exp
  // 2^512 = ((1023 + 512) << 52), 2^-512 = ((1023 - 512) << 52)
  let p512 = (1535UL << 52).reinterpret_as_double()
  let m512 = (511UL << 52).reinterpret_as_double()
  while rem >= 512 {
    cur = cur * p512
    rem = rem - 512
    if cur.is_inf() {
      return cur
    }
  }
  while rem <= -512 {
    cur = cur * m512
    rem = rem + 512
    if cur == 0.0 {
      return cur
    }
  }
  if rem != 0 {
    let factor_bits = (1023 + rem).to_int64().reinterpret_as_uint64() << 52
    cur = cur * factor_bits.reinterpret_as_double()
  }
  cur
}

///|
/// Encode an IEEE-754 `Double` into canonical ITU-T X.690 §11.3.1 / X.691 §15 binary/special content octets.
/// - `+0.0` -> `[]` (0 octets)
/// - `-0.0` -> `[0x43]` (`MINUS-ZERO`, X.690 §8.5.9)
/// - `+INF` -> `[0x40]` (`PLUS-INFINITY`)
/// - `-INF` -> `[0x41]` (`MINUS-INFINITY`)
/// - `NaN`  -> `[0x42]` (`NOT-A-NUMBER`)
/// - Finite `v != 0` -> normalized base-2 with odd unsigned mantissa `M > 0` (`|v| = M * 2^E`).
pub fn encode_real_binary_octets(v : Double) -> Array[Byte] {
  let bits = v.reinterpret_as_uint64()
  let sign = ((bits >> 63) & 1UL).to_int()
  let biased_exp = ((bits >> 52) & 0x7FFUL).to_int()
  let frac = bits & 0x000FFFFFFFFFFFFFUL
  if biased_exp == 0 && frac == 0UL {
    if sign == 1 {
      return [b'\x43']
    }
    return []
  }
  if biased_exp == 0x7FF {
    if frac == 0UL {
      return if sign == 0 { [b'\x40'] } else { [b'\x41'] }
    }
    return [b'\x42']
  }
  let mut m : UInt64 = if biased_exp == 0 { frac } else { (1UL << 52) | frac }
  let mut e : Int32 = if biased_exp == 0 { -1074 } else { biased_exp - 1075 }
  while (m & 1UL) == 0UL {
    m = m >> 1
    e = e + 1
  }
  let exp_bytes = encode_twos_complement(e.to_int64())
  let exp_len = exp_bytes.length()
  let exp_fmt = if exp_len == 1 {
    0
  } else if exp_len == 2 {
    1
  } else if exp_len == 3 {
    2
  } else {
    3
  }
  let header = 0x80 | (sign << 6) | exp_fmt
  let out : Array[Byte] = [header.to_byte()]
  if exp_fmt == 3 {
    out.push(exp_len.to_byte())
  }
  for i = 0; i < exp_len; i = i + 1 {
    out.push(exp_bytes[i])
  }
  let m_len = min_unsigned_octets(m)
  for i = m_len - 1; i >= 0; i = i - 1 {
    out.push(((m >> (i * 8)) & 0xFFUL).to_int().to_byte())
  }
  out
}

///|
/// Encode an IEEE-754 `Double` into canonical ITU-T X.690 §11.3.2 base-10 ISO 6093 NR3 content octets
/// (`0x03` header + canonical NR3 ASCII representation, e.g. `"15.E-1"`, `"1.E+0"`).
pub fn encode_real_decimal_octets(v : Double) -> Array[Byte] {
  let bits = v.reinterpret_as_uint64()
  let sign = ((bits >> 63) & 1UL).to_int()
  let biased_exp = ((bits >> 52) & 0x7FFUL).to_int()
  let frac = bits & 0x000FFFFFFFFFFFFFUL
  if biased_exp == 0 && frac == 0UL {
    if sign == 1 {
      return [b'\x43']
    }
    return []
  }
  if biased_exp == 0x7FF {
    if frac == 0UL {
      return if sign == 0 { [b'\x40'] } else { [b'\x41'] }
    }
    return [b'\x42']
  }
  let abs_v = if sign == 1 { -v } else { v }
  let raw = abs_v.to_string()
  // Parse `raw` (e.g. "1.5", "100", "1e-10", "1.25e+20") into canonical NR3 `digits.Eexp`
  let chars : Array[Char] = []
  for ch in raw {
    chars.push(ch)
  }
  let mut e_pos = chars.length()
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == 'e' || chars[i] == 'E' {
      e_pos = i
      break
    }
  }
  let mut exp10 = 0
  if e_pos < chars.length() {
    let mut idx = e_pos + 1
    let mut neg_e = false
    if idx < chars.length() && (chars[idx] == '+' || chars[idx] == '-') {
      neg_e = chars[idx] == '-'
      idx = idx + 1
    }
    let mut acc = 0
    while idx < chars.length() {
      acc = acc * 10 + (chars[idx].to_int() - '0'.to_int())
      idx = idx + 1
    }
    exp10 = if neg_e { -acc } else { acc }
  }
  let digits : Array[Char] = []
  let mut frac_digits = 0
  let mut seen_dot = false
  for i = 0; i < e_pos; i = i + 1 {
    if chars[i] == '.' {
      seen_dot = true
    } else if is_ascii_digit(chars[i]) {
      digits.push(chars[i])
      if seen_dot {
        frac_digits = frac_digits + 1
      }
    }
  }
  exp10 = exp10 - frac_digits
  // Strip leading zeros
  let mut start = 0
  while start < digits.length() && digits[start] == '0' {
    start = start + 1
  }
  // Strip trailing zeros, incrementing exp10
  let mut end = digits.length()
  while end > start + 1 && digits[end - 1] == '0' {
    end = end - 1
    exp10 = exp10 + 1
  }
  let sb = StringBuilder()
  if sign == 1 {
    sb.write_char('-')
  }
  if start >= end {
    sb.write_char('0')
    exp10 = 0
  } else {
    for i = start; i < end; i = i + 1 {
      sb.write_char(digits[i])
    }
  }
  sb.write_string(".E")
  if exp10 == 0 {
    sb.write_string("+0")
  } else {
    sb.write_string(exp10.to_string())
  }
  let ascii = @utf8.encode(sb.to_string()).to_array()
  let out : Array[Byte] = [b'\x03']
  for i = 0; i < ascii.length(); i = i + 1 {
    out.push(ascii[i])
  }
  out
}

///|
/// Decode ITU-T X.690 §8.5 `REAL` content octets (supporting binary base 2/8/16,
/// scale factor `F` in `0..3`, 1/2/3/multi-octet exponent, special values `0x40..0x43`,
/// and base-10 ISO 6093 NR1/NR2/NR3 decimal forms `0x01..0x03`).
pub fn decode_real_octets(
  octets : Array[Byte],
  canonical : Bool,
  bit_offset : Int32,
  path : String,
) -> Double raise {
  let len = octets.length()
  if len == 0 {
    return real_pos_zero()
  }
  let b0 = octets[0].to_int()
  if (b0 & 0x80) != 0 {
    // Binary encoding (X.690 §8.5.7)
    let sign = (b0 >> 6) & 1
    let base_code = (b0 >> 4) & 3
    let exp_mult = if base_code == 0 {
      1
    } else if base_code == 1 {
      3
    } else if base_code == 2 {
      4
    } else {
      raise make_error(
        Decode,
        InvalidConstraint,
        bit_offset,
        path,
        "reserved binary REAL base bits (11) in header 0x\{bytes_to_hex([octets[0]])}",
      )
    }
    let scale_f = (b0 >> 2) & 3
    if canonical && (base_code != 0 || scale_f != 0) {
      raise make_error(
        Decode,
        InvalidConstraint,
        bit_offset,
        path,
        "non-canonical binary REAL base or scale factor in CANONICAL-PER",
      )
    }
    let exp_fmt = b0 & 3
    let mut exp_start = 1
    let exp_len = if exp_fmt == 0 {
      1
    } else if exp_fmt == 1 {
      2
    } else if exp_fmt == 2 {
      3
    } else {
      if len < 2 {
        raise make_error(
          Decode,
          UnexpectedEof,
          bit_offset,
          path,
          "truncated multi-octet REAL exponent length",
        )
      }
      exp_start = 2
      let el = octets[1].to_int()
      if el <= 0 || el > 8 {
        raise make_error(
          Decode,
          IntegerOverflow,
          bit_offset,
          path,
          "unsupported REAL exponent byte length \{el}",
        )
      }
      if canonical && el <= 3 {
        raise make_error(
          Decode,
          InvalidConstraint,
          bit_offset,
          path,
          "non-canonical multi-octet REAL exponent format for length \{el} in CANONICAL-PER",
        )
      }
      el
    }
    let m_start = exp_start + exp_len
    if m_start >= len {
      raise make_error(
        Decode,
        UnexpectedEof,
        bit_offset,
        path,
        "REAL binary encoding missing exponent or mantissa octets",
      )
    }
    // Check minimal two's-complement exponent encoding per X.690 §8.5.7.4(d)
    if exp_len > 1 {
      let e0 = octets[exp_start].to_int()
      let e1 = octets[exp_start + 1].to_int()
      if (e0 == 0 && (e1 & 0x80) == 0) || (e0 == 0xFF && (e1 & 0x80) != 0) {
        raise make_error(
          Decode,
          InvalidConstraint,
          bit_offset,
          path,
          "non-minimal two's-complement REAL exponent octets",
        )
      }
    }
    let exp_slice : Array[Byte] = []
    for i = 0; i < exp_len; i = i + 1 {
      exp_slice.push(octets[exp_start + i])
    }
    let raw_exp64 = decode_twos_complement(exp_slice, bit_offset, path)
    if raw_exp64 < -1000000L || raw_exp64 > 1000000L {
      // Extreme exponent cleanly saturates to +/-Infinity or +/-0.0
      if raw_exp64 > 0L {
        return if sign == 1 { real_neg_inf() } else { real_pos_inf() }
      } else {
        return if sign == 1 { real_neg_zero() } else { real_pos_zero() }
      }
    }
    if canonical {
      if octets[m_start].to_int() == 0 {
        raise make_error(
          Decode,
          InvalidConstraint,
          bit_offset,
          path,
          "non-canonical leading 0x00 mantissa octet in CANONICAL-PER REAL",
        )
      }
      if (octets[len - 1].to_int() & 1) == 0 {
        raise make_error(
          Decode,
          InvalidConstraint,
          bit_offset,
          path,
          "non-canonical even mantissa in CANONICAL-PER REAL",
        )
      }
    }
    // Skip any leading 0x00 bytes in non-canonical Basic-PER mantissa
    let mut nz_start = m_start
    while nz_start < len && octets[nz_start] == b'\x00' {
      nz_start = nz_start + 1
    }
    if nz_start == len {
      return if sign == 1 { real_neg_zero() } else { real_pos_zero() }
    }
    let m_bytes = len - nz_start
    let mut total_exp = raw_exp64.to_int() * exp_mult + scale_f
    let mag : Double = if m_bytes <= 8 {
      let mut m_u64 = 0UL
      for i = nz_start; i < len; i = i + 1 {
        m_u64 = (m_u64 << 8) | octets[i].to_int().to_uint64()
      }
      scale_pow2(m_u64.to_double(), total_exp)
    } else {
      // Retain top 64 bits and fold remaining octets into binary exponent
      let mut m_u64 = 0UL
      for i = 0; i < 8; i = i + 1 {
        m_u64 = (m_u64 << 8) | octets[nz_start + i].to_int().to_uint64()
      }
      total_exp = total_exp + (m_bytes - 8) * 8
      scale_pow2(m_u64.to_double(), total_exp)
    }
    if sign == 1 {
      -mag
    } else {
      mag
    }
  } else if (b0 & 0xC0) == 0x40 {
    // SpecialRealValue (X.690 §8.5.9)
    if len != 1 {
      raise make_error(
        Decode,
        InvalidLengthDeterminant,
        bit_offset,
        path,
        "special REAL encoding must be 1 octet, got \{len}",
      )
    }
    if b0 == 0x40 {
      real_pos_inf()
    } else if b0 == 0x41 {
      real_neg_inf()
    } else if b0 == 0x42 {
      real_nan()
    } else if b0 == 0x43 {
      real_neg_zero()
    } else {
      raise make_error(
        Decode,
        InvalidConstraint,
        bit_offset,
        path,
        "unknown special REAL octet 0x\{bytes_to_hex([octets[0]])}",
      )
    }
  } else {
    // Decimal ISO 6093 NR1 (0x01), NR2 (0x02), NR3 (0x03) per X.690 §8.5.8 & §11.3.2
    if (b0 != 0x01 && b0 != 0x02 && b0 != 0x03) || len < 2 {
      raise make_error(
        Decode,
        SyntaxError,
        bit_offset,
        path,
        "invalid decimal REAL ISO 6093 header 0x\{bytes_to_hex([octets[0]])}",
      )
    }
    if canonical && (b0 != 0x03 || octets[1] == b' ' || octets[1] == b'+') {
      raise make_error(
        Decode,
        InvalidConstraint,
        bit_offset,
        path,
        "non-canonical ISO 6093 decimal REAL in CANONICAL-PER (expected NR3 without leading space or '+')",
      )
    }
    let sb = StringBuilder()
    let mut idx = 1
    while idx < len && octets[idx] == b' ' {
      idx = idx + 1
    }
    if idx >= len {
      raise make_error(
        Decode,
        SyntaxError,
        bit_offset,
        path,
        "empty ISO 6093 decimal REAL content",
      )
    }
    let mut negative = false
    if octets[idx] == b'-' {
      negative = true
    }
    let mut saw_digit = false
    while idx < len {
      let c = octets[idx].to_int()
      if c < 0x20 || c > 0x7E || c == ' '.to_int() {
        raise make_error(
          Decode,
          SyntaxError,
          bit_offset,
          path,
          "invalid character in ISO 6093 decimal REAL",
        )
      }
      let ch = c.to_char().unwrap()
      if is_ascii_digit(ch) {
        saw_digit = true
      }
      if ch == ',' {
        if canonical {
          raise make_error(
            Decode,
            InvalidConstraint,
            bit_offset,
            path,
            "comma decimal mark is non-canonical in CANONICAL-PER REAL",
          )
        }
        sb.write_char('.')
      } else {
        sb.write_char(ch)
      }
      idx = idx + 1
    }
    if !saw_digit {
      raise make_error(
        Decode,
        SyntaxError,
        bit_offset,
        path,
        "ISO 6093 decimal REAL must contain at least one digit",
      )
    }
    let norm = sb.to_string()
    let parsed = @string.parse_double(norm) catch {
      _ =>
        raise make_error(
          Decode,
          SyntaxError,
          bit_offset,
          path,
          "malformed ISO 6093 decimal REAL '\{norm}'",
        )
    }
    if parsed == 0.0 && negative {
      real_neg_zero()
    } else {
      parsed
    }
  }
}

///|
/// Parse a string representation of a `REAL` value (accepting `"INF"`, `"+INF"`,
/// `"Infinity"`, `"PLUS-INFINITY"`, `"-INF"`, `"-Infinity"`, `"MINUS-INFINITY"`,
/// `"NaN"`, `"NOT-A-NUMBER"`, `"-0.0"`, `"-0"`, and standard decimal notation).
pub fn parse_real_string(
  s : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Double raise {
  if s == "INF" ||
    s == "+INF" ||
    s == "Infinity" ||
    s == "+Infinity" ||
    s == "PLUS-INFINITY" {
    return real_pos_inf()
  }
  if s == "-INF" || s == "-Infinity" || s == "MINUS-INFINITY" {
    return real_neg_inf()
  }
  if s == "NaN" || s == "NOT-A-NUMBER" {
    return real_nan()
  }
  if s == "-0.0" || s == "-0" {
    return real_neg_zero()
  }
  if s.length() == 0 {
    raise make_error(stage, SyntaxError, offset, path, "empty REAL string")
  }
  let negative = s.has_prefix("-")
  let d = @string.parse_double(s) catch {
    _ =>
      raise make_error(
        stage,
        TypeMismatch,
        offset,
        path,
        "invalid REAL literal '\{s}'",
      )
  }
  if d == 0.0 && negative {
    real_neg_zero()
  } else {
    d
  }
}

///|
/// Convert a non-negative decimal digit array (most-significant digit `0..9` first)
/// into minimal base-128 big-endian VLQ bytes (all non-final bytes have `0x80` set).
fn decimal_digits_to_vlq(digits_in : Array[Int32]) -> Array[Byte] {
  let digits : Array[Int32] = []
  let mut start = 0
  while start + 1 < digits_in.length() && digits_in[start] == 0 {
    start = start + 1
  }
  for i = start; i < digits_in.length(); i = i + 1 {
    digits.push(digits_in[i])
  }
  if digits.length() == 1 && digits[0] == 0 {
    return [b'\x00']
  }
  let groups : Array[Int32] = []
  while !(digits.length() == 1 && digits[0] == 0) {
    let mut rem = 0
    let quot : Array[Int32] = []
    for i = 0; i < digits.length(); i = i + 1 {
      let cur = rem * 10 + digits[i]
      let q = cur / 128
      rem = cur % 128
      if quot.length() > 0 || q > 0 {
        quot.push(q)
      }
    }
    groups.push(rem)
    digits.clear()
    if quot.length() == 0 {
      digits.push(0)
    } else {
      for i = 0; i < quot.length(); i = i + 1 {
        digits.push(quot[i])
      }
    }
  }
  let out : Array[Byte] = []
  for i = groups.length() - 1; i >= 0; i = i - 1 {
    let b = if i > 0 { 0x80 | groups[i] } else { groups[i] }
    out.push(b.to_byte())
  }
  out
}

///|
/// Add a small non-negative integer (`0..120`) to a decimal digit array.
fn decimal_digits_add_small(
  digits_in : Array[Int32],
  addend : Int32,
) -> Array[Int32] {
  let rev : Array[Int32] = []
  let mut carry = addend
  for i = digits_in.length() - 1; i >= 0; i = i - 1 {
    let sum = digits_in[i] + carry
    rev.push(sum % 10)
    carry = sum / 10
  }
  while carry > 0 {
    rev.push(carry % 10)
    carry = carry / 10
  }
  let out : Array[Int32] = []
  for i = rev.length() - 1; i >= 0; i = i - 1 {
    out.push(rev[i])
  }
  out
}

///|
/// Subtract a small non-negative integer (`0..80`, guaranteed `<= value`) from a decimal digit array.
fn decimal_digits_sub_small(
  digits_in : Array[Int32],
  sub : Int32,
) -> Array[Int32] {
  let rev : Array[Int32] = []
  let mut borrow = sub
  for i = digits_in.length() - 1; i >= 0; i = i - 1 {
    let mut diff = digits_in[i] - borrow % 10
    borrow = borrow / 10
    if diff < 0 {
      diff = diff + 10
      borrow = borrow + 1
    }
    rev.push(diff)
  }
  while rev.length() > 1 && rev[rev.length() - 1] == 0 {
    let _ = rev.pop()
  }
  let out : Array[Int32] = []
  for i = rev.length() - 1; i >= 0; i = i - 1 {
    out.push(rev[i])
  }
  out
}

///|
/// Convert base-128 7-bit chunks (most-significant chunk first) into a decimal digit array.
fn vlq_chunks_to_decimal_digits(chunks : Array[Int32]) -> Array[Int32] {
  // Store little-endian decimal digits (`rev[0]` is ones place)
  let rev : Array[Int32] = [0]
  for k = 0; k < chunks.length(); k = k + 1 {
    let mut carry = chunks[k]
    for i = 0; i < rev.length(); i = i + 1 {
      let prod = rev[i] * 128 + carry
      rev[i] = prod % 10
      carry = prod / 10
    }
    while carry > 0 {
      rev.push(carry % 10)
      carry = carry / 10
    }
  }
  while rev.length() > 1 && rev[rev.length() - 1] == 0 {
    let _ = rev.pop()
  }
  let out : Array[Int32] = []
  for i = rev.length() - 1; i >= 0; i = i - 1 {
    out.push(rev[i])
  }
  out
}

///|
fn decimal_digits_to_string(digits : Array[Int32]) -> String {
  let sb = StringBuilder()
  for i = 0; i < digits.length(); i = i + 1 {
    sb.write_char(('0'.to_int() + digits[i]).to_char().unwrap())
  }
  sb.to_string()
}

///|
/// Parse an OID / RELATIVE-OID literal into canonical decimal digit arrays per arc.
/// Accepts dotted form (`"1.2.840.113549.1.1.11"`) AND ASN.1 curly-brace form
/// (`"{ iso(1) member-body(2) us(840) 113549 }"`).
fn parse_oid_arcs(
  raw : String,
  allow_empty : Bool,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Array[Array[Int32]] raise {
  let trimmed = raw.trim().to_owned()
  if trimmed.length() == 0 {
    if allow_empty {
      return []
    }
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "OBJECT IDENTIFIER cannot be empty",
    )
  }
  if trimmed.has_prefix("{") && trimmed.has_suffix("}") {
    return parse_curly_oid_arcs(trimmed, stage, offset, path)
  }
  let arcs : Array[Array[Int32]] = []
  let cur : Array[Int32] = []
  let chars : Array[Char] = []
  for ch in trimmed {
    chars.push(ch)
  }
  for i = 0; i < chars.length(); i = i + 1 {
    let ch = chars[i]
    if ch == '.' {
      if cur.length() == 0 {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "empty arc in OID '\{raw}'",
        )
      }
      if cur.length() > 1 && cur[0] == 0 {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "leading zero in OID arc '\{raw}'",
        )
      }
      let copy : Array[Int32] = []
      for j = 0; j < cur.length(); j = j + 1 {
        copy.push(cur[j])
      }
      arcs.push(copy)
      cur.clear()
    } else if is_ascii_digit(ch) {
      cur.push(ch.to_int() - '0'.to_int())
    } else {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "invalid character '\{ch}' in OID '\{raw}'",
      )
    }
  }
  if cur.length() == 0 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "trailing '.' in OID '\{raw}'",
    )
  }
  if cur.length() > 1 && cur[0] == 0 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "leading zero in OID arc '\{raw}'",
    )
  }
  arcs.push(cur)
  arcs
}

///|
fn parse_curly_oid_arcs(
  trimmed : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Array[Array[Int32]] raise {
  let chars : Array[Char] = []
  for ch in trimmed {
    chars.push(ch)
  }
  let arcs : Array[Array[Int32]] = []
  let mut i = 1
  let end = chars.length() - 1
  while i < end {
    let ch = chars[i]
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      i = i + 1
      continue
    }
    if is_ascii_digit(ch) {
      let digits : Array[Int32] = []
      while i < end && is_ascii_digit(chars[i]) {
        digits.push(chars[i].to_int() - '0'.to_int())
        i = i + 1
      }
      if digits.length() > 1 && digits[0] == 0 {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "leading zero in OID arc",
        )
      }
      arcs.push(digits)
    } else if is_ident_start(ch) {
      let sb = StringBuilder()
      while i < end && is_ident_continue(chars[i]) {
        sb.write_char(chars[i])
        i = i + 1
      }
      let name = sb.to_string()
      while i < end && (chars[i] == ' ' || chars[i] == '\t') {
        i = i + 1
      }
      if i < end && chars[i] == '(' {
        i = i + 1
        while i < end && (chars[i] == ' ' || chars[i] == '\t') {
          i = i + 1
        }
        let digits : Array[Int32] = []
        while i < end && is_ascii_digit(chars[i]) {
          digits.push(chars[i].to_int() - '0'.to_int())
          i = i + 1
        }
        while i < end && (chars[i] == ' ' || chars[i] == '\t') {
          i = i + 1
        }
        if digits.length() == 0 || i >= end || chars[i] != ')' {
          raise make_error(
            stage,
            SyntaxError,
            offset,
            path,
            "malformed named arc '\{name}(...)' in OID literal",
          )
        }
        if digits.length() > 1 && digits[0] == 0 {
          raise make_error(
            stage,
            InvalidConstraint,
            offset,
            path,
            "leading zero in named OID arc '\{name}(...)'",
          )
        }
        i = i + 1
        arcs.push(digits)
      } else if name == "itu-t" || name == "ccitt" || name == "recommendation" {
        arcs.push([0])
      } else if name == "iso" {
        arcs.push([1])
      } else if name == "joint-iso-itu-t" || name == "joint-iso-ccitt" {
        arcs.push([2])
      } else {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "unknown unnumbered OID arc identifier '\{name}'",
        )
      }
    } else {
      raise make_error(
        stage,
        SyntaxError,
        offset,
        path,
        "unexpected character '\{ch}' in OID literal",
      )
    }
  }
  arcs
}

///|
/// Validate and normalize an `OBJECT IDENTIFIER` string into canonical dotted form,
/// and return `(canonical_dotted, content_octets)` per ITU-T X.690 §8.19 & X.691 §24.
pub fn encode_oid_octets(
  raw : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> (String, Array[Byte]) raise {
  let arcs = parse_oid_arcs(raw, false, stage, offset, path)
  if arcs.length() < 2 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "OBJECT IDENTIFIER must contain at least 2 arcs, got \{arcs.length()}",
    )
  }
  if arcs[0].length() != 1 || arcs[0][0] > 2 {
    raise make_error(
      stage,
      OutOfRange,
      offset,
      path,
      "OBJECT IDENTIFIER first arc must be 0, 1, or 2",
    )
  }
  let arc0 = arcs[0][0]
  if arc0 < 2 {
    if arcs[1].length() > 2 {
      raise make_error(
        stage,
        OutOfRange,
        offset,
        path,
        "OBJECT IDENTIFIER second arc must be 0..39 when first arc is \{arc0}",
      )
    }
    let arc1_v = if arcs[1].length() == 1 {
      arcs[1][0]
    } else {
      arcs[1][0] * 10 + arcs[1][1]
    }
    if arc1_v >= 40 {
      raise make_error(
        stage,
        OutOfRange,
        offset,
        path,
        "OBJECT IDENTIFIER second arc \{arc1_v} >= 40 when first arc is \{arc0}",
      )
    }
  }
  let first_combined = decimal_digits_add_small(arcs[1], arc0 * 40)
  let out = decimal_digits_to_vlq(first_combined)
  for i = 2; i < arcs.length(); i = i + 1 {
    let sub = decimal_digits_to_vlq(arcs[i])
    for j = 0; j < sub.length(); j = j + 1 {
      out.push(sub[j])
    }
  }
  let sb = StringBuilder()
  for i = 0; i < arcs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('.')
    }
    sb.write_string(decimal_digits_to_string(arcs[i]))
  }
  (sb.to_string(), out)
}

///|
/// Decode `OBJECT IDENTIFIER` content octets into canonical dotted arc string per ITU-T X.690 §8.19.4.
/// Rejects empty octets, leading `0x80` non-minimal VLQ padding, and truncated subidentifiers.
pub fn decode_oid_octets(
  octets : Array[Byte],
  bit_offset : Int32,
  path : String,
) -> String raise {
  let len = octets.length()
  if len == 0 {
    raise make_error(
      Decode,
      InvalidLengthDeterminant,
      bit_offset,
      path,
      "OBJECT IDENTIFIER content cannot be 0 octets",
    )
  }
  let subids : Array[Array[Int32]] = []
  let chunks : Array[Int32] = []
  for i = 0; i < len; i = i + 1 {
    let b = octets[i].to_int()
    if chunks.length() == 0 && b == 0x80 {
      raise make_error(
        Decode,
        InvalidConstraint,
        bit_offset,
        path,
        "non-minimal 0x80 leading byte in OID subidentifier",
      )
    }
    chunks.push(b & 0x7F)
    if (b & 0x80) == 0 {
      subids.push(vlq_chunks_to_decimal_digits(chunks))
      chunks.clear()
    }
  }
  if chunks.length() > 0 {
    raise make_error(
      Decode,
      UnexpectedEof,
      bit_offset,
      path,
      "truncated VLQ subidentifier at end of OBJECT IDENTIFIER",
    )
  }
  let first = subids[0]
  let sb = StringBuilder()
  // X.690 §8.19.4: if first < 40 -> 0.(first); else if first < 80 -> 1.(first-40); else -> 2.(first-80)
  let is_lt_80 = first.length() == 1 || (first.length() == 2 && first[0] < 8)
  if is_lt_80 {
    let v = if first.length() == 1 {
      first[0]
    } else {
      first[0] * 10 + first[1]
    }
    if v < 40 {
      sb.write_string("0.\{v}")
    } else {
      sb.write_string("1.\{v - 40}")
    }
  } else {
    let arc1 = decimal_digits_sub_small(first, 80)
    sb.write_string("2.")
    sb.write_string(decimal_digits_to_string(arc1))
  }
  for i = 1; i < subids.length(); i = i + 1 {
    sb.write_char('.')
    sb.write_string(decimal_digits_to_string(subids[i]))
  }
  sb.to_string()
}

///|
/// Encode a `RELATIVE-OID` dotted arc string into content octets per ITU-T X.690 §8.20 & X.691 §25.
pub fn encode_relative_oid_octets(
  raw : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> (String, Array[Byte]) raise {
  let arcs = parse_oid_arcs(raw, true, stage, offset, path)
  let out : Array[Byte] = []
  let sb = StringBuilder()
  for i = 0; i < arcs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('.')
    }
    sb.write_string(decimal_digits_to_string(arcs[i]))
    let sub = decimal_digits_to_vlq(arcs[i])
    for j = 0; j < sub.length(); j = j + 1 {
      out.push(sub[j])
    }
  }
  (sb.to_string(), out)
}

///|
/// Decode `RELATIVE-OID` content octets into canonical dotted arc string.
pub fn decode_relative_oid_octets(
  octets : Array[Byte],
  bit_offset : Int32,
  path : String,
) -> String raise {
  let len = octets.length()
  if len == 0 {
    return ""
  }
  let subids : Array[Array[Int32]] = []
  let chunks : Array[Int32] = []
  for i = 0; i < len; i = i + 1 {
    let b = octets[i].to_int()
    if chunks.length() == 0 && b == 0x80 {
      raise make_error(
        Decode,
        InvalidConstraint,
        bit_offset,
        path,
        "non-minimal 0x80 leading byte in RELATIVE-OID subidentifier",
      )
    }
    chunks.push(b & 0x7F)
    if (b & 0x80) == 0 {
      subids.push(vlq_chunks_to_decimal_digits(chunks))
      chunks.clear()
    }
  }
  if chunks.length() > 0 {
    raise make_error(
      Decode,
      UnexpectedEof,
      bit_offset,
      path,
      "truncated VLQ subidentifier at end of RELATIVE-OID",
    )
  }
  let sb = StringBuilder()
  for i = 0; i < subids.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('.')
    }
    sb.write_string(decimal_digits_to_string(subids[i]))
  }
  sb.to_string()
}

///|
/// Validate `OID-IRI` (`require_leading_slash = true`) or `RELATIVE-OID-IRI` (`false`) syntax
/// per ITU-T X.680 §34 & X.691 §26.
pub fn validate_iri_syntax(
  s : String,
  require_leading_slash : Bool,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Unit raise {
  if s.length() == 0 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "IRI value cannot be empty",
    )
  }
  if require_leading_slash && !s.has_prefix("/") {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "OID-IRI must start with '/' (got '\{s}')",
    )
  }
  if !require_leading_slash && s.has_prefix("/") {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "RELATIVE-OID-IRI must not start with '/' (got '\{s}')",
    )
  }
  if s.has_suffix("/") || s.contains("//") {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "IRI cannot contain empty arc segment (got '\{s}')",
    )
  }
}

///|
/// Return true when `(year, month, day)` is a valid Gregorian calendar date.
pub fn is_valid_calendar_date(year : Int64, month : Int32, day : Int32) -> Bool {
  if month < 1 || month > 12 || day < 1 {
    return false
  }
  let max_day = if month == 2 {
    let is_leap = year % 4L == 0L && (year % 100L != 0L || year % 400L == 0L)
    if is_leap {
      29
    } else {
      28
    }
  } else if month == 4 || month == 6 || month == 9 || month == 11 {
    30
  } else {
    31
  }
  day <= max_day
}

///|
/// Parse an ISO 8601 `DATE` string (`"YYYY-MM-DD"`, or signed `"-YYYY-MM-DD"` / `"+YYYYY-MM-DD"`)
/// into `(year, month, day)` for ITU-T X.691 §31.3.1 `DATE-ENCODING`.
pub fn parse_asn1_date(
  s : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> (Int64, Int32, Int32) raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.length() < 10 {
    raise make_error(
      stage,
      SyntaxError,
      offset,
      path,
      "invalid DATE '\{s}', expected YYYY-MM-DD",
    )
  }
  let mut idx = 0
  let mut neg = false
  if chars[0] == '-' || chars[0] == '+' {
    neg = chars[0] == '-'
    idx = 1
  }
  let mut year : Int64 = 0L
  let mut y_digits = 0
  while idx < chars.length() && chars[idx] != '-' {
    if !is_ascii_digit(chars[idx]) {
      raise make_error(
        stage,
        SyntaxError,
        offset,
        path,
        "invalid year digit in DATE '\{s}'",
      )
    }
    y_digits = y_digits + 1
    if y_digits > 9 {
      raise make_error(
        stage,
        IntegerOverflow,
        offset,
        path,
        "DATE year exceeds 9 digits in '\{s}'",
      )
    }
    year = year * 10L + (chars[idx].to_int() - '0'.to_int()).to_int64()
    idx = idx + 1
  }
  if y_digits < 4 ||
    idx + 6 != chars.length() ||
    chars[idx] != '-' ||
    chars[idx + 3] != '-' {
    raise make_error(
      stage,
      SyntaxError,
      offset,
      path,
      "invalid DATE format '\{s}', expected YYYY-MM-DD",
    )
  }
  if neg {
    year = 0L - year
  }
  let m1 = chars[idx + 1]
  let m2 = chars[idx + 2]
  let d1 = chars[idx + 4]
  let d2 = chars[idx + 5]
  if !is_ascii_digit(m1) ||
    !is_ascii_digit(m2) ||
    !is_ascii_digit(d1) ||
    !is_ascii_digit(d2) {
    raise make_error(
      stage,
      SyntaxError,
      offset,
      path,
      "invalid month/day digits in DATE '\{s}'",
    )
  }
  let month = (m1.to_int() - '0'.to_int()) * 10 + (m2.to_int() - '0'.to_int())
  let day = (d1.to_int() - '0'.to_int()) * 10 + (d2.to_int() - '0'.to_int())
  if !is_valid_calendar_date(year, month, day) {
    raise make_error(
      stage,
      OutOfRange,
      offset,
      path,
      "invalid calendar DATE (\{year}-\{month}-\{day})",
    )
  }
  (year, month, day)
}

///|
fn write_pad2(sb : StringBuilder, n : Int32) -> Unit {
  if n < 10 {
    sb.write_char('0')
  }
  sb.write_string(n.to_string())
}

///|
/// Format `(year, month, day)` into canonical ISO 8601 `"YYYY-MM-DD"`.
pub fn format_asn1_date(year : Int64, month : Int32, day : Int32) -> String {
  let sb = StringBuilder()
  let mut abs_y = year
  if year < 0L {
    sb.write_char('-')
    abs_y = 0L - year
  }
  let ys = abs_y.to_string()
  for _i = ys.length(); _i < 4; _i = _i + 1 {
    sb.write_char('0')
  }
  sb.write_string(ys)
  sb.write_char('-')
  write_pad2(sb, month)
  sb.write_char('-')
  write_pad2(sb, day)
  sb.to_string()
}

///|
/// Parse an ISO 8601 `TIME-OF-DAY` string (`"HH:MM:SS"`) into `(hours, minutes, seconds)`
/// for ITU-T X.691 §31.3.2 `TIME-OF-DAY-ENCODING`.
pub fn parse_asn1_time_of_day(
  s : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> (Int32, Int32, Int32) raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.length() != 8 || chars[2] != ':' || chars[5] != ':' {
    raise make_error(
      stage,
      SyntaxError,
      offset,
      path,
      "invalid TIME-OF-DAY '\{s}', expected HH:MM:SS",
    )
  }
  if !is_ascii_digit(chars[0]) ||
    !is_ascii_digit(chars[1]) ||
    !is_ascii_digit(chars[3]) ||
    !is_ascii_digit(chars[4]) ||
    !is_ascii_digit(chars[6]) ||
    !is_ascii_digit(chars[7]) {
    raise make_error(
      stage,
      SyntaxError,
      offset,
      path,
      "non-digit in TIME-OF-DAY '\{s}'",
    )
  }
  let hh = (chars[0].to_int() - '0'.to_int()) * 10 +
    (chars[1].to_int() - '0'.to_int())
  let mm = (chars[3].to_int() - '0'.to_int()) * 10 +
    (chars[4].to_int() - '0'.to_int())
  let ss = (chars[6].to_int() - '0'.to_int()) * 10 +
    (chars[7].to_int() - '0'.to_int())
  if hh < 0 ||
    hh > 24 ||
    mm < 0 ||
    mm > 59 ||
    ss < 0 ||
    ss > 60 ||
    (hh == 24 && (mm != 0 || ss != 0)) {
    raise make_error(
      stage,
      OutOfRange,
      offset,
      path,
      "TIME-OF-DAY (\{hh}:\{mm}:\{ss}) out of range",
    )
  }
  (hh, mm, ss)
}

///|
/// Format `(hours, minutes, seconds)` into canonical ISO 8601 `"HH:MM:SS"`.
pub fn format_asn1_time_of_day(hh : Int32, mm : Int32, ss : Int32) -> String {
  let sb = StringBuilder()
  write_pad2(sb, hh)
  sb.write_char(':')
  write_pad2(sb, mm)
  sb.write_char(':')
  write_pad2(sb, ss)
  sb.to_string()
}

///|
/// Parse an ISO 8601 `DATE-TIME` string (`"YYYY-MM-DDTHH:MM:SS"` or `"YYYY-MM-DD HH:MM:SS"`).
pub fn parse_asn1_date_time(
  s : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> ((Int64, Int32, Int32), (Int32, Int32, Int32)) raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let mut sep = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == 'T' || chars[i] == 't' || chars[i] == ' ' {
      sep = i
      break
    }
  }
  if sep <= 0 || sep + 1 >= chars.length() {
    raise make_error(
      stage,
      SyntaxError,
      offset,
      path,
      "invalid DATE-TIME '\{s}', expected YYYY-MM-DDTHH:MM:SS",
    )
  }
  let d_sb = StringBuilder()
  for i = 0; i < sep; i = i + 1 {
    d_sb.write_char(chars[i])
  }
  let t_sb = StringBuilder()
  for i = sep + 1; i < chars.length(); i = i + 1 {
    t_sb.write_char(chars[i])
  }
  let d = parse_asn1_date(d_sb.to_string(), stage, offset, path)
  let t = parse_asn1_time_of_day(t_sb.to_string(), stage, offset, path)
  (d, t)
}

///|
/// Normalize a named-bit `BIT STRING` bit buffer by stripping trailing `0` bits down to
/// `min_len` (or padding trailing `0` bits up to `min_len`) per ITU-T X.691 §16.2–§16.3.
pub fn normalize_named_bitstring(
  data : Array[Byte],
  bit_len : Int32,
  sc : SizeConstraint,
) -> (Array[Byte], Int32) {
  let min_len = match sc {
    Unbounded => 0
    SemiConstrained(min, _) => min
    Bounded(min, _, _) => min
  }
  let mut eff_len = bit_len
  while eff_len > min_len {
    let idx = eff_len - 1
    let byte_idx = idx / 8
    let shift = 7 - idx % 8
    let is_one = if byte_idx < data.length() {
      ((data[byte_idx].to_int() >> shift) & 1) == 1
    } else {
      false
    }
    if is_one {
      break
    }
    eff_len = eff_len - 1
  }
  if eff_len < min_len {
    eff_len = min_len
  }
  let needed = (eff_len + 7) / 8
  let out : Array[Byte] = []
  for i = 0; i < needed; i = i + 1 {
    let mut b = if i < data.length() { data[i].to_int() } else { 0 }
    if i == needed - 1 && eff_len % 8 != 0 {
      let rem = eff_len % 8
      let mask = (0xFF << (8 - rem)) & 0xFF
      b = b & mask
    }
    out.push(b.to_byte())
  }
  (out, eff_len)
}

///|
fn parse_fixed_digits(
  chars : Array[Char],
  start : Int32,
  count : Int32,
) -> Int32? {
  if start + count > chars.length() {
    return None
  }
  let mut acc = 0
  for i = 0; i < count; i = i + 1 {
    let c = chars[start + i]
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
/// Validate ITU-T X.680 §46 & X.690 §11.7 `GeneralizedTime` syntax, calendar date,
/// timezone suffix, and `CANONICAL-PER` UTC `'Z'` / fractional-second rules.
pub fn validate_generalized_time(
  s : String,
  canonical : Bool,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Unit raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let n = chars.length()
  if n < 10 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "GeneralizedTime '\{s}' must begin with YYYYMMDDHH",
    )
  }
  let year = match parse_fixed_digits(chars, 0, 4) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime '\{s}' has invalid 4-digit year",
      )
  }
  let month = match parse_fixed_digits(chars, 4, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime '\{s}' has invalid 2-digit month",
      )
  }
  let day = match parse_fixed_digits(chars, 6, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime '\{s}' has invalid 2-digit day",
      )
  }
  if !is_valid_calendar_date(year.to_int64(), month, day) {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "GeneralizedTime '\{s}' contains invalid calendar date",
    )
  }
  let hour = match parse_fixed_digits(chars, 8, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime '\{s}' has invalid 2-digit hour",
      )
  }
  if hour > 23 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "GeneralizedTime hour \{hour} outside 00..23",
    )
  }
  let mut idx = 10
  let mut has_min = false
  let mut has_sec = false
  if idx + 2 <= n &&
    chars[idx] >= '0' &&
    chars[idx] <= '9' &&
    chars[idx + 1] >= '0' &&
    chars[idx + 1] <= '9' {
    let mm = parse_fixed_digits(chars, idx, 2).unwrap()
    if mm > 59 {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime minute \{mm} outside 00..59",
      )
    }
    has_min = true
    idx = idx + 2
    if idx + 2 <= n &&
      chars[idx] >= '0' &&
      chars[idx] <= '9' &&
      chars[idx + 1] >= '0' &&
      chars[idx + 1] <= '9' {
      let ss = parse_fixed_digits(chars, idx, 2).unwrap()
      if ss > 60 {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "GeneralizedTime second \{ss} outside 00..60",
        )
      }
      has_sec = true
      idx = idx + 2
    }
  }
  if canonical && (!has_min || !has_sec) {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "CANONICAL-PER GeneralizedTime must include MM and SS fields",
    )
  }
  // Optional fractional time unit
  if idx < n && (chars[idx] == '.' || chars[idx] == ',') {
    let sep = chars[idx]
    if canonical && sep != '.' {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "CANONICAL-PER GeneralizedTime must use '.' decimal point",
      )
    }
    idx = idx + 1
    let frac_start = idx
    while idx < n && chars[idx] >= '0' && chars[idx] <= '9' {
      idx = idx + 1
    }
    if idx == frac_start {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime decimal point requires at least one fractional digit",
      )
    }
    if canonical && chars[idx - 1] == '0' {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "CANONICAL-PER GeneralizedTime cannot have trailing '0' in fractional seconds",
      )
    }
  }
  // Timezone suffix: empty (Basic only), 'Z', or ('+'|'-')HH[MM] (Basic only)
  if idx == n {
    if canonical {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "CANONICAL-PER GeneralizedTime must terminate with 'Z'",
      )
    }
    return
  }
  if chars[idx] == 'Z' {
    if idx + 1 != n {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "unexpected trailing characters after 'Z' in GeneralizedTime",
      )
    }
    return
  }
  if chars[idx] == '+' || chars[idx] == '-' {
    if canonical {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "CANONICAL-PER GeneralizedTime must use UTC 'Z' rather than local offset",
      )
    }
    idx = idx + 1
    let tz_h = match parse_fixed_digits(chars, idx, 2) {
      Some(v) => v
      None =>
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "invalid timezone offset hour in GeneralizedTime",
        )
    }
    if tz_h > 23 {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "GeneralizedTime timezone hour \{tz_h} outside 00..23",
      )
    }
    idx = idx + 2
    if idx < n {
      let tz_m = match parse_fixed_digits(chars, idx, 2) {
        Some(v) => v
        None =>
          raise make_error(
            stage,
            InvalidConstraint,
            offset,
            path,
            "invalid timezone offset minute in GeneralizedTime",
          )
      }
      if tz_m > 59 {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "GeneralizedTime timezone minute \{tz_m} outside 00..59",
        )
      }
      idx = idx + 2
    }
    if idx != n {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "unexpected trailing characters in GeneralizedTime '\{s}'",
      )
    }
    return
  }
  raise make_error(
    stage,
    InvalidConstraint,
    offset,
    path,
    "malformed GeneralizedTime '\{s}'",
  )
}

///|
/// Validate ITU-T X.680 §47 & X.690 §11.8 `UTCTime` syntax (`YYMMDDHHMM[SS](Z|±HHMM)`).
pub fn validate_utc_time(
  s : String,
  canonical : Bool,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Unit raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let n = chars.length()
  if n < 11 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "UTCTime '\{s}' must contain YYMMDDHHMM[SS] and timezone suffix",
    )
  }
  let yy = match parse_fixed_digits(chars, 0, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "UTCTime '\{s}' has invalid 2-digit year",
      )
  }
  let month = match parse_fixed_digits(chars, 2, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "UTCTime '\{s}' has invalid 2-digit month",
      )
  }
  let day = match parse_fixed_digits(chars, 4, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "UTCTime '\{s}' has invalid 2-digit day",
      )
  }
  if !is_valid_calendar_date(2000L + yy.to_int64(), month, day) {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "UTCTime '\{s}' contains invalid calendar date",
    )
  }
  let hh = match parse_fixed_digits(chars, 6, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "UTCTime '\{s}' has invalid 2-digit hour",
      )
  }
  let mm = match parse_fixed_digits(chars, 8, 2) {
    Some(v) => v
    None =>
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "UTCTime '\{s}' has invalid 2-digit minute",
      )
  }
  if hh > 23 || mm > 59 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "UTCTime clock \{hh}:\{mm} out of range",
    )
  }
  let mut idx = 10
  let mut has_sec = false
  if idx + 2 <= n &&
    chars[idx] >= '0' &&
    chars[idx] <= '9' &&
    chars[idx + 1] >= '0' &&
    chars[idx + 1] <= '9' {
    let ss = parse_fixed_digits(chars, idx, 2).unwrap()
    if ss > 59 {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "UTCTime second \{ss} outside 00..59",
      )
    }
    has_sec = true
    idx = idx + 2
  }
  if canonical && !has_sec {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "CANONICAL-PER UTCTime must include 2-digit seconds",
    )
  }
  if idx >= n {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "UTCTime '\{s}' requires explicit 'Z' or '±HHMM' timezone",
    )
  }
  if chars[idx] == 'Z' {
    if idx + 1 != n {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "unexpected trailing characters after 'Z' in UTCTime",
      )
    }
    return
  }
  if chars[idx] == '+' || chars[idx] == '-' {
    if canonical {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "CANONICAL-PER UTCTime must terminate with 'Z'",
      )
    }
    idx = idx + 1
    let tzh = match parse_fixed_digits(chars, idx, 2) {
      Some(v) => v
      None =>
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "UTCTime offset requires 4 digits HHMM",
        )
    }
    let tzm = match parse_fixed_digits(chars, idx + 2, 2) {
      Some(v) => v
      None =>
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "UTCTime offset requires 4 digits HHMM",
        )
    }
    if tzh > 23 || tzm > 59 || idx + 4 != n {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "invalid UTCTime timezone offset in '\{s}'",
      )
    }
    return
  }
  raise make_error(
    stage,
    InvalidConstraint,
    offset,
    path,
    "malformed UTCTime '\{s}'",
  )
}

///|
/// Validate ITU-T X.680 §38 / ISO 8601 `DURATION` string (`P[nY][nM][nD][T[nH][nM][nS]]` or `PnW`).
pub fn validate_duration_syntax(
  s : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Unit raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let n = chars.length()
  let mut idx = 0
  if idx < n && (chars[idx] == '+' || chars[idx] == '-') {
    idx = idx + 1
  }
  if idx >= n || chars[idx] != 'P' {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "DURATION '\{s}' must start with 'P'",
    )
  }
  idx = idx + 1
  if idx >= n {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "DURATION '\{s}' must specify at least one unit after 'P'",
    )
  }
  let mut in_time = false
  let mut last_rank = 0
  let mut units = 0
  let mut saw_fraction = false
  let mut saw_week = false
  let mut time_units = 0

  while idx < n {
    if chars[idx] == 'T' {
      if in_time || saw_week || saw_fraction {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "invalid 'T' placement in DURATION '\{s}'",
        )
      }
      in_time = true
      last_rank = 0
      idx = idx + 1
      if idx >= n {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "DURATION '\{s}' cannot end immediately after 'T'",
        )
      }
      continue
    }
    if saw_fraction || saw_week {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "DURATION fractional or week component must be final in '\{s}'",
      )
    }
    let d_start = idx
    while idx < n && chars[idx] >= '0' && chars[idx] <= '9' {
      idx = idx + 1
    }
    if idx == d_start {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "expected integer digits before unit designator in DURATION '\{s}'",
      )
    }
    if idx < n && (chars[idx] == '.' || chars[idx] == ',') {
      idx = idx + 1
      let f_start = idx
      while idx < n && chars[idx] >= '0' && chars[idx] <= '9' {
        idx = idx + 1
      }
      if idx == f_start {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "expected fractional digits in DURATION '\{s}'",
        )
      }
      saw_fraction = true
    }
    if idx >= n {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "missing unit designator at end of DURATION '\{s}'",
      )
    }
    let desig = chars[idx]
    idx = idx + 1
    if !in_time {
      if desig == 'W' {
        if units > 0 {
          raise make_error(
            stage,
            InvalidConstraint,
            offset,
            path,
            "DURATION 'W' cannot combine with Y/M/D units in '\{s}'",
          )
        }
        saw_week = true
      } else {
        let rank = if desig == 'Y' {
          1
        } else if desig == 'M' {
          2
        } else if desig == 'D' {
          3
        } else {
          0
        }
        if rank == 0 || rank <= last_rank {
          raise make_error(
            stage,
            InvalidConstraint,
            offset,
            path,
            "invalid or out-of-order date unit '\{desig}' in DURATION '\{s}'",
          )
        }
        last_rank = rank
      }
    } else {
      let rank = if desig == 'H' {
        1
      } else if desig == 'M' {
        2
      } else if desig == 'S' {
        3
      } else {
        0
      }
      if rank == 0 || rank <= last_rank {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "invalid or out-of-order time unit '\{desig}' in DURATION '\{s}'",
        )
      }
      last_rank = rank
      time_units = time_units + 1
    }
    units = units + 1
  }
  if units == 0 || (in_time && time_units == 0) {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "empty DURATION '\{s}'",
    )
  }
}

///|
/// Validate ITU-T X.680 §38 / ISO 8601 `TIME` string after space removal.
pub fn validate_time_syntax(
  s : String,
  stage : PerErrorStage,
  offset : Int32,
  path : String,
) -> Unit raise {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let n = chars.length()
  if n < 2 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "TIME '\{s}' is too short for an ISO 8601 representation",
    )
  }
  if chars[0] == 'P' ||
    (n >= 2 && (chars[0] == '+' || chars[0] == '-') && chars[1] == 'P') {
    validate_duration_syntax(s, stage, offset, path)
    return
  }
  let mut digits = 0
  for i = 0; i < n; i = i + 1 {
    let c = chars[i]
    if c >= '0' && c <= '9' {
      digits = digits + 1
    } else if c == '-' ||
      c == ':' ||
      c == 'T' ||
      c == 'Z' ||
      c == '+' ||
      c == '.' ||
      c == ',' ||
      c == '/' ||
      c == 'W' {
      if i + 1 < n &&
        (c == ':' || c == '.' || c == ',' || c == 'T' || c == 'Z' || c == '/') &&
        chars[i + 1] == c {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "repeated separator '\{c}' in TIME '\{s}'",
        )
      }
    } else {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "illegal non-ISO-8601 character '\{c}' in TIME '\{s}'",
      )
    }
  }
  if digits < 2 {
    raise make_error(
      stage,
      InvalidConstraint,
      offset,
      path,
      "TIME '\{s}' lacks numeric ISO 8601 fields",
    )
  }
  // If formatted as HH:MM... clock time, verify hour/minute/second bounds
  if n >= 5 && chars[2] == ':' {
    let hh = match parse_fixed_digits(chars, 0, 2) {
      Some(v) => v
      None =>
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "invalid hour in TIME '\{s}'",
        )
    }
    let mm = match parse_fixed_digits(chars, 3, 2) {
      Some(v) => v
      None =>
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "invalid minute in TIME '\{s}'",
        )
    }
    if hh > 24 || mm > 59 || (hh == 24 && mm != 0) {
      raise make_error(
        stage,
        InvalidConstraint,
        offset,
        path,
        "clock out of range in TIME '\{s}'",
      )
    }
    if n >= 8 && chars[5] == ':' {
      let ss = match parse_fixed_digits(chars, 6, 2) {
        Some(v) => v
        None =>
          raise make_error(
            stage,
            InvalidConstraint,
            offset,
            path,
            "invalid second in TIME '\{s}'",
          )
      }
      if ss > 60 || (hh == 24 && ss != 0) {
        raise make_error(
          stage,
          InvalidConstraint,
          offset,
          path,
          "second out of range in TIME '\{s}'",
        )
      }
    }
  }
}
