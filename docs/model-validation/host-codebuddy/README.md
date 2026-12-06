# 形态 B：CodeBuddy / WorkBuddy 宿主接入（零 API Key）

本形态把体检器封装为 CodeBuddy 技能，由已登录的 CodeBuddy 模型（界面标识如 `Hy4 flash`）调用仓库内 PowerShell 脚本、读取体检 JSON 并生成中文诊断。无需单独申请 API Key，适合先快速拿到 AC-08 的 Agent 形态闭环与演示素材。

> 官网认可「Agent 宿主」作为模型接入方式；但宿主形态的可复现性依赖 IDE 版本、登录态与模型版本，因此务必按本文件第 4 节完整导出对话、截图与报告，作为可复现运行记录。

## 1. 技能安装（二选一）

### 方式一：项目级（推荐，随仓库走，评审克隆后即可用）

技能已放在仓库内：

```
.codebuddy/skills/eda-health-check/SKILL.md
.codebuddy/skills/eda-health-check/references/samples.md
```

在仓库根目录用 CodeBuddy 打开本项目（`File → Open Folder` 选择 `eda-project-health-check`），CodeBuddy 会自动加载项目级 `.codebuddy/skills/`。在对话输入框输入 `/skills`，应能看到 `eda-health-check`（User / Project 分组下）。

### 方式二：用户级（所有项目可用）

把整个 `eda-health-check` 文件夹复制到用户级技能目录（Windows PowerShell）：

```powershell
$dst = Join-Path $env:USERPROFILE '.codebuddy\skills\eda-health-check'
New-Item -ItemType Directory -Force -Path $dst | Out-Null
Copy-Item -Recurse -Force '.\.codebuddy\skills\eda-health-check\*' $dst
Get-ChildItem -Recurse $dst | Select-Object FullName
```

> 注意：`SKILL.md` 必须直接位于 `eda-health-check\` 文件夹下，不要多套一层 `eda-health-check\eda-health-check\`。

## 2. 安装后自检

1. 新开一个 CodeBuddy 会话（确保技能被加载）。
2. 输入 `/skills`，确认列表含 `eda-health-check`。
3. 若未出现：确认目录层级、确认是用 CodeBuddy 打开的仓库根（含 `.codebuddy` 的那一层），必要时重启 CodeBuddy。

## 3. 跑固定样例（建议按 a → b → c 顺序）

在 CodeBuddy 对话面板发送下面这段（可直接复制；先跑 case-a，再把案例名替换为 b、c）。发送前确认 CodeBuddy 当前工作目录是仓库根。

```text
请使用 eda-health-check 技能，对固定样例 case-a-floating-net 做体检并按技能的「模型输出契约」生成中文 AI 解读。

要求：
1. 先在仓库根目录执行 Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass（如需要），再运行：
.\scripts\Invoke-HealthCheck.ps1 -Bom .\test-fixtures\case-a-floating-net\BOM.csv -Netlist .\test-fixtures\case-a-floating-net\Netlist.net -Drc .\test-fixtures\case-a-floating-net\drc.json -OutDir .\reports\ai-demo-case-a
2. 读取生成的 health-report-*.json 的 summary 与 findings，严格按 SKILL.md 第 2 节的五段结构输出。
3. 只依据 JSON 中实际存在的 findings 解读，不要编造问题；脚本退出码 1 表示检出警告，不是崩溃。
4. 最后给出修复后重跑同一命令的复检闭环。
```

- case-b：把 `case-a-floating-net` 替换为 `case-b-duplicate-designator`，`-OutDir` 改为 `.\reports\ai-demo-case-b`；预期 `1/4/0/5`、exit 2。
- case-c：替换为 `case-c-bom-missing-fields`，`-OutDir` 改为 `.\reports\ai-demo-case-c`；预期 `0/2/1/3`、exit 1。

> 也可以让 Agent 先跑 `.\tests\Run-Tests.ps1` 确认三案例 3/3 PASS，再逐个解读；但 AC-08 记录需要每个案例各自的模型解读输出，建议分别发起会话或在同一会话按顺序执行并分别留存。

## 4. 每个样例必须留存的证据

在 `docs/model-validation/host-codebuddy/<日期>-case-<x>/` 下保存（文件夹名示例 `2026-12-06-case-a`）：

1. `command.txt`：实际发送的指令原文 + 实际执行的体检命令。
2. `console-summary.txt`：体检控制台摘要（严/警/提/合、退出码），可从终端复制。
3. `health-report.json`：`reports/ai-demo-case-<x>/health-report-*.json` 复制一份改名。
4. `ai-response.md`：模型输出全文（从 CodeBuddy 对话复制；若支持导出对话，导出 Markdown/JSON 一并放入）。
5. `screenshot-*.png`：至少两张截图——① CodeBuddy 对话面板（含右下角模型标识、指令、模型回答）；② 体检控制台摘要或生成的报告文件。
6. `record.md`：复制 [`_TEMPLATE.md`](_TEMPLATE.md) 填写六要素与预期 vs 实际判定。

> 截图与对话可能含本机用户名 / 路径 / 企业微信账号信息，入库前脱敏（用户名、邮箱、会话 ID 可打码）；仓库默认只提交脱敏后的 `record.md` 与 `ai-response.md`，截图是否入库由作者决定。

## 5. 模型版本怎么记

- CodeBuddy 对话面板右下角 / 模型选择器显示的标识（如 `Hy4 flash`、`hy4flash-free · high`）原样记录。
- 若在 `/model` 命令、设置页或「关于」中能看到更精确的模型名称 / 版本 / 发行说明，一并抄录到 `record.md`。
- 若宿主模型在验证期间发生版本更新，以本次实际会话界面显示与 `/model` 返回为准，并在记录中注明验证日期；同一作品版本同一组样例，建议在同一模型版本下跑完 a/b/c 三个案例。

## 6. 常见问题

- **技能没被触发 / Agent 不知道 eda-health-check**：用 `/skills` 确认加载；在指令里显式写「使用 eda-health-check 技能」；必要时新开会话。
- **Agent 找不到脚本或报路径错误**：确认工作目录是仓库根（含 `scripts\` 与 `test-fixtures\`）；让 Agent 先 `Get-Location` 与 `dir scripts` 核对。
- **Agent 把退出码 1/2 当失败**：在指令中明确「退出码 1/2 是检出问题的正常信号，继续读 JSON 解读」。
- **模型回答与 JSON 不一致**：要求其重新 `ConvertFrom-Json` 读取报告并逐条对照 `findings`，不要凭记忆作答。
- **想换宿主（如 WorkBuddy 桌面版 / Claude Code）**：技能目录结构同为 `SKILL.md`，按对应宿主的技能目录安装即可；每个宿主单独建记录文件夹，分别注明宿主与模型版本。
