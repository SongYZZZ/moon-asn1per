# Security Policy

## Scope & Threat Model

`SongYZZZ/moon-asn1per` is designed to parse and decode untrusted ASN.1 schemas, JSON payloads, and binary UPER/APER bitstreams safely across `native`, `js`, and `wasm-gc` runtimes.

### Defensive Guarantees Enforced by Default

1. **No Panics on Untrusted Input**: All public entrypoints convert internal errors into structured `Result[T, PerError]` values without `unwrap` or `abort` on external data.
2. **Checked Arithmetic**: Constrained integer spans use unsigned `UInt64` differences (`ub - lb`) across the full `Int64` domain; length additions check remaining budget before allocating or advancing cursors.
3. **Explicit Resource Budgets (`CodecBudget`)**:
   - `max_bits` (default `8,388,608` = 1 MiB) prevents oversized bit-buffer allocation.
   - `max_depth` (default `64`) stops stack exhaustion from recursive `SEQUENCE`/`CHOICE`/`TypeRef` payloads and deeply nested JSON or ASN.1 definitions.
   - `max_items` (default `131,072`) bounds `SEQUENCE OF`, `BIT STRING`, `OCTET STRING`, and extension slot counts before decoding.
   - `max_fragments` (default `64`) bounds 16K/32K/48K/64K length fragmentation chains.
   - `max_string_len` (default `262,144`) bounds character and UTF-8 string decoding.
4. **Strict Canonical Trailing Bits**: `strict_trailing_zero_bits` defaults to `true`, rejecting non-zero alignment/trailing pad bits and unexpected trailing bytes. Callers integrating with non-conformant legacy peers can explicitly disable this via `CodecBudget::default().with_strict_trailing_zero_bits(false)`.

## Recommended Deployment Practices

- Tighten `CodecBudget` for small-frame protocols (e.g., V2X or LoRaWAN): set `max_bits = 16384`, `max_depth = 16`, `max_items = 256`, `max_fragments = 2`.
- Validate schemas once at startup via `parse_asn1_module` or `validate_schema` before decoding network traffic.

## Reporting a Vulnerability

If you discover a panic, out-of-bounds read, resource exhaustion bypass, or X.691 mis-encoding with security implications:

1. Please open a private security advisory on GitHub (`https://github.com/SongYZZZ/moon-asn1per/security/advisories/new`) rather than posting an exploit payload in a public issue.
2. Include the minimal `.asn` schema, PER variant (`uper` or `aper`), hex payload (or JSON value), `CodecBudget` configuration, and target backend (`native` / `js` / `wasm-gc`).
3. We aim to acknowledge reports within 72 hours and publish a regression test alongside the fix.
