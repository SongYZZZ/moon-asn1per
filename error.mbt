///|
/// Processing stage where an ASN.1 PER error occurred.
pub(all) enum PerErrorStage {
  SchemaParse
  SchemaValidate
  JsonParse
  ValueValidate
  Encode
  Decode
  Bitstream
  Budget
}

///|
/// Convert `PerErrorStage` to a stable ASCII identifier.
pub fn PerErrorStage::to_string(self : PerErrorStage) -> String {
  match self {
    SchemaParse => "SchemaParse"
    SchemaValidate => "SchemaValidate"
    JsonParse => "JsonParse"
    ValueValidate => "ValueValidate"
    Encode => "Encode"
    Decode => "Decode"
    Bitstream => "Bitstream"
    Budget => "Budget"
  }
}

///|
/// Structured error category for programmatic error handling.
pub(all) enum PerErrorKind {
  SyntaxError
  DuplicateDefinition
  DuplicateField
  UnknownTypeRef
  RecursiveType
  InvalidConstraint
  TypeMismatch
  MissingField
  UnknownField
  UnknownAlternative
  OutOfRange
  InvalidAlphabetChar
  UnexpectedEof
  NonZeroTrailingBits
  InvalidLengthDeterminant
  InvalidExtension
  BudgetExceeded
  IntegerOverflow
  InvalidHex
  UnsupportedFeature
}

///|
/// Convert `PerErrorKind` to a stable ASCII identifier.
pub fn PerErrorKind::to_string(self : PerErrorKind) -> String {
  match self {
    SyntaxError => "SyntaxError"
    DuplicateDefinition => "DuplicateDefinition"
    DuplicateField => "DuplicateField"
    UnknownTypeRef => "UnknownTypeRef"
    RecursiveType => "RecursiveType"
    InvalidConstraint => "InvalidConstraint"
    TypeMismatch => "TypeMismatch"
    MissingField => "MissingField"
    UnknownField => "UnknownField"
    UnknownAlternative => "UnknownAlternative"
    OutOfRange => "OutOfRange"
    InvalidAlphabetChar => "InvalidAlphabetChar"
    UnexpectedEof => "UnexpectedEof"
    NonZeroTrailingBits => "NonZeroTrailingBits"
    InvalidLengthDeterminant => "InvalidLengthDeterminant"
    InvalidExtension => "InvalidExtension"
    BudgetExceeded => "BudgetExceeded"
    IntegerOverflow => "IntegerOverflow"
    InvalidHex => "InvalidHex"
    UnsupportedFeature => "UnsupportedFeature"
  }
}

///|
/// Structured error payload raised internally and converted to `Result[T, PerError]`
/// at every public API boundary.
pub suberror PerError {
  PerError(PerErrorStage, PerErrorKind, Int32, String, String)
}

///|
/// Return the error stage.
pub fn PerError::stage(self : PerError) -> PerErrorStage {
  match self {
    PerError(stage, _, _, _, _) => stage
  }
}

///|
/// Return the error kind.
pub fn PerError::kind(self : PerError) -> PerErrorKind {
  match self {
    PerError(_, kind, _, _, _) => kind
  }
}

///|
/// Return the bit offset (or character offset for parser stages) where the error occurred.
pub fn PerError::bit_offset(self : PerError) -> Int32 {
  match self {
    PerError(_, _, bit_offset, _, _) => bit_offset
  }
}

///|
/// Return the logical field or type path (e.g. `CAM.header.protocolVersion`).
pub fn PerError::path(self : PerError) -> String {
  match self {
    PerError(_, _, _, path, _) => path
  }
}

///|
/// Return the human-readable diagnostic message.
pub fn PerError::message(self : PerError) -> String {
  match self {
    PerError(_, _, _, _, message) => message
  }
}

///|
/// Render a single-line human-readable error summary.
pub fn PerError::to_display(self : PerError) -> String {
  let stage = self.stage().to_string()
  let kind = self.kind().to_string()
  let off = self.bit_offset()
  let path = self.path()
  let msg = self.message()
  if path.length() == 0 {
    "[\{stage}/\{kind}@\{off}] \{msg}"
  } else {
    "[\{stage}/\{kind}@\{off} \{path}] \{msg}"
  }
}

///|
/// Internal helper to construct a `PerError`.
fn make_error(
  stage : PerErrorStage,
  kind : PerErrorKind,
  bit_offset : Int32,
  path : String,
  message : String,
) -> PerError {
  PerError(stage, kind, bit_offset, path, message)
}

///|
/// Internal boundary helper to recover `PerError` from a caught `Error`.
fn unwrap_per_error(e : Error) -> PerError {
  match e {
    PerError(stage, kind, bit_offset, path, message) =>
      PerError(stage, kind, bit_offset, path, message)
    _ =>
      abort(
        "internal error: unexpected non-PerError propagated to Result boundary",
      )
  }
}
