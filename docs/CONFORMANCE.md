# ITU-T X.691 标准符合性矩阵（`docs/CONFORMANCE.md`）

## 1. 目标标准与适用范围声明

- **标准正式名称**：**ITU-T Recommendation X.691 (02/2021) | ISO/IEC 8825-2:2021** — *Information technology — ASN.1 encoding rules: Specification of Packed Encoding Rules (PER)*
- **配套规范引用**：
  - **ITU-T Rec. X.680 (02/2021) | ISO/IEC 8824-1:2021**（ASN.1 基本记法、标签推导、扩展标记与内置关联类型定义）
  - **ITU-T Rec. X.681 / X.682 / X.683 (02/2021)**（信息对象类 `CLASS`、开放类型字段与参数化类型定义）
  - **ITU-T Rec. X.690 (02/2021) | ISO/IEC 8825-1:2021**（X.691 §15/§24/§25 引用的 `REAL` CER/DER 内容八位组与 `OBJECT IDENTIFIER` / `RELATIVE-OID` VLQ 内容八位组规则）
- **适用编码模式**：
  - `BASIC-PER, UNALIGNED`（`PerVariant::Uper` / CLI `--variant uper`）
  - `BASIC-PER, ALIGNED`（`PerVariant::Aper` / CLI `--variant aper`）
  - `CANONICAL-PER, UNALIGNED`（`PerVariant::CanonicalUper` / CLI `--variant cuper`）
  - `CANONICAL-PER, ALIGNED`（`PerVariant::CanonicalAper` / CLI `--variant caper`）
- **实现目标说明**：本项目以符合 ITU-T X.691 (02/2021)（ISO/IEC 8825-2）标准规定的全部内置数据类型与 BASIC/CANONICAL UPER/APER 编码规则为实现目标，不在 X.691 标准内部人为排除必需类型；各章节具体实现位置、测试位置、外部参考实现交叉验证状态与已知限制如下表所示。

---

## 2. 逐章节符合性矩阵（§10–§32 / Annex A）

> 说明：ITU-T X.691 (02/2021) 正文规范条款为 §10–§31，其后为附录（Annex A 等）；表中第 32 行涵盖 Annex A 标准算例及支撑 PER 开放类型的 X.681–X.683 参数化类型与信息对象类语法。

| 标准章节 | 具体规范要求 | 要求性质 | 实现位置 | 测试位置 | 验证状态 | 参考实现 | 剩余问题 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| §10（§10.1–§10.9） | BASIC-PER 与 CANONICAL-PER、ALIGNED 与 UNALIGNED 四种编码模式切换；PER 可见约束（值域、`SIZE`、`FROM(...)`、`CONTAINING`）；§10.9.3.3 零长八位组对齐位域不插入对齐填充位 | 强制 | `budget.mbt`、`schema.mbt`、`encoder.mbt`、`decoder.mbt` | `foundation_test.mbt`、`x691_vectors_test.mbt`、`set_strings_ioc_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（`uper` / `per`）+ X.691 条款手工向量 | `asn1tools` 在零长可变串上无条件对齐（偏离 §10.9.3.3），本库按标准零长不对齐实现 |
| §11.1 | 完整编码生成规则：尾部补 `0` 至八位组整数倍；0 比特完整编码输出单字节 `0x00` | 强制 | `bitstream.mbt`、`encoder.mbt`、`decoder.mbt` | `bitstream_test.mbt`、`x691_vectors_test.mbt`、`adversarial_test.mbt` | 已验证通过 | X.691 §11.1 规范向量 + `asn1tools 0.169.0` | `asn1tools` 对顶层单独 `NULL` 输出空字节串，本库严格按 §11.1 输出 `0x00` |
| §11.2 | Open Type 开放类型字段编解码（长度限定符 + 内部完整 PER 字节流，APER 八位组对齐） | 强制 | `per_length.mbt`、`encoder.mbt`、`decoder.mbt` | `extensions_test.mbt`、`set_strings_ioc_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（扩展字段与 `CLASS` 开放字段） | 无 |
| §11.3 | ALIGNED 模式八位组对齐填充位写入 `0`；解码按 `strict_trailing_zero_bits` 校验填充位与尾随位全为 `0` | 强制 | `bitstream.mbt`、`budget.mbt` | `bitstream_test.mbt`、`redteam_boundary_test.mbt`、`adversarial_test.mbt` | 已验证通过 | `asn1tools 0.169.0` + 红队非零填充注入向量 | 无 |
| §11.4 | 非负二进制整数与最小二补码二进制整数（大端序）编解码 | 强制 | `per_length.mbt` | `per_length_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 整数值模型以 `Int64` 表示（覆盖 `[-2^63, 2^63-1]`）；超出 64 位的大整数返回 `IntegerOverflow` |
| §11.5 | 受限整数（`range == 1` 占 0 bit；UPER 最小位宽；APER `<=255` 位域、`256` 1B、`257..65536` 2B、`>65536` 长度限定符 + 最小无符号字节） | 强制 | `per_length.mbt` | `per_length_test.mbt`、`coverage_matrix_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（含 255/256/65536/>65536 边界） | 无 |
| §11.6 | 通常小非负整数（`0..63` 编码为 `0` + 6 bit；`>=64` 编码为 `1` + 半受限非负整数） | 强制 | `per_length.mbt` | `per_length_test.mbt`、`coverage_matrix_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §11.7 | 半受限整数（`lb..MAX`，长度限定符 + `v - lb` 的最小非负字节） | 强制 | `per_length.mbt` | `per_length_test.mbt`、`x691_vectors_test.mbt` | 已验证通过 | X.691 §11.7 规范向量 | `asn1tools 0.169.0` 未减去 `lb`，本库按 X.691 §11.7 标准偏移实现 |
| §11.8 | 无约束整数（长度限定符 + 最小有符号二补码字节） | 强制 | `per_length.mbt` | `per_length_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 受 `Int64` 表示范围上限约束 |
| §11.9 | 长度限定符通用规则（受限长度、通常小长度 `1..64` / `>64`、无约束长度 `0..127` 单字节、`128..16383` 双字节及 `16K/32K/48K/64K` 分片） | 强制 | `per_length.mbt` | `per_length_test.mbt`、`fragmentation_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（127/128/16K/20K/32K 分片逐字节一致） | 无 |
| §12 | `BOOLEAN` 类型（单比特 `0` / `1`） | 强制 | `encoder.mbt`、`decoder.mbt` | `x691_vectors_test.mbt`、`codec_uper_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §13 | `INTEGER` 类型（单值、受限、可扩展受限、半受限、可扩展半受限、无约束） | 强制 | `encoder.mbt`、`decoder.mbt` | `x691_vectors_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §14 | `ENUMERATED` 类型（根枚举按数值升序索引编码；扩展项使用扩展位 + 通常小非负索引） | 强制 | `schema.mbt`、`encoder.mbt`、`decoder.mbt` | `codec_uper_test.mbt`、`x691_vectors_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §15 | `REAL` 类型（长度限定符 + X.690 §8.5 / §11.3.1 CER/DER 规范八位组：`+0.0` 零长、`-0.0` `0x43`、`+INF` `0x40`、`-INF` `0x41`、`NaN` `0x42`、二进制奇数尾数归一化、解码支持底数 2/8/16 与缩放因子 `F` 及 ISO 6093 NR1/NR2/NR3 十进制，支持 `base(10)` 十进制编码） | 强制 | `real_oid.mbt`、`encoder.mbt`、`decoder.mbt`、`value.mbt` | `real_oid_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0` + X.690 §8.5/§11.3.1 规范向量 | `asn1tools 0.169.0` 在奇数尾数位宽恰为 8 的倍数时多写前导 `0x00`（违反 X.690 §11.3.1），本库按标准最小奇数尾数输出，解码同时兼容两种形式 |
| §16 | `BIT STRING` 类型（定长 `<=16` 不对齐、`>16` APER 对齐、变长/可扩展/无界及 16K–64K 分片；§16.2–§16.3 具名比特位串尾部零截断；§16.4 `CONTAINING` 子类型） | 强制 | `encoder.mbt`、`decoder.mbt`、`real_oid.mbt` | `set_strings_ioc_test.mbt`、`fragmentation_test.mbt`、`x691_vectors_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（含具名位串 `03a0` 对齐） | 无 |
| §17 | `OCTET STRING` 类型（定长 `0` / `1..2` 不对齐 / `>2` APER 对齐、变长/可扩展/无界及 16K–64K 分片；§17.3 `CONTAINING` 子类型） | 强制 | `encoder.mbt`、`decoder.mbt` | `codec_aper_test.mbt`、`set_strings_ioc_test.mbt`、`fragmentation_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §18 | `NULL` 类型（0 载荷比特） | 强制 | `encoder.mbt`、`decoder.mbt` | `x691_vectors_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §19 | `SEQUENCE` 类型（扩展位、根 `OPTIONAL`/`DEFAULT` 存在位图、§19.5 CANONICAL-PER 等于 `DEFAULT` 时省略、根组件、扩展位图 + Open Type 包装单扩展与 `[[ ... ]]` 扩展组、v2→v1 未知扩展跳过） | 强制 | `encoder.mbt`、`decoder.mbt` | `extensions_test.mbt`、`set_strings_ioc_test.mbt`、`property_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §20 | `SEQUENCE OF` 类型（定长、受限、可扩展、半受限、无界元素计数与 16K–64K 元素分片） | 强制 | `encoder.mbt`、`decoder.mbt` | `fragmentation_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §21 | `SET` 类型（根字段按 X.680 §8.6 规范标签 `Universal < Application < ContextSpecific < Private` 及递增标签号排序，支持 `AUTOMATIC` / `IMPLICIT` / `EXPLICIT TAGS`；扩展字段按声明顺序编码） | 强制 | `schema.mbt`、`asn_parser.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（自动标签与显式标签 `SET` 均逐字节一致） | 无 |
| §22 | `SET OF` 类型（BASIC-PER 保持输入顺序；CANONICAL-PER 按 §22.1 将各元素编码补零至八位组倍数后按字节字典序升序排列输出） | 强制 | `encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（BASIC）+ X.691 §22.1 规范向量（CANONICAL） | 无 |
| §23 | `CHOICE` 类型（非自动标签下根分支按规范标签升序索引、受限根索引、可扩展分支通常小索引 + Open Type 包装） | 强制 | `schema.mbt`、`encoder.mbt`、`decoder.mbt` | `codec_uper_test.mbt`、`set_strings_ioc_test.mbt` | 已验证通过 | `asn1tools 0.169.0` | 无 |
| §24 | `OBJECT IDENTIFIER` 类型（长度限定符 + X.690 §8.19 内容八位组：`arc0*40+arc1` 合并与首弧合法性校验、任意大整数十进制 base-128 VLQ 编解码、拒绝前导 `0x80` 冗余字节与截断 VLQ，支持点分串与 `{ iso(1) ... }` 字面量） | 强制 | `real_oid.mbt`、`encoder.mbt`、`decoder.mbt`、`asn_parser.mbt` | `real_oid_test.mbt`、`redteam_boundary_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（标准 OID 与超大整数弧均逐字节一致） | 无 |
| §25 | `RELATIVE-OID` 类型（长度限定符 + X.690 §8.20 各弧直接 base-128 VLQ 编解码，拒绝前导 `0x80` 与截断） | 强制 | `real_oid.mbt`、`encoder.mbt`、`decoder.mbt` | `real_oid_test.mbt` | 已验证通过 | X.690 §8.20 / X.691 §25 规范向量 | `asn1tools 0.169.0` 的 PER 编解码器未实现 `RELATIVE-OID`，本库通过标准向量与四变体往返验证 |
| §26 | `OID-IRI` 与 `RELATIVE-OID-IRI` 类型（长度限定符 + UTF-8 八位组及 `/arc1/arc2` IRI 语法校验） | 强制 | `real_oid.mbt`、`encoder.mbt`、`decoder.mbt` | `real_oid_test.mbt` | 已验证通过 | X.691 §26 规范向量 | `asn1tools 0.169.0` 未实现 IRI 类型，本库通过标准向量与非法语法拒绝测试验证 |
| §27 | `GeneralizedTime` 与 `UTCTime` 类型（按 X.680 §46.3/§47.3 等价 `[UNIVERSAL 24/23] IMPLICIT VisibleString`，无 PER 可见大小约束：UPER 7 bit/char、APER 8 bit/char 八位组对齐；严格校验格里高利闰年日历、时区偏移，并在 `CANONICAL-PER` 下强制执行 X.690 §11.7/§11.8 UTC `'Z'` 后缀与小数秒无尾随零规则） | 强制 | `schema.mbt`、`real_oid.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt`、`time_and_constants_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（UPER 与 APER 逐字节一致）+ X.690 §11.7/§11.8 规范向量 | 无 |
| §28 | `EXTERNAL` 类型（按 X.691 §28.2 关联 `SEQUENCE` 表示编解码） | 强制 | `schema.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt` | 已验证通过 | X.691 §28.2 关联类型规范结构 | 无 |
| §29 | `EMBEDDED PDV` 与 `CHARACTER STRING` 类型（按 X.691 §29 / X.680 §36.5、§44.5 关联 `SEQUENCE` 表示编解码） | 强制 | `schema.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt` | 已验证通过 | X.691 §29 关联类型规范结构 | 无 |
| §30（§30.1–§30.5） | 已知乘数受限字符串（`NumericString`、`PrintableString`、`VisibleString`、`ISO646String`、`IA5String`、`BMPString`、`UniversalString`）：`FROM(...)` 有效字母表升序映射、UPER/APER 字符位宽计算、APER `ub*b > 16` / `>= 16` 对齐及 16K–64K 分片 | 强制 | `schema.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt`、`extensions_test.mbt`、`coverage_matrix_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（含 `BMPString`、`UniversalString` 及 `FROM(...)` 子集逐字节一致） | 无 |
| §30.6 | 非已知乘数字符串（`UTF8String`、`GeneralString`、`GraphicString`、`TeletexString`/`T61String`、`VideotexString`、`ObjectDescriptor`）：长度限定符 + 八位组载荷（APER 八位组对齐） | 强制 | `schema.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt`、`x691_vectors_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（`UTF8String`、`GeneralString`、`GraphicString` 等逐字节一致） | 无 |
| §31 | `TIME`、`DATE`、`TIME-OF-DAY`、`DATE-TIME` 与 `DURATION` 类型（`TIME`/`DURATION` 按 X.691 §31.2 去空格 UTF-8 串编码并执行 ISO 8601 `P...T...`/`PnW` 与时钟语法校验；`DATE`、`TIME-OF-DAY`、`DATE-TIME` 按 §31.3 关联类型编码并校验闰年日历） | 强制 | `schema.mbt`、`real_oid.mbt`、`encoder.mbt`、`decoder.mbt` | `set_strings_ioc_test.mbt`、`time_and_constants_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（`DATE`、`TIME-OF-DAY`、`DATE-TIME` UPER/APER 逐字节一致）+ ISO 8601 向量 | 无 |
| §32 / Annex A 及 X.681–X.683 | X.691 Annex A 编码算例；支撑 PER 协议定义的模块级具名整数常量（`maxN INTEGER ::= 32` 用于 `INTEGER`/`SIZE`/`DEFAULT`）、X.683 参数化类型（`T { Param }` 实例化展开）与 X.681/X.682 信息对象类（`CLASS { &id ..., &Type }` 开放类型字段与表约束解析） | 条件性 | `asn_parser.mbt`、`schema.mbt`、`encoder.mbt`、`decoder.mbt` | `x691_vectors_test.mbt`、`set_strings_ioc_test.mbt`、`time_and_constants_test.mbt` | 已验证通过 | `asn1tools 0.169.0`（参数化消息 UPER/APER 逐字节一致） | `.asn` 解析器聚焦单模块内 PER 编解码所需的类型、标签、具名整数常量、约束、参数化模板与 `CLASS` 字段引用，不覆盖跨文件 `IMPORTS` 文件系统加载 |

---

## 3. 明确不在本项目标准范围内的非 X.691 规范与外部层

以下内容属于**独立的非 X.691 标准或操作系统传输层**，不属于 ITU-T X.691 标准缺失：

1. **独立的 ITU-T X.690 BER / DER / CER TLV 帧编解码器**（注：X.691 §15/§24/§25 内部引用的 `REAL`、`OBJECT IDENTIFIER`、`RELATIVE-OID` 内容八位组已在本库内按规范实现）。
2. **独立的 ITU-T X.693 XER（XML 编码规则）与 ITU-T X.696 OER（八位组编码规则）**。
3. **操作系统网络套接字、串口或无线空口硬件驱动 I/O**（本库为纯内存确定性编解码运行时，可在 `native`、`js`、`wasm-gc` 任意宿主 I/O 层之上调用）。
