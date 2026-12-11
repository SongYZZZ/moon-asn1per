# Testing & Differential Verification (`docs/TESTING.md`)

## Test Architecture (`248` Tests Across `19` Files)

All `*_test.mbt` files execute as blackbox tests against the public API of `SongYZZZ/moon-asn1per` (`v0.3.0`) on all three MoonBit targets (`native`, `js`, `wasm-gc`) under `--deny-warn` (`moonc v1.0.0-rc2+ca74ebe6d`):

| Test File | Focus | Count |
| --- | --- | --- |
| `foundation_test.mbt` | Version single-source (`"0.3.0"`), `CodecBudget`, 4-mode `PerVariant` (`uper`/`aper`/`cuper`/`caper`) | 4 |
| `bitstream_test.mbt` | MSB-first bit read/write, 64-bit bitfields, alignment, trailing-zero checks, hex, budgets | 7 |
| `per_length_test.mbt` | X.691 whole numbers, two's complement, APER alignment thresholds, 16K–70K byte fragmentation | 7 |
| `schema_test.mbt` | Schema validation (duplicates, bounds, refs, recursion), effective alphabets, trace formatting | 8 |
| `asn_parser_test.mbt` | `.asn` lexer/parser round-trips, comments, `SIZE`/`FROM`, syntax/semantic errors | 4 |
| `value_test.mbt` | Strict JSON parser/serializer (`REAL` floats & specials), bitstring helpers, schema-directed `validate_value` | 4 |
| `codec_uper_test.mbt` | UPER composite types, `ENUMERATED` sorting, `CHOICE` Open Types, `asn1tools` UPER vectors | 5 |
| `codec_aper_test.mbt` | APER alignment vectors, fixed `OCTET STRING` 2B vs 3B, S1AP-like nested PDU | 3 |
| `cli_test.mbt` | Pure `run_cli` commands + 3-target `strip_program_name` argv shapes | 3 |
| `extensions_test.mbt` | v2→v1 unknown Open Type skipping, `diff_schemas`, `FROM(...)` compaction, `[[ ... ]]` groups | 5 |
| `fragmentation_test.mbt` | 16K/32K/48K/64K/70K fragmentation across `OCTET STRING`, `BIT STRING`, `SEQUENCE OF`, `IA5String` | 4 |
| `x691_vectors_test.mbt` | Targeted ITU-T X.691 clause worked examples & edge cases | 59 |
| `coverage_matrix_test.mbt` | API boundaries, APER alignment thresholds, >64 extensions, and CLI arity checks | 47 |
| `real_oid_test.mbt` | X.691 §15 `REAL` (binary base 2/8/16, scale factor `F`, NR1/NR2/NR3 decimal, `+0.0`/`-0.0`/`±INF`/`NaN`) & §24–§26 `OID` / `RELATIVE-OID` / `OID-IRI` / `RELATIVE-OID-IRI` | 25 |
| `set_strings_ioc_test.mbt` | `SET` canonical tag sorting, `SET OF` Canonical-PER sorting, named-bit `BIT STRING`, `CONTAINING`, `BMPString`/`UniversalString`/general strings, §27/§31 times, §28–§29 associated types, parameterized types & `CLASS` IOC | 21 |
| `redteam_boundary_test.mbt` | Dedicated red-team boundary conditions: `[lb, ub]` endpoints & `lb-1`/`ub+1`, `127/128/16383/16384/16385/32768/49152/65535/65536` lengths, empty/single containers, `Int64` extremes, `REAL` specials & §15.1 vs §15.2 canonical checks, `OID` first-arc bounds, truncations & non-zero pad bits | 12 |
| `property_test.mbt` | 6 fixed-seed Park–Miller PRNG suites (**1,200** randomized round-trip & v2→v1 trials) | 6 |
| `adversarial_test.mbt` | 24 malformed-input & bomb suites (**300** fuzz buffers, full byte-truncation & bit-flip sweeps) | 24 |
| `test_support_test.mbt` | Shared deterministic PRNG and assertion helpers | 0 |
| **Total** | **Passing across `native`, `js`, and `wasm-gc` (`--deny-warn`)** | **248** |

## External Differential Oracle (`scripts/diff_asn1tools.py`)

To verify wire-level interoperability independent of our own decoder, `scripts/diff_asn1tools.py` cross-checks `moon-asn1per` (`v0.3.0`) against Python **`asn1tools 0.169.0`** across **128 cases** (`64` UPER + `64` APER), covering scalars, `REAL` (zero, finite, negative, powers of two, `+INF`, `-INF`, `NaN`), `OBJECT IDENTIFIER` (standard & 128-bit UUID arcs), `SET` (automatic & explicit tags), `SET OF`, `BMPString`, `UniversalString`, `GeneralizedTime`, `UTCTime`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, `GeneralString`, `GraphicString`, `PrintableString`, `UTF8String`, named-bit `BIT STRING`, parameterized types, 16K/32K fragmentation, and V2X/RRC/S1AP/CPDLC schemas:

- Encodes with `asn1tools` (`'uper'` / `'per'`) → `oracle_hex`
- Encodes with `moon-asn1per` native CLI → `moon_hex`, asserting `moon_hex == oracle_hex` (and verifying interoperability where `asn1tools` has its documented `encode_real` leading-zero bug)
- Decodes `oracle_hex` with `moon-asn1per` CLI → JSON value
- Re-encodes decoded JSON with `moon-asn1per` CLI → asserting canonical re-encoding round-trips cleanly

Measured result (stored in [interop-results.json](./interop-results.json)):
- **Total cases**: `128` (`64` UPER + `64` APER)
- **Passed**: `128/128` (`100.0%`, `0` failures)

## Running the Full Verification Matrix

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/verify_all.ps1
```
