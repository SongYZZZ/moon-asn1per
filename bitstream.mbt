///|
/// MSB-first checked bit writer with resource budget enforcement and
/// bit-offset tracking.
pub struct BitWriter {
  bytes : Array[Byte]
  mut bit_len : Int32
  max_bits : Int32
}

///|
/// Create a new `BitWriter` bounded by `budget.max_bits`.
pub fn BitWriter::new(budget : CodecBudget) -> BitWriter {
  { bytes: [], bit_len: 0, max_bits: budget.max_bits, }
}

///|
/// Total number of bits written so far.
pub fn BitWriter::bit_length(self : BitWriter) -> Int32 {
  self.bit_len
}

///|
/// Current bit offset within the current octet (`0..7`).
pub fn BitWriter::bit_in_octet(self : BitWriter) -> Int32 {
  self.bit_len % 8
}

///|
/// Ensure writing `count` additional bits will not exceed `max_bits`.
fn BitWriter::ensure_capacity(
  self : BitWriter,
  count : Int32,
  path : String,
) -> Unit raise {
  if count < 0 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.bit_len,
      path,
      "negative bit count \{count}",
    )
  }
  if count > self.max_bits - self.bit_len {
    raise make_error(
      Budget,
      BudgetExceeded,
      self.bit_len,
      path,
      "write of \{count} bits exceeds max_bits budget (\{self.max_bits})",
    )
  }
}

///|
/// Write a single bit (`true` = 1, `false` = 0) in MSB-first order.
pub fn BitWriter::write_bit(
  self : BitWriter,
  bit : Bool,
  path~ : String = "",
) -> Unit raise {
  self.ensure_capacity(1, path)
  let bit_idx = self.bit_len % 8
  if bit_idx == 0 {
    self.bytes.push(b'\x00')
  }
  if bit {
    let last_idx = self.bytes.length() - 1
    let shift = 7 - bit_idx
    let mask = 1 << shift
    let cur = self.bytes[last_idx].to_int()
    self.bytes[last_idx] = (cur | mask).to_byte()
  }
  self.bit_len = self.bit_len + 1
}

///|
/// Write the lowest `count` (`0..64`) bits of `value` in MSB-first order.
pub fn BitWriter::write_bits_u64(
  self : BitWriter,
  value : UInt64,
  count : Int32,
  path~ : String = "",
) -> Unit raise {
  if count < 0 || count > 64 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.bit_len,
      path,
      "bit width \{count} out of 0..64 range",
    )
  }
  if count == 0 {
    return
  }
  self.ensure_capacity(count, path)
  for i = count - 1; i >= 0; i = i - 1 {
    let bit = ((value >> i) & 1UL) == 1UL
    self.write_bit(bit, path~)
  }
}

///|
/// Write the lowest `count` (`0..31`) bits of non-negative `value` in MSB-first order.
pub fn BitWriter::write_bits_int(
  self : BitWriter,
  value : Int32,
  count : Int32,
  path~ : String = "",
) -> Unit raise {
  if count < 0 || count > 31 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.bit_len,
      path,
      "int bit width \{count} out of 0..31 range",
    )
  }
  if count == 0 {
    return
  }
  self.write_bits_u64(value.to_int64().reinterpret_as_uint64(), count, path~)
}

///|
/// Write a single byte (8 bits) in MSB-first order (fast path when octet-aligned).
pub fn BitWriter::write_byte(
  self : BitWriter,
  b : Byte,
  path~ : String = "",
) -> Unit raise {
  self.ensure_capacity(8, path)
  if self.bit_len % 8 == 0 {
    self.bytes.push(b)
    self.bit_len = self.bit_len + 8
  } else {
    self.write_bits_int(b.to_int(), 8, path~)
  }
}

///|
/// Write an array of bytes sequentially.
pub fn BitWriter::write_bytes(
  self : BitWriter,
  data : Array[Byte],
  path~ : String = "",
) -> Unit raise {
  let n = data.length()
  if n == 0 {
    return
  }
  if n > (self.max_bits - self.bit_len) / 8 {
    raise make_error(
      Budget,
      BudgetExceeded,
      self.bit_len,
      path,
      "write of \{n} bytes exceeds max_bits budget (\{self.max_bits})",
    )
  }
  if self.bit_len % 8 == 0 {
    for i = 0; i < n; i = i + 1 {
      self.bytes.push(data[i])
    }
    self.bit_len = self.bit_len + n * 8
  } else {
    for i = 0; i < n; i = i + 1 {
      self.write_bits_int(data[i].to_int(), 8, path~)
    }
  }
}

///|
/// Write `bit_count` bits from a byte array (`bits` packed MSB-first).
pub fn BitWriter::write_bit_bytes(
  self : BitWriter,
  data : Array[Byte],
  bit_count : Int32,
  path~ : String = "",
) -> Unit raise {
  if bit_count < 0 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.bit_len,
      path,
      "negative bit_count \{bit_count}",
    )
  }
  let needed_bytes = (bit_count + 7) / 8
  if data.length() < needed_bytes {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.bit_len,
      path,
      "bitstring backing array too short: have \{data.length()} bytes, need \{needed_bytes}",
    )
  }
  self.ensure_capacity(bit_count, path)
  let full_bytes = bit_count / 8
  let rem_bits = bit_count % 8
  if self.bit_len % 8 == 0 {
    for i = 0; i < full_bytes; i = i + 1 {
      self.bytes.push(data[i])
    }
    self.bit_len = self.bit_len + full_bytes * 8
  } else {
    for i = 0; i < full_bytes; i = i + 1 {
      self.write_bits_int(data[i].to_int(), 8, path~)
    }
  }
  if rem_bits > 0 {
    let last_byte = data[full_bytes].to_int()
    for j = 0; j < rem_bits; j = j + 1 {
      let shift = 7 - j
      let bit = ((last_byte >> shift) & 1) == 1
      self.write_bit(bit, path~)
    }
  }
}

///|
/// Pad with zero bits up to the next octet boundary (0..7 bits).
/// Returns the number of padding bits written.
pub fn BitWriter::align_to_octet(
  self : BitWriter,
  path~ : String = "",
) -> Int32 raise {
  let rem = self.bit_len % 8
  if rem == 0 {
    return 0
  }
  let pad = 8 - rem
  self.ensure_capacity(pad, path)
  self.bit_len = self.bit_len + pad
  pad
}

///|
/// Finalize the bit writer into an octet-aligned byte array.
/// Per X.691 §11.1, a 0-bit complete encoding produces a single 0x00 octet.
pub fn BitWriter::to_bytes(self : BitWriter) -> Array[Byte] {
  if self.bytes.length() == 0 {
    return [b'\x00']
  }
  let out : Array[Byte] = []
  for i = 0; i < self.bytes.length(); i = i + 1 {
    out.push(self.bytes[i])
  }
  out
}

///|
/// Finalize the bit writer into exact written bytes (empty array if 0 bits written).
pub fn BitWriter::to_raw_bytes(self : BitWriter) -> Array[Byte] {
  let out : Array[Byte] = []
  for i = 0; i < self.bytes.length(); i = i + 1 {
    out.push(self.bytes[i])
  }
  out
}

///|
/// MSB-first checked bit reader with resource budget and trailing-bit verification.
pub struct BitReader {
  bytes : Array[Byte]
  total_bits : Int32
  mut pos : Int32
}

///|
/// Create a `BitReader` over `data`, verifying total bits do not exceed `budget.max_bits`.
pub fn BitReader::new(
  data : Array[Byte],
  budget : CodecBudget,
) -> BitReader raise {
  validate_budget(budget)
  let byte_len = data.length()
  if byte_len > budget.max_bits / 8 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      "",
      "input length \{byte_len} bytes exceeds max_bits budget (\{budget.max_bits})",
    )
  }
  { bytes: data, total_bits: byte_len * 8, pos: 0, }
}

///|
/// Current read cursor bit offset.
pub fn BitReader::bit_offset(self : BitReader) -> Int32 {
  self.pos
}

///|
/// Remaining unread bits in the buffer.
pub fn BitReader::remaining_bits(self : BitReader) -> Int32 {
  self.total_bits - self.pos
}

///|
/// Check that at least `count` bits remain to be read.
fn BitReader::ensure_available(
  self : BitReader,
  count : Int32,
  path : String,
) -> Unit raise {
  if count < 0 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.pos,
      path,
      "negative read count \{count}",
    )
  }
  if count > self.total_bits - self.pos {
    raise make_error(
      Decode,
      UnexpectedEof,
      self.pos,
      path,
      "need \{count} bits, but only \{self.total_bits - self.pos} bits remain",
    )
  }
}

///|
/// Read a single bit in MSB-first order.
pub fn BitReader::read_bit(self : BitReader, path~ : String = "") -> Bool raise {
  self.ensure_available(1, path)
  let byte_idx = self.pos / 8
  let bit_idx = self.pos % 8
  let shift = 7 - bit_idx
  let bit = ((self.bytes[byte_idx].to_int() >> shift) & 1) == 1
  self.pos = self.pos + 1
  bit
}

///|
/// Read `count` (`0..64`) bits as an unsigned 64-bit integer (MSB-first).
pub fn BitReader::read_bits_u64(
  self : BitReader,
  count : Int32,
  path~ : String = "",
) -> UInt64 raise {
  if count < 0 || count > 64 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.pos,
      path,
      "read bit width \{count} out of 0..64 range",
    )
  }
  if count == 0 {
    return 0UL
  }
  self.ensure_available(count, path)
  let mut acc = 0UL
  for _i = 0; _i < count; _i = _i + 1 {
    let b = self.read_bit(path~)
    acc = (acc << 1) | (if b { 1UL } else { 0UL })
  }
  acc
}

///|
/// Read `count` (`0..31`) bits as a non-negative `Int` (MSB-first).
pub fn BitReader::read_bits_int(
  self : BitReader,
  count : Int32,
  path~ : String = "",
) -> Int32 raise {
  if count < 0 || count > 31 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.pos,
      path,
      "read int bit width \{count} out of 0..31 range",
    )
  }
  if count == 0 {
    return 0
  }
  self.read_bits_u64(count, path~).to_int()
}

///|
/// Read one octet (8 bits).
pub fn BitReader::read_byte(
  self : BitReader,
  path~ : String = "",
) -> Byte raise {
  self.ensure_available(8, path)
  if self.pos % 8 == 0 {
    let b = self.bytes[self.pos / 8]
    self.pos = self.pos + 8
    b
  } else {
    self.read_bits_int(8, path~).to_byte()
  }
}

///|
/// Read `count` octets into a new byte array.
pub fn BitReader::read_bytes(
  self : BitReader,
  count : Int32,
  path~ : String = "",
) -> Array[Byte] raise {
  if count < 0 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.pos,
      path,
      "negative byte read count \{count}",
    )
  }
  if count > (self.total_bits - self.pos) / 8 {
    raise make_error(
      Decode,
      UnexpectedEof,
      self.pos,
      path,
      "need \{count} bytes, but only \{(self.total_bits - self.pos) / 8} bytes remain",
    )
  }
  let out : Array[Byte] = []
  if self.pos % 8 == 0 {
    let start = self.pos / 8
    for i = 0; i < count; i = i + 1 {
      out.push(self.bytes[start + i])
    }
    self.pos = self.pos + count * 8
  } else {
    for _i = 0; _i < count; _i = _i + 1 {
      out.push(self.read_bits_int(8, path~).to_byte())
    }
  }
  out
}

///|
/// Read `bit_count` bits into a packed MSB-first byte array (trailing unused bits zeroed).
pub fn BitReader::read_bit_bytes(
  self : BitReader,
  bit_count : Int32,
  path~ : String = "",
) -> Array[Byte] raise {
  if bit_count < 0 {
    raise make_error(
      Bitstream,
      InvalidConstraint,
      self.pos,
      path,
      "negative bit_count \{bit_count}",
    )
  }
  self.ensure_available(bit_count, path)
  let full_bytes = bit_count / 8
  let rem_bits = bit_count % 8
  let out = self.read_bytes(full_bytes, path~)
  if rem_bits > 0 {
    let mut last = 0
    for j = 0; j < rem_bits; j = j + 1 {
      if self.read_bit(path~) {
        last = last | (1 << (7 - j))
      }
    }
    out.push(last.to_byte())
  }
  out
}

///|
/// Skip to the next octet boundary (0..7 bits).
/// When `strict_zero` is true, verifies every skipped padding bit is 0.
pub fn BitReader::align_to_octet(
  self : BitReader,
  strict_zero : Bool,
  path~ : String = "",
) -> Int32 raise {
  let rem = self.pos % 8
  if rem == 0 {
    return 0
  }
  let pad = 8 - rem
  self.ensure_available(pad, path)
  for _i = 0; _i < pad; _i = _i + 1 {
    let bit = self.read_bit(path~)
    if strict_zero && bit {
      raise make_error(
        Decode,
        NonZeroTrailingBits,
        self.pos - 1,
        path,
        "non-zero alignment padding bit encountered",
      )
    }
  }
  pad
}

///|
/// Verify end-of-message padding per X.691 §11.1.
/// When `strict_zero` is true:
/// - If 0 bits were consumed, expects exactly 1 zero octet (0x00).
/// - Otherwise, any remaining bits in the final octet must be 0 and no extra bytes may follow.
pub fn BitReader::verify_trailing_bits(
  self : BitReader,
  strict_zero : Bool,
  path~ : String = "",
) -> Unit raise {
  if !strict_zero {
    return
  }
  if self.pos == 0 {
    if self.bytes.length() == 1 && self.bytes[0] == b'\x00' {
      self.pos = 8
      return
    }
    if self.bytes.length() == 0 {
      return
    }
    raise make_error(
      Decode,
      NonZeroTrailingBits,
      0,
      path,
      "0-bit PER message must be encoded as a single 0x00 octet",
    )
  }
  let rem = self.pos % 8
  if rem != 0 {
    let _ = self.align_to_octet(true, path~)
  }
  if self.pos != self.total_bits {
    raise make_error(
      Decode,
      NonZeroTrailingBits,
      self.pos,
      path,
      "unexpected trailing data: \{(self.total_bits - self.pos) / 8} unconsumed byte(s)",
    )
  }
}

///|
/// Encode a byte array as lowercase hexadecimal ASCII.
pub fn bytes_to_hex(data : Array[Byte]) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < data.length(); i = i + 1 {
    let v = data[i].to_int()
    let hi = (v >> 4) & 0xF
    let lo = v & 0xF
    sb.write_char(digits[hi].to_int().to_char().unwrap())
    sb.write_char(digits[lo].to_int().to_char().unwrap())
  }
  sb.to_string()
}

///|
/// Parse a hexadecimal string (ignoring ASCII spaces/tabs/newlines) into bytes.
pub fn hex_to_bytes(hex : String) -> Result[Array[Byte], PerError] {
  Ok(hex_to_bytes_inner(hex)) catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn hex_nibble(ch : Char, offset : Int32) -> Int32 raise {
  let code = ch.to_int()
  if code >= '0'.to_int() && code <= '9'.to_int() {
    code - '0'.to_int()
  } else if code >= 'a'.to_int() && code <= 'f'.to_int() {
    10 + code - 'a'.to_int()
  } else if code >= 'A'.to_int() && code <= 'F'.to_int() {
    10 + code - 'A'.to_int()
  } else {
    raise make_error(
      Bitstream,
      InvalidHex,
      offset,
      "",
      "invalid hexadecimal character '\{ch}'",
    )
  }
}

///|
fn hex_to_bytes_inner(hex : String) -> Array[Byte] raise {
  let nibbles : Array[Int32] = []
  let mut idx = 0
  for ch in hex {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' || ch == '_' {
      idx = idx + 1
      continue
    }
    nibbles.push(hex_nibble(ch, idx))
    idx = idx + 1
  }
  if nibbles.length() % 2 != 0 {
    raise make_error(
      Bitstream,
      InvalidHex,
      idx,
      "",
      "hexadecimal string must contain an even number of hex digits",
    )
  }
  let out : Array[Byte] = []
  for i = 0; i < nibbles.length(); i = i + 2 {
    let b = (nibbles[i] << 4) | nibbles[i + 1]
    out.push(b.to_byte())
  }
  out
}
