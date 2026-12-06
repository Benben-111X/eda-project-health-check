# 宿主形态验证记录：2026-12-07 CodeBuddy CN Hy4 flash case-b

> 本文件由 `_TEMPLATE.md` 填写。证据同目录：`command.txt`、`console-summary.txt`、`health-report.json`、`ai-response.md`、`screenshot-*.png`。

## 1. 作品与环境

- 作品仓库：`github.com/Benben-111X/eda-project-health-check`
- 作品版本（commit）：`d390961`（完整哈希 `d390961c3a8d4a91e6e7923e26dd80`，`feat(ac08): CodeBuddy Hy4 flash 宿主形态三案例实测通过并留存可复现证据`，已 push origin/main；验证时工作区含未提交改动，证据与本记录随该次提交入库）
- 验证日期：2026-12-07
- 操作系统：Microsoft Windows 11 家庭版 中文版（`Win32_OperatingSystem.Caption` 实测）
- PowerShell 版本：Windows PowerShell 5.1.26100.9818（`$PSVersionTable.PSVersion` 实测）
- 宿主名称与版本：CodeBuddy CN IDE（图形对话面板；首启界面显示 5.0.0，精确 IDE 版本以「帮助 / 关于」为准；本次验证以模型选择器界面标识 `Hy4 flash` 为准）
- 模型名称与版本：界面标识 `Hy4 flash`（模型选择器标注「限免」，倍率 0.00x）；模型自报身份为腾讯混元 Hy（Tencent Hunyuan Hy）。宿主界面未暴露更精确的底层模型版本号，按宿主形态如实记录，验证日期 2026-12-07。
- 登录方式：企业微信（WeCom）账号登录；不记录账号 ID / 密钥。

## 2. 测试样例（固定三案例之二）

- 案例 ID：`case-b-duplicate-designator`（案例 B：位号重复 / 未标注 / BOM-网表位号差集）
- 输入文件（相对仓库根）：
  - `test-fixtures/case-b-duplicate-designator/BOM.csv`
  - `test-fixtures/case-b-duplicate-designator/Netlist.net`
  - `test-fixtures/case-b-duplicate-designator/drc.json`
- 预期脚本摘要（严/警/提/合）：`1 / 4 / 0 / 5`（来自 `expected.json` 的 `expectedSummary`）
- 预期退出码：`2`（检出严重问题，退出码 2 是严重态的正常信号，非崩溃）
- 模型解读必答要点（来自 `.codebuddy/skills/eda-health-check/references/samples.md`）：
  - 准确复述 summary `1/4/0/5` 与退出码 `2`，说明退出码 2 表示检出严重问题；
  - 逐条覆盖 5 条 R001 finding：严重「BOM 中存在重复位号 -> R1」；警告「网表有位号但 BOM 中缺失 -> R2」「-> C1」；警告「BOM 中存在未标注位号（R?/C?）-> C?」；警告「BOM 有位号但网表中缺失 -> R3」；
  - 不得编造 R002 / R003（`expected.json` 的 forbid 项）；
  - 给出修复方向（删除 BOM 重复行、补全/规范位号、对齐 BOM 与网表位号）与修复后重跑同一命令的复检闭环。

## 3. 运行命令 / 指令原文

### 3.1 体检命令（PowerShell，仓库根 `C:\eda-project-health-check\eda-project-health-check`）

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\Invoke-HealthCheck.ps1 -Bom .\test-fixtures\case-b-duplicate-designator\BOM.csv -Netlist .\test-fixtures\case-b-duplicate-designator\Netlist.net -Drc .\test-fixtures\case-b-duplicate-designator\drc.json -OutDir .\reports\ai-demo-case-b
```

> 说明：手动在终端复跑时，为避免相对路径被解析到用户主目录，实际使用 `Set-Location` 到仓库根并以 `$root = (Get-Location).Path` 拼绝对路径传入；命令语义与上式完全一致。完整命令与控制台输出见 `command.txt`、`console-summary.txt`。

### 3.2 发送给宿主模型的指令原文

```text
请使用 eda-health-check 技能，对固定样例 case-b-duplicate-designator 做体检并按技能的「模型输出契约」生成中文 AI 解读。

要求：
1. 先在仓库根目录执行 Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass（如需要），再运行：
.\scripts\Invoke-HealthCheck.ps1 -Bom .\test-fixtures\case-b-duplicate-designator\BOM.csv -Netlist .\test-fixtures\case-b-duplicate-designator\Netlist.net -Drc .\test-fixtures\case-b-duplicate-designator\drc.json -OutDir .\reports\ai-demo-case-b
2. 读取生成的 health-report-*.json 的 summary 与 findings，严格按 SKILL.md 第 2 节的五段结构输出。
3. 只依据 JSON 中实际存在的 findings 解读，不要编造问题；脚本退出码 2 表示检出严重问题，不是崩溃。
4. 最后给出修复后重跑同一命令的复检闭环。
```

## 4. 实际结果

### 4.1 脚本控制台摘要与退出码

```text
===== 嘉立创 EDA 工程体检（Day11）=====
BOM   : C:\eda-project-health-check\eda-project-health-check\test-fixtures\case-b-duplicate-designator\BOM.csv
网表  : C:\eda-project-health-check\eda-project-health-check\test-fixtures\case-b-duplicate-designator\Netlist.net
DRC   : C:\eda-project-health-check\eda-project-health-check\test-fixtures\case-b-duplicate-designator\drc.json
报告已生成：...\reports\ai-demo-case-b\health-report-2026-12-07-010608.md
结构化结果：...\reports\ai-demo-case-b\health-report-2026-12-07-010608.json
===== 体检摘要 =====
严重 1 / 警告 4 / 提示 0 / 合计 5
[严重] R001 BOM 中存在重复位号 -> R1
[警告] R001 网表有位号但 BOM 中缺失 -> R2
[警告] R001 网表有位号但 BOM 中缺失 -> C1
[警告] R001 BOM 中存在未标注位号（R?/C?） -> C?
[警告] R001 BOM 有位号但网表中缺失 -> R3
EXITCODE=2
```

- 实际摘要（严/警/提/合）：`1 / 4 / 0 / 5`
- 实际退出码：`2`
- 与 expected.json 是否一致：**一致**（summary 五项、退出码、R001 严重重复 R1 与 4 条警告位置均匹配；无 R002/R003）。

### 4.2 模型输出

- 模型回答全文：见同目录 `ai-response.md`（CodeBuddy 对话「AI 体检解读（case-b-duplicate-designator）」，2026-12-07 01:06 左右生成，Tokens 约 581,649，耗时约 1 分钟）。
- 模型是否准确复述 summary 与退出码：**是**。总体结论写明「体检摘要：严重 1 / 警告 4 / 提示 0 / 合计 5（来源 health-report JSON 的 summary）」，并明确「脚本退出码 2 表示检出严重问题，不是崩溃；必须优先修复严重项 R1 重复位号，再处理 4 条位号差集/未标注警告」，且注明本次结果与 `expected.json` 的 `1/4/0/5`、exit 2 一致。
- 模型是否逐条覆盖 5 条 R001 finding（严重重复 R1；R2/C1 BOM 缺失；C? 未标注；R3 网表缺失）：**是**。第二节按严重程度排序逐条解读：
  1. `[严重][R001] BOM 中存在重复位号`，位置 R1（BOM 第 1 行、第 2 行重复出现），给出风险（同一 R1 对应两行 BOM 记录，无法判断哪个是某 BOM 条目对应板上的哪一个元件）与修复建议（EDA 内「工具→标注/重图标注」或手动改唯一编号后重新导出 BOM，保留正确行、删除重复行）；
  2. `[警告][R001] BOM 中存在未标注位号（R?/C?）`，位置 C?，说明 C? 非正位号、无法与原理图/网表元件一一对应，建议 EDA 内重新标注或手动补位号；
  3. `[警告][R001] BOM 有位号但网表中缺失`，位置 R3，说明 BOM 采购 R3 但 Protel2 网表元件块找不到，建议确认 R3 是否已放置/连接、或为机械/结构件在 BOM 备注；
  4. `[警告][R001] 网表有位号但 BOM 中缺失`，位置 R2，说明 R2 在网表/电路已连接但 BOM 无采购条目，建议重新导出 BOM 并核对是否应采购/补料；
  5. `[警告][R001] 网表有位号但 BOM 中缺失`，位置 C1，同上，建议核对 C1 是否应装配并补入 BOM。
- 是否出现 findings 之外的编造问题（R002/R003）：**无**。第三节「模型推断的人工复核方向」明确「JSON 中只检出上述 5 条 R001 问题，未检出 R002/R003；C? 应改成什么编号、R3/R2/C1 的差集属于脚本列出的哪种常见原因，均属设计意图判断，已归入第 2 节对应修复建议，不额外列为问题」。
- 是否给出修复方向与复检闭环：**是**。第四节给出修复后重跑同一命令的 PowerShell 命令，预期 summary 由 `1/4/0/5` 降为 `0/0/0/0`、退出码由 2 变 0；并用 `scripts/Compare-Reports.ps1 -Before <本次报告> -After <修复后最新报告>` 做前后对比（退出码 0 无新增问题 / 1 出现新增问题回归 / 2 参数或文件错误）。
- 运行元信息（第五节）：宿主 CodeBuddy 宿主（IDE 版本未在会话中提供更精确标识）；模型 Tencent Hunyuan Hy（版本未提供更精确界面标识）；输入样例与报告 JSON 路径；运行命令；报告生成时间 2026-12-07 01:06:11 +08:00、本次解读约 01:06:18 +08:00；Tokens 581,649。

### 4.3 证据文件清单

- [x] `command.txt`（指令与命令原文，1304 B）
- [x] `console-summary.txt`（控制台摘要 + 退出码，1658 B）
- [x] `health-report.json`（体检 JSON 副本，4613 B）
- [x] `ai-response.md`（模型回答全文，从 CodeBuddy 对话复制/导出，6881 B；复制带 Markdown 转义符 `\#`/`\-`/`\\`，GitHub 渲染正常，原样保留为真实导出）
- [ ] `screenshot-ai-response.png`（对话面板含右下角 Hy4 flash 模型标识、指令、模型回答；本轮已截图核验，待另存到本目录）
- [ ] `screenshot-console.png`（控制台摘要与 EXITCODE=2；本轮已截图核验，待另存到本目录）

## 5. 预期 vs 实际判定

- 脚本层：**PASS**（`1/4/0/5`、exit 2、R001 严重重复 R1 与 4 条警告位置与 expected.json 完全一致，无 R002/R003）。
- 模型解读层：**PASS**（准确复述摘要 `1/4/0/5` 与退出码 2；按严重度逐条覆盖 5 条 R001 并给出证据/风险/修复/操作指引；未编造 R002/R003；人工复核方向边界清晰；给出修复复检闭环与完整运行元信息）。
- 总体结论：**实测通过**（CodeBuddy CN 宿主 + Hy4 flash / 腾讯混元 Hy，case-b-duplicate-designator）。
- 备注（版本更新、宿主限制、复现注意事项）：
  1. 宿主形态依赖 CodeBuddy 登录态与 IDE 版本，模型精确底层版本号界面未暴露，已如实记录界面标识与自报家族；评审复现以同一作品 commit、同一组样例、同一模型选择器标识为准。
  2. 手动终端复跑时，相对路径参数需在仓库根执行，或使用绝对路径，否则会被解析到用户主目录导致 `DirectoryNotFoundException`；CodeBuddy Agent 自动执行时工作目录正确，不受此影响。
  3. 本次验证时 AC-08 技能与 `docs/model-validation/` 文档尚未 git commit；首次 AC-08 提交后在第 1 节补填该提交哈希（本记录随该次提交入库）。
  5. 模型回答第五节元信息引用的报告 `health-report-2026-12-07-010611.json`（约 01:06:11）与终端归档的 `health-report-2026-12-07-010608.json`（01:06:08）相差约 3 秒，系 Agent 在对话内自行重跑 / 读取最新报告所致；两者 summary 均为 `1/4/0/5`，本记录以终端归档的 `health-report.json` 为准。
  4. 截图可能含本机用户名 / 路径 / 企业微信账号信息，入库前脱敏；仓库默认只提交 `record.md` 与 `ai-response.md`，截图是否入库由作者决定。

## 6. 复现方法（供评审）

1. 克隆仓库并切到本记录对应的 commit（提交后回填第 1 节哈希）。
2. 安装 / 打开 CodeBuddy CN，用仓库根（含 `.codebuddy/` 的一层）打开项目，`/skills` 确认 `eda-health-check` 已加载（项目内 `.codebuddy/skills` 分组）。
3. 在仓库根按第 3.1 节命令跑体检，确认摘要 `1/4/0/5`、退出码 2，读取 `reports/ai-demo-case-b/health-report-*.json`。
4. 在 CodeBuddy 对话面板按第 3.2 节指令让模型解读，对照第 2 节预期与第 4 节实际结果；模型回答应覆盖 R001 严重 + 4 条警告必答要点且不编造 R002/R003。
5. 保存控制台摘要、JSON、模型回答与截图到本目录，填写本记录第 4.3 节清单。
