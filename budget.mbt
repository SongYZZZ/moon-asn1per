///|
/// Resource and strictness budget enforced during schema validation,
/// encoding, and decoding to prevent bit/depth/fragmentation exhaustion.
pub struct CodecBudget {
  max_bits : Int32
  max_depth : Int32
  max_items : Int32
  max_fragments : Int32
  max_string_len : Int32
  strict_trailing_zero_bits : Bool
}

///|
/// Default conservative resource budget suitable for untrusted network payloads.
pub fn CodecBudget::default() -> CodecBudget {
  {
    max_bits: 8 * 1024 * 1024, // 1 MiB (8,388,608 bits)
    max_depth: 64,
    max_items: 131072,
    max_fragments: 64,
    max_string_len: 262144,
    strict_trailing_zero_bits: true,
  }
}

///|
/// Construct a custom budget with explicit limits.
pub fn CodecBudget::new(
  max_bits : Int32,
  max_depth : Int32,
  max_items : Int32,
  max_fragments : Int32,
  max_string_len : Int32,
  strict_trailing_zero_bits : Bool,
) -> CodecBudget {
  {
    max_bits,
    max_depth,
    max_items,
    max_fragments,
    max_string_len,
    strict_trailing_zero_bits,
  }
}

///|
/// Return a copy with updated `max_bits`.
pub fn CodecBudget::with_max_bits(
  self : CodecBudget,
  max_bits : Int32,
) -> CodecBudget {
  { ..self, max_bits, }
}

///|
/// Return a copy with updated `max_depth`.
pub fn CodecBudget::with_max_depth(
  self : CodecBudget,
  max_depth : Int32,
) -> CodecBudget {
  { ..self, max_depth, }
}

///|
/// Return a copy with updated `max_items`.
pub fn CodecBudget::with_max_items(
  self : CodecBudget,
  max_items : Int32,
) -> CodecBudget {
  { ..self, max_items, }
}

///|
/// Return a copy with updated `max_fragments`.
pub fn CodecBudget::with_max_fragments(
  self : CodecBudget,
  max_fragments : Int32,
) -> CodecBudget {
  { ..self, max_fragments, }
}

///|
/// Return a copy with updated `max_string_len`.
pub fn CodecBudget::with_max_string_len(
  self : CodecBudget,
  max_string_len : Int32,
) -> CodecBudget {
  { ..self, max_string_len, }
}

///|
/// Return a copy with updated `strict_trailing_zero_bits`.
pub fn CodecBudget::with_strict_trailing_zero_bits(
  self : CodecBudget,
  strict_trailing_zero_bits : Bool,
) -> CodecBudget {
  { ..self, strict_trailing_zero_bits, }
}

///|
/// Validate budget invariants before starting an operation.
fn validate_budget(budget : CodecBudget) -> Unit raise {
  if budget.max_bits <= 0 {
    raise make_error(Budget, BudgetExceeded, 0, "", "max_bits must be positive")
  }
  if budget.max_depth <= 0 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      "",
      "max_depth must be positive",
    )
  }
  if budget.max_items <= 0 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      "",
      "max_items must be positive",
    )
  }
  if budget.max_fragments <= 0 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      "",
      "max_fragments must be positive",
    )
  }
  if budget.max_string_len <= 0 {
    raise make_error(
      Budget,
      BudgetExceeded,
      0,
      "",
      "max_string_len must be positive",
    )
  }
}

///|
/// Public boundary check for `CodecBudget` invariants.
pub fn check_budget(budget : CodecBudget) -> Result[Unit, PerError] {
  try {
    validate_budget(budget)
    Ok(())
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
/// PER encoding variant per ITU-T X.691 §10.1:
/// - `Uper`: BASIC-PER UNALIGNED (`"uper"`)
/// - `Aper`: BASIC-PER ALIGNED (`"aper"`)
/// - `CanonicalUper`: CANONICAL-PER UNALIGNED (`"cuper"`)
/// - `CanonicalAper`: CANONICAL-PER ALIGNED (`"caper"`)
pub(all) enum PerVariant {
  Uper
  Aper
  CanonicalUper
  CanonicalAper
}

///|
/// Return true when the variant uses octet-aligned PER rules (`Aper` or `CanonicalAper`).
pub fn PerVariant::is_aligned(self : PerVariant) -> Bool {
  match self {
    Aper | CanonicalAper => true
    Uper | CanonicalUper => false
  }
}

///|
/// Return true when the variant enforces CANONICAL-PER rules (`CanonicalUper` or `CanonicalAper`).
pub fn PerVariant::is_canonical(self : PerVariant) -> Bool {
  match self {
    CanonicalUper | CanonicalAper => true
    Uper | Aper => false
  }
}

///|
/// Convert `PerVariant` to lowercase ASCII (`"uper"`, `"aper"`, `"cuper"`, or `"caper"`).
pub fn PerVariant::to_string(self : PerVariant) -> String {
  match self {
    Uper => "uper"
    Aper => "aper"
    CanonicalUper => "cuper"
    CanonicalAper => "caper"
  }
}

///|
/// Return the Basic Unaligned PER (UPER) variant value for external callers.
pub fn variant_uper() -> PerVariant {
  Uper
}

///|
/// Return the Basic Aligned PER (APER) variant value for external callers.
pub fn variant_aper() -> PerVariant {
  Aper
}

///|
/// Return the Canonical Unaligned PER (CUPER) variant value for external callers.
pub fn variant_cuper() -> PerVariant {
  CanonicalUper
}

///|
/// Return the Canonical Aligned PER (CAPER) variant value for external callers.
pub fn variant_caper() -> PerVariant {
  CanonicalAper
}

///|
/// Parse variant name (`"uper"`, `"aper"`, `"cuper"`, `"caper"`, or `"basic-*"`/`"canonical-*"`, case-insensitive).
pub fn parse_variant(name : String) -> Result[PerVariant, PerError] {
  let lower = name.to_lower()
  if lower == "uper" || lower == "basic-uper" {
    Ok(Uper)
  } else if lower == "aper" || lower == "basic-aper" {
    Ok(Aper)
  } else if lower == "cuper" || lower == "canonical-uper" {
    Ok(CanonicalUper)
  } else if lower == "caper" || lower == "canonical-aper" {
    Ok(CanonicalAper)
  } else {
    Err(
      make_error(
        ValueValidate,
        UnsupportedFeature,
        0,
        "",
        "unknown PER variant '\{name}', expected 'uper', 'aper', 'cuper', or 'caper'",
      ),
    )
  }
}
