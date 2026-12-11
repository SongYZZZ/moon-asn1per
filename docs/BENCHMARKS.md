# Benchmarks (`docs/BENCHMARKS.md`)

All measurements below were collected locally from real release builds of `SongYZZZ/moon-asn1per` (`v0.3.0`) on Windows using `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`. No synthetic estimates or extrapolated figures are included.

## Workload

Built-in CLI benchmark (`cmd/main -- bench 5000`):

- **Schema**: `BenchV2X` (`CamLite`), a realistic 8-field extensible ETSI ITS CAM-style `SEQUENCE` containing:
  - Constrained `INTEGER` fields (`0..255`, `0..4294967295`, `-900000000..900000001`, `-1800000000..1800000001`, `0..16383`, `0..3601`)
  - Extensible `ENUMERATED` (`StationType`)
  - Optional `IA5String` with `FROM ("A".."Z" | "0".."9" | "-")` permitted alphabet compaction (`SIZE (1..10)`)
- **Operations per iteration**: 4 full operations (UPER encode + UPER decode + APER encode + APER decode) with strict trailing-zero-bit verification enabled.
- **Total operations per run**: `5,000 × 4 = 20,000` codec operations (`120,000` UPER wire bytes + `150,000` APER wire bytes, i.e., `24` bytes/frame UPER vs `30` bytes/frame APER).
- **Methodology**: 1 warmup run followed by 3 timed wall-clock runs; median reported below.

## Measured Results (`v0.3.0`, `--release`, `moonc v1.0.0-rc2+ca74ebe6d`)

| Target | Invocation | Run 1 (ms) | Run 2 (ms) | Run 3 (ms) | Median (ms) | Throughput (ops/s) | Avg Latency (μs/op) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `native` | `_build/native/release/build/cmd/main/main.exe bench 5000` | 370.44 | 384.48 | 355.11 | **370.44** | **53,990** | 18.52 |
| `wasm-gc` | `moon run --target wasm-gc --release cmd/main -- bench 5000` | 380.31 | 345.08 | 383.73 | **380.31** | **52,589** | 19.02 |
| `js` | `node _build/js/release/build/cmd/main/main.js bench 5000` | 482.99 | 432.88 | 436.21 | **436.21** | **45,849** | 21.81 |

## Wire-Size Compression Comparison (Measured on `v2x_cam` Example)

| Representation | Wire Size | Ratio vs JSON |
| --- | --- | --- |
| Canonical JSON (`CamMessage`) | 251 bytes | 100.0% |
| `moon-asn1per` UPER (`CamMessage`) | 23 bytes (180 payload bits) | **9.2%** (~90.8% smaller) |

## Reproducing Locally

```bash
moon build --target native --release
moon build --target js --release
moon build --target wasm-gc --release

_build/native/release/build/cmd/main/main bench 5000
node _build/js/release/build/cmd/main/main.js bench 5000
moon run --target wasm-gc --release cmd/main -- bench 5000
```
