# `SongYZZZ/moon-asn1per`

[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](./LICENSE)

Pure MoonBit **ITU-T X.691 (02/2021) | ISO/IEC 8825-2 ASN.1 Packed Encoding Rules (`BASIC-PER` & `CANONICAL-PER` × `UNALIGNED` & `ALIGNED`)** schema runtime, `.asn` module parser, bit-level codec, bit-offset tracer, schema compatibility diff checker, canonical JSON bridge, and cross-target CLI.

- **Standard Target & Conformance**: Targets all built-in ASN.1 data types and `BASIC-PER` / `CANONICAL-PER` (`UPER`, `APER`, `CUPER`, `CAPER`) encoding rules specified in **ITU-T Recommendation X.691 (02/2021) | ISO/IEC 8825-2**, without excluding required X.691 types; any deviation from X.691 is treated as a defect. Clause-by-clause implementation and verification status is documented in [docs/CONFORMANCE.md](./docs/CONFORMANCE.md), and end-to-end requirement verification is tracked in [docs/REQUIREMENTS_TRACEABILITY.md](./docs/REQUIREMENTS_TRACEABILITY.md).
- **Zero external third-party dependencies** (only `moonbitlang/core` built-in packages, zero C FFI).
- **Verified across all 3 MoonBit targets**: `native`, `js`, and `wasm-gc` (`252/252` tests passing and Debug & `--release` builds succeeding on all 3 targets with `--deny-warn` under `moonc v1.0.0-rc3+59b6157b9`).
- **Externally cross-checked**: `128/128` (`100.0%`) differential pass against Python `asn1tools 0.169.0` across `64` UPER + `64` APER cases (covering `REAL`, `OBJECT IDENTIFIER`, `SET` automatic/explicit tags, `SET OF`, `BMPString`, `UniversalString`, `GeneralizedTime`, `UTCTime`, `DATE`/`TIME-OF-DAY`/`DATE-TIME`, named-bit `BIT STRING`, parameterized types, 16K/32K fragmentation, `FROM(...)` alphabets, `[[ ... ]]` extension groups, V2X CAM, 5G NR RRC, S1AP, and Aviation CPDLC).

## Installation

```bash
moon add SongYZZZ/moon-asn1per
```

Import in your `moon.pkg`:

```text
import {
  "SongYZZZ/moon-asn1per" @per,
}
```

## Quick Start

```moonbit
fn main {
  let asn =
    #|BasicDemo DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Telemetry ::= SEQUENCE {
    #|    deviceId INTEGER (0..1023),
    #|    healthy BOOLEAN,
    #|    tempC INTEGER (-40..125),
    #|    voltage REAL,
    #|    protocol OBJECT IDENTIFIER,
    #|    batteryPct INTEGER (0..100) OPTIONAL
    #|  }
    #|END
  let json =
    "{\"deviceId\":512,\"healthy\":true,\"tempC\":24,\"voltage\":3.75,\"protocol\":\"1.2.840.113549\",\"batteryPct\":87}"
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println(e.to_display())
      return
    }
  }
  let budget = @per.CodecBudget::default()
  match @per.encode_json_per(schema, "Telemetry", json, @per.variant_cuper(), budget) {
    Ok(enc) => {
      println("CUPER hex (\{enc.total_bits} bits): \{@per.bytes_to_hex(enc.bytes)}")
      println(@per.format_trace_table(enc.trace))
    }
    Err(e) => println(e.to_display())
  }
}
```

Example output from `moon run examples/basic_uper`:

```text
Input JSON (58 bytes): {"deviceId":512,"healthy":true,"tempC":24,"batteryPct":87}
UPER hex (4 bytes, 27 bits): c0140ae0
Decoded JSON: {"deviceId":512,"healthy":true,"tempC":24,"batteryPct":87}
```

## Capabilities

| Area | Supported Features |
| --- | --- |
| **Encoding Variants** | `BASIC-PER` & `CANONICAL-PER` × `UNALIGNED` & `ALIGNED` (`Uper` / `Aper` / `CanonicalUper` / `CanonicalAper`, CLI `--variant uper\|aper\|cuper\|caper`) per ITU-T X.691 §10–§11 |
| **Scalar, `REAL` & OID Types** | `BOOLEAN`, `NULL`, `INTEGER` (constrained `lb..ub`, extensible `lb..ub, ...`, semi-constrained `lb..MAX`, unconstrained 2's complement), `ENUMERATED` (sorted root + `...`), `REAL` (X.691 §15 / X.690 §11.3.1 binary base-2 odd-mantissa normalization, base 2/8/16 & scale factor `F` decode, ISO 6093 NR1/NR2/NR3 decimal `base(10)`, `+0.0`, `-0.0`, `+INF`, `-INF`, `NaN`), `OBJECT IDENTIFIER` (arbitrary-precision decimal VLQ & `{ iso(1) ... }` literals), `RELATIVE-OID`, `OID-IRI`, `RELATIVE-OID-IRI` |
| **Bit & Octet Strings** | `BIT STRING` (fixed/variable/extensible/fragmented, named-bit `BIT STRING { read(0), ... }` trailing-zero stripping per X.691 §16.2–§16.3, `(CONTAINING TargetType)` per §16.4), `OCTET STRING` (fixed/variable/extensible/fragmented, `(CONTAINING TargetType)` per §17.3) |
| **Character Strings, Time & Associated Types** | Known-multiplier strings (`NumericString`, `PrintableString`, `VisibleString`, `ISO646String`, `IA5String`, `BMPString`, `UniversalString`) with `FROM(...)` permitted alphabet compaction & APER alignment; non-known-multiplier strings (`UTF8String`, `GeneralString`, `GraphicString`, `TeletexString`/`T61String`, `VideotexString`, `ObjectDescriptor`); time types (`GeneralizedTime`, `UTCTime`, `TIME`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, `DURATION` per X.691 §27 & §31); associated types (`EXTERNAL`, `EMBEDDED PDV`, `CHARACTER STRING` per X.691 §28–§29) |
| **Constructed, Tagged, Parameterized & Open Types** | `SEQUENCE` (`OPTIONAL`/`DEFAULT` bitmap, Canonical `DEFAULT` omission per §19.5, `...`, `[[ ... ]]` extension groups, v2→v1 unknown Open Type skipping), `SEQUENCE OF`, `SET` (canonical tag ordering across `Universal < Application < ContextSpecific < Private` under `AUTOMATIC`/`IMPLICIT`/`EXPLICIT TAGS` per §21), `SET OF` (Canonical PER padded-octet lexicographical sorting per §22.1), `CHOICE`, standalone `OpenType`/`ANY`, parameterized ASN.1 types (`Envelope { Payload }`), and Information Object Classes (`CLASS { &id ..., &Type }`) |
| **Schema Tooling & Safety** | `.asn` module lexer & parser, static validator (duplicate defs/fields, invalid bounds, missing refs, unguarded recursion cycles), canonical schema printer, PER wire-compatibility `diff_schemas`, field-level `BitTraceEntry` offset table/JSON, structured `PerError`, `CodecBudget` guards |

## Public API Overview

- **Version & Variant**: `library_version()`, `variant_uper()`, `variant_aper()`, `variant_cuper()`, `variant_caper()`, `parse_variant(name)`
- **Schema & Tagging**: `parse_asn1_module(src)`, `parse_asn1_module_unchecked(src)`, `validate_schema(schema)`, `format_schema(schema)`, `diff_schemas(v1, v2)`, `canonical_tag_of_type(...)`
- **Value, `REAL`/`OID` & JSON Bridge**: `parse_json_value(json)`, `value_to_json(val)`, `validate_value(schema, root, val, budget)`, `per_value_equal(a, b)`, `bytes_to_hex(bytes)`, `hex_to_bytes(hex)`, `encode_real_binary_octets(v)`, `encode_real_decimal_octets(v)`, `encode_oid_octets(...)`
- **Codec, Open Types & Tracer**: `encode_per(...)`, `encode_per_with_trace(...)`, `encode_json_per(...)`, `decode_per(...)`, `decode_per_with_trace(...)`, `decode_per_to_json(...)`, `encode_open_type_value(...)`, `decode_open_type_value(...)`, `format_trace_table(entries)`, `format_trace_json(entries)`
- **CLI Dispatch**: `run_cli(args)`, `strip_program_name(args)`

## CLI Usage

The CLI runs identically on `native`, `js`, and `wasm-gc` (both via `moon run` and compiled `--release` artifacts):

```bash
moon run --target native cmd/main -- version
moon run --target js cmd/main -- help
moon run --target wasm-gc cmd/main -- bench 1000
moon run --target native cmd/main -- encode --variant cuper "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), r REAL, oid OBJECT IDENTIFIER } END" P '{"id":10,"r":1.5,"oid":"1.2.840.113549"}'
moon run --target native cmd/main -- decode --variant cuper "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), r REAL, oid OBJECT IDENTIFIER } END" P a0380ff03062a864886f70d0
moon run --target native cmd/main -- trace --variant cuper --format table "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), ok BOOLEAN } END" P '{"id":10,"ok":true}'
```

### Windows PowerShell 5.1

In Windows PowerShell 5.1, escape inner double quotes as `\"` when passing inline JSON to native executables:

```powershell
moon build --target native --release
.\_build\native\release\build\cmd\main\main.exe version
.\_build\native\release\build\cmd\main\main.exe encode --variant cuper "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), r REAL, oid OBJECT IDENTIFIER } END" P '{\"id\":10,\"r\":1.5,\"oid\":\"1.2.840.113549\"}'
```

## Runnable Examples (12)

Run any example with `moon run examples/<name>`:

1. `examples/basic_uper` — Constrained `INTEGER`, `BOOLEAN`, and `OPTIONAL` UPER round-trip
2. `examples/v2x_cam` — ETSI ITS CAM-style nested V2X payload (`251 B` JSON → `23 B` UPER, ~90.8% reduction)
3. `examples/rrc_choice` — 5G NR RRC-style extensible `CHOICE`, `ENUMERATED`, and `BIT STRING`
4. `examples/aper_aligned` — Side-by-side UPER vs APER byte-alignment comparison
5. `examples/bit_trace` — Contiguous field-level bit-offset table inspection
6. `examples/extensible_open_type` — Forward compatibility: v2 payload with single & `[[ ... ]]` group extensions decoded by v1 schema + `diff_schemas`
7. `examples/permitted_alphabet` — `FROM(...)` permitted alphabet compaction (`"DEADBEEF0123"` → 48 bits `deadbeef0123`)
8. `examples/fragmentation_16k` — 16K/32K length fragmentation & reassembly on `OCTET STRING`
9. `examples/asn_parser_cli` — Aviation CPDLC-style module validation and UPER/APER CLI pipeline
10. `examples/adversarial_budget` — Rejecting truncated streams, non-zero padding bits, range overflows, and depth/bit bombs
11. `examples/real_and_oid` — ITU-T X.691 §15 `REAL` (binary, decimal `base(10)`, `-0.0`, `±INF`, `NaN`) and §24–§26 `OBJECT IDENTIFIER` / `RELATIVE-OID` / `OID-IRI`
12. `examples/set_and_strings` — `SET` canonical tag ordering, `SET OF` Canonical-PER sorting, `BMPString`/`UniversalString`/`GeneralizedTime`, named-bit `BIT STRING`, and parameterized ASN.1 types

## Verification Summary (Measured on `v0.3.2`)

- **Toolchain**: `moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9` (`native`, `js`, `wasm-gc`).
- **Effective MoonBit LOC**: `20,002` non-empty, non-comment lines across `50` `.mbt` files (`13,594` core, `5,673` tests, `20` CLI entrypoints, `715` examples).
- **Unit, Red-Team Boundary, Property & Adversarial Tests**: `252/252` passing on `native`, `js`, and `wasm-gc` (`--deny-warn`), including `.asn` named integer value constant resolution, strict X.680/X.690 `GeneralizedTime`/`UTCTime`/`DURATION`/`TIME` validation, closed-interval `[lb, ub]` / `lb-1` / `ub+1`, `BASIC-PER` vs `CANONICAL-PER` `REAL` canonical checks, and 16K–64K fragmentation boundary suites, `1,200` fixed-seed randomized property iterations, and `300` fuzz buffers + full truncation/bit-flip sweeps.
- **External Differential Oracle (`scripts/diff_asn1tools.py`)**: `128/128` (`100.0%`) pass vs `asn1tools 0.169.0` (`64` UPER + `64` APER). See [docs/interop-results.json](./docs/interop-results.json).
- **Release Throughput (`bench 5000`, 20,000 V2X CAM-lite ops)**: `53,990 ops/s` (`native`), `52,589 ops/s` (`wasm-gc`), `45,849 ops/s` (`js`). See [docs/BENCHMARKS.md](./docs/BENCHMARKS.md).

## Comparison with Mature External Implementations

| Dimension | `SongYZZZ/moon-asn1per` (MoonBit) | `eerimoq/asn1tools` (Python) | `vlm/asn1c` (C) | `P1sec/pycrate` (Python) |
| --- | --- | --- | --- | --- |
| Execution Model | Runtime `.asn` parser + typed AST + bit-offset tracer | Runtime `.asn` compiler in Python | Offline `.asn` -> C code generation | Runtime/compiled Python telecom schemas |
| PER Variants | `BASIC-PER` & `CANONICAL-PER` × `UPER` & `APER` (4 modes) | `uper` & `per` (BASIC) | `UPER` & `APER` | `UPER` & `APER` |
| Edge-Case Standard Strictness | Strict X.691 §10.9.3.3 0-len align, §11.1 `NULL`, §11.7 semi-constrained `- lb`, §15.2 `CANONICAL-PER` odd-mantissa `REAL`, §24 `OID` `arc0=2` large `arc1` | Known deviations on `REAL` multiple-of-8 odd mantissa, `OID` `2.999.*` decode, `INTEGER (lb..MAX)`, extensible `BIT STRING` | Production telecom C baseline | Telecom 3GPP focus |
| Runtime Targets | `native`, `js`, `wasm-gc` from single pure MoonBit source | CPython / PyPy | Native C / manual Emscripten port | CPython |
| External Dependencies | 0 (`moonbitlang/core` only, zero C FFI) | `bitstruct`, `pyparsing` | C compiler + POSIX/libc headers | Python packages |
| MoonBit Ecosystem Value | First X.691 PER runtime & bit-level tracer on Mooncakes | Used as external differential oracle | Requires C toolchain & FFI | Python-only |

## Documentation

- [Full-Lifecycle Final Acceptance Report](./docs/ACCEPTANCE_REPORT.md)
- [ITU-T X.691 Conformance Matrix (8-Column Normative Audit)](./docs/CONFORMANCE.md)
- [Requirements & Verification Traceability Matrix](./docs/REQUIREMENTS_TRACEABILITY.md)
- [Project Goal & Acceptance Plan](./goal.md)
- [Architecture & Design](./docs/DESIGN.md)
- [ITU-T X.691 Clause Coverage & Oracle Notes](./docs/X691_COVERAGE.md)
- [Testing & Differential Oracle](./docs/TESTING.md)
- [Cross-Target Benchmarks](./docs/BENCHMARKS.md)
- [Ecosystem Deduplication Review](./docs/ECOSYSTEM_REVIEW.md)
- [Standards & References](./docs/REFERENCES.md)
- [Security Policy](./SECURITY.md)
- [AI Usage Disclosure](./AI_USAGE.md)
- [Third-Party Notices](./THIRD_PARTY_NOTICES.md)
- [Notice](./NOTICE)
- [Changelog](./CHANGELOG.md)

## Non-X.691 Scope Boundaries

`SongYZZZ/moon-asn1per` implements ITU-T X.691 Packed Encoding Rules without excluding X.691 built-in types. The following separate standards and host I/O layers are outside the scope of this library:

- Standalone **ITU-T X.690 BER / DER / CER** TLV wire framing (note: X.690 content octets referenced internally by X.691 §15 `REAL` and §24–§25 `OBJECT IDENTIFIER` / `RELATIVE-OID` are implemented).
- Standalone **ITU-T X.693 XER** (XML Encoding Rules) and **ITU-T X.696 OER** (Octet Encoding Rules).
- Operating-system network sockets, serial ports, or hardware radio transport drivers.

## License

Licensed under the [Apache License, Version 2.0](./LICENSE) (see also [NOTICE](./NOTICE)).
