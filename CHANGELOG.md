# Changelog

All notable changes to `SongYZZZ/moon-asn1per` are documented in this file.

## [0.3.2] - 2026-12-26

### Added
- **`.asn` named integer value constant resolution (`asn_parser.mbt`)**: supported module-level integer value assignments (`maxNROfCells INTEGER ::= 32`, `aliasMax INTEGER ::= maxNROfCells`) across `INTEGER (min..max)` value-range constraints, `SIZE (min..max)` bounds, and `DEFAULT` field clauses.
- **ITU-T X.680 §38/§46/§47 & X.690 §11.7/§11.8 calendar & `CANONICAL-PER` time validation (`real_oid.mbt`, `encoder.mbt`, `decoder.mbt`)**: added `validate_generalized_time`, `validate_utc_time`, `validate_duration_syntax`, and `validate_time_syntax` enforcing Gregorian leap-year calendar validity, timezone offset ranges, `CANONICAL-PER` (`CanonicalUper` / `CanonicalAper`) mandatory UTC `'Z'` & trailing-fractional-zero rejection on `GeneralizedTime` / `UTCTime`, and ISO 8601 unit ordering on `DURATION` (`P...T...` / `PnW`) and `TIME`.
- **Toolchain & test suite update**: updated `.mbti` interface snapshots for `moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`, expanding tests to **252/252** across `native`, `js`, and `wasm-gc` (`--deny-warn`) alongside **128/128** `asn1tools 0.169.0` differential verification.

## [0.3.1] - 2026-12-20

### Fixed
- **ITU-T X.691 / X.690 / ISO 8601 / RFC 8259 red-team boundary hardening**:
  - Enforced `SemiConstrained(min, ext)` (`SIZE (min..MAX)`) and large `Bounded(min, max >= 65536, ext)` root size bounds on PER decode across `BIT STRING`, `OCTET STRING`, `RestrictedString`, `SEQUENCE OF`, and `SET OF` (`decoder.mbt`).
  - Added strict `CANONICAL-PER` (`CanonicalUper` / `CanonicalAper`) decode verification for `SET OF` padded-octet ascending order (`decoder.mbt`, X.691 §22.1) and ISO 6093 NR3 base-10 decimal `REAL` (`real_oid.mbt`, X.690 §11.3.2).
  - Enforced X.680 §51.5 character-count `SIZE` bounds on `UTF8String` and non-known-multiplier character strings across `validate_value`, `encode_per`, and `decode_per` while preserving X.691 §30.6 unconstrained octet-length wire framing.
  - Added Gregorian calendar leap-year day checks and `24:00:00` upper-bound validation on `DATE`, `TIME-OF-DAY`, and `DATE-TIME`, rejected leading zeros in named curly-brace OID arcs (`{ iso(1) member-body(02) }`), and added UTF-16 surrogate-pair (`\uD800..\uDBFF\uDC00..\uDFFF`) JSON string decoding (`real_oid.mbt`, `value.mbt`).

### Added
- Expanded `redteam_boundary_test.mbt` (**249/249** tests passing across `native`, `js`, and `wasm-gc`), added subpackage `README.md` documentation for `cmd/main` and all 12 `examples/*` packages on Mooncakes, and upgraded CI to `hustcer/setup-moonbit@v1.27`.

## [0.3.0] - 2026-12-11

### Added
- **ITU-T X.691 §15 `REAL`**: Binary base-2 odd-mantissa normalization (X.690 §11.3.1), decoder support for binary bases 2/8/16, scale factor `F` (`0..3`), multi-octet signed exponents, special octets (`+0.0` empty, `+INF` `0x40`, `-INF` `0x41`, `NaN` `0x42`, `-0.0` `0x43`), and ISO 6093 NR1/NR2/NR3 decimal `REAL (WITH COMPONENTS { ..., base(10) })` encoding/decoding, plus JSON number and special-string bridge (`"INF"`, `"-INF"`, `"NaN"`, `"-0.0"`).
- **ITU-T X.691 §24–§26 `OBJECT IDENTIFIER`, `RELATIVE-OID`, `OID-IRI`, `RELATIVE-OID-IRI`**: Arbitrary-precision decimal base-128 big-endian VLQ encoding/decoding (supporting >64-bit UUID arcs), `{ iso(1) member-body(2) ... }` literal parsing, strict first-arc range and minimal-VLQ validation, and IRI `/arc` syntax checking.
- **ITU-T X.691 §21–§22 `SET`, `SET OF`, ASN.1 Tagging & `CANONICAL-PER`**: Module tagging modes (`AUTOMATIC TAGS`, `IMPLICIT TAGS`, `EXPLICIT TAGS`), field/type tags (`Universal`, `Application`, `ContextSpecific`, `Private`), X.680 §8.6 canonical tag derivation and `SET`/`CHOICE` sorting, four `PerVariant` modes (`Uper`, `Aper`, `CanonicalUper`, `CanonicalAper`), Canonical `SET OF` padded-octet lexicographical sorting (§22.1), and Canonical `DEFAULT` value omission (§19.5).
- **ITU-T X.691 §16–§17 Named-Bit `BIT STRING` & `CONTAINING` Subtypes**: Named-bit parsing (`BIT STRING { read(0), ... }`), trailing-zero stripping down to `lb` (§16.2–§16.3), JSON named-flag array bridge, and `(CONTAINING TargetType)` subtypes on `BIT STRING` and `OCTET STRING`.
- **ITU-T X.691 §27–§31 Strings, Time Types & Associated Types**: Added `BMPString` (16-bit UCS-2), `UniversalString` (32-bit UCS-4 via 64-bit bitstream helpers), `ISO646String`, `GeneralString`, `GraphicString`, `TeletexString`/`T61String`, `VideotexString`, `ObjectDescriptor`, `GeneralizedTime`, `UTCTime`, `TIME`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, `DURATION` (including §31.3 associated encodings), plus `EXTERNAL`, `EMBEDDED PDV`, and `CHARACTER STRING`.
- **Parameterized Types & Information Object Classes (`CLASS`)**: Template expansion (`Envelope { Payload }`), standalone `OpenType`/`ANY` helpers (`encode_open_type_value`, `decode_open_type_value`), and `CLASS { &id ..., &Type } WITH SYNTAX` open-type field parsing.
- **Examples, Tests, Differential Oracle & Conformance Matrices**:
  - Added `examples/real_and_oid` and `examples/set_and_strings` (12 runnable examples total).
  - Added `real_oid_test.mbt` (25 tests), `set_strings_ioc_test.mbt` (21 tests), and `redteam_boundary_test.mbt` (11 tests), reaching `247/247` tests across `native`, `js`, and `wasm-gc` (`--deny-warn`).
  - Expanded `scripts/diff_asn1tools.py` from 80 to **128 cases** (`64` UPER + `64` APER, `128/128` passing vs `asn1tools 0.169.0`).
  - Added `NOTICE`, `docs/CONFORMANCE.md` (8-column clause-by-clause conformance matrix), and `docs/REQUIREMENTS_TRACEABILITY.md` (9-column requirement traceability matrix).

### Changed
- Aligned root `LICENSE` byte-for-byte with the verbatim official Apache-2.0 text (SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) and enforced check in `.github/workflows/ci.yml`.
- Updated CI workflow to run `--release` builds across all 3 targets, execute compiled native CLI binary subcommand & exit-code checks, run all 12 examples, run the 128-case differential suite, and verify `SongYZZZ/moon-asn1per@0.3.0`.
- Bumped `library_version()` and `moon.mod` to `0.3.0` on official toolchain `moonc v1.0.0-rc2+ca74ebe6d`.

## [0.2.0] - 2026-12-09

### Added
- Wire-compatibility `diff_schemas(v1, v2)` analyzer (`schema_diff.mbt`) detecting breaking root changes vs forward-compatible Open Type extensions.
- Exhaustive extension compatibility tests (`v2` → `v1` unknown Open Type skipping for single additions and `[[ ... ]]` extension groups) across UPER and APER.
- Full 16K/32K/48K/64K fragmentation boundary tests (`16383`, `16384`, `16385`, `32768`, `49152`, `65536`, `70000`) on `OCTET STRING`, `BIT STRING`, `IA5String`, and `SEQUENCE OF`.
- 5 additional runnable examples (`extensible_open_type`, `permitted_alphabet`, `fragmentation_16k`, `asn_parser_cli`, `adversarial_budget`), bringing the total to 10.
- Fixed-seed deterministic Park–Miller PRNG property tests (`1,200` randomized round-trip and compatibility iterations) and adversarial malformed-input harness (`300` fuzz buffers, full truncation & bit-flip sweeps, budget bombs).
- Live 80-case external differential oracle (`scripts/diff_asn1tools.py`) verified (`80/80`) byte-for-byte against `asn1tools 0.169.0` with reproducible output in `docs/interop-results.json`.
- Real cross-target release benchmarks (`docs/BENCHMARKS.md`), verification automation (`scripts/verify_all.ps1`, `scripts/count_code.py`), GitHub Actions CI (`.github/workflows/ci.yml`), and documentation suite (`docs/`).

### Changed
- Bumped library single source of truth (`library_version()`) and `moon.mod` to `0.2.0`.

## [0.1.0] - 2026-12-09

### Added
- Initial pure MoonBit ITU-T X.691 UPER & APER runtime with zero external dependencies and zero C FFI.
- MSB-first checked `BitWriter` and `BitReader` with `CodecBudget` resource limits and strict trailing zero-bit verification.
- X.691 constrained, normally-small, semi-constrained, and unconstrained whole numbers plus length determinants with 16K–64K fragmentation.
- ASN.1 Schema AST, static validator (including unguarded recursion cycle detection), canonical schema printer, and `.asn` module lexer/parser.
- Typed `PerValue` DOM, strict JSON parser/serializer, and field-level `BitTraceEntry` bit-offset tracer.
- Cross-target CLI (`cmd/main`) working identically on `native`, `js`, and `wasm-gc`, plus 5 initial runnable examples (`basic_uper`, `v2x_cam`, `rrc_choice`, `aper_aligned`, `bit_trace`).
