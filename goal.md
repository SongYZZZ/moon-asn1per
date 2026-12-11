# `SongYZZZ/moon-asn1per` 项目规划与验收说明（`goal.md`）

> 本文档记录项目设计目标、架构边界与历次里程碑实测验收基线；所有量化数据均来自仓库内可复现脚本与官方工具链实测输出。

---

## 1. 项目基本信息

| 项目项 | 内容 |
| --- | --- |
| 模块名 | `SongYZZZ/moon-asn1per` |
| 仓库地址 | `https://github.com/SongYZZZ/moon-asn1per` |
| 许可证 | `Apache-2.0`（根目录 `LICENSE` 与 Apache 官方原文逐字节一致，附 `NOTICE`） |
| 实现语言与依赖 | 纯 MoonBit（仅使用 `moonbitlang/core` 标准库，零外部第三方依赖、零 C FFI） |
| 目标工具链 | `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`（`native` / `js` / `wasm-gc` 三后端） |
| 版本演进路线 | 初验 `0.1.0` → 扩展验证 `0.2.0` → X.691 全内置类型与四模式升级 `0.3.0` |
| 项目定位 | ITU-T X.691 (02/2021)（ISO/IEC 8825-2）ASN.1 Packed Encoding Rules（BASIC/CANONICAL × UPER/APER）Schema 运行时、`.asn` 模块解析器、位级编解码器、位偏移追踪器、Schema 演进兼容性分析器、规范 JSON 桥接器与跨后端 CLI |

---

## 2. 项目标准目标与数据流

**标准目标声明**：本项目以符合 ITU-T X.691 (02/2021)（ISO/IEC 8825-2）标准规定的全部内置数据类型与 BASIC/CANONICAL UPER & APER 编码规则为标准目标，不在 X.691 标准内部划定永久排除的子集；任何与 X.691 规范存在偏差之处均作为缺陷修复处理。具体各条款实现位置、测试覆盖与外部参考实现交叉验证状态见 [docs/CONFORMANCE.md](./docs/CONFORMANCE.md)，需求与验收命令追踪见 [docs/REQUIREMENTS_TRACEABILITY.md](./docs/REQUIREMENTS_TRACEABILITY.md)。

`moon-asn1per` 为 MoonBit 生态提供 ASN.1 压缩编码规则（Packed Encoding Rules，简称 PER）的纯语言实现。开发者既可通过 `.asn` 模块文本（支持标签模式、约束、参数化类型与信息对象类 `CLASS` 开放字段）加载 Schema，也可通过类型安全的 AST 构造器声明 Schema，在统一资源预算下完成 BASIC/CANONICAL × UPER/APER 四种变体的双向编解码、位级字段布局追踪及 JSON 互转。

```text
   .asn 模块文本 ──▶ [Lex/Parse/ParamExpand] ──▶ Schema AST ──▶ [Validate] ──▶ Checked Schema
   (或代码构造)                                      │                               │
                                                     │                               ▼
   JSON 字符串   ──▶ [Strict JSON Bridge] ───▶ PerValue ──▶ [ValueValidate] ──▶ [PER Encoder]
                                                     ▲                         (UPER/APER/CUPER/CAPER)
                                                     │                       ┌───────┴───────┐
                                                     │                       ▼               ▼
   [JSON Serializer] ◀────────────────────────── PerValue ◀── [PER Decoder] ◀── 紧凑字节流   BitTrace 位偏移表
                                                                  │         (含 16K 分片、    (字段路径/起止位/
                                                                  │          CONTAINING 与     X.691 规则说明)
                                                                  │          Open Type)
                                                                  ▼
                                                           CodecBudget 守卫
                                                  (max_bits / max_depth / max_items /
                                                   max_fragments / strict_trailing_zero)
```

---

## 3. 项目解决的实际问题与使用场景

1. **车联网 V2X 消息编解码（SAE J2735 / ETSI ITS CAM & DENM）**：V2X 空口广播帧（如 CAM 协作感知消息、BSM 基本安全消息）受限于无线带宽与时延，行业标准采用 ASN.1 UPER 位级压缩编码。实测 `examples/v2x_cam` 中 251 字节的 JSON 消息经 UPER 编码后仅占 23 字节（180 bit）。`moon-asn1per` 使嵌入式网关、边缘节点及 Web 仿真平台共享同一套纯 MoonBit 编解码逻辑。
2. **浏览器 Wasm 端 5G RRC、S1AP/NGAP 与航空 CPDLC 信令分析**：3GPP 5G NR RRC（UPER）、LTE S1AP / 5G NGAP（APER，大量使用参数化容器与信息对象类 `CLASS` 开放字段）及民航 ATN CPDLC（UPER）广泛使用可扩展 `CHOICE`、`SET`/`SEQUENCE`、`OBJECT IDENTIFIER`、`REAL` 与 Open Type 扩展组。`moon-asn1per` 零 C FFI 且支持 `wasm-gc` 与 `js`，可直接在浏览器端配合位偏移追踪器（Bit-Offset Tracer）展示每个字段占用的精确比特区间。
3. **低带宽 IoT 与卫星链路紧凑位级协议**：LoRaWAN、NB-IoT 及短报文链路单帧可用载荷通常仅有数十字节。借助 X.691 受限整数（如 `0..1023` 占 10 bit）、受限字母表（`FROM("0123456789ABCDEF")` 压缩至 4 bit/char）、具名位串尾零截断与前向兼容扩展标记（`...`），协议可在保持严格 Schema 演进能力的同时压缩链路体积。

---

## 4. 与现有项目的区别及规范依据

### 4.1 双站排重证据

截至 2026-12-09，在 Mooncakes 注册表（共检索 4,353 个模块）与 GitHub MoonBit 仓库中，针对 `X.691`、`UPER`、`APER`、`asn1per` 及 ASN.1 Packed Encoding Rules 的检索结果均为 **0 命中**。生态中与 ASN.1 相关的近邻项目均为 **ITU-T X.690（BER/DER）字节级 TLV** 编码器，具体差异如下：

| 项目 | 编码标准 | 编码粒度 | 约束驱动压缩 | 扩展标记与 Open Type | 与本项目差异 |
| --- | --- | --- | --- | --- | --- |
| `hbYlj/moonldap` | X.690 BER（LDAP 子集） | 字节级 TLV | 无 | 无 | 仅面向 LDAP 报文，不支持 X.691 位级打包 |
| `oilleelssq-wq/MoonBit-PKI` | X.690 DER（X.509/PKI） | 字节级 TLV | 无 | 无 | 面向证书/密钥 DER 序列化，无 UPER/APER |
| `lindividual/der` | X.690 DER | 字节级 TLV | 无 | 无 | 通用 DER 读写，不包含 `.asn` Schema 解析与 PER |
| **`SongYZZZ/moon-asn1per`** | **ITU-T X.691 BASIC/CANONICAL × UPER/APER** | **比特级（MSB-first）** | **受限整数/大小/字母表/`CONTAINING` 压缩** | **支持 `...`、`[[ ... ]]`、参数化与 `CLASS` 开放类型** | 填补 MoonBit 生态 X.691 空白 |

### 4.2 规范依据

核心编解码规则严格对照 **ITU-T Recommendation X.691 (02/2021) | ISO/IEC 8825-2:2021**、**ITU-T Rec. X.680–X.683 (02/2021)** 以及 X.691 §15/§24/§25 引用的 **ITU-T Rec. X.690 (02/2021)** 内容八位组规范实现，并以 Python `asn1tools 0.169.0` 作为外部独立差分预言机（Oracle）逐字节交叉核验（128 个双变体差分用例，见 [docs/interop-results.json](./docs/interop-results.json)）。

---

## 5. 项目设计原则与架构取舍

- **以 X.691 全条款为目标，不人为裁切标准内置类型**：覆盖 ITU-T X.691 §10–§31 规定的全部内置数据类型与 BASIC/CANONICAL × UNALIGNED/ALIGNED 编码规则；任何与 X.691 规范存在偏差之处均作为缺陷修复处理，逐条款验证状态公开于 [docs/CONFORMANCE.md](./docs/CONFORMANCE.md)。
- **零外部依赖与三后端一致**：仅依赖 `moonbitlang/core`，使 `native`、`js`、`wasm-gc` 三个后端保持一致的编解码与错误处理语义。
- **内部 `raise`，公共边界全 `Result[T, PerError]`**：所有公共 API 不向调用方抛出未捕获异常，不调用 `unwrap` 处理外部输入；每个错误均携带阶段、错误类、比特偏移、字段路径与可读消息。
- **运行时 Schema 解释器 + 参数化展开**：支持直接解析 `.asn` 模块文本（含 `AUTOMATIC` / `IMPLICIT` / `EXPLICIT TAGS`、标签、参数化模板展开与 `CLASS` 字段引用），降低浏览器与 CLI 动态协议分析门槛。
- **CANONICAL-PER 确定性输出与严格预算守卫**：在 `CanonicalUper` / `CanonicalAper` 模式下强制执行 `DEFAULT` 等值省略（§19.5）、`SET OF` 补零八位组字典序升序排列（§22.1）与具名位串尾零剥离（§16.3）；位预算、嵌套深度、集合元素数、16K 分片次数与字符串长度上限在位流与解码入口统一校验。

---

## 6. 标准覆盖矩阵与明确不做范围

### 6.1 ITU-T X.691 能力覆盖演进矩阵

本项目以符合 ITU-T X.691 (02/2021)（ISO/IEC 8825-2）全部内置数据类型与 BASIC/CANONICAL UPER & APER 编码规则为标准目标，不在 X.691 标准内部划定永久排除的子集：

| 能力域 | 初验 `0.1.0` | 扩展验证 `0.2.0` | 标准全覆盖升级 `0.3.0`（当前版本） |
| --- | --- | --- | --- |
| 编码模式（X.691 §10–§11） | BASIC UPER + BASIC APER | 补充 16K–64K 分片矩阵与外部差分 | **BASIC-PER / CANONICAL-PER × UNALIGNED / ALIGNED 四模式**（`uper` / `aper` / `cuper` / `caper`） |
| 标量、实数与 OID（§12–§15、§18、§24–§26） | `BOOLEAN`、`NULL`、`INTEGER`、`ENUMERATED` | 64 位整数全跨度边界与属性测试 | 新增 **`REAL`**（二进制奇数尾数、底数 2/8/16、缩放因子 `F`、ISO 6093 NR1/NR2/NR3 十进制、`+0.0`/`-0.0`/`±INF`/`NaN`）、**`OBJECT IDENTIFIER`**（任意大整数弧 VLQ 与 `{ ... }` 字面量）、**`RELATIVE-OID`**、**`OID-IRI`**、**`RELATIVE-OID-IRI`** |
| 位串与八位组串（§16–§17） | `BIT STRING`、`OCTET STRING` | 16K/32K/48K/64K 分片与重组 | 新增 **具名比特 `BIT STRING` 尾零截断**（§16.2–§16.3）与 **`BIT STRING` / `OCTET STRING` `(CONTAINING TargetType)` 子类型**（§16.4、§17.3） |
| 构造类型与标签（§19–§23） | `SEQUENCE`、`SEQUENCE OF`、`CHOICE`、`TypeRef` | `[[ ... ]]` 扩展组、v2→v1 未知扩展跳过、`diff_schemas` | 新增 **`SET`**（按 X.680 §8.6 规范标签跨 `Universal`/`Application`/`ContextSpecific`/`Private` 及 `AUTOMATIC`/`IMPLICIT`/`EXPLICIT TAGS` 排序）、**`SET OF`**（CANONICAL-PER §22.1 补零八位组字典序排序）、CANONICAL `DEFAULT` 省略（§19.5） |
| 字符串、时间与关联类型（§27–§31） | `IA5String`、`VisibleString`、`NumericString`、`PrintableString`、`UTF8String` | `FROM(...)` 受限字母表比特压缩 | 新增已知乘数串 **`BMPString`**、**`UniversalString`**、**`ISO646String`**；非已知乘数串 **`GeneralString`**、**`GraphicString`**、**`TeletexString`/`T61String`**、**`VideotexString`**、**`ObjectDescriptor`**；时间类型 **`GeneralizedTime`**、**`UTCTime`**、**`TIME`**、**`DATE`**、**`TIME-OF-DAY`**、**`DATE-TIME`**、**`DURATION`**；关联类型 **`EXTERNAL`**、**`EMBEDDED PDV`**、**`CHARACTER STRING`** |
| 参数化与开放类型（§11.2、X.681–X.683） | 扩展槽内部 Open Type | 扩展版本组 Open Type | 新增独立 **`OpenType` / `ANY`**、**参数化类型定义与展开**（`Envelope { Payload }`）及 **信息对象类 `CLASS { &id ..., &Type }` 开放字段与表约束解析** |
| 验证与工程交付 | 5 个示例、基础单测与 CLI | 10 个示例、190 项测试、80 例 `asn1tools` 差分 | **12 个可运行示例、248 项三后端测试（含红队边界专项测试）、128 例 `asn1tools` 差分、`docs/CONFORMANCE.md`、`docs/REQUIREMENTS_TRACEABILITY.md` 与 `docs/ACCEPTANCE_REPORT.md`** |

### 6.2 明确不做范围（仅限独立的非 X.691 标准与宿主 I/O 层）

以下内容属于独立于 ITU-T X.691 之外的其他编码标准或操作系统传输驱动层，不在本库职责范围内：

1. **独立的 ITU-T X.690 BER / DER / CER TLV 线缆帧编解码**（注：X.691 §15/§24/§25 在 PER 长度限定符内部复用的 X.690 `REAL`、`OBJECT IDENTIFIER`、`RELATIVE-OID` 内容八位组已在本库内实现）。
2. **独立的 ITU-T X.693 XER（XML 编码规则）与 ITU-T X.696 OER（八位组编码规则）**。
3. **操作系统网络套接字（Socket）、串口或无线空口硬件传输驱动**。

---

## 7. 总体架构、模块职责与公开 API

### 7.1 模块职责划分（核心库 14 个 `.mbt` 文件）

- `version.mbt`：唯一版本号来源（`library_version()` = `"0.3.0"`）。
- `error.mbt`：`PerErrorStage`、`PerErrorKind`、`PerError` 结构化诊断错误。
- `budget.mbt`：`CodecBudget` 资源守卫与 `PerVariant`（`Uper` / `Aper` / `CanonicalUper` / `CanonicalAper`）。
- `bitstream.mbt`：MSB-first 受检 `BitWriter`（含 64 位宽写入 `write_bits_u64`）与 `BitReader`、八位组对齐与尾部零填充检查。
- `per_length.mbt`：X.691 受限整数、通常小非负整数、半受限整数、无约束二补码整数、长度限定符与 16K–64K 分片。
- `real_oid.mbt`：X.691 §15 `REAL` 二进制/十进制/特殊值编解码、§24–§26 `OBJECT IDENTIFIER` / `RELATIVE-OID` 任意精度十进制 base-128 VLQ 编解码与 IRI 语法校验、§16 具名位串归一化、§31 `DATE` / `TIME-OF-DAY` / `DATE-TIME` 解析与格式化。
- `schema.mbt`：`AsnType`、`AsnTag`、`TagClass`、`TaggingMode`、`StringKind`、有效字母表计算、规范标签推导（`canonical_tag_of_type`）、`SET` / `CHOICE` 根组件排序与关联类型构造器。
- `inspector.mbt`：Schema 静态合法性校验、规范 ASN.1 打印器与位偏移追踪表/JSON 渲染器。
- `schema_diff.mbt`：Schema 线缆级演进兼容性分析器（`diff_schemas(v1, v2)`）。
- `asn_parser.mbt`：`.asn` 词法分析器与递归下降解析器（支持三种模块标签模式、显式/隐式标签、值引用、参数化模板实例化与 `CLASS` 信息对象类语法）。
- `value.mbt`：`PerValue` 值模型（含 `RealVal`、`OidVal`）、JSON 桥接器（支持浮点数与 `"INF"`/`"-INF"`/`"NaN"`/`"-0.0"` 特殊字面量）、Hex/BitString 转换与按 Schema 强类型校验。
- `encoder.mbt` / `decoder.mbt`：BASIC/CANONICAL × UPER/APER 四模式编解码引擎、可选 `BitTraceEntry` 追踪、`CONTAINING` / `OpenType` 二次编解码与未知扩展跳过。
- `cli.mbt` + `cmd/main/`：跨 `native` / `js` / `wasm-gc` 三端一致的 CLI 工具。

### 7.2 核心公开 API

```moonbit
pub fn library_version() -> String
pub fn variant_uper() -> PerVariant
pub fn variant_aper() -> PerVariant
pub fn variant_cuper() -> PerVariant
pub fn variant_caper() -> PerVariant
pub fn parse_asn1_module(source : String) -> Result[Schema, PerError]
pub fn validate_schema(schema : Schema) -> Result[Unit, PerError]
pub fn diff_schemas(v1 : Schema, v2 : Schema) -> Result[SchemaDiffReport, PerError]
pub fn parse_json_value(json : String) -> Result[PerValue, PerError]
pub fn value_to_json(val : PerValue) -> String
pub fn encode_per(schema : Schema, root : String, val : PerValue, variant : PerVariant, budget : CodecBudget) -> Result[Array[Byte], PerError]
pub fn encode_per_with_trace(schema : Schema, root : String, val : PerValue, variant : PerVariant, budget : CodecBudget) -> Result[EncodeResult, PerError]
pub fn decode_per(schema : Schema, root : String, data : Array[Byte], variant : PerVariant, budget : CodecBudget) -> Result[PerValue, PerError]
pub fn decode_per_with_trace(schema : Schema, root : String, data : Array[Byte], variant : PerVariant, budget : CodecBudget) -> Result[DecodeResult, PerError]
pub fn encode_open_type_value(schema : Schema, type_name : String, inner : PerValue, variant : PerVariant, budget : CodecBudget) -> Result[PerValue, PerError]
pub fn decode_open_type_value(schema : Schema, type_name : String, holder : PerValue, variant : PerVariant, budget : CodecBudget) -> Result[PerValue, PerError]
pub fn format_trace_table(entries : Array[BitTraceEntry]) -> String
```

---

## 8. 核心数据模型与正确性/安全契约

1. **受检整数与任意精度 OID 契约**：受限整数跨度运算通过 `UInt64` 无符号差值覆盖完整 `Int64` 域且零静默溢出；单值区间（`lb == ub`）严格占用 `0` bit；`OBJECT IDENTIFIER` 与 `RELATIVE-OID` 弧支持任意大十进制无符号整数 VLQ 编解码，拒绝前导 `0x80` 填充字节与截断 VLQ。
2. **位预算契约（`max_bits`）**：`BitWriter` 在每次写入前、`BitReader` 在加载与每次读取前检查总比特数不超过 `budget.max_bits`，超限立即返回 `Budget/BudgetExceeded`。
3. **嵌套深度契约（`max_depth`）**：递归处理构造类型、`Tagged`、`CONTAINING` 与 `TypeRef` 时显式传递 `depth`，超过 `budget.max_depth` 立即终止。
4. **分片上限契约（`max_fragments`）**：16K/32K/48K/64K 分片长度解码累计分片数，超过 `budget.max_fragments` 或总元素数超过 `budget.max_items` 即拒绝。
5. **尾部填充位契约（`strict_trailing_zero_bits`）**：默认模式下，解码完顶层值后，当前字节剩余比特必须全为 `0` 且不得存在未消费的额外尾随字节。

---

## 9. 阶段演进记录（`0.1.0` → `0.2.0` → `0.3.0`）

### 9.1 初验阶段（`0.1.0`）

完成纯 MoonBit UPER/APER 基础编解码引擎、基础 `.asn` 解析器、JSON 桥接、位偏移追踪器、跨三端 CLI 与前 5 个示例（`basic_uper`、`v2x_cam`、`rrc_choice`、`aper_aligned`、`bit_trace`）。

### 9.2 扩展验证阶段（`0.2.0`）

补齐扩展版本组（`[[ ... ]]`）前向兼容、`diff_schemas` 兼容性分析、受限字母表 `FROM(...)` 比特压缩、16K–64K 大载荷分片边界、固定种子属性测试、对抗性畸形输入 Harness、80 例 `asn1tools 0.169.0` 外部差分与后 5 个示例（`extensible_open_type`、`permitted_alphabet`、`fragmentation_16k`、`asn_parser_cli`、`adversarial_budget`）。

### 9.3 X.691 全条款升级与终审合规阶段（`0.3.0`）

- 逐字节对齐 Apache-2.0 官方许可证原文（SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`）并新增 `NOTICE`。
- 补齐 ITU-T X.691 §15 `REAL`、§24–§26 `OBJECT IDENTIFIER` / `RELATIVE-OID` / `OID-IRI` / `RELATIVE-OID-IRI`、§21–§22 `SET` / `SET OF` 与 ASN.1 标签推导、BASIC/CANONICAL 四种 PER 变体、§16–§17 具名位串与 `CONTAINING`、§27–§31 全部字符集串（含 `BMPString`、`UniversalString`、`GeneralString` 等 15 种）、时间日期类型与关联类型，以及参数化类型和 `CLASS` 信息对象类开放字段。
- 新增 `examples/real_and_oid` 与 `examples/set_and_strings`（共 12 个示例），新增 `real_oid_test.mbt`、`set_strings_ioc_test.mbt` 与 `redteam_boundary_test.mbt`（共 248 项测试），将 `scripts/diff_asn1tools.py` 扩展至 **128 个差分用例（64 UPER + 64 APER）**，并建立 [docs/CONFORMANCE.md](./docs/CONFORMANCE.md)、[docs/REQUIREMENTS_TRACEABILITY.md](./docs/REQUIREMENTS_TRACEABILITY.md) 与 [docs/ACCEPTANCE_REPORT.md](./docs/ACCEPTANCE_REPORT.md)。

---

## 10. 测试体系与红队边界专项覆盖

1. **条款与模块单元测试**：覆盖 X.691 §10–§31 各数据类型在 `Uper`、`Aper`、`CanonicalUper`、`CanonicalAper` 四种模式下的编解码、位偏移追踪与 Schema 校验。
2. **红队边界条件专项测试（`redteam_boundary_test.mbt`）**：
   - 受限闭区间端点 `[lb, ub]`（`v == lb`、`v == ub`）及紧邻越界值（`v == lb - 1`、`v == ub + 1`）；
   - 长度限定符与分片阈值（`127`、`128`、`16383`、`16384`、`16385`、`32768`、`49152`、`65535`、`65536`）；
   - 空数组、单元素容器、零长串与 `Int64` 极值（`Int64::min_value` / `Int64::max_value`）及溢出拒绝；
   - `REAL` 特殊值（`+0.0`、`-0.0`、`+INF`、`-INF`、`NaN`、2 的幂与十进制）及 `OID` 首弧合法边界（`0.0`、`0.39`、`1.0`、`1.39`、`2.0`、`2.999`）与非法值（`0.40`、`1.40`、`3.0`、前导 `0x80`、截断 VLQ）；
   - 截断字节流与尾部非零填充位拒绝。
3. **固定种子确定性属性测试（`property_test.mbt`）**：Park–Miller LCG PRNG 固定种子运行 1,200 轮随机载荷往返与 v2→v1 前向兼容测试，三后端行为一致。
4. **对抗性畸形输入 Harness（`adversarial_test.mbt`）**：300 组随机模糊缓冲、全字节截断与全单比特翻转扫描、深度/分片炸弹测试，零 panic。
5. **外部独立预言机差分测试（`scripts/diff_asn1tools.py`）**：对照 Python `asn1tools 0.169.0` 执行 128 个双变体用例（64 UPER + 64 APER），逐字节核验编码一致性并输出 `docs/interop-results.json`。

---

## 11. CI 持续集成与发布校验设计

工作流文件位于 `.github/workflows/ci.yml`，使用官方 MoonBit `v1.0.0-rc2` 工具链执行三项作业：

1. **`verify`**：
   - 校验根目录 `LICENSE` SHA-256 严格等于 Apache-2.0 官方原文哈希；
   - `moon fmt --check`；
   - `moon check --target native/js/wasm-gc --deny-warn`；
   - `moon test --target native/js/wasm-gc --deny-warn`（248/248）；
   - `moon build --target native/js/wasm-gc`（Debug 与 `--release`）与 `moon info`；
   - 全部 12 个 `examples/*` 运行验证；
   - 直接运行编译产出的原生 Release CLI 可执行文件，验证公开子命令正常退出（exit `0`）与非法命令非零退出码。
2. **`interop-asn1tools`**：安装 `asn1tools==0.169.0` 并运行 `python3 scripts/diff_asn1tools.py`（128/128 用例通过）。
3. **`registry-install`**：在全新临时模块执行 `moon add SongYZZZ/moon-asn1per@0.3.0`，验证三后端独立消费者依赖安装与运行。

---

## 12. 实测验收指标汇总（`v0.3.0`）

| 维度 | `0.1.0` 基线 | `0.2.0` 基线 | `0.3.0` 实测结果 |
| --- | --- | --- | --- |
| 目标标准范围 | X.691 核心子集 | 扩展组/字母表/16K 分片 | X.691 §10–§31 全部内置类型 + BASIC/CANONICAL × UPER/APER（详见 `docs/CONFORMANCE.md`） |
| 有效 MoonBit 代码量（非空非注释） | ≥ 2,800 行 | 11,886 行（43 文件） | **18,485 行**（49 个 `.mbt` 文件：核心 12,375、测试 5,375、CLI 20、示例 715） |
| 具名自动化测试 | ≥ 80 项 | 190 项 | **248 项**（`native` / `js` / `wasm-gc` 三后端 `--deny-warn` 全部 248/248 通过） |
| 外部差分（`asn1tools 0.169.0`） | — | 80/80 通过 | **128/128 通过（64 UPER + 64 APER，0 失败）** |
| 可运行示例数 | 5 个 | 10 个 | **12 个**（`examples/*` 全部独立运行通过） |
| Release 构建与原生 CLI 校验 | — | 三端基准 | 三后端 `--release` 构建全绿，原生 CLI 全部 9 个子命令及错误退出码实测通过 |
