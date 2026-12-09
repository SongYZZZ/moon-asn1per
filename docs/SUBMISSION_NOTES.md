# Project Submission Reference Notes (`docs/SUBMISSION_NOTES.md`)

This document summarizes verified, factual project metrics for `SongYZZZ/moon-asn1per` (`v0.2.0`).

| Field | Verified Value |
|-------|----------------|
| Module Name | `SongYZZZ/moon-asn1per` |
| Repository URL | `https://github.com/SongYZZZ/moon-asn1per` |
| Version | `0.2.0` (`version.mbt` + `moon.mod`) |
| License | `Apache-2.0` |
| Dependencies | Zero external dependencies (`moonbitlang/core` only, zero C FFI) |
| Toolchain | `moonc v0.10.9+6e6c44045` (`native`, `js`, `wasm-gc`) |
| Effective MoonBit LOC | `11,886` non-empty, non-comment lines (`43` `.mbt` files: `7,694` core, `3,598` tests, `20` CLI, `574` examples) |
| Named MoonBit Tests | `190/190` passing on `native`, `js`, and `wasm-gc` (`--deny-warn`) |
| Deterministic Property Tests | `1,200` randomized round-trip & v2→v1 compatibility iterations (fixed-seed Park–Miller PRNG) |
| Adversarial Fuzz & Mutation Tests | `300` fuzz buffers + complete byte-truncation & single-bit-flip sweeps + resource budget bombs (0 panics) |
| External Differential Oracle | `80/80` (`100.0%`) byte-for-byte match vs `asn1tools 0.169.0` (40 UPER + 40 APER, including 16K/32K fragmentation) |
| Runnable Examples | `10` standalone examples (`examples/*`), all verified runnable |
| Release Benchmark Throughput | `wasm-gc`: `60,907 ops/s` (`328.37 ms`), `js`: `54,366 ops/s` (`367.88 ms`), `native`: `45,002 ops/s` (`444.42 ms`) on 20,000 V2X CAM-lite ops |
| Wire Compression (V2X CAM example) | `251 B` JSON → `23 B` UPER (`180` bits, ~90.8% size reduction) |
