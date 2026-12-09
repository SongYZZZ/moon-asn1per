# Benchmarks (`docs/BENCHMARKS.md`)

All measurements below were collected locally from real release builds of `SongYZZZ/moon-asn1per` (`v0.2.0`) on Windows using `moonc v0.10.9+6e6c44045`. No synthetic estimates or extrapolated figures are included.

## Workload

Built-in CLI benchmark (`cmd/main -- bench 5000`):

- **Schema**: `BenchV2X` (`CamLite`), a realistic 8-field extensible ETSI ITS CAM-style `SEQUENCE` containing:
  - Constrained `INTEGER` fields (`0..255`, `0..4294967295`, `-900000000..900000001`, `-1800000000..1800000001`, `0..16383`, `0..3601`)
  - Extensible `ENUMERATED` (`StationType`)
  - Optional `IA5String` with `FROM ("A".."Z" | "0".."9" | "-")` permitted alphabet compaction (`SIZE (1..10)`)
- **Operations per iteration**: 4 full operations (UPER encode + UPER decode + APER encode + APER decode) with strict trailing-zero-bit verification enabled.
- **Total operations per run**: `5,000 × 4 = 20,000` codec operations (`120,000` UPER wire bytes + `150,000` APER wire bytes, i.e., `24` bytes/frame UPER vs `30` bytes/frame APER).
- **Methodology**: 1 warmup run followed by 3 timed wall-clock runs; median reported below.

## Measured Results (`v0.2.0`, `--release`)

| Target | Invocation | Run 1 (ms) | Run 2 (ms) | Run 3 (ms) | Median (ms) | Throughput (ops/s) | Avg Latency (μs/op) |
|--------|------------|------------|------------|------------|-------------|--------------------|---------------------|
| `wasm-gc` | `moon.exe run --target wasm-gc --release cmd/main -- bench 5000` | 328.66 | 328.37 | 302.56 | **328.37** | **60,907** | 16.42 |
| `js` | `node _build/js/release/build/cmd/main/main.js bench 5000` | 351.13 | 367.88 | 393.24 | **367.88** | **54,366** | 18.39 |
| `native` | `_build/native/release/build/cmd/main/main.exe bench 5000` | 444.42 | 451.73 | 401.27 | **444.42** | **45,002** | 22.22 |

## Wire-Size Compression Comparison (Measured on `v2x_cam` Example)

| Representation | Wire Size | Ratio vs JSON |
|----------------|-----------|---------------|
| Canonical JSON (`CamMessage`) | 251 bytes | 100.0% |
| `moon-asn1per` UPER (`CamMessage`) | 23 bytes (180 payload bits) | **9.2%** (~90.8% smaller) |

## Reproducing Locally

```powershell
$env:MOON_HOME = "D:\Moonbit"
D:\Moonbit\bin\moon.exe build --target native --release cmd/main
D:\Moonbit\bin\moon.exe build --target js --release cmd/main
D:\Moonbit\bin\moon.exe build --target wasm-gc --release cmd/main

_build\native\release\build\cmd\main\main.exe bench 5000
node _build\js\release\build\cmd\main\main.js bench 5000
D:\Moonbit\bin\moon.exe run --target wasm-gc --release cmd/main -- bench 5000
```
