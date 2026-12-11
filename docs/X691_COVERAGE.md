# ITU-T X.691 Clause Coverage & Oracle Notes (`docs/X691_COVERAGE.md`)

Reference standard: **ITU-T Recommendation X.691 (02/2021) | ISO/IEC 8825-2:2021**.

> For the formal 8-column clause-by-clause conformance audit matrix (`标准章节 | 具体规范要求 | 要求性质 | 实现位置 | 测试位置 | 验证状态 | 参考实现 | 剩余问题`), see [docs/CONFORMANCE.md](./CONFORMANCE.md).

## Summary of Implemented Clauses (§10–§31 + X.681–X.683)

`SongYZZZ/moon-asn1per` (`v0.3.0`) targets all built-in ASN.1 data types and `BASIC-PER` / `CANONICAL-PER` (`Uper`, `Aper`, `CanonicalUper`, `CanonicalAper`) encoding rules defined in ITU-T X.691 (§10–§31):

| X.691 Clause | Feature / Rule | BASIC / CANONICAL UPER | BASIC / CANONICAL APER | Verified By |
| --- | --- | --- | --- | --- |
| §10 | `BASIC-PER` vs `CANONICAL-PER`, `ALIGNED` vs `UNALIGNED`, PER-visible constraints (`SIZE`, value range, `FROM(...)`, `CONTAINING`), §10.9.3.3 zero-length non-alignment | Implemented & Verified | Implemented & Verified | `foundation_test.mbt`, `set_strings_ioc_test.mbt` |
| §11.1–§11.3 | Complete encoding zero-padding (0-bit → `0x00`), Open Type fields, alignment pad verification (`strict_trailing_zero_bits`) | Implemented & Verified | Implemented & Verified | `bitstream_test.mbt`, `extensions_test.mbt`, `redteam_boundary_test.mbt` |
| §11.4–§11.8 | Non-negative & 2's-complement integers, constrained, normally-small, semi-constrained, and unconstrained whole numbers | Implemented & Verified | Implemented & Verified | `per_length_test.mbt`, `redteam_boundary_test.mbt`, `asn1tools` diff |
| §11.9 | Constrained, normally-small (`1..64` / `>64`), and unconstrained length determinants (`0..127`, `128..16383`, 16K/32K/48K/64K fragmentation) | Implemented & Verified | Implemented & Verified | `fragmentation_test.mbt`, `redteam_boundary_test.mbt`, `asn1tools` diff |
| §12–§14 | `BOOLEAN`, `INTEGER` (all constraint classes), `ENUMERATED` (sorted root + extensible `...`) | Implemented & Verified | Implemented & Verified | `x691_vectors_test.mbt`, `codec_uper_test.mbt`, `asn1tools` diff |
| §15 | `REAL` (`+0.0`, `-0.0`, `+INF`, `-INF`, `NaN`, X.690 §11.3.1 binary base-2 odd mantissa, base 2/8/16 & scale factor `F` decode, ISO 6093 NR1/NR2/NR3 decimal `base(10)`) | Implemented & Verified | Implemented & Verified | `real_oid_test.mbt`, `redteam_boundary_test.mbt`, `asn1tools` diff |
| §16 | `BIT STRING` (fixed `<=16` vs `>16`, variable, extensible, fragmented, named-bit trailing-zero stripping §16.2–§16.3, `CONTAINING` §16.4) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt`, `fragmentation_test.mbt`, `asn1tools` diff |
| §17 | `OCTET STRING` (fixed `0` / `1..2` / `>2`, variable, extensible, fragmented, `CONTAINING` §17.3) | Implemented & Verified | Implemented & Verified | `codec_aper_test.mbt`, `set_strings_ioc_test.mbt`, `asn1tools` diff |
| §18 | `NULL` (0 payload bits) | Implemented & Verified | Implemented & Verified | `x691_vectors_test.mbt`, `asn1tools` diff |
| §19–§20 | `SEQUENCE` (`OPTIONAL`/`DEFAULT` bitmap, Canonical `DEFAULT` omission §19.5, `...`, `[[ ... ]]` extension groups, v2→v1 unknown extension skipping) & `SEQUENCE OF` | Implemented & Verified | Implemented & Verified | `extensions_test.mbt`, `property_test.mbt`, `asn1tools` diff |
| §21–§22 | `SET` (canonical tag sorting across `Universal < Application < ContextSpecific < Private` under `AUTOMATIC`/`IMPLICIT`/`EXPLICIT TAGS`) & `SET OF` (Canonical PER §22.1 padded-octet lexicographical sorting) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt`, `asn1tools` diff |
| §23 | `CHOICE` (canonical tag ordering when non-automatic, constrained root index, extensible Open Type alternatives) | Implemented & Verified | Implemented & Verified | `codec_uper_test.mbt`, `set_strings_ioc_test.mbt`, `asn1tools` diff |
| §24–§26 | `OBJECT IDENTIFIER` (arbitrary-precision decimal VLQ + `{ ... }` syntax), `RELATIVE-OID`, `OID-IRI`, `RELATIVE-OID-IRI` | Implemented & Verified | Implemented & Verified | `real_oid_test.mbt`, `redteam_boundary_test.mbt`, `asn1tools` diff |
| §27 | `GeneralizedTime` and `UTCTime` (`[UNIVERSAL 24/23] IMPLICIT VisibleString`, 7-bit UPER / 8-bit aligned APER) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt`, `asn1tools` diff |
| §28–§29 | `EXTERNAL`, `EMBEDDED PDV`, and `CHARACTER STRING` (associated `SEQUENCE` encodings) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt` |
| §30 | Known-multiplier strings (`NumericString`, `PrintableString`, `VisibleString`, `ISO646String`, `IA5String`, `BMPString`, `UniversalString`) with `FROM(...)` compaction; non-known-multiplier strings (`UTF8String`, `GeneralString`, `GraphicString`, `TeletexString`/`T61String`, `VideotexString`, `ObjectDescriptor`) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt`, `coverage_matrix_test.mbt`, `asn1tools` diff |
| §31 | `TIME`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, `DURATION` (`DATE` / `TIME-OF-DAY` / `DATE-TIME` via §31.3 associated types) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt`, `asn1tools` diff |
| X.681–X.683 | Parameterized ASN.1 types (`Envelope { Payload }`), standalone `OpenType`/`ANY`, and Information Object Classes (`CLASS { &id ..., &Type }`) | Implemented & Verified | Implemented & Verified | `set_strings_ioc_test.mbt`, `asn1tools` diff |

## Verified Quirks in External Oracle (`asn1tools 0.169.0`)

During live differential testing against Python `asn1tools 0.169.0` (`128/128` cases passing in `scripts/diff_asn1tools.py`), we directly inspected `asn1tools/codecs/per.py` and `asn1tools/codecs/uper.py` and documented six areas where `moon-asn1per` adheres strictly to ITU-T X.690 / X.691 / X.683 while `asn1tools 0.169.0` diverges or omits support:

1. **Extensible `BIT STRING` SIZE constraints**: `asn1tools 0.169.0` raises `NotImplementedError: BIT STRING extension is not yet implemented.` `moon-asn1per` encodes and decodes extensible `BIT STRING` constraints across all four PER variants.
2. **Semi-constrained `INTEGER (lb..MAX)`**: `asn1tools 0.169.0` treats `lb..MAX` as unconstrained without subtracting `lb`, whereas ITU-T X.691 §13.2.3 & §11.7 mandate encoding `v - lb` as a non-negative binary integer. `moon-asn1per` follows X.691 §11.7.
3. **Top-level `NULL` (0-bit complete encoding)**: `asn1tools 0.169.0` outputs `0` bytes (`b""`) for a standalone top-level `NULL`, whereas ITU-T X.691 §11.1 specifies a single zero octet (`0x00`) whenever the complete encoding is empty. Inside a `SEQUENCE` or `CHOICE`, both match byte-for-byte.
4. **APER zero-length variable `BIT STRING` / `OCTET STRING`**: `asn1tools 0.169.0` calls `encoder.align()` unconditionally even when the encoded length is `0`, whereas ITU-T X.691 §10.9.3.3 states an octet-aligned bit-field of zero length adds no alignment padding bits. For all non-empty lengths (and trailing-field empties), both match byte-for-byte.
5. **`REAL` binary odd-mantissa byte-length off-by-one**: In `asn1tools/codecs/ber.py` (`encode_real`), `asn1tools 0.169.0` computes `(mantissa.bit_length() // 8) + 1` instead of `(mantissa.bit_length() + 7) // 8`, prepending a redundant `0x00` octet whenever the normalized odd mantissa's bit-length is an exact multiple of 8 (violating ITU-T X.690 §8.5.7.5 & §11.3.1 CER/DER canonical form required by X.691 §15.2). `moon-asn1per` emits minimal unsigned big-endian odd-mantissa octets per X.690 §11.3.1 while accepting both forms on decode.
6. **Inline subtype constraints inside parameterized type arguments**: `asn1tools 0.169.0`'s parser drops inline constraints such as `Envelope { IA5String (SIZE (1..8)) }` unless bound via an intermediate `TypeDef` (`ShortStr ::= IA5String (SIZE (1..8))`). `moon-asn1per` preserves both inline constraints and named `TypeRef` arguments during parameterized instantiation.
