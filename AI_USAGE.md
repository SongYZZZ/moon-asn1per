# AI Usage Disclosure (`AI_USAGE.md`)

In accordance with open-source engineering transparency, this repository documents how AI tools assisted during development and how every artifact was independently verified.

## How AI Was Used

- AI coding agents assisted with module scaffolding, ITU-T X.691 encoder/decoder implementation, `.asn` subset parser authoring, unit/property/adversarial test generation, and technical documentation drafting.
- All code was authored originally for this project in pure MoonBit without copying GPL/LGPL or proprietary ASN.1 compiler implementations.

## Independent Verification & Ground Truth

No claim in this repository relies solely on AI self-assessment. Every behavioral and quantitative claim was verified by executable tools:

1. **Compiler & Formatter Verification**: `moon fmt --check`, `moon check --deny-warn`, and `moon test --deny-warn` passed with zero warnings across all three MoonBit targets (`native`, `js`, `wasm-gc`) on `moonc v0.10.9+6e6c44045`.
2. **Independent External Differential Oracle**: `scripts/diff_asn1tools.py` executed live against Python `asn1tools 0.169.0` across 80 UPER and APER test cases (40 UPER + 40 APER), achieving `80/80` (100.0%) byte-for-byte equality (`docs/interop-results.json`). Where `asn1tools 0.169.0` diverges from ITU-T X.691 (e.g., semi-constrained integers, top-level `NULL`, extensible `BIT STRING`), the oracle's Python source was directly inspected and documented transparently in `docs/X691_COVERAGE.md`.
3. **Adversarial & Property Testing**: 1,200 fixed-seed randomized property iterations, 300 random fuzz buffers, and complete byte-truncation and single-bit-flip sweeps ran on all 3 targets with zero panics.
4. **Measured Metrics Only**: All LOC counts (`scripts/count_code.py`), test counts (`moon test`), example outputs (`moon run examples/*`), and release benchmarks (`docs/BENCHMARKS.md`) were directly measured and recorded verbatim.
