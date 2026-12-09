# ITU-T X.691 Clause Coverage Matrix (`docs/X691_COVERAGE.md`)

Reference standard: **ITU-T Recommendation X.691 (02/2021) / ISO/IEC 8825-2**.

## Clause-by-Clause Coverage

| X.691 Clause | Feature / Rule | UPER | APER | Verified By |
|--------------|----------------|------|------|-------------|
| §11.1 | Complete encoding zero-padding; 0-bit message → single `0x00` octet | Full | Full | Unit tests + strict trailing check |
| §11.2 | Open Type fields (length determinant + octet-aligned content) | Full | Full | `extensions_test.mbt` + `asn1tools` diff |
| §11.4 | Minimal two's-complement big-endian encoding | Full | Full | `per_length_test.mbt` + `asn1tools` diff |
| §11.5 | Constrained whole number (0-bit single value, UPER minimal bits, APER 255/256/65536/>65536) | Full | Full | `per_length_test.mbt` + `asn1tools` diff |
| §11.6 | Normally-small non-negative whole number (`<= 63` in 7 bits; `>= 64` semi-constrained) | Full | Full | `per_length_test.mbt` + `coverage_matrix_test.mbt` |
| §11.7 | Semi-constrained whole number (`lb..MAX`, offset `v - lb`) | Full | Full | `per_length_test.mbt` + `x691_vectors_test.mbt` |
| §11.8 | Unconstrained whole number | Full | Full | `per_length_test.mbt` + `asn1tools` diff |
| §11.9.3.4 | Normally-small length (`<= 64` as `0` + 6-bit `n-1`; `> 64` unconstrained) | Full | Full | `per_length_test.mbt` + 70-extension matrix test |
| §11.9.3.5–§11.9.3.8 | Unconstrained length determinant (`<= 127`, `128..16383`, 16K/32K/48K/64K fragmentation) | Full | Full | `fragmentation_test.mbt` + `asn1tools` 16K/20K/32K diff |
| §12 | `BOOLEAN` (1 bit) | Full | Full | `x691_vectors_test.mbt` + `asn1tools` diff |
| §13 | `INTEGER` (constrained, extensible constrained, semi-constrained, extensible semi-constrained, unconstrained) | Full | Full | `x691_vectors_test.mbt` + `asn1tools` diff |
| §14 | `ENUMERATED` (root sorted by ascending numeric value; extensions in declaration order) | Full | Full | `codec_uper_test.mbt` + `asn1tools` diff |
| §15 | `REAL` | Out of Scope | Out of Scope | Documented in `goal.md` & `README.md` |
| §16 | `BIT STRING` (fixed `<= 16` vs `> 16`, variable, extensible, unbounded, fragmented) | Full | Full | `x691_vectors_test.mbt` + `fragmentation_test.mbt` + `asn1tools` diff |
| §17 | `OCTET STRING` (fixed `<= 2` vs `> 2`, variable, extensible, unbounded, fragmented) | Full | Full | `codec_aper_test.mbt` + `fragmentation_test.mbt` + `asn1tools` diff |
| §18 | `NULL` (0 bits) | Full | Full | `x691_vectors_test.mbt` + `asn1tools` diff |
| §19 | `SEQUENCE` (`OPTIONAL`/`DEFAULT` presence bitmap, `...`, extension additions, `[[ ... ]]` extension groups, unknown Open Type skipping) | Full | Full | `extensions_test.mbt` + `asn1tools` diff |
| §20 | `SEQUENCE OF` (fixed, bounded, extensible, unbounded, 16K+ fragmented) | Full | Full | `fragmentation_test.mbt` + `asn1tools` diff |
| §21–§22 | `SET` / `SET OF` | Out of Scope | Out of Scope | Documented in `goal.md` |
| §23 | `CHOICE` (`AUTOMATIC TAGS` declaration order, root index, extensible Open Type alternatives) | Full | Full | `codec_uper_test.mbt` + `asn1tools` diff |
| §24–§25 | `OBJECT IDENTIFIER` / `RELATIVE-OID` | Out of Scope | Out of Scope | Documented in `goal.md` |
| §30 | Known-multiplier strings (`IA5String`, `VisibleString`, `NumericString`, `PrintableString`), `FROM(...)` permitted alphabet compaction, APER power-of-2 bit rounding & alignment (`ub * b > 16` fixed / `>= 16` variable), `UTF8String` | Full | Full | `extensions_test.mbt` + `coverage_matrix_test.mbt` + `asn1tools` diff |

## Verified Quirks in External Oracle (`asn1tools 0.169.0`)

During live differential testing against Python `asn1tools 0.169.0`, we directly inspected `asn1tools/codecs/per.py` and `asn1tools/codecs/uper.py` and verified four areas where `moon-asn1per` adheres strictly to ITU-T X.691 while `asn1tools 0.169.0` diverges or omits support:

1. **Extensible `BIT STRING` SIZE constraints**: `asn1tools 0.169.0` raises `NotImplementedError: BIT STRING extension is not yet implemented.` `moon-asn1per` fully encodes and decodes extensible `BIT STRING` constraints in both UPER and APER.
2. **Semi-constrained `INTEGER (lb..MAX)`**: `asn1tools 0.169.0` treats `lb..MAX` as unconstrained without subtracting `lb`, whereas ITU-T X.691 §13.2.3 & §11.7 mandate encoding `v - lb` as a non-negative binary integer. `moon-asn1per` follows X.691 §11.7.
3. **Top-level `NULL` (0-bit complete encoding)**: `asn1tools 0.169.0` outputs `0` bytes (`b""`) for a standalone top-level `NULL`, whereas ITU-T X.691 §11.1 specifies a single zero octet (`0x00`) whenever the complete encoding is empty. Inside a `SEQUENCE` or `CHOICE`, both match byte-for-byte.
4. **APER zero-length variable `BIT STRING` / `OCTET STRING`**: `asn1tools 0.169.0` calls `encoder.align()` unconditionally even when the encoded length is `0`, whereas ITU-T X.691 §10.9.3.3 states an octet-aligned bit-field of zero length adds no alignment padding bits. For all non-empty lengths (and trailing-field empties), both match byte-for-byte.
