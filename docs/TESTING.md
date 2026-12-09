# Testing & Differential Verification (`docs/TESTING.md`)

## Test Architecture

All `*_test.mbt` files execute as blackbox tests against the public API of `SongYZZZ/moon-asn1per` on all three MoonBit targets (`native`, `js`, `wasm-gc`) under `--deny-warn`:

| Test File | Focus | Count |
|-----------|-------|-------|
| `foundation_test.mbt` | Version single-source, `CodecBudget`, `PerVariant` | 4 |
| `bitstream_test.mbt` | MSB-first bit read/write, alignment, trailing-zero checks, hex, budgets | 7 |
| `per_length_test.mbt` | X.691 whole numbers, two's complement, APER alignment thresholds, 16K–70K byte fragmentation | 7 |
| `schema_test.mbt` | Schema validation (duplicates, bounds, refs, recursion), effective alphabets, trace formatting | 8 |
| `asn_parser_test.mbt` | `.asn` lexer/parser round-trips, comments, `SIZE`/`FROM`, syntax/semantic errors | 4 |
| `value_test.mbt` | Strict JSON parser/serializer, bitstring helpers, schema-directed `validate_value` | 4 |
| `codec_uper_test.mbt` | UPER composite types, ENUMERATED sorting, CHOICE Open Types, `asn1tools` UPER vectors | 5 |
| `codec_aper_test.mbt` | APER alignment vectors, fixed OCTET STRING 2B vs 3B, S1AP-like nested PDU | 3 |
| `cli_test.mbt` | Pure `run_cli` commands + 3-target `strip_program_name` argv shapes | 3 |
| `extensions_test.mbt` | v2→v1 unknown Open Type skipping, `diff_schemas`, `FROM(...)` compaction, `[[ ... ]]` groups | 5 |
| `fragmentation_test.mbt` | 16K/32K/48K/64K/70K fragmentation across OCTET STRING, BIT STRING, SEQUENCE OF, IA5String | 4 |
| `x691_vectors_test.mbt` | 53 targeted ITU-T X.691 clause worked examples & edge cases | 53 |
| `coverage_matrix_test.mbt` | 48 API boundary, APER alignment threshold, >64 extension, and CLI arity tests | 48 |
| `property_test.mbt` | 6 fixed-seed Park–Miller PRNG suites (**1,200** randomized round-trip & v2→v1 trials) | 6 |
| `adversarial_test.mbt` | 29 malformed-input & bomb tests (**300** fuzz buffers, full byte-truncation & bit-flip sweeps) | 29 |
| **Total** | **100% passing on `native`, `js`, and `wasm-gc`** | **190** |

## External Differential Oracle (`scripts/diff_asn1tools.py`)

To guarantee wire-level interoperability independent of our own decoder, `scripts/diff_asn1tools.py` cross-checks `moon-asn1per` (`v0.2.0`) against Python **`asn1tools 0.169.0`** across **80 cases** (40 UPER + 40 APER):

- Encodes with `asn1tools` (`'uper'` / `'per'`) → `oracle_hex`
- Encodes with `moon-asn1per` native CLI → `moon_hex`, asserting `moon_hex == oracle_hex`
- Decodes `oracle_hex` with `moon-asn1per` CLI → JSON value
- Re-encodes decoded JSON with `moon-asn1per` CLI → asserting re-encoded hex equals `oracle_hex`

Measured result (stored in [interop-results.json](./interop-results.json)):
- **Total cases**: `80` (`40` UPER + `40` APER)
- **Passed**: `80/80` (`100.0%` byte-for-byte match, `0` failures)

## Running the Full Verification Matrix

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/verify_all.ps1
```
