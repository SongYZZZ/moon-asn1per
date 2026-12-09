# `SongYZZZ/moon-asn1per` 项目规划与验收目标（`goal.md`）

> 本文档按项目规划编写，尚未完成实测的量化指标均标注为**拟定验收目标**（以固定语料实测为准），后续交付文档中的结果数据将全部替换为实测输出。

---

## 1. 项目基本信息

| 项目项 | 内容 |
|--------|------|
| 模块名 | `SongYZZZ/moon-asn1per` |
| 仓库地址 | `https://github.com/SongYZZZ/moon-asn1per` |
| 许可证 | `Apache-2.0` |
| 实现语言与依赖 | 纯 MoonBit（仅使用 `moonbitlang/core` 标准库，零外部第三方依赖、零 C FFI） |
| 目标工具链 | `moonc v0.10.9+6e6c44045`（`native` / `js` / `wasm-gc` 三后端） |
| 计划版本路线 | 初验 `0.1.0` → 终验 `0.2.0` |
| 项目定位 | ITU-T X.691 ASN.1 Packed Encoding Rules（UPER 与 APER）Schema 运行时、`.asn` 子集解析器、位级编解码器、位偏移追踪器、规范 JSON 桥接器与 CLI |

---

## 2. 项目最终定位与完整数据流

`moon-asn1per` 为 MoonBit 生态补齐 ASN.1 压缩编码规则（Packed Encoding Rules，简称 PER，对应 ITU-T X.691）的纯语言实现。开发者既可通过 `.asn` 模块文本动态加载 Schema，也可通过类型安全的 AST 构造器声明 Schema，在统一资源预算下完成 UPER/APER 双向编解码、位级字段布局追踪及 JSON 互转。

```text
   .asn 模块文本 ──▶ [Lex/Parse] ──▶ Schema AST ──▶ [Validate] ──▶ Checked Schema
   (或代码构造)                          │                               │
                                         │                               ▼
   JSON 字符串   ──▶ [Strict JSON] ──▶ PerValue ──▶ [ValueValidate] ──▶ [PER Encoder (UPER/APER)]
                                         ▲                               │
                                         │                       ┌───────┴───────┐
                                         │                       ▼               ▼
   [JSON Serializer] ◀────────────── PerValue ◀── [PER Decoder] ◀── 紧凑字节流   BitTrace 位偏移表
                                                      │         (含 16K 分片     (字段路径/起止位/
                                                      │          与 Open Type)     X.691 规则说明)
                                                      ▼
                                               CodecBudget 守卫
                                      (max_bits / max_depth / max_items /
                                       max_fragments / strict_trailing_zero)
```

---

## 3. 项目解决的实际问题与真实使用场景

1. **车联网 V2X 消息编解码（SAE J2735 / ETSI ITS CAM & DENM）**：V2X 空口广播帧（如 CAM 协作感知消息、BSM 基本安全消息）受限于无线带宽与时延，行业标准要求采用 ASN.1 UPER 位级压缩编码。同一条结构体消息经 UPER 编码后通常比 JSON 节省 70% 以上载荷体积。`moon-asn1per` 提供纯 MoonBit 运行时，使嵌入式网关、边缘节点及 Web 仿真平台共享同一份编解码逻辑。
2. **浏览器 Wasm 端 5G RRC 与航空 CPDLC 信令分析**：3GPP 5G NR RRC、LTE S1AP/NGAP（APER）及民航 ATN CPDLC（UPER）协议大量使用可扩展 `CHOICE`、`ENUMERATED`、`OPTIONAL` 位图及 Open Type 扩展组。由于 `moon-asn1per` 零 C FFI 且支持 `wasm-gc` 与 `js`，可直接编译到浏览器端，配合位偏移追踪器（Bit-Offset Tracer）实时展示每个字段占用的精确比特区间，无需依赖服务端 C 工具（如 `asn1c`）。
3. **低带宽 IoT 与卫星链路紧凑位级协议**：LoRaWAN、NB-IoT 及短报文链路中，单帧可用载荷常在数十字节以内。借助 X.691 受限整数（如 `0..1023` 仅占 10 bit）、受限字母表（`FROM("0123456789")` 字符压缩到 4 bit/char）和前向兼容扩展标记（`...`），团队可在保持严格 Schema 演进能力的同时最小化链路开销。

---

## 4. 与现有项目的区别及规范依据

### 4.1 2026-12-09 双站排重证据

截至 2026-12-09，在 Mooncakes 注册表（共检索 4,353 个模块）与 GitHub MoonBit 仓库中，针对 `X.691`、`UPER`、`APER`、`asn1per` 及 ASN.1 Packed Encoding Rules 的检索结果均为 **0 命中**。生态中与 ASN.1 相关的近邻项目均为 **ITU-T X.690（BER/DER）字节级 TLV** 编码器，具体差异如下：

| 项目 | 编码标准 | 编码粒度 | 约束驱动压缩 | 扩展标记与 Open Type | 与本项目差异 |
|------|----------|----------|--------------|----------------------|--------------|
| `hbYlj/moonldap` | X.690 BER（LDAP 子集） | 字节级 TLV | 无 | 无 | 仅面向 LDAP 报文，不支持 X.691 位级打包 |
| `oilleelssq-wq/MoonBit-PKI` | X.690 DER（X.509/PKI） | 字节级 TLV | 无 | 无 | 面向证书/密钥 DER 序列化，无 UPER/APER |
| `lindividual/der` | X.690 DER | 字节级 TLV | 无 | 无 | 通用 DER 读写，不包含 `.asn` Schema 解析与 PER |
| **`SongYZZZ/moon-asn1per`** | **ITU-T X.691 UPER & APER** | **比特级（MSB-first）** | **完整受限整数/大小/字母表压缩** | **支持 `...` 与 `[[ ... ]]` 前向兼容** | 填补 MoonBit 生态 X.691 空白 |

### 4.2 规范依据

核心规则严格对照 **ITU-T Recommendation X.691 (02/2021) / ISO/IEC 8825-2**（ASN.1 Encoding Rules: Specification of Packed Encoding Rules）以及 **ITU-T X.680**（ASN.1 基本记法）的子集实现，并以 Python `asn1tools 0.169.0` 作为外部独立差分预言机（Oracle）逐字节核验。

---

## 5. 项目设计原则与架构方案取舍

- **零外部依赖与三后端一致**：仅依赖 `moonbitlang/core`，确保 `native`、`js`、`wasm-gc` 三个目标共享完全一致的编解码与错误处理语义。
- **内部 `raise`，公共边界全 `Result[T, PerError]`**：所有公共 API 不向调用方抛出未捕获异常，不调用 `unwrap` 处理外部输入；每个错误都携带阶段、错误类、比特偏移、字段路径与可读消息。
- **运行时 Schema 解释器优先于离线代码生成**：直接提供 `.asn` 解析器 + AST 解释执行，降低浏览器/CLI 动态分析场景的使用门槛；同时保留清晰 AST 结构，便于未来扩展静态代码生成。
- **确定性编码与严格校验**：解码默认校验尾部填充位必须全为 `0`（`strict_trailing_zero_bits = true`），编码对受限整数、长度限定符和字符集采取规范最小表示。
- **安全预算内置于位流层**：位预算、嵌套深度、集合元素数、16K 分片次数与字符串长度上限在编解码入口统一校验，防止畸形输入引发内存放大或栈溢出。

---

## 6. 功能边界与支持矩阵

| 能力域 | 初验 `0.1.0` | 终验 `0.2.0` | 明确范围外（Out of Scope） |
|--------|--------------|--------------|----------------------------|
| 编码变体 | UPER + APER 核心规则 | UPER + APER 全量矩阵 + 外部差分核验 | BER / DER / CER / XER / OER / JER 扩展选项 |
| 基础类型 | `BOOLEAN`、`NULL`、`INTEGER`（受限/半受限/无约束）、`ENUMERATED`（含 `...`） | 补充 `INTEGER` 扩展范围 `(lb..ub, ...)` 与 63 位边界覆盖 | `REAL`、`OBJECT IDENTIFIER`、`RELATIVE-OID`、`GeneralizedTime` |
| 串类型 | `BIT STRING`、`OCTET STRING`、`IA5String`/`VisibleString`/`NumericString`/`PrintableString`/`UTF8String` | `FROM(...)` 受限字母表比特压缩、16K/32K/48K/64K 分片与重组 | `BMPString`、`UniversalString`、`TeletexString` |
| 构造类型 | `SEQUENCE`（`OPTIONAL`/`DEFAULT` 位图、`...`）、`SEQUENCE OF`、`CHOICE`（含 `...`）、`TypeRef` | `[[ ... ]]` 扩展版本组、Open Type 包装与未知扩展静默跳过 | `SET`、`SET OF`、Information Object Class（IOC）与参数化类型 |
| `.asn` 解析器 | `DEFINITIONS AUTOMATIC TAGS ::= BEGIN ... END`、注释、范围与 `SIZE` 约束 | `FROM(...)` 字母表、扩展组 `[[ ... ]]`、约束语义与环依赖校验 | 完整 X.680 值引用表达式与宏语法 |
| 诊断与工具 | 结构化 `PerError`、Bit-Offset Tracer、JSON 桥接、CLI、5 个示例 | 10 个示例、确定性属性测试、对抗性 Harness、`asn1tools` 差分脚本、三端基准 | 图形化 GUI 客户端 |

---

## 7. 总体架构、模块职责与候选公共 API

### 7.1 模块职责划分

- `version.mbt`：唯一版本号来源（`library_version()`）。
- `error.mbt`：`PerErrorStage`、`PerErrorKind`、`PerError` 与边界转换。
- `budget.mbt`：`CodecBudget` 资源守卫与 `PerVariant`（`Uper` / `Aper`）。
- `bitstream.mbt`：MSB-first 受检 `BitWriter` 与 `BitReader`、位偏移查询、八位组对齐与尾部零填充检查。
- `per_length.mbt`：X.691 受限整数、通常小非负整数（Normally-Small Non-Negative Whole Number）、半受限整数、无约束二补码整数、长度限定符（`<= 127`、`128..16383`、16K–64K 分片）。
- `schema.mbt`：`AsnType`、`FieldDef`、`ChoiceAlt`、`Schema` AST 与字母表定义。
- `inspector.mbt`：Schema 合法性校验（重复字段、越界 `lb > ub`、未定义 `TypeRef`、直接递归环）、规范 Schema 打印器、位布局追踪表格式化器。
- `asn_parser.mbt`：`.asn` 词法分析器与递归下降解析器。
- `value.mbt`：`PerValue` 值模型、严格 JSON 解析器、规范 JSON 序列化器、Hex 编解码、按 Schema 校验值。
- `encoder.mbt` / `decoder.mbt`：UPER 与 APER 完整编解码引擎，支持可选 `BitTraceEntry` 记录。
- `cmd/main/`：跨三端一致的 CLI 工具（`version` / `help` / `parse-schema` / `validate-schema` / `encode` / `decode` / `trace` / `roundtrip` / `bench`）。

### 7.2 候选公共 API

```moonbit
pub fn library_version() -> String
pub fn parse_asn1_module(source : String) -> Result[Schema, PerError]
pub fn validate_schema(schema : Schema) -> Result[Unit, PerError]
pub fn parse_json_value(json : String) -> Result[PerValue, PerError]
pub fn value_to_json(val : PerValue) -> String
pub fn encode_per(schema : Schema, root : String, val : PerValue, variant : PerVariant, budget : CodecBudget) -> Result[Array[Byte], PerError]
pub fn encode_per_with_trace(schema : Schema, root : String, val : PerValue, variant : PerVariant, budget : CodecBudget) -> Result[EncodeResult, PerError]
pub fn decode_per(schema : Schema, root : String, data : Array[Byte], variant : PerVariant, budget : CodecBudget) -> Result[PerValue, PerError]
pub fn decode_per_with_trace(schema : Schema, root : String, data : Array[Byte], variant : PerVariant, budget : CodecBudget) -> Result[DecodeResult, PerError]
pub fn format_trace_table(entries : Array[BitTraceEntry]) -> String
```

---

## 8. 核心数据模型与正确性/安全契约

1. **受检整数契约**：内部整数统一采用 `Int64`，区间跨度 `range = ub - lb + 1` 与二补码边界运算均执行溢出检查，禁止静默回绕；单值区间（`lb == ub`）严格写入/读取 `0` bit。
2. **位预算契约（`max_bits`）**：`BitWriter` 在每次写入前、`BitReader` 在加载与每次读取前检查总比特数不超过 `budget.max_bits`，超限立即返回 `Budget/BudgetExceeded`。
3. **嵌套深度契约（`max_depth`）**：递归处理 `Sequence`、`SequenceOf`、`Choice` 与 `TypeRef` 时显式传递 `depth`，超过 `budget.max_depth` 立即终止，防止畸形或深嵌套结构导致栈溢出。
4. **分片上限契约（`max_fragments`）**：16K/32K/48K/64K 分片长度解码累计分片数，超过 `budget.max_fragments` 或总元素数超过 `budget.max_items` 即拒绝。
5. **尾部填充位契约（`strict_trailing_zero_bits`）**：默认模式下，解码完顶层值后，当前字节剩余比特必须全为 `0` 且不得存在未消费的额外尾随字节。

---

## 9. 初验阶段计划（`0.1.0`）

- **阶段目标**：完成纯 MoonBit UPER/APER 核心引擎、`.asn` 子集解析器、JSON 桥接、位偏移追踪器与三后端 CLI，确保全套基础测试在 `native`/`js`/`wasm-gc` 上零警告通过。
- **功能范围**：基础类型、受限/半受限/无约束整数、枚举、串类型、`SEQUENCE`/`SEQUENCE OF`/`CHOICE`/`TypeRef`、基础扩展标记、Bit-Offset Tracer、CLI。
- **初验示例（5 个）**：`basic_uper`、`v2x_cam`、`rrc_choice`、`aper_aligned`、`bit_trace`。
- **拟定验收目标（以固定语料实测为准）**：
  - 核心库 + 测试 + CLI 有效代码 ≥ 2,800 行；
  - 具名单元测试 ≥ 80 个，三后端 100% 通过，`--deny-warn` 零告警；
  - 有效原子提交 ≥ 7 次（阶段内，终验累计 ≥ 12 次）。

---

## 10. 终验阶段计划（`0.2.0`）

- **阶段目标**：在 `0.1.0` 基础上补齐扩展版本组（`[[ ... ]]`）前向兼容、受限字母表 `FROM(...)` 比特压缩、16K–64K 大载荷分片边界、确定性属性测试、对抗性畸形输入 Harness，并完成与 `asn1tools 0.169.0` 的外部差分互操作验证与三后端实测基准。
- **新增能力**：
  - v2 编码含未知扩展与扩展组的 Open Type 载荷，由 v1 Schema 安全解码跳过；
  - `IA5String` / `VisibleString` / `NumericString` / `PrintableString` 的 `FROM(...)` 字符集压缩；
  - 16383 / 16384 / 16385 / 32768 / 65536 / 70000 边界分片与重组；
  - 新增 5 个示例（总计 10 个）：`extensible_open_type`、`permitted_alphabet`、`fragmentation_16k`、`asn_parser_cli`、`adversarial_budget`。
- **拟定验收目标（以固定语料实测为准）**：
  - 有效非空非注释 MoonBit 代码 4,200–6,000 行；
  - 具名测试 ≥ 150 个，确定性属性测试迭代 ≥ 1,000 次；
  - `asn1tools 0.169.0` 差分用例 ≥ 60 个，字节级 100% 一致（0 偏差）；
  - 10 个示例全部可独立运行，三后端测试与构建全绿。

---

## 11. 开发里程碑与有效 Git 提交规划（M0–M6）

| 里程碑 | 提交范围 | 核心交付物 |
|--------|----------|------------|
| M0 | Commit 1 | 仓库初始化、`moon.mod` (`0.1.0`)、`LICENSE`、`goal.md`、`version.mbt`、`error.mbt`、`budget.mbt` |
| M1 | Commit 2 | `bitstream.mbt`、`per_length.mbt` 及位流/长度限定符测试 |
| M2 | Commit 3–4 | `schema.mbt`、`inspector.mbt`、`asn_parser.mbt` 及校验/解析测试 |
| M3 | Commit 5–6 | `value.mbt`、`encoder.mbt`、`decoder.mbt` 及 UPER/APER 编解码与追踪测试 |
| M4 | Commit 7 | `0.1.0` 里程碑：跨三端 CLI（`cmd/main/`）与前 5 个示例 |
| M5 | Commit 8–10 | 升级 `0.2.0`：扩展/字母表/分片强化测试、后 5 个示例、确定性属性测试与对抗性 Harness |
| M6 | Commit 11–14 | `asn1tools 0.169.0` 外部差分脚本与结果、实测基准、CI 工作流、完整文档套件与终检收尾 |

---

## 12. 测试体系与 Harness 设计

1. **模块单元测试**：覆盖位流边界、X.691 Annex A 示例、所有类型 UPER/APER 双向编解码、Schema 解析与静态校验。
2. **固定种子确定性属性测试**：自实现 Park–Miller LCG PRNG（固定种子，无墙钟/随机熵依赖），在 `native` / `js` / `wasm-gc` 上产生完全一致的测试序列，拟定运行 ≥ 1,000 轮随机载荷往返与变异测试。
3. **对抗性畸形输入 Harness**：对合法载荷执行逐字节截断、单比特翻转、尾部非零填充注入、非法长度限定符、越界枚举索引及深度/分片炸弹，验证一律返回 `Err(PerError)` 而零 panic。
4. **外部差分测试（`scripts/diff_asn1tools.py`）**：调用本机 `asn1tools 0.169.0` 分别以 `uper` 和 `aper` 规范编解码，与 `moon.exe run cmd/main --target native` 的输出逐字节比对，拟定覆盖 ≥ 60 个用例并输出 `docs/interop-results.json`。
5. **跨后端基准测试**：通过 CLI `bench` 命令在 `native`、`js`、`wasm-gc` 上实测编码/解码吞吐并写入 `docs/BENCHMARKS.md`。

---

## 13. CI 设计

工作流文件位于 `.github/workflows/ci.yml`，工具链严格锁定 `hustcer/setup-moonbit@v1.22`（`version: '0.10.9+6e6c44045'`，`core-version: '0.10.9+6e6c44045'`），包含以下作业步骤：

1. `moon fmt --check`
2. `moon check --target native --deny-warn`、`--target js --deny-warn`、`--target wasm-gc --deny-warn`
3. `moon test --target native --deny-warn`、`--target js --deny-warn`、`--target wasm-gc --deny-warn`
4. `moon build` 与 `moon info`
5. 全部 10 个 `examples/*` 运行验证与 CLI 冒烟测试
6. 安装 `asn1tools==0.169.0` 并执行 `python3 scripts/diff_asn1tools.py` 外部互操作核验

---

## 14. 文档目标

- 根目录文档：`README.md`、`goal.md`、`CHANGELOG.md`、`SECURITY.md`、`AI_USAGE.md`、`THIRD_PARTY_NOTICES.md`、`LICENSE`。
- `docs/` 目录：`DESIGN.md`、`X691_COVERAGE.md`（按 ITU-T X.691 条款逐条标注覆盖状态）、`TESTING.md`、`BENCHMARKS.md`、`ECOSYSTEM_REVIEW.md`（2026-12-09 双站排重记录）、`REFERENCES.md`、`SUBMISSION_NOTES.md`、`interop-results.json`。
- 所有文档中引用的代码行数、测试数量、互操作结果与基准耗时均来源于脚本实测，严禁预估或编造。

---

## 15. 安全与资源目标

- 公共 API 零 `abort` / 零未受检 `unwrap` 处理用户可控输入。
- 解码路径采用预估与增量双重预算检查，杜绝单帧声明超大长度导致一次性 OOM 分配。
- 严格拒绝非规范尾部非零填充位与未消费尾随字节（支持通过 `CodecBudget` 显式放宽以兼容遗留设备）。
- 在 `SECURITY.md` 中明确漏洞披露流程、安全假设与信任边界。

---

## 16. 开源合规、数据来源与 AI 使用方案

- **许可证**：全仓采用 Apache-2.0，与 `moon.mod` 中声明一致；所有源码均原创编写，不复制 GPL/LGPL 或专有 ASN.1 编译器代码。
- **测试数据来源**：所有测试 Schema（如简化版 V2X CAM、5G RRC、CPDLC）均为根据公开协议结构手工编写的合成语料，不引入受限专有 `.asn` 原始文件；`asn1tools`（MIT 许可）仅作为外部差分测试脚本的运行时比对工具，在 `THIRD_PARTY_NOTICES.md` 中注明。
- **AI 使用透明度**：在 `AI_USAGE.md` 中如实披露开发辅助方式、人工/自动化核验机制及外部预言机交叉验证流程。

---

## 17. 主要风险与应对策略

| 风险项 | 潜在影响 | 应对策略 |
|--------|----------|----------|
| APER 与 UPER 对齐细节差异（如 16K 分片、单字符定长串、Open Type 前置对齐） | 与标准实现出现单比特错位导致后续字段全错 | 逐条款对照 X.691 编写单元测试，并以 `asn1tools 0.169.0` 覆盖 UPER/APER 双变体逐字节差分验证 |
| 64 位整数受限区间跨度溢出（`ub - lb + 1` 超出 `Int64` 正数范围） | 大跨度有符号整数编解码异常或溢出 | 使用 `UInt64` 无符号跨度运算并严格校验边界 |
| MoonBit `v0.10.9` 语法与三后端 CLI `argv`/退出码差异 | `js` 或 `wasm-gc` 后端测试/运行失败 | 复用已验证的 `strip_program_name` 与 `#cfg(target=...)` 条件编译，每次里程碑均跑通三后端 |
| 受限字母表 `FROM(...)` 字符映射顺序错误 | 字符索引编码与 X.691 不一致 | 严格按基准字符集升序去重排序后分配索引，并用 `asn1tools` 交叉核对 |

---

## 18. 项目成功标准

1. **规范正确性**：`scripts/diff_asn1tools.py` 针对 UPER 与 APER 双变体全部用例达到 100% 字节级一致。
2. **三后端可用性**：`native`、`js`、`wasm-gc` 全部通过 `moon check --deny-warn` 与 `moon test --deny-warn`，无外部依赖、无 C FFI。
3. **工程完备性**：格式检查、接口快照（`moon info`）、打包清单（`moon package --list`）、10 个示例、CLI 与文档体系全部通过闭环核验。
4. **抗恶意输入能力**：对抗性 Harness 与属性测试下零未捕获崩溃。

---

## 19. 初验与终验目标摘要

| 维度 | 初验 `0.1.0`（拟定验收目标） | 终验 `0.2.0`（拟定验收目标） |
|------|------------------------------|------------------------------|
| 编码标准 | ITU-T X.691 UPER & APER 核心 | UPER & APER 全量支持（含扩展组、字母表压缩、16K 分片） |
| 有效代码量（非空非注释） | ≥ 2,800 行 | 4,200–6,000 行 |
| 具名测试数 | ≥ 80 个 | ≥ 150 个 |
| 属性测试迭代数 | — | ≥ 1,000 次（固定种子确定性） |
| 外部差分（`asn1tools 0.169.0`） | — | ≥ 60 用例，100% 字节一致 |
| 可运行示例数 | 5 个 | 10 个 |
| 目标后端 | `native` / `js` / `wasm-gc` 全绿 | `native` / `js` / `wasm-gc` 全绿 + 三端实测基准 |
| 有效 Git 提交数 | ≥ 7 次 | 12–15 次 |
