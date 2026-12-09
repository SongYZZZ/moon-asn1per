# Changelog

All notable changes to `SongYZZZ/moon-asn1per` are documented in this file.

## [0.2.0] - 2026-12-09

### Added
- Wire-compatibility `diff_schemas(v1, v2)` analyzer (`schema_diff.mbt`) detecting breaking root changes vs forward-compatible Open Type extensions.
- Exhaustive extension compatibility tests (`v2` → `v1` unknown Open Type skipping for single additions and `[[ ... ]]` extension groups) across UPER and APER.
- Full 16K/32K/48K/64K fragmentation boundary tests (`16383`, `16384`, `16385`, `32768`, `49152`, `65536`, `70000`) on `OCTET STRING`, `BIT STRING`, `IA5String`, and `SEQUENCE OF`.
- 5 additional runnable examples (`extensible_open_type`, `permitted_alphabet`, `fragmentation_16k`, `asn_parser_cli`, `adversarial_budget`), bringing the total to 10.
- Fixed-seed deterministic Park–Miller PRNG property tests (`1,200` randomized round-trip and compatibility iterations) and adversarial malformed-input harness (`300` fuzz buffers, full truncation & bit-flip sweeps, budget bombs).
- Live 80-case external differential oracle (`scripts/diff_asn1tools.py`) verified 100% (`80/80`) byte-for-byte against `asn1tools 0.169.0` with reproducible output in `docs/interop-results.json`.
- Real cross-target release benchmarks (`docs/BENCHMARKS.md`), verification automation (`scripts/verify_all.ps1`, `scripts/count_code.py`), GitHub Actions CI (`.github/workflows/ci.yml`), and full documentation suite (`docs/`).

### Changed
- Bumped library single source of truth (`library_version()`) and `moon.mod` to `0.2.0`.

## [0.1.0] - 2026-12-09

### Added
- Initial pure MoonBit ITU-T X.691 UPER & APER runtime with zero external dependencies and zero C FFI.
- MSB-first checked `BitWriter` and `BitReader` with `CodecBudget` resource limits and strict trailing zero-bit verification.
- X.691 constrained, normally-small, semi-constrained, and unconstrained whole numbers plus length determinants with 16K–64K fragmentation.
- ASN.1 Schema AST, static validator (including unguarded recursion cycle detection), canonical schema printer, and `.asn` subset lexer/parser (`DEFINITIONS AUTOMATIC TAGS ::= BEGIN ... END`, `SIZE`, `FROM`, `OPTIONAL`, `DEFAULT`, `...`, `[[ ... ]]`).
- Typed `PerValue` DOM, strict JSON parser/serializer, and field-level `BitTraceEntry` bit-offset tracer.
- Cross-target CLI (`cmd/main`) working identically on `native`, `js`, and `wasm-gc`, plus 5 initial runnable examples (`basic_uper`, `v2x_cam`, `rrc_choice`, `aper_aligned`, `bit_trace`).
