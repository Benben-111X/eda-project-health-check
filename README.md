# 嘉立创 EDA 工程体检助手（eda-project-health-check）

> 参赛项目：嘉立创 EDA「AI 驱动硬件开发工具生态热身赛」· AI Agent 赛道（暂定）
> 项目状态：🚧 最小可用版本已成型（Day 13：CLI 采集 + 中文体检器 + 三案例一键回归均已真机跑通；Day 15：AC-08 宿主形态已在 CodeBuddy CN + Hy4 flash（腾讯混元 Hy）上用固定 case-a/b/c 三案例实测通过，脚本层与模型解读层双 PASS 并留存可复现证据；云端 API 模块为可选增强）
> 仓库建立日期：2026-12-04（连续提交记录自启动阶段保留）

## 一句话介绍

面向电子信息类学生与硬件新手的嘉立创 EDA 工程「体检 + 中文解读」助手：通过嘉立创 EDA 专业版 CLI 真实读取工程的 BOM、网表、DRC 等数据，输出分级（严重 / 警告 / 提示）的中文体检报告与可执行修复建议，并提供可复现的测试工程与运行记录。

本项目**不替代** EDA 自带的 DRC / ERC，而是在官方检查之外补一层「新手可读的解读与跨文件一致性核对」：位号、封装、BOM 与网表的一致性，缺料 / 缺封装 / 位号重复等常见问题的中文说明，以及面向初学者的修复指引。

## 目标用户与场景

- **目标用户**：电子信息类专业学生、硬件新手、参加电赛 / 毕设 / 课程设计但不熟悉 EDA 规范的人。
- **典型痛点**：
  1. 跑完 EDA 自带 DRC 只看到英文报错，不知道怎么改；
  2. BOM、原理图、PCB 之间位号 / 封装 / 料号对不上，投产前才发现；
  3. 缺少可重复的检查流程，每次靠肉眼核对；
  4. 希望把检查过程接入脚本 / CI，在提交工程前自动体检。
- **目标场景**：在嘉立创 EDA 专业版中打开工程 → 运行本工具 → 得到一份中文体检报告（含问题定位与修复建议）→ 按建议修改后复检。

## 与官方能力的关系（差异化说明）

| 维度 | EDA 自带 DRC / ERC | 本项目 |
| --- | --- | --- |
| 检查内容 | 电气规则、设计规则（官方定义） | 官方检查之外的 BOM / 网表 / 位号 / 封装跨文件一致性核对、新手可读性解读 |
| 输出形式 | 软件内报错列表（英文为主） | 中文分级报告 + 修复建议 + 可追溯证据 |
| 使用方式 | GUI 内手动操作 | CLI 脚本 / Agent 调用，可接入 CI 与多模型追问 |
| 定位 | 官方基础检查 | 新手体检与中文解读层，不替代官方检查 |

## 技术路线与完成情况

1. **CLI 会话层 ✅**：`lceda-pro doctor` / `session list` / `invoke --ext-uuid eda` 连接桌面客户端，在工程内执行 JS 读取数据。
2. **数据采集层 ✅**：导出 BOM（CSV）、原理图截图（PNG）、网表（.net）、DRC（JSON），均有固化脚本。
3. **规则检查层 ✅**：对 BOM / 网表 / DRC / 位号 / 封装做一致性与完整性规则检查（R001–R003），输出结构化问题列表。
4. **报告层 ✅**：生成中文 Markdown / JSON / 终端报告，按严重级别排序并给出修复建议，另附修复前后 diff 工具。
5. **Agent 层（AI Agent 赛道要求）✅（宿主形态）**：接入大模型对检查结果进行中文解读、追问与修复建议生成。已提供 CodeBuddy/WorkBuddy 宿主技能（`.codebuddy/skills/eda-health-check/`）与 AC-08 可复现记录（`docs/model-validation/`）；已在 CodeBuddy CN + Hy4 flash（腾讯混元 Hy）上用固定 case-a/b/c 三案例实测通过（脚本层 + 模型解读层双 PASS，证据含命令、控制台摘要、JSON、模型回答与记录）；云端 API 独立模块为可选增强（见 `docs/model-validation/README.md`）。
6. **测试与交付层 🚧**：≥3 个故意制造缺陷的测试案例 + 一键回归 + 本 README 验收表已完成；演示视频待录制。

> 说明：第 1–4、6 层已完成最小真实闭环（CLI 采集 → 中文分级体检报告 → 三案例一键回归，见 `docs/DEVLOG.md`）；第 5 层 AI Agent 模型接入（AC-08）已以 CodeBuddy 宿主形态（Hy4 flash / 腾讯混元 Hy）用固定 case-a/b/c 三案例实测通过并留存证据（见 `docs/model-validation/`），云端 API 独立模块为可选增强。

## 环境要求

- Windows 10/11 x64（开发与实测环境：Windows PowerShell 5.1，纯脚本零第三方依赖）
- 嘉立创 EDA 专业版（实测 `lceda-pro doctor` 返回 `connected:true`，CLI 桥接 `4.1.126`；需 4.1.70+ 内置 CLI；仅「真机采集 / 导出」步骤需要，跑离线回归不需要打开 EDA）
- Git for Windows（实测 `2.56.1.windows.1`，仅克隆 / 提交用）
- 可选：Python 3（仅 `tests/verify_logic.py` 开发自检使用；一键回归 `tests/Run-Tests.ps1` 不需要 Python）
- 可选：大模型 API Key（仅「云端 API 独立模块」形态使用；CodeBuddy/WorkBuddy 宿主形态使用已登录账号，无需 API Key。当前离线体检与回归不需要）

## 快速开始

本项目提供两条使用路径：**路径 A 离线一键回归**（无需安装 EDA、无需联网、无需 Python，评审可直接复现）；**路径 B 真机工程体检**（连接嘉立创 EDA 专业版，对真实工程采集并体检）。

### 路径 A：离线一键回归（推荐评审先跑，约 10 秒）

在仓库根目录打开 Windows PowerShell 5.1：

```powershell
# 1) 当前窗口临时放行脚本（只影响本窗口，关闭即失效；不改全局策略）
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# 2) 一键跑全部 3 个故意缺陷案例（自动调用体检器并比对预期）
.\tests\Run-Tests.ps1
```

预期输出（实测于 Windows PowerShell 5.1，2026-12-06）：

```text
===== 案例：case-a-floating-net =====
[警告] R003 ... 悬空引脚 ...
[PASS] case-a-floating-net
===== 案例：case-b-duplicate-designator =====
[严重] R001 ... 重复位号 R1 ...
[PASS] case-b-duplicate-designator
===== 案例：case-c-bom-missing-fields =====
[警告] R002 ... 缺少封装 ...
[PASS] case-c-bom-missing-fields
===== 回归汇总 =====
通过 3 个，失败 0 个（共 3 个案例）
全部案例 PASS。
```

- 退出码：全部 PASS 为 `0`，任一 FAIL 为 `1`，参数 / 环境错误为 `2`。
- 只跑单个案例：`.\tests\Run-Tests.ps1 -Case case-a-floating-net`；跑完清理临时报告：加 `-Clean`。
- 每个案例的预期摘要、退出码、必含 / 禁含断言见下文「测试案例」与 `scripts/README.md`「一键回归」章节。

### 路径 B：真机工程体检（连接嘉立创 EDA 专业版）

1. 安装并打开嘉立创 EDA 专业版，进入目标工程编辑器，确认桥接连通：

```powershell
lceda-pro doctor
# 期望 ok:true, connected:true（实测桥接 4.1.126）
```

2. 确认当前会话（会话 ID 每次重启 EDA 会变化，脚本会自动获取，无需硬编码）：

```powershell
lceda-pro session list
```

3. 用已固化脚本一键采集并体检（脚本清单与参数见 `scripts/README.md`）：

```powershell
# 导出 BOM / 原理图截图 / DRC / 网表（按需，详见 scripts/README.md）
.\scripts\Export-Bom.ps1
.\scripts\Export-Drc.ps1
.\scripts\Export-Netlist.ps1

# 对采集到的 BOM + 网表 + DRC 跑中文体检，生成 Markdown / JSON 报告
# 注意：-InputDir 只自动发现 BOM*.csv 与 *.net；DRC 需显式 -Drc 指定，
# 否则缺省取 docs\run-logs 下最新的 *export-drc.json（可能不是当前工程）。
.\scripts\Invoke-HealthCheck.ps1 `
  -Bom  <采集目录>\BOM.csv `
  -Netlist <采集目录>\Netlist.net `
  -Drc  <采集目录>\drc.json
```

> 也可只传 `-InputDir <采集目录>` 自动发现 BOM / 网表，但请同时显式加 `-Drc <采集目录>\drc.json`。

4. 已真机验证的最小闭环命令、返回 JSON 与产物存档见：
   - `docs/run-logs/2026-12-04-day5-bom.json`、`docs/run-logs/2026-12-04-day5-shot.json`
   - `examples/day12-defect/`（修复前真机缺陷工程，体检 `0/1/0/1`）、`examples/day12-fixed/`（修复后 `0/0/0/0`）
   - `docs/DEVLOG.md`（Day 5–13 完整开发与踩坑记录）

> 说明：`lceda-pro invoke` 直接执行 JS 的底层用法见 `scripts/README.md` 与 `docs/DEVLOG.md`；日常使用优先走上面的固化脚本。

### 路径 C：AI 模型解读（AC-08，宿主形态，无需 API Key）

本项目提供 CodeBuddy / WorkBuddy 宿主技能 `.codebuddy/skills/eda-health-check/`，由宿主内模型调用上面的体检脚本并把 JSON 报告转成结构化中文诊断。

1. 用 CodeBuddy 打开本仓库根目录，输入 `/skills` 确认 `eda-health-check` 已加载（项目级技能随仓库提供；也可复制到 `~/.codebuddy/skills/` 做用户级安装，见 `docs/model-validation/host-codebuddy/README.md`）。
2. 让技能对固定样例 `case-a-floating-net` 跑体检并按技能输出契约解读（指令原文见 `docs/model-validation/host-codebuddy/README.md` 第 3 节），再依次跑 case-b / case-c。
3. 按 `docs/model-validation/host-codebuddy/_TEMPLATE.md` 留存模型名称版本、样例、预期、命令、模型回答与截图，形成 AC-08 可复现记录。

> 云端 API 独立模块（命令行一键复现、多厂商兼容性加分）为可选增强，见 `docs/model-validation/api/README.md`；不做不影响 AC-08 以宿主形态达标。

## 目录结构

```
eda-project-health-check/
├── README.md                     # 本文件（中文说明 + 目标验收表 + 复现命令）
├── LICENSE                       # MIT License
├── docs/
│   ├── DEVLOG.md                 # 真实开发日志（按日期追加，不事后补写）
│   └── run-logs/                 # 每次 CLI 调用的原始返回 JSON 证据
├── examples/                     # 真机证据（在开发机提交；含 day12 修复前/后对照）
│   ├── day5-minimal-loop/        # Day5 最小闭环产物（BOM.csv / sch.png / Netlist.net）
│   ├── day12-defect/             # Day12 真机缺陷工程（修复前，R003 六引脚悬空，0/1/0/1）
│   └── day12-fixed/              # Day12 真机修复工程（修复后，体检 0/0/0/0）
├── test-fixtures/                # Day13 一键回归夹具（3 个故意缺陷案例 + expected.json）
│   ├── case-a-floating-net/      # 悬空引脚（R003，exit 1）
│   ├── case-b-duplicate-designator/  # 重复位号（R001 严重，exit 2）
│   └── case-c-bom-missing-fields/     # BOM 缺封装/料号/数值（R002，exit 1）
├── tests/
│   ├── Run-Tests.ps1             # Day13 一键回归（纯 PS5.1 零依赖，跑三案例并比对预期）
│   └── verify_logic.py           # 开发自检（Python 等价规则，仅开发侧使用）
├── .codebuddy/skills/eda-health-check/  # AC-08 宿主形态：CodeBuddy/WorkBuddy 技能（SKILL.md + 固定样例参考）
├── docs/model-validation/        # AC-08 模型接入与可复现记录（宿主形态 + 云端 API 形态模板与进度表）
└── scripts/                      # 可复用导出 / 体检 / 报告 diff 脚本（含 scripts/README.md）
```

> 注：`examples/`、`reports/` 等真机产物以开发机实际提交为准；离线评审只需 `test-fixtures/` + `tests/` + `scripts/Invoke-HealthCheck.ps1` 即可跑通路径 A。

## 目标验收表（比赛要求：README 含目标验收表）

| 编号 | 验收目标 | 验收方式 | 当前状态 |
| --- | --- | --- | --- |
| AC-01 | 本机 CLI 与 EDA 桥接连通 | `lceda-pro doctor` 返回 `ok:true, connected:true` | ✅ 已验证（2026-12-04） |
| AC-02 | CLI 能在真实工程内执行 JS 并读工程信息 | `invoke` 返回工程 version / uuid / name | ✅ 已验证 |
| AC-03 | CLI 能导出真实 BOM CSV | 导出文件非空、含立创料号与位号 | ✅ 已验证（584 字节，3 行元件） |
| AC-04 | CLI 能导出原理图截图 PNG | 导出文件非空且画面含元件 | ✅ 已验证（41784 字节） |
| AC-05 | 固化可复用导出脚本，一键复现 AC-03/04 | `scripts/` 下 Export-Bom/Shot/Drc/Netlist 脚本运行成功并产出文件 | ✅ 已完成（Day9–10，真机导出验证） |
| AC-06 | 至少 3 个可运行测试案例（含故意缺陷工程） | `.\tests\Run-Tests.ps1` 一键回归，三案例 PASS；每案例有 `expected.json` 预期 | ✅ 已完成（Day13，3 案例 + 一键回归，PS5.1 实测 3/3 PASS） |
| AC-07 | 输出中文分级体检报告（含修复建议） | 对缺陷工程跑出报告并人工核对 | ✅ 已验证（Day11–12，真机 day12-defect→fixed 闭环，0/1/0/1→0/0/0/0） |
| AC-08 | 接入至少一家大模型并保留可复现记录 | 模型调用命令 / 样例 / 预期 / 实际结果存档 | ✅ 已完成（宿主形态）：CodeBuddy CN + Hy4 flash（腾讯混元 Hy），固定 case-a/b/c 三案例脚本层与模型解读层双 PASS，证据存于 `docs/model-validation/host-codebuddy/2026-12-07-case-*/`；云端 API 模块为可选增强 |
| AC-09 | 公开 GitHub 仓库 + 连续真实 Commit | 仓库公开、提交历史从启动阶段连续 | ✅ 已完成（`github.com/Benben-111X/eda-project-health-check`，2026-12-04 起连续提交） |
| AC-10 | 完整演示视频（真实输入与可核验结果） | 视频可正常观看，含操作与结果 | ⬜ 后续阶段（Day14 准备脚本/分镜） |

## 测试案例（≥3 个，Day13 已补齐）

> 一键回归：在仓库根目录运行 `.\tests\Run-Tests.ps1`（先 `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`）。
> 每个案例位于 `test-fixtures\<案例>\`，含 `BOM.csv` / `Netlist.net` / `drc.json` 与 `expected.json`；
> 脚本自动调用体检器并比对摘要、退出码与命中/禁止项，全部 PASS 退出码 `0`。详见 `scripts/README.md`「一键回归」章节。
>
> **复现环境与运行记录**：Windows 10/11 + Windows PowerShell 5.1（桌面版，`$PSVersionTable.PSVersion` 可查），纯脚本零第三方依赖，无需安装嘉立创 EDA / Python / Node。2026-12-06 在开发机实测 `通过 3 个，失败 0 个（共 3 个案例）/ 全部案例 PASS。`，三案例摘要与退出码与下表一致；完整控制台输出与逐案例报告见 `docs/DEVLOG.md` Day13 段及 `test-fixtures/*/.run/`（运行时产物，不入库）。

| 案例 | 缺陷设计 | 预期检出（严/警/提/合，退出码） | 状态 |
| --- | --- | --- | --- |
| TC-01 `case-b-duplicate-designator` | BOM 中 R1 重复两行、`C?` 未标注、R3 仅 BOM 有；网表有 C1/R2 但 BOM 无 | R001 严重重复位号 + 未标注 + 位号差集，`1/4/0/5`，exit 2 | ✅ 已实现 |
| TC-02 `case-a-floating-net` | 三元件 BOM/网表齐全但引脚未连接，DRC `CHECKFLOATPIN` 报 6 个悬空引脚（真机 day12-defect 等价夹具） | R003 警告悬空引脚，`0/1/0/1`，exit 1 | ✅ 已实现 |
| TC-03 `case-c-bom-missing-fields` | R2 缺封装、缺立创/厂商料号、缺数值；网表齐全且已接入、DRC 干净 | R002 缺封装/缺料号警告 + 缺数值提示，`0/2/1/3`，exit 1 | ✅ 已实现 |

> 说明：三案例为可在任意机器复现的最小合成夹具（案例 A 按 Day12 真机缺陷结构等价合成）；
> 真机原始证据见 `examples/day12-defect/`、`examples/day12-fixed/` 与 `reports/` 历史报告。
> 后续可继续补充「BOM↔网表封装/料号不一致」等案例（R002 跨文件比对已在 `tests/verify_logic.py` 覆盖）。

## 开发记录与可复现证据

- 完整过程见 [`docs/DEVLOG.md`](docs/DEVLOG.md)（Day 5–13 按日期追加，含每步真机输入、实际输出、踩坑与修复）。
- 原始 CLI 命令返回 JSON 见 [`docs/run-logs/`](docs/run-logs/)；真机缺陷工程修复前 / 后对照见 `examples/day12-defect/` 与 `examples/day12-fixed/`。
- 一键回归的逐案例报告由 `tests/Run-Tests.ps1` 运行时生成在 `test-fixtures/<案例>/.run/`（已被 `.gitignore` 忽略，可随时用命令重建）。
- 本仓库从项目启动阶段（2026-12-04）开始保留连续 Git 提交记录（`git log --oneline` 可查），符合赛事「保留从启动阶段开始的真实连续开发记录」要求。

## 许可

本项目代码采用 [MIT License](LICENSE)（见仓库根目录 `LICENSE`）。参赛作品知识产权归创作者所有；参赛者授权主办方按赛事规则免费使用作品图片、视频及相关资料用于赛事宣传与成果展示（以赛事官方参赛须知为准）。

## 当前限制与后续计划（诚实说明）

- **已实现**：CLI 会话连通与 BOM / 截图 / DRC / 网表采集脚本；离线中文体检器（R001 位号重复 / 未标注 / 位号差集，R002 缺封装 / 缺料号 / 缺数值与 BOM↔网表跨文件一致性，R003 悬空引脚）；中文 Markdown / JSON 报告与修复前后 diff；3 个故意缺陷案例 + 纯 PS5.1 一键回归。
- **当前限制**：
  1. 体检规则覆盖常见新手问题，尚未覆盖全部 EDA DRC/ERC 规则，也不替代官方检查；
  2. 真机采集依赖 Windows + 嘉立创 EDA 专业版 + CLI 桥接，离线回归（路径 A）不需要 EDA；
  3. AI Agent 层（AC-08）已以 CodeBuddy 宿主形态（Hy4 flash / 腾讯混元 Hy）完成固定 case-a/b/c 三案例实测留证；宿主形态依赖 GUI 登录态与模型选择器标识，精确底层模型版本号宿主未暴露；云端 API 独立模块尚未实现（可选增强，不影响 AC-08 宿主形态达标）；
  4. 案例夹具为最小合成工程（案例 A 按 Day12 真机缺陷结构等价合成），真机原始证据另存于 `examples/`。
- **下一阶段（AC-08 增强 / 视频）**：B 宿主形态已达标并入库；可选①用 CodeBuddy 内置 Deepseek-V4.1-Flash / GLM-5.4 以同一 commit、同一组 case-a/b/c 复跑，做「同版本同样例多厂商」兼容性加分；可选②实现云端 API 模块（`docs/model-validation/api/`）补命令行一键复现；随后录制含模型解读段的演示视频。

## 参赛话题

> 发布 README / 演示视频时完整保留以下统一话题（以赛事提交页最终显示为准，两个都带更稳妥）：

`#嘉立创EDA AI生态热身赛`
`#嘉立创EDA CLI API AI硬件开发工具生态热身赛`
