# 嘉立创 EDA 工程体检助手（eda-project-health-check）

> 参赛项目：嘉立创 EDA「AI 驱动硬件开发工具生态热身赛」· AI Agent 赛道（暂定）
> 项目状态：🚧 开发早期（Day 8 建仓，技术底座搭建中）
> 仓库建立日期：2026-12-04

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

## 技术路线（规划）

1. **CLI 会话层**：`lceda-pro doctor` / `session list` / `invoke --ext-uuid eda` 连接桌面客户端，在工程内执行 JS 读取数据。
2. **数据采集层**：导出 BOM（CSV）、原理图截图（PNG），后续接入网表、DRC 结果等。
3. **规则检查层**：对 BOM / 网表 / 位号 / 封装做一致性与完整性规则检查，输出结构化问题列表。
4. **报告层**：生成中文 Markdown / 终端报告，按严重级别排序，给出修复建议。
5. **Agent 层（AI Agent 赛道要求）**：接入大模型对检查结果进行中文解读、追问与修复建议生成；至少验证一家模型厂商并保留可复现运行记录。
6. **测试与交付层**：≥3 个故意制造缺陷的测试工程 + 可运行测试案例 + 本 README 验收表 + 演示视频。

> 说明：以上为规划路线，当前仅完成第 1–2 层的最小真实闭环（见 `docs/DEVLOG.md`）。

## 环境要求

- Windows 10/11 x64（开发与实测环境：Windows PowerShell 5.1）
- 嘉立创 EDA 专业版（实测 `4.1.123`，CLI 主程序 `4.1.100.53085c8e`；需 4.1.70+ 内置 CLI）
- Git for Windows（实测 `2.56.1.windows.1`）
- Node.js / Python（具体运行时在 Day 9 脚本固化时确定并补充版本要求）
- 可选：大模型 API Key（Agent 层阶段使用，当前阶段不需要）

## 快速开始（当前阶段）

> 当前仓库处于 Day 8 初始化阶段，脚本尚未固化。以下为已真机验证的最小闭环手动步骤，完整脚本将在 Day 9 提交。

1. 安装并打开嘉立创 EDA 专业版，进入目标工程编辑器（`lceda-pro doctor` 返回 `connected:true`）。
2. 在 PowerShell 中确认会话：

```powershell
lceda-pro session list
```

3. 用 `invoke` 执行导出（会话 ID 以本机 `session list` 为准，每次重启 EDA 会变化）：

```powershell
lceda-pro invoke --session <SESSION_ID> --ext-uuid eda --code "<JS 异步函数体>"
```

4. 已验证的 BOM 导出与原理图截图命令、返回 JSON 与产物存档见：
   - `docs/run-logs/2026-12-04-day5-bom.json`
   - `docs/run-logs/2026-12-04-day5-shot.json`
   - `docs/DEVLOG.md`

## 目录结构

```
eda-project-health-check/
├── README.md                     # 本文件（中文说明 + 目标验收表）
├── docs/
│   ├── DEVLOG.md                 # 真实开发日志（按日期追加，不事后补写）
│   └── run-logs/                 # 每次 CLI 调用的原始返回 JSON 证据
├── examples/
│   ├── day5-minimal-loop/        # Day5 最小闭环产物（BOM.csv / sch.png / Netlist.net）
│   ├── day12-defect/             # Day12 真机缺陷工程（修复前，R003 六引脚悬空）
│   └── day12-fixed/               # Day12 真机修复工程（修复后，体检 0/0/0/0）
├── test-fixtures/                # Day13 一键回归夹具（3 个故意缺陷案例 + expected.json）
│   ├── case-a-floating-net/
│   ├── case-b-duplicate-designator/
│   └── case-c-bom-missing-fields/
├── tests/
│   ├── Run-Tests.ps1             # Day13 一键回归（纯 PS5.1，跑三案例并比对预期）
│   └── verify_logic.py            # 开发自检（Python 等价规则，VM 侧使用）
└── scripts/                      # 可复用导出 / 体检 / 报告 diff 脚本
```

## 目标验收表（比赛要求：README 含目标验收表）

| 编号 | 验收目标 | 验收方式 | 当前状态 |
| --- | --- | --- | --- |
| AC-01 | 本机 CLI 与 EDA 桥接连通 | `lceda-pro doctor` 返回 `ok:true, connected:true` | ✅ 已验证（2026-12-04） |
| AC-02 | CLI 能在真实工程内执行 JS 并读工程信息 | `invoke` 返回工程 version / uuid / name | ✅ 已验证 |
| AC-03 | CLI 能导出真实 BOM CSV | 导出文件非空、含立创料号与位号 | ✅ 已验证（584 字节，3 行元件） |
| AC-04 | CLI 能导出原理图截图 PNG | 导出文件非空且画面含元件 | ✅ 已验证（41784 字节） |
| AC-05 | 固化可复用导出脚本，一键复现 AC-03/04 | 脚本运行成功并产出文件 | ⬜ Day9 计划 |
| AC-06 | 至少 3 个可运行测试案例（含故意缺陷工程） | `.\tests\Run-Tests.ps1` 一键回归，三案例 PASS；每案例有 `expected.json` 预期 | ✅ 已完成（Day13，3 案例 + 一键回归） |
| AC-07 | 输出中文分级体检报告（含修复建议） | 对缺陷工程跑出报告并人工核对 | ✅ 已验证（Day11–12，真机 day12-defect→fixed 闭环） |
| AC-08 | 接入至少一家大模型并保留可复现记录 | 模型调用命令 / 样例 / 预期 / 实际结果存档 | ⬜ 后续阶段 |
| AC-09 | 公开 GitHub 仓库 + 连续真实 Commit | 仓库公开、提交历史从启动阶段连续 | 🚧 建仓中 |
| AC-10 | 完整演示视频（真实输入与可核验结果） | 视频可正常观看，含操作与结果 | ⬜ 后续阶段 |

## 测试案例（≥3 个，Day13 已补齐）

> 一键回归：在仓库根目录运行 `.\tests\Run-Tests.ps1`（先 `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`）。
> 每个案例位于 `test-fixtures\<案例>\`，含 `BOM.csv` / `Netlist.net` / `drc.json` 与 `expected.json`；
> 脚本自动调用体检器并比对摘要、退出码与命中/禁止项，全部 PASS 退出码 `0`。详见 `scripts/README.md`「一键回归」章节。

| 案例 | 缺陷设计 | 预期检出（严/警/提/合，退出码） | 状态 |
| --- | --- | --- | --- |
| TC-01 `case-b-duplicate-designator` | BOM 中 R1 重复两行、`C?` 未标注、R3 仅 BOM 有；网表有 C1/R2 但 BOM 无 | R001 严重重复位号 + 未标注 + 位号差集，`1/4/0/5`，exit 2 | ✅ 已实现 |
| TC-02 `case-a-floating-net` | 三元件 BOM/网表齐全但引脚未连接，DRC `CHECKFLOATPIN` 报 6 个悬空引脚（真机 day12-defect 等价夹具） | R003 警告悬空引脚，`0/1/0/1`，exit 1 | ✅ 已实现 |
| TC-03 `case-c-bom-missing-fields` | R2 缺封装、缺立创/厂商料号、缺数值；网表齐全且已接入、DRC 干净 | R002 缺封装/缺料号警告 + 缺数值提示，`0/2/1/3`，exit 1 | ✅ 已实现 |

> 说明：三案例为可在任意机器复现的最小合成夹具（案例 A 按 Day12 真机缺陷结构等价合成）；
> 真机原始证据见 `examples/day12-defect/`、`examples/day12-fixed/` 与 `reports/` 历史报告。
> 后续可继续补充「BOM↔网表封装/料号不一致」等案例（R002 跨文件比对已在 `tests/verify_logic.py` 覆盖）。

## 开发记录

- 完整过程见 [`docs/DEVLOG.md`](docs/DEVLOG.md)。
- 原始命令返回见 [`docs/run-logs/`](docs/run-logs/)。
- 本仓库从项目启动阶段（2026-12-04）开始保留连续提交记录，符合赛事「保留从启动阶段开始的真实连续开发记录」要求。

## 许可

计划采用 MIT License（建仓时在 GitHub 勾选，或在 `LICENSE` 文件中补充）。参赛作品知识产权归创作者所有；参赛者授权主办方按赛事规则免费使用作品图片、视频及相关资料用于赛事宣传与成果展示（以赛事官方参赛须知为准）。

## 参赛话题

`#嘉立创EDA AI生态热身赛`
`#嘉立创EDA CLI API AI硬件开发工具生态热身赛`
