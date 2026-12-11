# `SongYZZZ/moon-asn1per` `v0.3.0` 工程终审自查记录（`docs/FINAL_REVIEW.md`）

- **自查日期**：2026-12-11（Asia/Shanghai）
- **公开仓库**：`https://github.com/SongYZZZ/moon-asn1per`（默认分支：`main`）
- **当前版本**：`0.3.0`（`moon.mod` 与 `version.mbt` 单一事实源一致）
- **目标标准**：**ITU-T Recommendation X.691 (02/2021) | ISO/IEC 8825-2:2021**（`BASIC-PER` / `CANONICAL-PER` × `UNALIGNED` / `ALIGNED`）

---

## 1. `v0.3.0` 核心整改与标准覆盖闭环

针对 `0.2.0` 初审反馈（此前在文档中将 `REAL`、`OBJECT IDENTIFIER` 等类型列为不支持范围）及终审合规要求，`v0.3.0` 已从代码实现、验证体系与合规文档三方面完成闭环：

1. **标准范围与代码补全**：取消 X.691 标准内部的一切人工类型排除，补齐 §15 `REAL`（二进制奇数尾数、底数 2/8/16、缩放因子 `F`、ISO 6093 NR1/NR2/NR3 十进制、`+0.0`/`-0.0`/`±INF`/`NaN`）、§24–§26 `OBJECT IDENTIFIER` / `RELATIVE-OID` / `OID-IRI` / `RELATIVE-OID-IRI`（任意大整数十进制 VLQ 与 `{ ... }` 字面量）、§21–§22 `SET` / `SET OF` 与规范标签排序、`BASIC-PER` / `CANONICAL-PER` 四种模式、§16–§17 具名比特 `BIT STRING` 与 `CONTAINING` 子类型、§27–§31 全部 15 种字符串、5 种时间类型与 3 种关联类型，以及 X.681–X.683 参数化类型与 `CLASS` 开放字段。
2. **许可证逐字节对齐**：根目录 `LICENSE` 与 Apache-2.0 官方原文逐字节一致（202 行、11,358 字节，SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`），新增根目录 `NOTICE`，并在 CI 中加入 SHA-256 强制门禁。
3. **符合性与追踪矩阵**：新增 8 列逐章节符合性矩阵 [docs/CONFORMANCE.md](./CONFORMANCE.md)（覆盖 §10–§32 / Annex A）与 9 列需求追踪矩阵 [docs/REQUIREMENTS_TRACEABILITY.md](./REQUIREMENTS_TRACEABILITY.md)。

---

## 2. 本地实测核验证据（`v0.3.0`）

| 检查项 | 实测结果与依据 |
| --- | --- |
| 工具链版本 | 官方 `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`，三后端一致 |
| 许可证完整性 | `LICENSE` SHA-256 = `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`，附 `NOTICE` |
| 有效 MoonBit 代码量 | `python scripts/count_code.py`：**18,485 行**有效代码（49 个 `.mbt` 文件：核心库 12,375 行、测试 5,375 行、CLI 入口 20 行、12 个示例 715 行） |
| 格式与静态检查 | `moon fmt --check` 零差异；`moon check --target native/js/wasm-gc --deny-warn` 三后端 0 警告、0 错误 |
| 全量测试与红队边界 | `moon test --target native/js/wasm-gc --deny-warn` 三后端均 **248/248 passed, 0 failed**（含 `redteam_boundary_test.mbt`、`real_oid_test.mbt`、`set_strings_ioc_test.mbt`、1,200 轮固定种子属性测试与 300 组模糊缓冲对抗测试） |
| 三端 Release 构建与原生 CLI | `moon build --target native/js/wasm-gc --release` 全部通过；直接运行 `_build/native/release/build/cmd/main/main.exe` 验证 9 个公开子命令（exit `0`）与非法输入错误退出码（exit `1`） |
| 可运行示例 | 12 个 `examples/*`（含新增 `real_and_oid` 与 `set_and_strings`）全部运行通过 |
| 外部成熟工具差分 | `python scripts/diff_asn1tools.py` 对照 `asn1tools 0.169.0`：**128/128 passed, 0 failed（100.0%）**，含 64 UPER + 64 APER 用例，记录于 `docs/interop-results.json` |
