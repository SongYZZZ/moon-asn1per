# AI Usage Disclosure (`AI_USAGE.md`)

In accordance with open-source engineering transparency, this repository documents how AI tools assisted during development and how every artifact was independently verified.

## How AI Was Used

- AI coding agents assisted with module scaffolding, ITU-T X.691 encoder/decoder implementation, `.asn` parser authoring, unit/boundary/property/adversarial test generation, and technical documentation drafting.
- All code was authored originally for this project in pure MoonBit without copying GPL/LGPL or proprietary ASN.1 compiler implementations.

## Independent Verification & Ground Truth

No claim in this repository relies solely on AI self-assessment. Every behavioral and quantitative claim was verified by executable tools:

1. **Compiler, Formatter & Release Verification**: `moon fmt --check`, `moon check --deny-warn`, `moon test --deny-warn` (`247/247` tests), and `moon build --release` passed with zero warnings across all three MoonBit targets (`native`, `js`, `wasm-gc`) on `moonc v1.0.0-rc2+ca74ebe6d`.
2. **Independent External Differential Oracle**: `scripts/diff_asn1tools.py` executed live against Python `asn1tools 0.169.0` across 128 UPER and APER test cases (`64` UPER + `64` APER), achieving `128/128` (`100.0%`) pass (`docs/interop-results.json`). Where `asn1tools 0.169.0` diverges from ITU-T X.690 / X.691 (e.g., `REAL` odd-mantissa multiple-of-8 leading `0x00`, semi-constrained integers, top-level `NULL`, extensible `BIT STRING`), the oracle's Python source was directly inspected and documented transparently in `docs/X691_COVERAGE.md` and `docs/CONFORMANCE.md`.
3. **Red-Team Boundary, Adversarial & Property Testing**: Dedicated endpoint/overflow/fragmentation boundary checks (`redteam_boundary_test.mbt`), 1,200 fixed-seed randomized property iterations, 300 random fuzz buffers, and byte-truncation and single-bit-flip sweeps ran on all 3 targets with zero panics.
4. **Measured Metrics Only**: All LOC counts (`scripts/count_code.py`), test counts (`moon test`), example outputs (`moon run examples/*`), native CLI exit-code checks, and release benchmarks (`docs/BENCHMARKS.md`) were directly measured and recorded verbatim.
