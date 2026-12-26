# 内部终审交付验收报告（`SongYZZZ/moon-asn1per` `v0.3.2`）

本文档严格按照《MoonBit 黑客松项目全生命周期开发、合规审计与最终验收规范》第二十五节与第二十六节编制。所有检查项状态仅使用 `PASS`、`FAIL`、`UNVERIFIED` 或带依据的 `NOT APPLICABLE`，每项结论均附实测证据来源。

---

## 1. 当前参赛规则及来源（状态：`PASS`）

- **核查日期**：2026-12-26（Asia/Shanghai）
- **适用赛期**：2026 MoonBit 黑客松十二月赛（报名与验收截止：北京时间 2026-12-31 23:59）
- **已核验官方来源（实测 HTTP 200）**：
  1. `https://moonbitlang.github.io/Hackathon2026/`、`https://moonbitlang.github.io/Hackathon2026/events/2026-12/`（2026-12-18 新增十二月赛专题页，提交 `c175f90` / `a596db4`）与 `https://github.com/moonbitlang/Hackathon2026`：明确当前赛季为「十二月赛」，滚动资格审核，公开仓库持续提交。
  2. 飞书官方章程 `https://bxup9uklfcb.feishu.cn/wiki/Dx4Bwd6D1i3GfHkajQCcF7SznEd` 与 12 月报名表 `https://bxup9uklfcb.feishu.cn/share/base/form/shrcnWUMlgpbwHaXgzV7HmNhNhg`：4 项各 25 分季度评选标准（工程深度与实现强度、技术贡献与攻关、生态增量、开发与验证能力）。
  3. `https://moonbitlang.github.io/OSC2026/` 与 `https://github.com/moonbitlang/OSC2026`：核实为母赛事暑期历史赛程，未将历史赛期时间套用于 12 月赛。
  4. `https://mooncakes.io/` 与 `https://docs.moonbitlang.com/`：核实包注册表索引及官方文档站当前线上工具链规范。
  5. 组委会初审反馈邮件（2026-12-11）：指出 `0.2.0` 排除了 X.691 标准规定的 `REAL` 和 `OBJECT IDENTIFIER` 编解码，要求标准实现类项目必须以符合所选标准规定的能力为目标，不得在标准内部人为划定排除范围。

## 2. 项目核心价值与生态查重结果（状态：`PASS`）

- **检索范围与日期**：2026-12-09 初查、2026-12-11 二轮复查、2026-12-20 三轮复查、**2026-12-26 四轮实时检索** `mooncakes.io` 注册表（`moon search`）与 GitHub MoonBit 仓库。
- **多词根关键词**：`x691`、`x.691`、`uper`、`aper`、`asn1per`、`packed encoding rules`、`asn.1`、`asn1`。
- **近邻源码逐功能对比**：核查 `hbYlj/moonldap`、`oilleelssq-wq/MoonBit-PKI`、`lindividual/der`，确认三者均仅实现 ITU-T X.690 字节级 BER/DER（TLV 格式），均不具备 `.asn` 约束解析、X.691 受限整数/字母表位级压缩、16K–64K 分片、Open Type 扩展组或位偏移追踪能力。详见 [`docs/ECOSYSTEM_REVIEW.md`](ECOSYSTEM_REVIEW.md)。

## 3. 当前 Git Commit SHA 和版本（状态：`PASS`）

- **模块名称**：`SongYZZZ/moon-asn1per`
- **当前版本**：`0.3.2`（`moon.mod` 与 `version.mbt` `library_version()` 单一真相源一致）
- **代码基准提交**：以本仓库 `main` 分支最新公开提交为准（累计连续有效提交 ≥ 26 次，最新提交与对应 CI Run 见 GitHub `commits/main` 及第 17 节 CI 记录）。
- **有效代码规模**：实测 50 个 `.mbt` 文件，共 **20,002 行**有效非空非注释 MoonBit 代码（核心库 14 文件 `13,594` 行、测试 20 文件 `5,673` 行、CLI 入口 4 文件 `20` 行、12 个示例 `715` 行；总行数 `21,888` 行）。

## 4. 标准符合性检查结果（状态：`PASS`）

- **目标标准**：**ITU-T Recommendation X.691 (02/2021) | ISO/IEC 8825-2:2021**（覆盖 `BASIC-PER` / `CANONICAL-PER` × `UNALIGNED` / `ALIGNED` 四种编码模式），配套引用 ITU-T X.680–X.683 (02/2021) 及 X.691 §15/§24/§25 引用的 ITU-T X.690 内容八位组规范。
- **逐条款验证**：已补齐并逐条核验 §10–§31 全部内置类型与规则，包括 `BOOLEAN`、`INTEGER`、`ENUMERATED`、`REAL`（二进制奇数尾数、底数 2/8/16、缩放因子 `F`、ISO 6093 NR1/NR2/NR3 十进制、`+0.0`/`-0.0`/`±INF`/`NaN` 以及 §15.1 `BASIC-PER` 与 §15.2 `CANONICAL-PER` 严格区分）、`BIT STRING`（含具名比特尾零剥离、`SemiConstrained` 解码下界与 `CONTAINING`）、`OCTET STRING`（含 `CONTAINING`）、`NULL`、`SEQUENCE`（含扩展组 `[[...]]` 与 CANONICAL `DEFAULT` 省略）、`SEQUENCE OF`、`SET`（跨四类标签规范排序）、`SET OF`（CANONICAL 补零字节字典序编码排序与解码校验）、`CHOICE`、`OBJECT IDENTIFIER`（任意大整数十进制 VLQ 与 `{...}` 字面量）、`RELATIVE-OID`、`OID-IRI`、`RELATIVE-OID-IRI`、15 种已知/非已知乘数字符集串（含 `BMPString`、`UniversalString`、`GeneralString`、`UTF8String` `SIZE` 字符计数校验等）、7 种时间日期类型（`GeneralizedTime`、`UTCTime`、`TIME`、`DATE`、`TIME-OF-DAY`、`DATE-TIME`、`DURATION`，含格里高利闰年日历与 `24:00:00` 校验）、3 种关联类型（`EXTERNAL`、`EMBEDDED PDV`、`CHARACTER STRING`）、16K–64K 长度分片，以及参数化类型展开与 `CLASS` 信息对象类开放类型字段。X.691 标准内部无任何被排除的内置数据类型。8 列逐章节矩阵详见 [`docs/CONFORMANCE.md`](CONFORMANCE.md)。

## 5. 核心功能完成情况（状态：`PASS`）

- 16 项核心需求（`REQ-01` 至 `REQ-16`）全部实现并通过对应单测、示例、CLI 与外部差分验证，核心路径中无 `TODO`、占位返回值或硬编码测试样例。9 列追踪矩阵详见 [`docs/REQUIREMENTS_TRACEABILITY.md`](REQUIREMENTS_TRACEABILITY.md)。

## 6. 工具链和依赖版本（状态：`PASS`）

- **操作系统及架构**：Windows 10/11 x86_64（本地开发环境）+ Ubuntu 24.04 x86_64（GitHub Actions CI 环境）
- **MoonBit 工具链**：`moon 0.1.20261218 (6ec65ea 2026-12-18)` / `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)` / `moonrun 0.1.20261218`（2026-12-23 官方最新发布，与 `hustcer/setup-moonbit@v1.27` 一致）
- **运行时直接与传递依赖**：仅标准库 `moonbitlang/core`（`moonbitlang/core/encoding/utf8`、`moonbitlang/core/string`、`moonbitlang/core/env`），零第三方 Mooncakes 依赖、零 C FFI
- **外部测试对照环境**：Python 3.12 + `asn1tools 0.169.0`（仅用于 `scripts/diff_asn1tools.py`，不随包分发）

## 7. 构建目标及构建结果（状态：`PASS`）

| 构建目标 | Debug 构建 | Release 构建 (`--release`) | 静态检查 (`--deny-warn`) | 状态 |
| --- | --- | --- | --- | --- |
| `native` | 成功（生成 `main.exe` 及 12 个示例可执行文件） | 成功（生成 `_build/native/release/build/cmd/main/main.exe`） | 0 警告、0 错误 | `PASS` |
| `js` | 成功（生成 `main.js` 及 12 个示例脚本） | 成功（生成 `_build/js/release/build/cmd/main/main.js`） | 0 警告、0 错误 | `PASS` |
| `wasm-gc` | 成功（生成 `main.wasm` 及 12 个示例模块） | 成功（生成 `_build/wasm-gc/release/build/cmd/main/main.wasm`） | 0 警告、0 错误 | `PASS` |

## 8. 实际执行的命令及退出码（状态：`PASS`）

| 执行命令 | 退出码 | 结果摘要 |
| --- | ---: | --- |
| `moon version --all` | `0` | `moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9` |
| `moon fmt --check` | `0` | 格式零差异 |
| `moon info` | `0` | `pkg.generated.mbti` 公共接口快照一致 |
| `moon check --target native --deny-warn` | `0` | 0 警告通过 |
| `moon check --target js --deny-warn` | `0` | 0 警告通过 |
| `moon check --target wasm-gc --deny-warn` | `0` | 0 警告通过 |
| `moon build --target native --release` | `0` | 生成原生 Release CLI 与 12 个示例 |
| `moon build --target js --release` | `0` | 生成 JS Release CLI 与 12 个示例 |
| `moon build --target wasm-gc --release` | `0` | 生成 Wasm-GC Release CLI 与 12 个示例 |
| `moon test --target native --deny-warn` | `0` | `Total tests: 252, passed: 252, failed: 0.` |
| `moon test --target js --deny-warn` | `0` | `Total tests: 252, passed: 252, failed: 0.` |
| `moon test --target wasm-gc --deny-warn` | `0` | `Total tests: 252, passed: 252, failed: 0.` |
| `moon run examples/<12 个示例>` | `0` | 12/12 示例运行输出正常 |
| `python scripts/diff_asn1tools.py` | `0` | `128/128 passed, 0 failed (100.0%)` |
| `_build/native/release/build/cmd/main/main.exe unknown-subcommand` | `1` | 非法输入输出结构化错误 JSON 并以退出码 `1` 终止 |

## 9. 单元测试和集成测试结果（状态：`PASS`）

- 20 个 `*_test.mbt` 测试文件共 **252 个具名测试**在 `native`、`js`、`wasm-gc` 三后端全部 `252/252` 通过，覆盖 X.691 §10–§31 全部类型与四种编码模式、`.asn` 模块解析器（含具名整数常量）、严格 X.680/X.690 时间历法校验、位偏移追踪器、`diff_schemas` 演进兼容性分析与 CLI 接口。

## 10. CLI 端到端验证结果（状态：`PASS`）

- 对编译产出的原生 Release 二进制 `_build/native/release/build/cmd/main/main.exe` 逐一实测全部 **9 个公开子命令**：`version`、`help`、`parse-schema`、`validate-schema`、`encode`、`decode`、`trace`、`roundtrip`、`bench`（支持 `--variant uper|aper|cuper|caper` 与 `--format table|json`），均返回结构化结果且退出码为 `0`。
- 对未知子命令、畸形十六进制与越界整数载荷实测返回 `{"ok":false,"error":...}` 且进程退出码为 `1`。

## 11. 边界测试与随机测试结果（状态：`PASS`）

- **确定性随机与对抗测试**：固定种子 Park-Miller PRNG 执行 **1,200 轮**随机往返及 v2→v1 扩展兼容属性测试（`property_test.mbt`），以及 **300 组**随机模糊字节流、全前缀截断与全单比特翻转扫描（`adversarial_test.mbt`）。
- **红队专项边界测试（`redteam_boundary_test.mbt`，12 项专项套件）**：覆盖闭区间 `[lb, ub]` 两个精确端点（`v == lb`、`v == ub`）及紧邻越界值（`lb - 1`、`ub + 1`）、长度限定符与 16K 分片阈值邻域（`0, 1, 127, 128, 16383, 16384, 16385, 32768, 49152, 65535, 65536`）、空数组与单元素容器、`Int64::MIN`/`Int64::MAX` 与 9 字节溢出拒绝、`REAL` 特殊值与 §15.1 `BASIC-PER` vs §15.2 `CANONICAL-PER` 规范编码校验、`OID` 首弧边界（`0.0..0.39`、`1.0..1.39`、`2.0..2.999` 及非法 `0.40`/`1.40`/`3.0`/前导 `0x80`/截断 VLQ）、截断流与非零对齐填充位拒绝。

## 12. 独立参考实现对比（状态：`PASS`）

- 通过 `scripts/diff_asn1tools.py` 调用独立 Python 开源实现 `asn1tools 0.169.0` 对拍 **128 组用例**（64 组 UPER + 64 组 APER，涵盖 `REAL`、`OBJECT IDENTIFIER`、`SET` 自动/显式标签、`SET OF`、`BMPString`、`UniversalString`、`GeneralizedTime`、`UTCTime`、`DATE`/`TIME-OF-DAY`/`DATE-TIME`、具名位串、参数化类型、16K/32K 分片及 V2X CAM / 5G RRC / S1AP / CPDLC 工业协议），结果 **128/128 通过，0 失败**，明细记录于 [`docs/interop-results.json`](interop-results.json)。

## 13. 性能测试及复现方法（状态：`PASS`）

- 在 Windows x86_64、`moonc v1.0.0-rc2+ca74ebe6d` `--release` 模式下执行 `bench 5000`（合计 20,000 次 V2X CAM-lite UPER/APER 编解码操作）：
  - `native`：`370.44 ms`（`53,990 ops/s`）
  - `wasm-gc`：`380.31 ms`（`52,589 ops/s`）
  - `js`：`436.21 ms`（`45,849 ops/s`）
  - 复现命令与硬件环境记录于 [`docs/BENCHMARKS.md`](BENCHMARKS.md)。

## 14. 开源许可证检查结果（状态：`PASS`）

- 根目录 [`LICENSE`](../LICENSE) 直接采用 `https://www.apache.org/licenses/LICENSE-2.0.txt` 官方完整原文（202 行、11,358 字节、LF 换行，SHA-256 为 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`），第 1 至第 9 节及附录完整无删改。
- 根目录 [`NOTICE`](../NOTICE)、[`moon.mod`](../moon.mod)（`license = "Apache-2.0"`）、[`README.md`](../README.md)、[`THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md) 与发布包内 `LICENSE` 完全一致，并在 GitHub Actions CI 三项作业中通过 `sha256sum -c` 自动强制校验。

## 15. 第三方来源检查结果（状态：`PASS`）

- 全仓 50 个 `.mbt` 源码文件 100% 为原创纯 MoonBit 实现，仅依赖 `moonbitlang/core`（Apache-2.0），未复制或重新授权任何第三方源码。
- 参考规范（ITU-T X.680–X.683 / X.690 / X.691 / X.697）与外部仅测试期工具（`asn1tools 0.169.0`，MIT，未打包）已在 [`THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md) 中完整记录。

## 16. GitHub 公开可访问性检查（状态：`PASS`）

- **公开仓库地址**：`https://github.com/SongYZZZ/moon-asn1per`（默认分支 `main`）。
- 在不携带任何 `Authorization` 凭据的匿名 HTTP 请求下核验仓库元数据与源码快照均可公开访问（`HTTP 200`，`private: false`），且仓库名称、模块名 `SongYZZZ/moon-asn1per` 与参赛材料完全一致。

## 17. CI 检查结果（状态：`PASS`）

- `.github/workflows/ci.yml` 包含三项作业：
  1. `verify`：`LICENSE` SHA-256 与 `NOTICE` 校验、`moon fmt --check`、三后端 `moon check --deny-warn`、三后端 `moon test --deny-warn`（252/252）、三后端 Debug & Release 构建、`moon info` 差异检查、原生 Release CLI 全子命令与非零退出码实测、12 个示例运行、`moon package --list`。
  2. `interop-asn1tools`：校验 `LICENSE` SHA-256，安装 `asn1tools==0.169.0` 并运行 128 组 UPER/APER 差分套件。
  3. `registry-install`：干净 Ubuntu 环境执行 `moon new` + `moon add SongYZZZ/moon-asn1per@0.3.2`，校验 `.mooncakes/SongYZZZ/moon-asn1per/LICENSE` SHA-256 并在三后端编译运行 `SEQUENCE + OBJECT IDENTIFIER + REAL` 公开 API。
- 每次推送后均核验最新 `HEAD` Commit 对应的 GitHub Actions Run 状态为 `completed / success`。

## 18. Mooncakes 发布及独立安装验证（状态：`PASS`）

- 已发布至 `https://mooncakes.io/docs/SongYZZZ/moon-asn1per`（版本 `0.3.2`，下载地址 `https://download.mooncakes.io/user/SongYZZZ/moon-asn1per/0.3.2.zip`），实测核验发布归档内含完整无删减 `LICENSE`（SHA-256 `cfc7749b...`）、`NOTICE` 及全部子包 `README.md`。
- 在脱离开发工作区的独立干净临时目录中执行无凭据冷启动下载、构建、252 项测试与原生 Release CLI 验证，并创建独立消费者工程安装 `SongYZZZ/moon-asn1per@0.3.2` 在 `native`、`js`、`wasm-gc` 三后端调用公开 API（含 `OBJECT IDENTIFIER` 与 `REAL` 编解码往返）验证通过。

## 19. 申报承诺与实际交付一致性（状态：`PASS`）

- 已消除 `0.2.0` 初审驳回指出的类型排除问题，申报材料与实际仓库、版本 `0.3.2`、252 项测试、128 组外部差分、12 个示例及许可证全文完全一致。

## 20. 未完成事项、已知限制及剩余风险（状态：`PASS`）

- **已知合理边界**：
  1. `INTEGER` 运行时值模型 `IntVal(Int64)` 采用 64 位有符号整数（覆盖 `[-2^63, 2^63 - 1]`），超过 8 字节二补码范围的超大整数在解码时返回确定性 `IntegerOverflow`（注：`OBJECT IDENTIFIER` 与 `RELATIVE-OID` 弧则已采用任意长度十进制数字数组实现，不受 64 位限制）。
  2. 内置 `.asn` 解析器聚焦单模块内 PER 编解码所需的类型、标签、具名整数常量、约束、参数化模板与 `CLASS` 开放字段解析，不涉及跨文件 `IMPORTS` 文件系统解析（多模块定义可合并传入同一文本解析）。
  3. Windows PowerShell 5.1 向原生 `.exe` 传递内联 JSON 参数时需转义内部双引号 `\"`（已在 `README.md` 单独提供 PowerShell 5.1 示例）。

---

## 内部提交门禁结论

**READY：已核验的核心要求全部通过，可以进入人工提交复核。**
