///|
test "u64_bit_length edge values" {
  assert_true(u64_bit_length(0UL) == 0, msg="0 -> 0 bits")
  assert_true(u64_bit_length(1UL) == 1, msg="1 -> 1 bit")
  assert_true(u64_bit_length(254UL) == 8, msg="254 -> 8 bits")
  assert_true(u64_bit_length(255UL) == 8, msg="255 -> 8 bits")
  assert_true(u64_bit_length(256UL) == 9, msg="256 -> 9 bits")
  assert_true(u64_bit_length(65535UL) == 16, msg="65535 -> 16 bits")
  assert_true(u64_bit_length(65536UL) == 17, msg="65536 -> 17 bits")
  assert_true(
    u64_bit_length(0xFFFFFFFFFFFFFFFFUL) == 64,
    msg="u64 max -> 64 bits",
  )
}

///|
test "two's complement minimal encoding matches X.691 examples" {
  inspect(bytes_to_hex(encode_twos_complement(0L)), content="00")
  inspect(bytes_to_hex(encode_twos_complement(127L)), content="7f")
  inspect(bytes_to_hex(encode_twos_complement(128L)), content="0080")
  inspect(bytes_to_hex(encode_twos_complement(-1L)), content="ff")
  inspect(bytes_to_hex(encode_twos_complement(-128L)), content="80")
  inspect(bytes_to_hex(encode_twos_complement(-129L)), content="ff7f")
  inspect(bytes_to_hex(encode_twos_complement(32767L)), content="7fff")
  inspect(bytes_to_hex(encode_twos_complement(-32768L)), content="8000")
  inspect(bytes_to_hex(encode_twos_complement(-32769L)), content="ff7fff")
}

///|
test "constrained whole number UPER single-value, negative, and 63-bit ranges" {
  let budget = CodecBudget::default()
  let w = BitWriter::new(budget)
  try {
    // Single-value range: 0 bits
    write_constrained_whole(w, 42L, 42L, 42L, variant_uper(), "single")
    assert_true(w.bit_length() == 0, msg="single-value uses 0 bits")
    // Negative range -500..500 (span 1001 -> 10 bits)
    write_constrained_whole(w, -123L, -500L, 500L, variant_uper(), "neg")
    assert_true(w.bit_length() == 10, msg="span 1001 uses 10 bits")
    // Full signed 63-bit span: -1000000000000 .. 1000000000000
    write_constrained_whole(
      w,
      987654321012L,
      -1000000000000L,
      1000000000000L,
      variant_uper(),
      "wide",
    )
    let bytes = w.to_bytes()
    let r = BitReader::new(bytes, budget)
    assert_true(
      read_constrained_whole(r, 42L, 42L, variant_uper(), true, "single") == 42L,
      msg="decode single",
    )
    assert_true(
      read_constrained_whole(r, -500L, 500L, variant_uper(), true, "neg") ==
      -123L,
      msg="decode neg",
    )
    assert_true(
      read_constrained_whole(
        r,
        -1000000000000L,
        1000000000000L,
        variant_uper(),
        true,
        "wide",
      ) ==
      987654321012L,
      msg="decode wide",
    )
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="unexpected constrained whole error")
  }
}

///|
test "constrained whole number APER alignment thresholds 255, 256, 65536, >65536" {
  let budget = CodecBudget::default()
  // Range 256 (0..255) after 1 bit: must align to octet boundary!
  try {
    let w = BitWriter::new(budget)
    w.write_bit(true)
    write_constrained_whole(w, 0xAB, 0L, 255L, variant_aper(), "r256")
    inspect(bytes_to_hex(w.to_bytes()), content="80ab")
    let r = BitReader::new(w.to_bytes(), budget)
    assert_true(r.read_bit(), msg="leading bit")
    assert_true(
      read_constrained_whole(r, 0L, 255L, variant_aper(), true, "r256") == 0xAB,
      msg="decode r256",
    )
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="aper r256 failed")
  }

  // Range 255 (0..254) after 1 bit: NO alignment, 8 bits immediately!
  try {
    let w = BitWriter::new(budget)
    w.write_bit(true)
    write_constrained_whole(w, 0xAA, 0L, 254L, variant_aper(), "r255")
    // 1 + 10101010 = 11010101 0(0000000) -> d500
    inspect(bytes_to_hex(w.to_bytes()), content="d500")
  } catch {
    _ => assert_true(false, msg="aper r255 failed")
  }

  // Range > 65536 (0..1000000 -> max 3 octets): length in 1..3 (2 bits), align, octets
  try {
    let w = BitWriter::new(budget)
    write_constrained_whole(w, 0x12345L, 0L, 1000000L, variant_aper(), "big")
    // len=3 -> delta=2 -> 2 bits '10' -> align to 0x80 -> 3 octets 01 23 45
    inspect(bytes_to_hex(w.to_bytes()), content="80012345")
    let r = BitReader::new(w.to_bytes(), budget)
    assert_true(
      read_constrained_whole(r, 0L, 1000000L, variant_aper(), true, "big") ==
      0x12345L,
      msg="decode aper big",
    )
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="aper big failed")
  }
}

///|
test "normally-small non-negative whole number and length roundtrip" {
  let budget = CodecBudget::default()
  let vals = [0, 1, 63, 64, 127, 128, 5000]
  for i = 0; i < vals.length(); i = i + 1 {
    let v = vals[i]
    try {
      let wu = BitWriter::new(budget)
      write_normally_small_nonneg(wu, v, variant_uper(), "ns")
      let ru = BitReader::new(wu.to_bytes(), budget)
      assert_true(
        read_normally_small_nonneg(ru, variant_uper(), true, "ns") == v,
        msg="uper ns \{v}",
      )
      ru.verify_trailing_bits(true)

      let wa = BitWriter::new(budget)
      write_normally_small_nonneg(wa, v, variant_aper(), "ns")
      let ra = BitReader::new(wa.to_bytes(), budget)
      assert_true(
        read_normally_small_nonneg(ra, variant_aper(), true, "ns") == v,
        msg="aper ns \{v}",
      )
      ra.verify_trailing_bits(true)
    } catch {
      _ => assert_true(false, msg="ns failed for \{v}")
    }
  }
  let lens = [1, 2, 64, 65, 200]
  for i = 0; i < lens.length(); i = i + 1 {
    let n = lens[i]
    try {
      let w = BitWriter::new(budget)
      write_normally_small_length(w, n, variant_uper(), "nsl")
      let r = BitReader::new(w.to_bytes(), budget)
      assert_true(
        read_normally_small_length(r, variant_uper(), true, "nsl") == n,
        msg="nsl \{n}",
      )
      r.verify_trailing_bits(true)
    } catch {
      _ => assert_true(false, msg="nsl failed for \{n}")
    }
  }
}

///|
test "semi-constrained and unconstrained whole numbers" {
  let budget = CodecBudget::default()
  let vals : Array[Int64] = [
    -1000000000L, -32769L, -128L, -1L, 0L, 127L, 128L, 65536L, 10000000000L,
  ]
  for i = 0; i < vals.length(); i = i + 1 {
    let v = vals[i]
    try {
      let w = BitWriter::new(budget)
      write_unconstrained_whole(w, v, variant_uper(), "u")
      let r = BitReader::new(w.to_bytes(), budget)
      assert_true(
        read_unconstrained_whole(r, variant_uper(), true, "u") == v,
        msg="unconstrained \{v}",
      )
      r.verify_trailing_bits(true)
    } catch {
      _ => assert_true(false, msg="unconstrained failed for \{v}")
    }
  }
  try {
    let w = BitWriter::new(budget)
    write_semi_constrained_whole(w, 1000L, -50L, variant_aper(), "sc")
    let r = BitReader::new(w.to_bytes(), budget)
    assert_true(
      read_semi_constrained_whole(r, -50L, variant_aper(), true, "sc") == 1000L,
      msg="semi-constrained decode",
    )
    r.verify_trailing_bits(true)
  } catch {
    _ => assert_true(false, msg="semi-constrained failed")
  }
}

///|
test "fragmented bytes at 16383, 16384, 16385, and 70000 boundaries" {
  let budget = CodecBudget::default()
  let sizes = [0, 127, 128, 16383, 16384, 16385, 32768, 70000]
  for s_idx = 0; s_idx < sizes.length(); s_idx = s_idx + 1 {
    let n = sizes[s_idx]
    let payload : Array[Byte] = []
    for i = 0; i < n; i = i + 1 {
      payload.push(((i * 31 + 7) & 0xFF).to_byte())
    }
    try {
      let w = BitWriter::new(budget)
      write_fragmented_bytes(w, payload, variant_uper(), "frag")
      let encoded = w.to_bytes()
      // Exact 16384 must start with 0xC1 and end with 0x00 terminator
      if n == 16384 {
        assert_true(encoded[0] == b'\xC1', msg="16384 starts with 0xC1")
        assert_true(
          encoded[encoded.length() - 1] == b'\x00',
          msg="16384 ends with 0x00",
        )
      }
      let r = BitReader::new(encoded, budget)
      let decoded = read_fragmented_bytes(r, variant_uper(), budget, "frag")
      assert_true(decoded.length() == n, msg="decoded len \{n}")
      for i = 0; i < n; i = i + 1 {
        if decoded[i] != payload[i] {
          assert_true(false, msg="byte mismatch at \{i} for len \{n}")
        }
      }
      r.verify_trailing_bits(true)
    } catch {
      _ => assert_true(false, msg="fragmented bytes failed for \{n}")
    }
  }
}
