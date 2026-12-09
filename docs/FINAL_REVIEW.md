# `SongYZZZ/moon-asn1per` 终审自查报告

- **自查日期**：2026-12-09（Asia/Shanghai）
- **仓库目录**：`d:\Moonbit\projects\moon-asn1per`（目标仓库：`https://github.com/SongYZZZ/moon-asn1per`）
- **版本**：`0.2.0`
- **自查依据**：本机 `C:/Users/Lenovo/.codex/skills/osc2026-guide/SKILL.md` 的 `Review Mode / Acceptance Review Checks`，结合已核实的 2026 MoonBit 黑客松官网（12 月赛）与飞书官方章程条款。

---

## 总体判断

**本地工程侧已达到终审硬性质量标准；线上发布侧尚余两项受当前沙箱网络/鉴权限制未在会话内自动完成的外部动作（GitHub 建仓推送与 `mooncakes.io` 正式上传）。**

- **本地已全部通过**：有效 MoonBit 工程（零第三方依赖、零 C FFI）、`moon fmt --check`、`moon check --deny-warn`（`native`/`js`/`wasm-gc`）、`moon test --deny-warn`（三后端各 `190/190` 全部通过）、`moon build`、`moon info`、10 个可运行示例全部通过、跨三后端 CLI 冒烟通过、外部成熟工具 `asn1tools 0.169.0` 逐字节差分对拍 `80/80`（100.0%）通过、打包产物 `SongYZZZ-moon-asn1per-0.2.0.zip` 解包独立消费者三后端运行验证通过、Apache-2.0 许可证完整、工作区整洁、15+ 次渐进有效 Git 提交。
- **待你在本机常规终端执行的外部阻塞项**：① 刷新 `gh` 登录态并创建公开 GitHub 仓库 `SongYZZZ/moon-asn1per` 推送 `main` 分支，确认 GitHub Actions 远程 CI 绿灯；② 在本机直连终端执行 `moon publish` 将 `0.2.0` 上传至 `mooncakes.io` 并做一次在线 `moon add SongYZZZ/moon-asn1per@0.2.0` 复验（原因见下节）。

---

## 提交前需要处理的问题

1. **GitHub 公开仓库创建与推送尚未执行（外部鉴权阻塞）**
   - 核查事实：本机 `gh auth status` 显示历史 keyring 令牌均已失效，且代理环境变量下 `gh api user` 报 `x509: certificate signed by unknown authority`；全局 Git 配置指向的 `http://127.0.0.1:7897` 代理端口当前未监听。
   - 处理方式：请在本机常规网络终端执行 `gh auth login`（登录 `SongYZZZ`），然后执行：
     ```powershell
     cd d:\Moonbit\projects\moon-asn1per
     gh repo create SongYZZZ/moon-asn1per --public --source=. --remote=origin --push
     gh run list --repo SongYZZZ/moon-asn1per --limit 3
     ```
2. **`mooncakes.io` 线上上传尚未完成（当前代理中断 POST 通道）**
   - 核查事实：在 `MOON_HOME=D:\Moonbit` 下 `moon.exe whoami` 返回 `Logged in as SongYZZZ`；执行 `moon.exe publish` 时本地 `moon check`、打包 `SongYZZZ-moon-asn1per-0.2.0.zip`（143,394 字节）及解包后二次 `moon check` 均已通过，但在向 `https://mooncakes.io/api/v0/publish` 上传阶段因环境代理（`127.0.0.1:63209`）连接中断返回 `channel closed`。
   - 处理方式：请在本机常规终端执行：
     ```powershell
     $env:MOON_HOME = "D:\Moonbit"
     cd d:\Moonbit\projects\moon-asn1per
     D:\Moonbit\bin\moon.exe publish
     ```
     发布成功后，建议新建空目录执行 `moon add SongYZZZ/moon-asn1per@0.2.0` 完成在线注册表独立安装复验。

---

## 需要进一步确认的问题

1. **报名申报材料与双项目口径**：
   - 飞书 12 月报名表需上传 1 页以内 Markdown 项目申报书（含 GitHub 仓库链接与 ≥ 10 次有效 commits）。仓库内 `docs/SUBMISSION_NOTES.md` 已汇总全部实测事实、排重证据与边界说明，供你结合官方最新口径整理最终申报文档。
   - 章程第 3.2 节写明「每位参赛者原则上提交一个参赛项目」；如同时申报 `moon-asn1per` 与 `moon-ssz`，请提前与赛事组确认是否允许单账号双报。
2. **公众号原文临时通知**：
   - 公众号文章 `https://mp.weixin.qq.com/s/dzzs7ElnW5WhwVW-8qwa5g` 访问触发微信环境验证页未自动读取，十二月赛具体报名与终验截止时间请以赛事交流群通知为准。

---

## 建议改进

- 后续维护版本可按需补齐 ASN.1 `REAL`（IEEE 754）、`OBJECT IDENTIFIER` 与信息对象类（Information Object Class）表约束。
- 远程推送后建议在 `README.md` 顶部补充真实的 GitHub Actions CI 状态徽章与 `mooncakes.io` 文档链接。

---

## 已检查的证据

| 检查项 | 实测结果与依据 |
| --- | --- |
| 工具链版本 | `moon 0.1.20260819` / `moonc v0.10.9+6e6c44045`（`D:\Moonbit\bin\moon.exe`），CI `.github/workflows/ci.yml` 锁定相同版本 `hustcer/setup-moonbit@v1.22` |
| 模块元数据 | `moon.mod`：`name = "SongYZZZ/moon-asn1per"`、`version = "0.2.0"`、`license = "Apache-2.0"`、`repository = "https://github.com/SongYZZZ/moon-asn1per"`，零第三方依赖 |
| 有效 MoonBit 代码量 | `python scripts/count_code.py`：**11,886 行**有效代码（43 个 `.mbt` 文件：核心库 7,694 行、测试 3,598 行、CLI 入口 20 行、10 个示例 574 行），远高于 4k 行参考规模 |
| 格式与静态检查 | `moon.exe fmt --check` 通过；`moon.exe check --target native/js/wasm-gc --deny-warn` 全部 0 警告通过 |
| 单元测试与 Harness | `moon.exe test --target native/js/wasm-gc --deny-warn` 三后端均 **190/190 passed, 0 failed**（含 1,200 次固定种子 PRNG 属性测试、300 次随机模糊输入、全字节截断与单比特翻转对抗测试） |
| 外部成熟工具差分 | `python scripts/diff_asn1tools.py` 对照 `asn1tools 0.169.0`：**80/80 passed, 0 failed（100.0% 逐字节一致）**，含 40 UPER + 40 APER 用例，完整记录于 `docs/interop-results.json` |
| 示例与 CLI 实跑 | `scripts/verify_all.ps1` **28/28 全部通过**；全部 10 个示例（`basic_uper` 至 `adversarial_budget`）及三后端 CLI（`version`/`help`/`bench`）均实测通过 |
| 打包与干净消费验证 | `moon.exe package --list` 产物清单干净（无 `_build`/凭据/临时文件）；将 `SongYZZZ-moon-asn1per-0.2.0.zip` 解压至独立消费者目录并在 `native`/`js`/`wasm-gc` 三端调用公共 API，三端输出完全一致且退出码均为 `0` |
| 许可证与隐私安全 | 根目录 `LICENSE` 为完整 Apache-2.0；源码与文档扫描无凭据泄露（`ghp_` / `sk-` / 本机用户目录均 0 命中） |
| 提交历史与排重 | `main` 分支包含 ≥ 15 次连续、有实质工程增量的原子提交（署名 `SongYZZZ`）；2026-12-09 双站排重（Mooncakes 4,353 模块 + GitHub）0 撞题，记录于 `docs/ECOSYSTEM_REVIEW.md` |

---

## 可选环境建议

- 当前本机 `moonc v0.10.9+6e6c44045` 已高于 `osc2026-guide` 建议的 `0.10.7`，且与 `.github/workflows/ci.yml` 锁定版本完全一致，可保证本地与远程 CI 格式化结果一致。
- 本机未检出 `moonbitlang/skills`，属于可选开发辅助扩展，不构成终审阻塞项。
