# Architecture & Design (`docs/DESIGN.md`)

## Overview

`SongYZZZ/moon-asn1per` is organized as a layered, pure MoonBit library with zero external runtime dependencies. Every layer enforces explicit resource limits (`CodecBudget`) and propagates errors internally via `raise` while converting all public boundaries to `Result[T, PerError]`.

```text
  .asn Text ──▶ asn_parser.mbt ──▶ Schema (schema.mbt) ──▶ inspector.mbt (validate/print)
                                            │                     │
                                            │                     ▼
                                            │              schema_diff.mbt (v1 -> v2 compat)
                                            ▼
  JSON Text ──▶ value.mbt (strict JSON) ──▶ PerValue ──▶ encoder.mbt ──▶ bitstream.mbt ──▶ Bytes + BitTrace
                                                ▲                                             │
                                                └──────────── decoder.mbt ◀───────────────────┘
                                                                  │
                                                          per_length.mbt
                                              (X.691 whole numbers, length determinants,
                                                  16K..64K fragmentation, Open Types)
```

## Module Breakdown

| File | Responsibility |
|------|----------------|
| `version.mbt` | Single source of truth `library_version()` (`"0.2.0"`), mirrored in `moon.mod`. |
| `error.mbt` | Structured `PerError(stage, kind, bit_offset, path, message)` with `PerErrorStage` and `PerErrorKind`. |
| `budget.mbt` | `CodecBudget` limits (`max_bits`, `max_depth`, `max_items`, `max_fragments`, `max_string_len`, `strict_trailing_zero_bits`) and `PerVariant` (`Uper` / `Aper`). |
| `bitstream.mbt` | MSB-first `BitWriter` & `BitReader`, octet-aligned fast paths, `align_to_octet`, strict trailing zero-bit verification, and hex utilities. |
| `per_length.mbt` | ITU-T X.691 §11.4–§11.9 primitives: two's-complement minimal octets, constrained/normally-small/semi-constrained/unconstrained whole numbers, length determinants, 16K–64K fragmentation, and Open Type wrappers. |
| `schema.mbt` | `AsnType`, `SizeConstraint`, `IntConstraint`, `StringKind`, `SeqField`, `SeqExtension`, `ChoiceAlt`, `Schema`, effective permitted alphabet calculation (`compute_effective_alphabet`), and `BitTraceEntry`. |
| `inspector.mbt` | `validate_schema` (duplicate definitions/fields, invalid bounds, unknown `TypeRef`, unguarded recursion cycles), canonical ASN.1 printer (`format_schema`), and bit-trace renderers (`format_trace_table`, `format_trace_json`). |
| `schema_diff.mbt` | `diff_schemas(v1, v2)` wire-level compatibility analyzer distinguishing breaking root mutations from safe Open Type extensions. |
| `asn_parser.mbt` | Lexer & recursive-descent parser for ASN.1 modules (`DEFINITIONS AUTOMATIC TAGS ::= BEGIN ... END`, comments, `SIZE`, `FROM`, `OPTIONAL`, `DEFAULT`, `...`, `[[ ... ]]`). |
| `value.mbt` | Typed `PerValue` DOM, structural equality, strict RFC 8259 integer-only JSON parser, canonical JER-style JSON serializer, and schema-directed `validate_value`. |
| `encoder.mbt` / `decoder.mbt` | Full UPER & APER codec engines with optional contiguous `BitTraceEntry` recording and v2→v1 unknown Open Type skipping. |
| `cli.mbt` + `cmd/main/` | Pure testable `run_cli(args)` + cross-target `strip_program_name` and `#cfg(target=...)` process exit adapters for `native`, `js`, and `wasm-gc`. |

## Key Engineering Decisions

1. **Unsigned `UInt64` Constrained Span Arithmetic**: For any `Int64` bounds `lb <= ub`, computing `range_minus_1 = ub.reinterpret_as_uint64() - lb.reinterpret_as_uint64()` and `delta = v.reinterpret_as_uint64() - lb.reinterpret_as_uint64()` is exact across the entire 64-bit signed integer domain without intermediate signed overflow.
2. **Unified UPER & APER Engine**: Both encoding variants share the same type-dispatch logic parameterized by `PerVariant`, keeping APER's octet-alignment thresholds (X.691 §11.5.7, §16.9–11, §17.6–8, §30.5.2/§30.5.7) localized and auditable.
3. **Open Type Isolation**: Extension additions and `[[ ... ]]` extension groups encode into an isolated temporary `BitWriter` (same `PerVariant`), finalize per §11.1 (0-bit payload → single `0x00` octet), and wrap as an unconstrained octet sequence. On decode, unknown future extensions are consumed by length determinant alone, preserving forward compatibility.
4. **Cross-Target Determinism**: No wall-clock timers, OS file descriptors, C stubs, or non-deterministic random generators exist in the core library or test suite.
