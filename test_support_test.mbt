///|
/// Deterministic Park-Miller LCG PRNG (`a = 48271, m = 2147483647`) using Schrage's
/// method so sequences are identical across native, js, and wasm-gc.
struct DetPrng {
  mut state : Int32
}

///|
fn DetPrng::new(seed : Int32) -> DetPrng {
  let s = if seed <= 0 { 1 } else { seed % 2147483647 }
  { state: if s == 0 { 1 } else { s }, }
}

///|
fn DetPrng::next_int(self : DetPrng) -> Int32 {
  let q = 44488
  let r = 3399
  let hi = self.state / q
  let lo = self.state % q
  let test_v = 48271 * lo - r * hi
  self.state = if test_v > 0 { test_v } else { test_v + 2147483647 }
  self.state
}

///|
fn DetPrng::next_range(self : DetPrng, lo : Int32, hi : Int32) -> Int32 {
  if hi <= lo {
    return lo
  }
  let span = hi - lo + 1
  lo + self.next_int() % span
}

///|
fn DetPrng::next_range_i64(self : DetPrng, lo : Int64, hi : Int64) -> Int64 {
  if hi <= lo {
    return lo
  }
  let span = (hi - lo + 1L).reinterpret_as_uint64()
  let r1 = self.next_int().to_int64().reinterpret_as_uint64()
  let r2 = self.next_int().to_int64().reinterpret_as_uint64()
  let combined = (r1 << 31) ^ r2
  (lo.reinterpret_as_uint64() + combined % span).reinterpret_as_int64()
}

///|
fn DetPrng::next_bool(self : DetPrng) -> Bool {
  self.next_int() % 2 == 0
}

///|
fn DetPrng::next_bytes(self : DetPrng, len : Int32) -> Array[Byte] {
  let out : Array[Byte] = []
  for _i = 0; _i < len; _i = _i + 1 {
    out.push((self.next_int() & 0xFF).to_byte())
  }
  out
}

///|
fn DetPrng::next_string_from(
  self : DetPrng,
  alphabet : String,
  len : Int32,
) -> String {
  let chars : Array[Char] = []
  for ch in alphabet {
    chars.push(ch)
  }
  let n = chars.length()
  let sb = StringBuilder()
  for _i = 0; _i < len; _i = _i + 1 {
    sb.write_char(chars[self.next_int() % n])
  }
  sb.to_string()
}

///|
fn assert_roundtrip_both(
  schema : Schema,
  root : String,
  val : PerValue,
  label : String,
) -> Unit {
  let budget = CodecBudget::default()
  let variants = [variant_uper(), variant_aper()]
  for vi = 0; vi < variants.length(); vi = vi + 1 {
    let v = variants[vi]
    match encode_per(schema, root, val, v, budget) {
      Ok(bytes) =>
        match decode_per(schema, root, bytes, v, budget) {
          Ok(dec) =>
            if !per_value_equal(dec, val) {
              abort(
                "roundtrip mismatch (\{v.to_string()}) \{label}: expected \{value_to_json(val)}, got \{value_to_json(dec)}",
              )
            }
          Err(e) =>
            abort(
              "decode failed (\{v.to_string()}) \{label}: \{e.to_display()}",
            )
        }
      Err(e) =>
        abort("encode failed (\{v.to_string()}) \{label}: \{e.to_display()}")
    }
  }
}

///|
fn expect_encode_hex(
  schema : Schema,
  root : String,
  json_in : String,
  variant : PerVariant,
  expected_hex : String,
) -> Unit {
  let budget = CodecBudget::default()
  match encode_json_per(schema, root, json_in, variant, budget) {
    Ok(enc) => {
      let got = bytes_to_hex(enc.bytes)
      if got != expected_hex {
        abort(
          "hex mismatch (\{variant.to_string()} \{root}): expected \{expected_hex}, got \{got}",
        )
      }
      match decode_per(schema, root, enc.bytes, variant, budget) {
        Ok(_) => ()
        Err(e) => abort("decode after hex check failed: \{e.to_display()}")
      }
    }
    Err(e) => abort("encode failed: \{e.to_display()}")
  }
}
