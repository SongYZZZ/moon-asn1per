# `SongYZZZ/moon-asn1per`

[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](./LICENSE)

Pure MoonBit **ITU-T X.691 ASN.1 Packed Encoding Rules (UPER & APER)** schema runtime, `.asn` subset parser, bit-level codec, bit-offset tracer, schema compatibility diff checker, canonical JSON bridge, and cross-target CLI.

- **Zero external third-party dependencies** (only `moonbitlang/core` built-in packages, zero C FFI).
- **Verified across all 3 MoonBit targets**: `native`, `js`, and `wasm-gc` (`190/190` tests passing on each target with `--deny-warn`).
- **Externally cross-checked**: `80/80` (100.0%) byte-for-byte match against Python `asn1tools 0.169.0` across 40 UPER + 40 APER cases (including 16K/32K fragmentation, `FROM(...)` alphabets, `[[ ... ]]` extension groups, V2X CAM, 5G NR RRC, S1AP, and Aviation CPDLC).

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
    #|    batteryPct INTEGER (0..100) OPTIONAL
    #|  }
    #|END
  let json = "{\"deviceId\":512,\"healthy\":true,\"tempC\":24,\"batteryPct\":87}"
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println(e.to_display())
      return
    }
  }
  let budget = @per.CodecBudget::default()
  match @per.encode_json_per(schema, "Telemetry", json, @per.variant_uper(), budget) {
    Ok(enc) => {
      println("UPER hex (\{enc.total_bits} bits): \{@per.bytes_to_hex(enc.bytes)}")
      println(@per.format_trace_table(enc.trace))
    }
    Err(e) => println(e.to_display())
  }
}
```

Output (measured via `moon run examples/basic_uper`):

```text
Input JSON (58 bytes): {"deviceId":512,"healthy":true,"tempC":24,"batteryPct":87}
UPER hex (4 bytes, 27 bits): c0140ae0
Decoded JSON: {"deviceId":512,"healthy":true,"tempC":24,"batteryPct":87}
```

## Capabilities

| Area | Supported Features |
|------|--------------------|
| **Encoding Variants** | Unaligned PER (**UPER**) and Aligned PER (**APER**) per ITU-T X.691 |
| **Primitive Types** | `BOOLEAN`, `NULL`, `INTEGER` (constrained `lb..ub`, extensible `lb..ub, ...`, semi-constrained `lb..MAX`, unconstrained 2's complement), `ENUMERATED` (sorted root values + extension additions `...`) |
| **String Types** | `BIT STRING`, `OCTET STRING`, `IA5String`, `VisibleString`, `NumericString`, `PrintableString`, `UTF8String`, `FROM(...)` permitted alphabet bit compaction, 16K/32K/48K/64K fragmentation & reassembly |
| **Constructed Types** | `SEQUENCE` (`OPTIONAL`/`DEFAULT` presence bitmap, `...`, extension additions, `[[ ... ]]` extension groups wrapped as Open Types, unknown extension skipping), `SEQUENCE OF`, `CHOICE` (root + extensible Open Type alternatives), `TypeRef` |
| **Schema Tooling** | `.asn` module lexer & parser, static validator (duplicate defs/fields, invalid bounds, missing refs, unguarded recursion cycles), canonical schema printer, PER wire-compatibility `diff_schemas` |
| **Diagnostics & Safety** | Field-level `BitTraceEntry` offset table/JSON, structured `PerError` (`stage`/`kind`/`bit_offset`/`path`/`message`), `CodecBudget` (`max_bits`, `max_depth`, `max_items`, `max_fragments`, `max_string_len`, `strict_trailing_zero_bits`) |

## Public API Overview

- **Version & Variant**: `library_version()`, `variant_uper()`, `variant_aper()`, `parse_variant(name)`
- **Schema**: `parse_asn1_module(src)`, `parse_asn1_module_unchecked(src)`, `validate_schema(schema)`, `format_schema(schema)`, `diff_schemas(v1, v2)`
- **Value & JSON Bridge**: `parse_json_value(json)`, `value_to_json(val)`, `validate_value(schema, root, val, budget)`, `per_value_equal(a, b)`, `bytes_to_hex(bytes)`, `hex_to_bytes(hex)`
- **Codec & Tracer**: `encode_per(...)`, `encode_per_with_trace(...)`, `encode_json_per(...)`, `decode_per(...)`, `decode_per_with_trace(...)`, `decode_per_to_json(...)`, `format_trace_table(entries)`, `format_trace_json(entries)`
- **CLI Dispatch**: `run_cli(args)`, `strip_program_name(args)`

## CLI Usage

The CLI runs identically on `native`, `js`, and `wasm-gc`:

```bash
moon run --target native cmd/main -- version
moon run --target js cmd/main -- help
moon run --target wasm-gc cmd/main -- bench 1000
moon run --target native cmd/main -- encode --variant uper "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), ok BOOLEAN } END" P '{"id":10,"ok":true}'
moon run --target native cmd/main -- decode --variant uper "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), ok BOOLEAN } END" P a8
moon run --target native cmd/main -- trace --variant uper --format table "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN P ::= SEQUENCE { id INTEGER (0..15), ok BOOLEAN } END" P '{"id":10,"ok":true}'
```

## Runnable Examples (10)

Run any example with `moon run examples/<name>`:

1. `examples/basic_uper` — Constrained `INTEGER`, `BOOLEAN`, and `OPTIONAL` UPER round-trip
2. `examples/v2x_cam` — ETSI ITS CAM-style nested V2X payload (251B JSON → 23B UPER, ~90% reduction)
3. `examples/rrc_choice` — 5G NR RRC-style extensible `CHOICE`, `ENUMERATED`, and `BIT STRING`
4. `examples/aper_aligned` — Side-by-side UPER vs APER byte-alignment comparison
5. `examples/bit_trace` — Contiguous field-level bit-offset table inspection
6. `examples/extensible_open_type` — Forward compatibility: v2 payload with single & `[[ ... ]]` group extensions decoded cleanly by v1 schema + `diff_schemas`
7. `examples/permitted_alphabet` — `FROM(...)` permitted alphabet compaction (`"DEADBEEF0123"` → 48 bits `deadbeef0123`)
8. `examples/fragmentation_16k` — 16K/32K length fragmentation & reassembly on `OCTET STRING`
9. `examples/asn_parser_cli` — Aviation CPDLC-style module validation and UPER/APER CLI pipeline
10. `examples/adversarial_budget` — Rejecting truncated streams, non-zero padding bits, range overflows, and depth/bit bombs

## Verification Summary (Measured on `v0.2.0`)

- **Effective MoonBit LOC**: `11,886` non-empty, non-comment lines across `43` `.mbt` files (`7,694` core, `3,598` tests, `20` CLI entrypoints, `574` examples).
- **Unit, Property & Adversarial Tests**: `190/190` passing on `native`, `js`, and `wasm-gc` (`--deny-warn`), including `1,200` fixed-seed randomized property iterations and `300` fuzz buffers + full truncation/bit-flip sweeps.
- **External Differential Oracle (`scripts/diff_asn1tools.py`)**: `80/80` (`100.0%`) byte-for-byte match vs `asn1tools 0.169.0` (40 UPER + 40 APER). See [docs/interop-results.json](./docs/interop-results.json).
- **Release Throughput (`bench 5000`, 20,000 V2X CAM-lite ops)**: `60,907 ops/s` (`wasm-gc`), `54,366 ops/s` (`js`), `45,002 ops/s` (`native`). See [docs/BENCHMARKS.md](./docs/BENCHMARKS.md).

## Documentation

- [Project Goal & Acceptance Plan](./goal.md)
- [Architecture & Design](./docs/DESIGN.md)
- [ITU-T X.691 Clause Coverage](./docs/X691_COVERAGE.md)
- [Testing & Differential Oracle](./docs/TESTING.md)
- [Cross-Target Benchmarks](./docs/BENCHMARKS.md)
- [Ecosystem Deduplication Review](./docs/ECOSYSTEM_REVIEW.md)
- [Standards & References](./docs/REFERENCES.md)
- [Security Policy](./SECURITY.md)
- [AI Usage Disclosure](./AI_USAGE.md)
- [Third-Party Notices](./THIRD_PARTY_NOTICES.md)
- [Changelog](./CHANGELOG.md)

## Known Scope Boundaries

Out of scope for `0.2.0`: BER/DER/CER/XER/OER encodings, `REAL`, `OBJECT IDENTIFIER`, `SET`/`SET OF`, `BMPString`/`UniversalString`, Information Object Classes (IOC), and parameterized ASN.1 types.

## License

Licensed under the [Apache License, Version 2.0](./LICENSE).
