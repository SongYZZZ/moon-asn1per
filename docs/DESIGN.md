# Architecture & Design (`docs/DESIGN.md`)

## Overview

`SongYZZZ/moon-asn1per` (`v0.3.0`) is organized as a layered, pure MoonBit library with zero external runtime dependencies. Every layer enforces explicit resource limits (`CodecBudget`) and propagates errors internally via `raise` while converting all public boundaries to `Result[T, PerError]`.

```text
  .asn Text ──▶ asn_parser.mbt ──▶ Schema (schema.mbt) ──▶ inspector.mbt (validate/print)
               (tags, templates,             │                     │
                CLASS &Type)                 │                     ▼
                                             │              schema_diff.mbt (v1 -> v2 compat)
                                             ▼
  JSON Text ──▶ value.mbt (JSON bridge) ──▶ PerValue ──▶ encoder.mbt ──▶ bitstream.mbt ──▶ Bytes + BitTrace
                                                ▲      (UPER/APER/CUPER/CAPER)                  │
                                                └──────────── decoder.mbt ◀─────────────────────┘
                                                                  │
                                                   per_length.mbt + real_oid.mbt
                                           (X.691 whole numbers, 16K..64K fragmentation,
                                            REAL binary/decimal, arbitrary-arc OID VLQ,
                                            IRI syntax, named bits, §31 DATE/TIME)
```

## Module Breakdown (14 Core `.mbt` Files)

| File | Responsibility |
| --- | --- |
| `version.mbt` | Single source of truth `library_version()` (`"0.3.0"`), mirrored in `moon.mod`. |
| `error.mbt` | Structured `PerError(stage, kind, bit_offset, path, message)` with `PerErrorStage` and `PerErrorKind`. |
| `budget.mbt` | `CodecBudget` limits (`max_bits`, `max_depth`, `max_items`, `max_fragments`, `max_string_len`, `strict_trailing_zero_bits`) and 4-mode `PerVariant` (`Uper`, `Aper`, `CanonicalUper`, `CanonicalAper`). |
| `bitstream.mbt` | MSB-first `BitWriter` & `BitReader` (including 32/64-bit `write_bits_u64` / `read_bits_u64` for `UniversalString`), octet-aligned fast paths, `align_to_octet`, strict trailing zero-bit verification, and hex utilities. |
| `per_length.mbt` | ITU-T X.691 §11.4–§11.9 primitives: two's-complement minimal octets, constrained/normally-small/semi-constrained/unconstrained whole numbers, length determinants, 16K–64K fragmentation, and Open Type wrappers. |
| `real_oid.mbt` | ITU-T X.691 §15 `REAL` (X.690 §11.3.1 binary base-2 odd-mantissa normalization, base 2/8/16 & scale factor `F` decoding, ISO 6093 NR1/NR2/NR3 decimal `base(10)`, `+0.0`/`-0.0`/`±INF`/`NaN`), §24–§26 `OBJECT IDENTIFIER` & `RELATIVE-OID` arbitrary-precision decimal base-128 VLQ + `OID-IRI`/`RELATIVE-OID-IRI` validation, §16 named-bit trailing-zero normalization, and §31 `DATE` / `TIME-OF-DAY` / `DATE-TIME` parsers/formatters. |
| `schema.mbt` | `AsnType`, `AsnTag`, `TagClass`, `TaggingMode`, `SizeConstraint`, `IntConstraint`, `StringKind` (15 string/time varieties), `SeqField`, `SeqExtension`, `ChoiceAlt`, `Schema`, effective permitted alphabet calculation (`compute_effective_alphabet`), canonical tag derivation (`canonical_tag_of_type`), `SET`/`CHOICE` canonical sorting, X.691 §28–§29 associated types, and `BitTraceEntry`. |
| `inspector.mbt` | `validate_schema` (duplicate definitions/fields, invalid bounds, unknown `TypeRef`, unguarded recursion cycles), canonical ASN.1 printer (`format_schema`), and bit-trace renderers (`format_trace_table`, `format_trace_json`). |
| `schema_diff.mbt` | `diff_schemas(v1, v2)` wire-level compatibility analyzer distinguishing breaking root mutations from safe Open Type extensions across `SEQUENCE`, `SET`, `CHOICE`, `REAL`, `OID`, and string types. |
| `asn_parser.mbt` | Lexer & recursive-descent parser for ASN.1 modules (`AUTOMATIC`/`IMPLICIT`/`EXPLICIT TAGS`, explicit/implicit `[UNIVERSAL/APPLICATION/PRIVATE/context n]` tags, `REAL`, `OID` `{ iso(1) ... }` literals, named-bit `BIT STRING`, `CONTAINING`, parameterized types `T { Param }`, and `CLASS { &id ..., &Type }`). |
| `value.mbt` | Typed `PerValue` DOM (`RealVal`, `OidVal`, etc.), structural equality (`-0.0` vs `+0.0` and `NaN` aware), RFC 8259 JSON parser & special float/OID/named-bit bridge, canonical JSON serializer, and schema-directed `validate_value`. |
| `encoder.mbt` / `decoder.mbt` | Unified BASIC/CANONICAL × UPER/APER codec engines with Canonical `DEFAULT` omission (§19.5), Canonical `SET OF` padded-octet lexicographical sorting (§22.1), `CONTAINING` & `OpenType` helpers, contiguous `BitTraceEntry` recording, and v2→v1 unknown Open Type skipping. |
| `cli.mbt` + `cmd/main/` | Pure testable `run_cli(args)` + cross-target `strip_program_name` and `#cfg(target=...)` process exit adapters for `native`, `js`, and `wasm-gc`. |

## Key Engineering Decisions

1. **Unsigned `UInt64` Constrained Span Arithmetic**: For any `Int64` bounds `lb <= ub`, computing `range_minus_1 = ub.reinterpret_as_uint64() - lb.reinterpret_as_uint64()` and `delta = v.reinterpret_as_uint64() - lb.reinterpret_as_uint64()` is exact across the entire 64-bit signed integer domain without intermediate signed overflow.
2. **Exact IEEE-754 Bitwise `REAL` Normalization**: Finite non-zero `Double` values are decomposed via `reinterpret_as_uint64()` into sign, biased exponent, and 53-bit significand (including subnormals), then right-shifted until the integer mantissa `M` is strictly odd (`|v| = M * 2^E`), directly satisfying X.690 §11.3.1 without floating-point rounding drift.
3. **Arbitrary-Precision Decimal VLQ for OIDs**: Because ASN.1 UUID-backed OIDs (such as `2.25.<128-bit-integer>`) exceed `UInt64`, `real_oid.mbt` performs decimal string division-by-128 and multiplication-by-128 directly, supporting arbitrarily large OID arcs without external big-integer dependencies.
4. **Unified Four-Variant Engine**: `Uper`, `Aper`, `CanonicalUper`, and `CanonicalAper` share one type-dispatch pipeline parameterized by `variant.is_aligned()` and `variant.is_canonical()`, keeping APER alignment thresholds and Canonical PER sorting/omission rules localized and auditable.
5. **Cross-Target Determinism**: No wall-clock timers, OS file descriptors, C stubs, or non-deterministic random generators exist in the core library or test suite.
