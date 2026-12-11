# Project Submission Reference Notes (`docs/SUBMISSION_NOTES.md`)

This document summarizes verified, factual project metrics for `SongYZZZ/moon-asn1per` (`v0.3.0`).

| Field | Verified Value |
| --- | --- |
| Module Name | `SongYZZZ/moon-asn1per` |
| Repository URL | `https://github.com/SongYZZZ/moon-asn1per` |
| Version | `0.3.0` (`version.mbt` + `moon.mod`) |
| License | `Apache-2.0` (verbatim official Apache-2.0 `LICENSE`, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`, plus `NOTICE`) |
| Standard Target | ITU-T Recommendation X.691 (02/2021) \| ISO/IEC 8825-2:2021 — all built-in data types (§10–§31) across `BASIC-PER` / `CANONICAL-PER` × `UNALIGNED` / `ALIGNED` (see `docs/CONFORMANCE.md`) |
| Dependencies | Zero external dependencies (`moonbitlang/core` only, zero C FFI) |
| Toolchain | `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d` (`native`, `js`, `wasm-gc`) |
| Effective MoonBit LOC | `18,485` non-empty, non-comment lines (`49` `.mbt` files: `12,375` core, `5,375` tests, `20` CLI, `715` examples) |
| Named MoonBit Tests | `248/248` passing on `native`, `js`, and `wasm-gc` (`--deny-warn`) |
| Red-Team Boundary Suite | Closed-interval `[lb, ub]` & `lb-1`/`ub+1`, `127..65536` fragmentation thresholds, `Int64` extremes, `REAL` specials, `OID` arc bounds, truncations & non-zero pad bits (`redteam_boundary_test.mbt`) |
| Deterministic Property Tests | `1,200` randomized round-trip & v2→v1 compatibility iterations (fixed-seed Park–Miller PRNG) |
| Adversarial Fuzz & Mutation Tests | `300` fuzz buffers + byte-truncation & single-bit-flip sweeps + resource budget bombs (0 panics) |
| External Differential Oracle | `128/128` (`100.0%`) pass vs `asn1tools 0.169.0` (`64` UPER + `64` APER, recorded in `docs/interop-results.json`) |
| Runnable Examples | `12` standalone examples (`examples/*`), all verified runnable |
| Release Builds & Native CLI | `--release` builds verified on `native`, `js`, and `wasm-gc`; native CLI binary verified across all 9 public subcommands and non-zero error exit codes |
| Release Benchmark Throughput | `native`: `53,990 ops/s` (`370.44 ms`), `wasm-gc`: `52,589 ops/s` (`380.31 ms`), `js`: `45,849 ops/s` (`436.21 ms`) on 20,000 V2X CAM-lite ops |
| Wire Compression (V2X CAM example) | `251 B` JSON → `23 B` UPER (`180` bits, ~90.8% size reduction) |
