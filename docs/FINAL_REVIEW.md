# `SongYZZZ/moon-asn1per` 终审自查报告

- **自查日期**：2026-12-09（Asia/Shanghai）
- **公开仓库**：`https://github.com/SongYZZZ/moon-asn1per`（默认分支：`main`）
- **Mooncakes 包**：`https://mooncakes.io/docs/SongYZZZ/moon-asn1per`（版本：`0.2.0`）
- **自查依据**：本机 `C:/Users/Lenovo/.codex/skills/osc2026-guide/SKILL.md` 的 `Review Mode / Acceptance Review Checks`，结合已核实的 2026 MoonBit 黑客松官网（12 月赛）与飞书官方章程条款。

---

## 总体判断

**工程侧、远程 CI、Mooncakes 线上正式发布与独立消费者安装复验已全部满足终审硬标准。**

- 已在 GitHub 创建公开仓库 `SongYZZZ/moon-asn1per` 并推送完整提交历史（≥ 18 次连续有效提交，署名 `SongYZZZ`）。
- 已对齐当前官方 MoonBit `v1.0.0-rc2+ca74ebe6d`（2026-12-04）工具链：GitHub Actions 远程 CI（Run [`48252123081`](https://github.com/SongYZZZ/moon-asn1per/actions/runs/48252123081)）全部绿灯（`verify` + `interop-asn1tools` 80/80 逐字节一致）。
- 已正式发布 `SongYZZZ/moon-asn1per@0.2.0` 至 `mooncakes.io`（服务端 `HTTP 200 {"status":"ok"}`），线上 manifest、文档页与 `download.mooncakes.io` 归档均实测 `HTTP 200`，且从线上归档下载构建的独立消费者在 `native` / `js` / `wasm-gc` 三后端调用公开 API 全部一致通过。
- 最终验收与评奖结论以赛事主办方官方审核结果为准。

---

## 提交前需要处理的问题

无工程或发布侧硬性阻塞项。剩余仅为选手本人须在飞书平台完成的参赛行政动作（提交报名表与申报书、确认加入赛事交流群并将群昵称改为 `SongYZZZ`、登录 MoonBit365）。

---

## 需要进一步确认的问题

1. **报名申报材料与双项目口径**：
   - 飞书 12 月报名表需提交 1 页以内 Markdown 项目申报书（含公开 GitHub 仓库链接与 ≥ 10 次有效 commits）。仓库内 `docs/SUBMISSION_NOTES.md` 已汇总全部实测事实、双站排重证据与边界清单，供报名整理使用。
   - 章程第 3.2 节写明「每位参赛者原则上提交一个参赛项目」；如同时申报 `moon-asn1per` 与 `moon-ssz`，请提前在赛事交流群向主办方确认单账号双报口径。
2. **公众号临时通知**：
   - 公众号文章 `https://mp.weixin.qq.com/s/dzzs7ElnW5WhwVW-8qwa5g` 访问触发微信环境验证页未自动读取，十二月赛具体报名与终验截止日期以赛事交流群通知为准。

---

## 建议改进

- 后续维护版本可按需补齐 ASN.1 `REAL`（IEEE 754）、`OBJECT IDENTIFIER` 与信息对象类（Information Object Class）表约束。

---

## 已检查的证据

| 检查项 | 实测结果与依据 |
| --- | --- |
| 工具链版本 | 官方 `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`（2026-12-04），本地与 GitHub Actions CI（`hustcer/setup-moonbit@v1.22`）完全一致 |
| 模块元数据 | `moon.mod`：`name = "SongYZZZ/moon-asn1per"`、`version = "0.2.0"`、`license = "Apache-2.0"`、`repository = "https://github.com/SongYZZZ/moon-asn1per"`，零第三方依赖、零 C FFI |
| 有效 MoonBit 代码量 | `python scripts/count_code.py`：**11,886 行**有效代码（43 个 `.mbt` 文件：核心库 7,694 行、测试 3,598 行、CLI 入口 20 行、10 个示例 574 行） |
| 格式与静态检查 | `moon fmt --check` 通过；`moon check --target native/js/wasm-gc --deny-warn` 三后端 0 警告通过 |
| 单元测试与 Harness | `moon test --target native/js/wasm-gc --deny-warn` 三后端均 **190/190 passed, 0 failed**（含 1,200 次固定种子 PRNG 属性测试、300 次模糊输入、全字节截断与单比特翻转测试） |
| 外部成熟工具差分 | `python scripts/diff_asn1tools.py` 对照 `asn1tools 0.169.0`：**80/80 passed, 0 failed（100.0% 逐字节一致）**，含 40 UPER + 40 APER 用例，记录于 `docs/interop-results.json` |
| 远程 GitHub Actions CI | Run [`48252123081`](https://github.com/SongYZZZ/moon-asn1per/actions/runs/48252123081)（`sha=96ee22e`）`verify` 与 `interop-asn1tools` 全部 `success`；本提交另增 `registry-install` 作业在干净 Ubuntu 上执行 `moon new` + `moon add SongYZZZ/moon-asn1per@0.2.0` 三端验证 |
| Mooncakes 发布与线上校验 | `POST https://mooncakes.io/api/v0/publish` 返回 `HTTP 200 {"status":"ok"}`；`GET /api/v0/manifest/SongYZZZ/moon-asn1per` 与 `https://mooncakes.io/docs/SongYZZZ/moon-asn1per` 均 `HTTP 200`；`https://download.mooncakes.io/user/SongYZZZ/moon-asn1per/0.2.0.zip` 实测 147,316 字节，SHA-256 `23da35d18791dd91fb2d328f5453733e2618fd164db622d3113e11e0e4476ba9` |
| 独立消费者复验 | 从 `download.mooncakes.io` 下载 `0.2.0.zip` 解压后通过 `moon.work` 独立消费者在 `native` / `js` / `wasm-gc` 三端运行公开 API，输出一致（`hex=8020`）且退出码均为 `0` |
| 许可证与隐私安全 | 根目录 `LICENSE` 为完整 Apache-2.0；源码与文档扫描无凭据或敏感信息泄露 |
| 提交历史与排重 | `main` 分支包含 ≥ 18 次连续有效提交（署名 `SongYZZZ`）；2026-12-09 双站排重（Mooncakes 4,353 模块 + GitHub）0 撞题，记录于 `docs/ECOSYSTEM_REVIEW.md` |

---

## 可选环境建议

- 建议将本机日常使用的 `D:\Moonbit\bin` 工具链同步升级至最新官方版（`moonc v1.0.0-rc2` 及以上），以与 CI 和 `mooncakes.io` 保持一致。
- 本机未检出 `moonbitlang/skills`，属于可选开发扩展，不构成终审阻塞项。
