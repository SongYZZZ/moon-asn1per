///|
test "BitWriter and BitReader MSB-first roundtrip across unaligned widths" {
  let budget = CodecBudget::default()
  let w = BitWriter::new(budget)
  try {
    w.write_bit(true)
    w.write_bits_int(5, 3) // 101 -> 1101
    w.write_bits_int(0x2A, 6) // 101010 -> 11011010 10...
    w.write_bits_u64(0x123456UL, 21)
    assert_true(w.bit_length() == 31, msg="expected 31 bits")
    let bytes = w.to_bytes()
    assert_true(bytes.length() == 4, msg="expected 4 bytes")
    let r = BitReader::new(bytes, budget)
    assert_true(r.read_bit(), msg="first bit true")
    assert_true(r.read_bits_int(3) == 5, msg="3-bit value 5")
    assert_true(r.read_bits_int(6) == 0x2A, msg="6-bit value 0x2A")
    assert_true(r.read_bits_u64(21) == 0x123456UL, msg="21-bit value")
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="unexpected bitstream error")
  }
}

///|
test "BitWriter 0-bit message produces single 0x00 octet" {
  let budget = CodecBudget::default()
  let w = BitWriter::new(budget)
  let bytes = w.to_bytes()
  inspect(bytes_to_hex(bytes), content="00")
  try {
    let r = BitReader::new(bytes, budget)
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="expected valid 0-bit message")
  }
}

///|
test "BitReader rejects non-zero trailing padding bits when strict" {
  let budget = CodecBudget::default()
  let mut rejected = false
  try {
    let r = BitReader::new([b'\x81'], budget)
    let b = r.read_bit()
    assert_true(b, msg="msb bit is 1")
    r.verify_trailing_bits(true)
  } catch {
    _ => rejected = true
  }
  assert_true(rejected, msg="expected non-zero trailing bits rejection")
}

///|
test "BitReader rejects unconsumed trailing bytes when strict" {
  let budget = CodecBudget::default()
  let mut rejected = false
  try {
    let r = BitReader::new([b'\x80', b'\x00'], budget)
    let _ = r.read_bit()
    r.verify_trailing_bits(true)
  } catch {
    _ => rejected = true
  }
  assert_true(rejected, msg="expected trailing byte rejection")
}

///|
test "BitWriter enforces max_bits budget" {
  let budget = CodecBudget::default().with_max_bits(8)
  let w = BitWriter::new(budget)
  let mut rejected = false
  try {
    w.write_bits_int(0xFF, 8)
    w.write_bit(true)
  } catch {
    _ => rejected = true
  }
  assert_true(rejected, msg="expected budget exceeded")
}

///|
test "hex_to_bytes and bytes_to_hex roundtrip and error handling" {
  match hex_to_bytes("DE AD be ef 01") {
    Ok(bytes) => inspect(bytes_to_hex(bytes), content="deadbeef01")
    Err(e) => assert_true(false, msg=e.to_display())
  }
  match hex_to_bytes("ABC") {
    Ok(_) => assert_true(false, msg="expected odd hex length error")
    Err(e) => inspect(e.kind().to_string(), content="InvalidHex")
  }
  match hex_to_bytes("ZZ") {
    Ok(_) => assert_true(false, msg="expected invalid hex char error")
    Err(e) => inspect(e.kind().to_string(), content="InvalidHex")
  }
}

///|
test "BitWriter and BitReader bit_bytes unaligned copy" {
  let budget = CodecBudget::default()
  let w = BitWriter::new(budget)
  try {
    w.write_bits_int(0b101, 3)
    // 11 bits: 11001010 101(00000) -> 0xCA, 0xA0
    w.write_bit_bytes([b'\xCA', b'\xA0'], 11)
    assert_true(w.bit_length() == 14, msg="total 14 bits")
    let bytes = w.to_bytes()
    let r = BitReader::new(bytes, budget)
    assert_true(r.read_bits_int(3) == 5, msg="prefix 3 bits")
    let out = r.read_bit_bytes(11)
    inspect(bytes_to_hex(out), content="caa0")
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="unexpected error")
  }
}
