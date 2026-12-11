///|
/// Size constraint on BIT STRING, OCTET STRING, character strings, SEQUENCE OF, and SET OF.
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
/// ASN.1 tag class per ITU-T X.680 §8.
pub(all) enum TagClass {
  Universal
  Application
  ContextSpecific
  Private
}

///|
/// Canonical sort priority of `TagClass` per ITU-T X.680 §8.6
/// (`Universal < Application < ContextSpecific < Private`).
pub fn TagClass::priority(self : TagClass) -> Int32 {
  match self {
    Universal => 0
    Application => 1
    ContextSpecific => 2
    Private => 3
  }
}

///|
/// Convert `TagClass` to its ASN.1 keyword prefix (empty for `ContextSpecific`).
pub fn TagClass::to_string(self : TagClass) -> String {
  match self {
    Universal => "UNIVERSAL"
    Application => "APPLICATION"
    ContextSpecific => "CONTEXT"
    Private => "PRIVATE"
  }
}

///|
/// Module or explicit tag-environment mode per ITU-T X.680 §12 / §31.
pub(all) enum TaggingMode {
  AutomaticTags
  ExplicitTags
  ImplicitTags
}

///|
/// Convert `TaggingMode` to its ASN.1 header keyword phrase.
pub fn TaggingMode::to_string(self : TaggingMode) -> String {
  match self {
    AutomaticTags => "AUTOMATIC TAGS"
    ExplicitTags => "EXPLICIT TAGS"
    ImplicitTags => "IMPLICIT TAGS"
  }
}

///|
/// ASN.1 tag (`[UNIVERSAL n]`, `[APPLICATION n]`, `[n]`, `[PRIVATE n]`).
pub struct AsnTag {
  tag_class : TagClass
  number : Int32
}

///|
/// Create an `AsnTag`.
pub fn AsnTag::new(tag_class : TagClass, number : Int32) -> AsnTag {
  { tag_class, number, }
}

///|
/// Compare two tags in ITU-T X.680 §8.6 canonical tag order.
pub fn AsnTag::compare(self : AsnTag, other : AsnTag) -> Int32 {
  let p1 = self.tag_class.priority()
  let p2 = other.tag_class.priority()
  if p1 != p2 {
    p1 - p2
  } else {
    self.number - other.number
  }
}

///|
/// Structural equality check for `AsnTag`.
pub fn AsnTag::equal(self : AsnTag, other : AsnTag) -> Bool {
  self.compare(other) == 0
}

///|
/// Format an `AsnTag` in standard ASN.1 bracket notation.
pub fn AsnTag::to_string(self : AsnTag) -> String {
  match self.tag_class {
    ContextSpecific => "[\{self.number}]"
    Universal => "[UNIVERSAL \{self.number}]"
    Application => "[APPLICATION \{self.number}]"
    Private => "[PRIVATE \{self.number}]"
  }
}

///|
/// All ITU-T X.680 / X.691 restricted character string and useful string-based time types.
pub(all) enum StringKind {
  // Known-multiplier character string types (X.691 §30.1–§30.5)
  IA5String
  VisibleString
  ISO646String
  NumericString
  PrintableString
  BMPString
  UniversalString
  // Useful time types defined as IMPLICIT VisibleString (X.680 §46–§47, X.691 §30)
  GeneralizedTime
  UTCTime
  // Non-known-multiplier character string types (X.691 §27, §30.6)
  UTF8String
  GeneralString
  GraphicString
  TeletexString
  VideotexString
  ObjectDescriptor
}

///|
/// Convert `StringKind` to its canonical ASN.1 keyword.
pub fn StringKind::to_string(self : StringKind) -> String {
  match self {
    IA5String => "IA5String"
    VisibleString => "VisibleString"
    ISO646String => "ISO646String"
    NumericString => "NumericString"
    PrintableString => "PrintableString"
    BMPString => "BMPString"
    UniversalString => "UniversalString"
    GeneralizedTime => "GeneralizedTime"
    UTCTime => "UTCTime"
    UTF8String => "UTF8String"
    GeneralString => "GeneralString"
    GraphicString => "GraphicString"
    TeletexString => "TeletexString"
    VideotexString => "VideotexString"
    ObjectDescriptor => "ObjectDescriptor"
  }
}

///|
/// Return true when `self` is a known-multiplier character string type per ITU-T X.691 §3.7.15.
pub fn StringKind::is_known_multiplier(self : StringKind) -> Bool {
  match self {
    IA5String
    | VisibleString
    | ISO646String
    | NumericString
    | PrintableString
    | BMPString
    | UniversalString => true
    _ => false
  }
}

///|
/// Return true when `self` is `GeneralizedTime` or `UTCTime` (defined as `IMPLICIT VisibleString`
/// without PER-visible size/alphabet subtype constraints).
pub fn StringKind::is_visible_time(self : StringKind) -> Bool {
  match self {
    GeneralizedTime | UTCTime => true
    _ => false
  }
}

///|
/// Return the ITU-T X.680 Table 1 UNIVERSAL tag number for `StringKind`.
pub fn StringKind::universal_tag_number(self : StringKind) -> Int32 {
  match self {
    ObjectDescriptor => 7
    UTF8String => 12
    NumericString => 18
    PrintableString => 19
    TeletexString => 20
    VideotexString => 21
    IA5String => 22
    UTCTime => 23
    GeneralizedTime => 24
    GraphicString => 25
    VisibleString | ISO646String => 26
    GeneralString => 27
    UniversalString => 28
    BMPString => 30
  }
}

///|
/// Default value literal attached to a `SEQUENCE` or `SET` field.
pub(all) enum DefaultVal {
  DefBool(Bool)
  DefInt(Int64)
  DefReal(Double)
  DefString(String)
  DefIdent(String)
  DefOid(String)
  DefBitString(Array[Byte], Int32)
  DefOctetHex(Array[Byte])
  DefNull
}

///|
/// Single item inside an `ENUMERATED` or named-bit `BIT STRING` type definition.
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
/// Field inside a `SEQUENCE` or `SET` (either in the extension root or in an extension).
pub struct SeqField {
  name : String
  field_type : AsnType
  optional : Bool
  default_val : DefaultVal?
}

///|
/// Create a required `SEQUENCE` / `SET` field.
pub fn SeqField::required(name : String, field_type : AsnType) -> SeqField {
  { name, field_type, optional: false, default_val: None, }
}

///|
/// Create an `OPTIONAL` `SEQUENCE` / `SET` field.
pub fn SeqField::optional(name : String, field_type : AsnType) -> SeqField {
  { name, field_type, optional: true, default_val: None, }
}

///|
/// Create a `DEFAULT` `SEQUENCE` / `SET` field.
pub fn SeqField::with_default(
  name : String,
  field_type : AsnType,
  default_val : DefaultVal,
) -> SeqField {
  { name, field_type, optional: false, default_val: Some(default_val), }
}

///|
/// Return true when a field has an entry in the `SEQUENCE` / `SET` presence bitmap.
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
/// Extension addition inside an extensible `SEQUENCE` or `SET`:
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
/// Complete ITU-T X.680 / X.691 ASN.1 type AST supported by `SongYZZZ/moon-asn1per`.
pub(all) enum AsnType {
  Boolean
  Null
  Integer(IntConstraint)
  Real(Bool) // true => base-10 decimal NR3 constraint; false => general/binary base-2 REAL
  Enumerated(Array[EnumItem], Bool, Array[EnumItem]) // (root, extensible, extensions)
  BitString(SizeConstraint)
  BitStringNamed(Array[EnumItem], SizeConstraint) // named bits { read(0), ... } + size
  BitStringContaining(AsnType, SizeConstraint) // BIT STRING (CONTAINING Target)
  OctetString(SizeConstraint)
  OctetStringContaining(AsnType, SizeConstraint) // OCTET STRING (CONTAINING Target)
  RestrictedString(StringKind, SizeConstraint, String?) // (kind, size, permitted_alphabet)
  ObjectIdentifier
  RelativeOid
  OidIri
  RelativeOidIri
  Sequence(Array[SeqField], Bool, Array[SeqExtension]) // (root, extensible, extensions)
  SequenceOf(AsnType, SizeConstraint)
  Set(Array[SeqField], Bool, Array[SeqExtension]) // (root, extensible, extensions)
  SetOf(AsnType, SizeConstraint)
  Choice(Array[ChoiceAlt], Bool, Array[ChoiceAlt]) // (root, extensible, extensions)
  External
  EmbeddedPdv
  CharacterString
  Time
  Date
  TimeOfDay
  DateTime
  Duration
  OpenType
  Tagged(AsnTag, TaggingMode?, AsnType)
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
  tagging_mode : TaggingMode
  types : Array[TypeDef]
}

///|
/// Create a new `Schema` from module metadata and type definitions.
pub fn Schema::new(
  module_name : String,
  types : Array[TypeDef],
  automatic_tags~ : Bool = true,
  tagging_mode~ : TaggingMode? = None,
) -> Schema {
  let mode = match tagging_mode {
    Some(m) => m
    None => if automatic_tags { AutomaticTags } else { ExplicitTags }
  }
  let auto_flag = match mode {
    AutomaticTags => true
    _ => false
  }
  { module_name, automatic_tags: auto_flag, tagging_mode: mode, types, }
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
/// Build the ITU-T X.691 §29.1 associated `SEQUENCE` for `EXTERNAL`.
pub fn associated_external_type() -> AsnType {
  Sequence(
    [
      SeqField::optional("direct-reference", ObjectIdentifier),
      SeqField::optional("indirect-reference", Integer(Unconstrained)),
      SeqField::optional(
        "data-value-descriptor",
        RestrictedString(ObjectDescriptor, Unbounded, None),
      ),
      SeqField::required(
        "encoding",
        Choice(
          [
            ChoiceAlt::new(
              "single-ASN1-type",
              Tagged(
                AsnTag::new(ContextSpecific, 0),
                Some(ExplicitTags),
                OpenType,
              ),
            ),
            ChoiceAlt::new(
              "octet-aligned",
              Tagged(
                AsnTag::new(ContextSpecific, 1),
                Some(ImplicitTags),
                OctetString(Unbounded),
              ),
            ),
            ChoiceAlt::new(
              "arbitrary",
              Tagged(
                AsnTag::new(ContextSpecific, 2),
                Some(ImplicitTags),
                BitString(Unbounded),
              ),
            ),
          ],
          false,
          [],
        ),
      ),
    ],
    false,
    [],
  )
}

///|
fn associated_context_identification_choice() -> AsnType {
  let syntaxes_seq = Sequence(
    [
      SeqField::required("abstract", ObjectIdentifier),
      SeqField::required("transfer", ObjectIdentifier),
    ],
    false,
    [],
  )
  let ctx_neg_seq = Sequence(
    [
      SeqField::required("presentation-context-id", Integer(Unconstrained)),
      SeqField::required("transfer-syntax", ObjectIdentifier),
    ],
    false,
    [],
  )
  Choice(
    [
      ChoiceAlt::new(
        "syntaxes",
        Tagged(
          AsnTag::new(ContextSpecific, 0),
          Some(ImplicitTags),
          syntaxes_seq,
        ),
      ),
      ChoiceAlt::new(
        "syntax",
        Tagged(
          AsnTag::new(ContextSpecific, 1),
          Some(ImplicitTags),
          ObjectIdentifier,
        ),
      ),
      ChoiceAlt::new(
        "presentation-context-id",
        Tagged(
          AsnTag::new(ContextSpecific, 2),
          Some(ImplicitTags),
          Integer(Unconstrained),
        ),
      ),
      ChoiceAlt::new(
        "context-negotiation",
        Tagged(AsnTag::new(ContextSpecific, 3), Some(ImplicitTags), ctx_neg_seq),
      ),
      ChoiceAlt::new(
        "transfer-syntax",
        Tagged(
          AsnTag::new(ContextSpecific, 4),
          Some(ImplicitTags),
          ObjectIdentifier,
        ),
      ),
      ChoiceAlt::new(
        "fixed",
        Tagged(AsnTag::new(ContextSpecific, 5), Some(ImplicitTags), Null),
      ),
    ],
    false,
    [],
  )
}

///|
/// Build the ITU-T X.680 §36.5 / X.691 §28 associated `SEQUENCE` for `EMBEDDED PDV`.
pub fn associated_embedded_pdv_type() -> AsnType {
  Sequence(
    [
      SeqField::required(
        "identification",
        associated_context_identification_choice(),
      ),
      SeqField::required("data-value", OctetString(Unbounded)),
    ],
    false,
    [],
  )
}

///|
/// Build the ITU-T X.680 §44.5 / X.691 §28 associated `SEQUENCE` for unrestricted `CHARACTER STRING`.
pub fn associated_character_string_type() -> AsnType {
  Sequence(
    [
      SeqField::required(
        "identification",
        associated_context_identification_choice(),
      ),
      SeqField::required("string-value", OctetString(Unbounded)),
    ],
    false,
    [],
  )
}

///|
/// Check whether an `AsnType` carries an explicit outer `[...]` tag on the component itself.
pub fn has_outer_tag(ty : AsnType) -> Bool {
  match ty {
    Tagged(_, _, _) => true
    _ => false
  }
}

///|
/// Compute the canonical effective tag of any `AsnType` per ITU-T X.680 §8.6.
/// Resolves `TypeRef` chains and selects the smallest root tag for untagged `CHOICE`.
pub fn canonical_tag_of_type(
  schema : Schema,
  ty : AsnType,
  depth : Int32,
  path : String,
) -> AsnTag raise {
  if depth > 64 {
    raise make_error(
      SchemaValidate,
      RecursiveType,
      0,
      path,
      "tag resolution exceeded max depth (64)",
    )
  }
  match ty {
    Tagged(tag, _, _) => tag
    TypeRef(name) =>
      match schema.find_type(name) {
        Some(resolved) =>
          canonical_tag_of_type(schema, resolved, depth + 1, path)
        None =>
          raise make_error(
            SchemaValidate,
            UnknownTypeRef,
            0,
            path,
            "reference to undefined type '\{name}'",
          )
      }
    Choice(root, _, _) => {
      if root.length() == 0 {
        raise make_error(
          SchemaValidate,
          InvalidConstraint,
          0,
          path,
          "CHOICE must have at least one root alternative",
        )
      }
      let mut best = canonical_tag_of_type(
        schema,
        root[0].alt_type,
        depth + 1,
        "\{path}.\{root[0].name}",
      )
      for i = 1; i < root.length(); i = i + 1 {
        let cand = canonical_tag_of_type(
          schema,
          root[i].alt_type,
          depth + 1,
          "\{path}.\{root[i].name}",
        )
        if cand.compare(best) < 0 {
          best = cand
        }
      }
      best
    }
    Boolean => AsnTag::new(Universal, 1)
    Integer(_) => AsnTag::new(Universal, 2)
    BitString(_) | BitStringNamed(_, _) | BitStringContaining(_, _) =>
      AsnTag::new(Universal, 3)
    OctetString(_) | OctetStringContaining(_, _) => AsnTag::new(Universal, 4)
    Null => AsnTag::new(Universal, 5)
    ObjectIdentifier => AsnTag::new(Universal, 6)
    External => AsnTag::new(Universal, 8)
    Real(_) => AsnTag::new(Universal, 9)
    Enumerated(_, _, _) => AsnTag::new(Universal, 10)
    EmbeddedPdv => AsnTag::new(Universal, 11)
    RelativeOid => AsnTag::new(Universal, 13)
    Time => AsnTag::new(Universal, 14)
    Sequence(_, _, _) | SequenceOf(_, _) => AsnTag::new(Universal, 16)
    Set(_, _, _) | SetOf(_, _) => AsnTag::new(Universal, 17)
    CharacterString => AsnTag::new(Universal, 29)
    Date => AsnTag::new(Universal, 31)
    TimeOfDay => AsnTag::new(Universal, 32)
    DateTime => AsnTag::new(Universal, 33)
    Duration => AsnTag::new(Universal, 34)
    OidIri => AsnTag::new(Universal, 35)
    RelativeOidIri => AsnTag::new(Universal, 36)
    RestrictedString(kind, _, _) =>
      AsnTag::new(Universal, kind.universal_tag_number())
    OpenType => AsnTag::new(Universal, 0)
  }
}

///|
/// Return true when automatic tagging applies to a `SEQUENCE` or `SET` construction
/// per ITU-T X.680 §25.3 / §27.3 (module has `AUTOMATIC TAGS` and no component has an outer tag).
pub fn set_uses_automatic_tags(
  schema : Schema,
  root : Array[SeqField],
  exts : Array[SeqExtension],
) -> Bool {
  if !schema.automatic_tags {
    return false
  }
  for i = 0; i < root.length(); i = i + 1 {
    if has_outer_tag(root[i].field_type) {
      return false
    }
  }
  for i = 0; i < exts.length(); i = i + 1 {
    match exts[i] {
      Single(f) => if has_outer_tag(f.field_type) { return false }
      Group(g) =>
        for j = 0; j < g.length(); j = j + 1 {
          if has_outer_tag(g[j].field_type) {
            return false
          }
        }
    }
  }
  true
}

///|
/// Sort root components of a `SET` into canonical tag order per ITU-T X.691 §21.1 & X.680 §8.6.
/// When `AUTOMATIC TAGS` applies (no explicit component tags), declaration order `[0], [1], ...` is preserved.
pub fn sorted_set_root(
  schema : Schema,
  root : Array[SeqField],
  exts : Array[SeqExtension],
  path : String,
) -> Array[SeqField] raise {
  let out : Array[SeqField] = []
  for i = 0; i < root.length(); i = i + 1 {
    out.push(root[i])
  }
  if set_uses_automatic_tags(schema, root, exts) || out.length() <= 1 {
    return out
  }
  let tags : Array[AsnTag] = []
  for i = 0; i < out.length(); i = i + 1 {
    tags.push(
      canonical_tag_of_type(
        schema,
        out[i].field_type,
        0,
        "\{path}.\{out[i].name}",
      ),
    )
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key_f = out[i]
    let key_t = tags[i]
    let mut j = i - 1
    while j >= 0 && tags[j].compare(key_t) > 0 {
      out[j + 1] = out[j]
      tags[j + 1] = tags[j]
      j = j - 1
    }
    out[j + 1] = key_f
    tags[j + 1] = key_t
  }
  for i = 1; i < tags.length(); i = i + 1 {
    if tags[i - 1].equal(tags[i]) {
      raise make_error(
        SchemaValidate,
        InvalidConstraint,
        0,
        path,
        "SET root components '\{out[i - 1].name}' and '\{out[i].name}' share identical canonical tag \{tags[i].to_string()}",
      )
    }
  }
  out
}

///|
/// Return true when automatic tagging applies to a `CHOICE` construction per ITU-T X.680 §29.2.
pub fn choice_uses_automatic_tags(
  schema : Schema,
  root : Array[ChoiceAlt],
  exts : Array[ChoiceAlt],
) -> Bool {
  if !schema.automatic_tags {
    return false
  }
  for i = 0; i < root.length(); i = i + 1 {
    if has_outer_tag(root[i].alt_type) {
      return false
    }
  }
  for i = 0; i < exts.length(); i = i + 1 {
    if has_outer_tag(exts[i].alt_type) {
      return false
    }
  }
  true
}

///|
/// Sort root alternatives of a `CHOICE` into canonical tag order per ITU-T X.691 §23.1 & X.680 §8.6.
/// When `AUTOMATIC TAGS` applies (no explicit alternative tags), declaration order `[0], [1], ...` is preserved.
pub fn sorted_choice_root(
  schema : Schema,
  root : Array[ChoiceAlt],
  exts : Array[ChoiceAlt],
  path : String,
) -> Array[ChoiceAlt] raise {
  let out : Array[ChoiceAlt] = []
  for i = 0; i < root.length(); i = i + 1 {
    out.push(root[i])
  }
  if choice_uses_automatic_tags(schema, root, exts) || out.length() <= 1 {
    return out
  }
  let tags : Array[AsnTag] = []
  for i = 0; i < out.length(); i = i + 1 {
    tags.push(
      canonical_tag_of_type(
        schema,
        out[i].alt_type,
        0,
        "\{path}.\{out[i].name}",
      ),
    )
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key_a = out[i]
    let key_t = tags[i]
    let mut j = i - 1
    while j >= 0 && tags[j].compare(key_t) > 0 {
      out[j + 1] = out[j]
      tags[j + 1] = tags[j]
      j = j - 1
    }
    out[j + 1] = key_a
    tags[j + 1] = key_t
  }
  for i = 1; i < tags.length(); i = i + 1 {
    if tags[i - 1].equal(tags[i]) {
      raise make_error(
        SchemaValidate,
        InvalidConstraint,
        0,
        path,
        "CHOICE root alternatives '\{out[i - 1].name}' and '\{out[i].name}' share identical canonical tag \{tags[i].to_string()}",
      )
    }
  }
  out
}

///|
/// Return the canonical ascending ASCII code points for an 8-bit known-multiplier string's base alphabet.
/// Returns empty array for `BMPString`, `UniversalString`, and non-known-multiplier string types.
pub fn base_alphabet_codes(kind : StringKind) -> Array[Int32] {
  let out : Array[Int32] = []
  match kind {
    IA5String =>
      for c = 0; c <= 127; c = c + 1 {
        out.push(c)
      }
    VisibleString | ISO646String | GeneralizedTime | UTCTime =>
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
    _ => ()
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
  codes : Array[Int32] // sorted ascending unique code points (empty when range_max >= 0)
  range_max : Int32 // -1 when enumerated in `codes`; 0xFFFF for full BMPString; 0x10FFFF for full UniversalString
  bits_uper : Int32
  bits_aper : Int32
  use_raw_code_uper : Bool
  use_raw_code_aper : Bool
}

///|
/// Check whether `code` belongs to `EffectiveAlphabet`.
pub fn EffectiveAlphabet::contains(
  self : EffectiveAlphabet,
  code : Int32,
) -> Bool {
  if self.range_max >= 0 {
    code >= 0 && code <= self.range_max && !(code >= 0xD800 && code <= 0xDFFF)
  } else {
    sorted_codes_contains(self.codes, code)
  }
}

///|
/// Round bit width `b` up to the next power of 2 for APER (`0, 1, 2, 4, 8, 16, 32`) per X.691 §30.5.2.
fn round_up_pow2(b : Int32) -> Int32 {
  if b <= 0 {
    0
  } else if b == 1 {
    1
  } else if b == 2 {
    2
  } else if b <= 4 {
    4
  } else if b <= 8 {
    8
  } else if b <= 16 {
    16
  } else {
    32
  }
}

///|
/// Check whether `code` is valid in `kind`'s base character set.
fn is_valid_in_base_kind(
  kind : StringKind,
  base : Array[Int32],
  code : Int32,
) -> Bool {
  match kind {
    BMPString =>
      code >= 0 && code <= 0xFFFF && !(code >= 0xD800 && code <= 0xDFFF)
    UniversalString =>
      code >= 0 && code <= 0x10FFFF && !(code >= 0xD800 && code <= 0xDFFF)
    _ => sorted_codes_contains(base, code)
  }
}

///|
/// Compute the effective permitted alphabet and bit widths for a known-multiplier string.
pub fn compute_effective_alphabet(
  kind : StringKind,
  permitted : String?,
  path : String,
) -> EffectiveAlphabet raise {
  if !kind.is_known_multiplier() && !kind.is_visible_time() {
    raise make_error(
      SchemaValidate,
      InvalidConstraint,
      0,
      path,
      "\{kind.to_string()} does not have a known-multiplier permitted alphabet",
    )
  }
  match (kind, permitted) {
    (BMPString, None) =>
      return {
        codes: [],
        range_max: 0xFFFF,
        bits_uper: 16,
        bits_aper: 16,
        use_raw_code_uper: true,
        use_raw_code_aper: true,
      }
    (UniversalString, None) =>
      // ITU-T X.691 §30.5.1 Table 5: unconstrained UniversalString uses 32 bits/char in both UPER & APER
      return {
        codes: [],
        range_max: 0x10FFFF,
        bits_uper: 32,
        bits_aper: 32,
        use_raw_code_uper: true,
        use_raw_code_aper: true,
      }
    _ => ()
  }
  let base = base_alphabet_codes(kind)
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
        if !is_valid_in_base_kind(kind, base, code) {
          raise make_error(
            SchemaValidate,
            InvalidAlphabetChar,
            0,
            path,
            "character '\{ch}' (U+\{code}) is not valid in \{kind.to_string()} base alphabet",
          )
        }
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
  let max_code_u64 = codes[n - 1].to_int64().reinterpret_as_uint64()
  // X.691 §30.5.3: if max_code < 2^b, encode character's canonical code point directly;
  // otherwise encode its 0-based index in the sorted effective alphabet.
  let use_raw_code_uper = bits_uper > 0 && max_code_u64 < 1UL << bits_uper
  let use_raw_code_aper = bits_aper > 0 && max_code_u64 < 1UL << bits_aper
  {
    codes,
    range_max: -1,
    bits_uper,
    bits_aper,
    use_raw_code_uper,
    use_raw_code_aper,
  }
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
