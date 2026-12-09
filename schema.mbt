///|
/// Size constraint on BIT STRING, OCTET STRING, character strings, and SEQUENCE OF.
pub(all) enum SizeConstraint {
  Unbounded
  Bounded(Int32, Int32, Bool) // (min, max, extensible)
  SemiConstrained(Int32, Bool) // (min, extensible)
}

///|
/// Integer value constraint per ITU-T X.691 §13.
pub(all) enum IntConstraint {
  Unconstrained
  SemiConstrained(Int64, Bool) // (lb, extensible)
  Constrained(Int64, Int64, Bool) // (lb, ub, extensible)
}

///|
/// Supported ASN.1 character string types.
pub(all) enum StringKind {
  IA5String
  VisibleString
  NumericString
  PrintableString
  UTF8String
}

///|
/// Convert `StringKind` to its canonical ASN.1 keyword.
pub fn StringKind::to_string(self : StringKind) -> String {
  match self {
    IA5String => "IA5String"
    VisibleString => "VisibleString"
    NumericString => "NumericString"
    PrintableString => "PrintableString"
    UTF8String => "UTF8String"
  }
}

///|
/// Default value literal attached to a `SEQUENCE` field.
pub(all) enum DefaultVal {
  DefBool(Bool)
  DefInt(Int64)
  DefString(String)
  DefIdent(String)
  DefNull
}

///|
/// Single item inside an `ENUMERATED` type definition.
pub struct EnumItem {
  name : String
  value : Int64
}

///|
/// Create an `EnumItem`.
pub fn EnumItem::new(name : String, value : Int64) -> EnumItem {
  { name, value, }
}

///|
/// Field inside a `SEQUENCE` (either in the extension root or in an extension).
pub struct SeqField {
  name : String
  field_type : AsnType
  optional : Bool
  default_val : DefaultVal?
}

///|
/// Create a required `SEQUENCE` field.
pub fn SeqField::required(name : String, field_type : AsnType) -> SeqField {
  { name, field_type, optional: false, default_val: None, }
}

///|
/// Create an `OPTIONAL` `SEQUENCE` field.
pub fn SeqField::optional(name : String, field_type : AsnType) -> SeqField {
  { name, field_type, optional: true, default_val: None, }
}

///|
/// Create a `DEFAULT` `SEQUENCE` field.
pub fn SeqField::with_default(
  name : String,
  field_type : AsnType,
  default_val : DefaultVal,
) -> SeqField {
  { name, field_type, optional: false, default_val: Some(default_val), }
}

///|
/// Return true when a field has an entry in the SEQUENCE presence bitmap.
pub fn SeqField::has_presence_bit(self : SeqField) -> Bool {
  if self.optional {
    true
  } else {
    match self.default_val {
      Some(_) => true
      None => false
    }
  }
}

///|
/// Extension addition inside an extensible `SEQUENCE`:
/// either a single field or a version-bracketed extension group `[[ ... ]]`.
pub(all) enum SeqExtension {
  Single(SeqField)
  Group(Array[SeqField])
}

///|
/// Alternative inside a `CHOICE`.
pub struct ChoiceAlt {
  name : String
  alt_type : AsnType
}

///|
/// Create a `ChoiceAlt`.
pub fn ChoiceAlt::new(name : String, alt_type : AsnType) -> ChoiceAlt {
  { name, alt_type, }
}

///|
/// Core ASN.1 type AST supported by `SongYZZZ/moon-asn1per`.
pub(all) enum AsnType {
  Boolean
  Null
  Integer(IntConstraint)
  Enumerated(Array[EnumItem], Bool, Array[EnumItem]) // (root, extensible, extensions)
  BitString(SizeConstraint)
  OctetString(SizeConstraint)
  RestrictedString(StringKind, SizeConstraint, String?) // (kind, size, permitted_alphabet)
  Sequence(Array[SeqField], Bool, Array[SeqExtension]) // (root, extensible, extensions)
  SequenceOf(AsnType, SizeConstraint)
  Choice(Array[ChoiceAlt], Bool, Array[ChoiceAlt]) // (root, extensible, extensions)
  TypeRef(String)
}

///|
/// Named type assignment (`Name ::= Type`) inside an ASN.1 module.
pub struct TypeDef {
  name : String
  body : AsnType
}

///|
/// Create a `TypeDef`.
pub fn TypeDef::new(name : String, body : AsnType) -> TypeDef {
  { name, body, }
}

///|
/// Parsed or programmatically constructed ASN.1 schema registry.
pub struct Schema {
  module_name : String
  automatic_tags : Bool
  types : Array[TypeDef]
}

///|
/// Create a new `Schema` from module metadata and type definitions.
pub fn Schema::new(
  module_name : String,
  types : Array[TypeDef],
  automatic_tags~ : Bool = true,
) -> Schema {
  { module_name, automatic_tags, types, }
}

///|
/// Look up a named type definition in the schema.
pub fn Schema::find_type(self : Schema, name : String) -> AsnType? {
  for i = 0; i < self.types.length(); i = i + 1 {
    if self.types[i].name == name {
      return Some(self.types[i].body)
    }
  }
  None
}

///|
/// Return the number of named type definitions in the schema.
pub fn Schema::type_count(self : Schema) -> Int32 {
  self.types.length()
}

///|
/// Return all named type identifiers in declaration order.
pub fn Schema::type_names(self : Schema) -> Array[String] {
  let out : Array[String] = []
  for i = 0; i < self.types.length(); i = i + 1 {
    out.push(self.types[i].name)
  }
  out
}

///|
/// Return the canonical ascending ASCII code points for a known-multiplier string's base alphabet.
/// Returns empty array for `UTF8String` (which is not a known-multiplier character string).
pub fn base_alphabet_codes(kind : StringKind) -> Array[Int32] {
  let out : Array[Int32] = []
  match kind {
    IA5String =>
      for c = 0; c <= 127; c = c + 1 {
        out.push(c)
      }
    VisibleString =>
      for c = 32; c <= 126; c = c + 1 {
        out.push(c)
      }
    NumericString => {
      out.push(32) // ' '
      for c = 48; c <= 57; c = c + 1 {
        out.push(c)
      }
    }
    PrintableString => {
      // ITU-T X.680 Table 10: A-Z, a-z, 0-9, space, ' ( ) + , - . / : = ?
      let raw = " '()+,-./0123456789:=?ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
      for ch in raw {
        out.push(ch.to_int())
      }
    }
    UTF8String => ()
  }
  out
}

///|
/// Check whether `code` is in a sorted ascending `Array[Int]`.
pub fn sorted_codes_contains(codes : Array[Int32], code : Int32) -> Bool {
  let mut lo = 0
  let mut hi = codes.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let v = codes[mid]
    if v == code {
      return true
    } else if v < code {
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  false
}

///|
/// Find index of `code` in a sorted ascending `Array[Int]`, or `-1` if absent.
pub fn sorted_codes_index(codes : Array[Int32], code : Int32) -> Int32 {
  let mut lo = 0
  let mut hi = codes.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let v = codes[mid]
    if v == code {
      return mid
    } else if v < code {
      lo = mid + 1
    } else {
      hi = mid - 1
    }
  }
  -1
}

///|
/// Effective permitted alphabet info for a known-multiplier character string.
pub struct EffectiveAlphabet {
  codes : Array[Int32] // sorted ascending unique code points
  bits_uper : Int32
  bits_aper : Int32
  use_raw_code_uper : Bool
  use_raw_code_aper : Bool
}

///|
/// Round bit width `b` up to the next power of 2 for APER (0, 1, 2, 4, 8) per X.691 §30.5.2.
fn round_up_pow2(b : Int32) -> Int32 {
  if b <= 0 {
    0
  } else if b == 1 {
    1
  } else if b == 2 {
    2
  } else if b <= 4 {
    4
  } else {
    8
  }
}

///|
/// Compute the effective permitted alphabet and bit widths for a known-multiplier string.
pub fn compute_effective_alphabet(
  kind : StringKind,
  permitted : String?,
  path : String,
) -> EffectiveAlphabet raise {
  let base = base_alphabet_codes(kind)
  if base.length() == 0 {
    raise make_error(
      SchemaValidate,
      InvalidConstraint,
      0,
      path,
      "UTF8String does not have a known-multiplier permitted alphabet",
    )
  }
  let codes : Array[Int32] = match permitted {
    None => base
    Some(spec) => {
      if spec.length() == 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "permitted alphabet FROM(...) cannot be empty",
        )
      }
      let collected : Array[Int32] = []
      for ch in spec {
        let code = ch.to_int()
        if !sorted_codes_contains(base, code) {
          raise make_error(
            SchemaValidate,
            InvalidAlphabetChar,
            0,
            path,
            "character '\{ch}' (U+\{code}) is not valid in \{kind.to_string()} base alphabet",
          )
        }
        // Insert keeping unique ascending order
        let mut exists = false
        for i = 0; i < collected.length(); i = i + 1 {
          if collected[i] == code {
            exists = true
            break
          }
        }
        if !exists {
          collected.push(code)
        }
      }
      // Insertion sort ascending
      for i = 1; i < collected.length(); i = i + 1 {
        let key = collected[i]
        let mut j = i - 1
        while j >= 0 && collected[j] > key {
          collected[j + 1] = collected[j]
          j = j - 1
        }
        collected[j + 1] = key
      }
      collected
    }
  }
  let n = codes.length()
  let bits_uper = if n <= 1 {
    0
  } else {
    u64_bit_length((n - 1).to_int64().reinterpret_as_uint64())
  }
  let bits_aper = round_up_pow2(bits_uper)
  let max_code = codes[n - 1]
  // X.691 §30.5.3: if max_code < 2^b, encode character's canonical code point directly;
  // otherwise encode its 0-based index in the sorted effective alphabet.
  let use_raw_code_uper = bits_uper > 0 && max_code < 1 << bits_uper
  let use_raw_code_aper = bits_aper > 0 && max_code < 1 << bits_aper
  { codes, bits_uper, bits_aper, use_raw_code_uper, use_raw_code_aper, }
}

///|
/// Single field-level bit-offset trace entry emitted during traced encode or decode.
pub struct BitTraceEntry {
  path : String
  start_bit : Int32
  bit_len : Int32
  rule : String
  summary : String
}

///|
/// Create a `BitTraceEntry`.
pub fn BitTraceEntry::new(
  path : String,
  start_bit : Int32,
  bit_len : Int32,
  rule : String,
  summary : String,
) -> BitTraceEntry {
  { path, start_bit, bit_len, rule, summary, }
}
