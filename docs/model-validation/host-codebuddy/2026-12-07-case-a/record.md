# 宿主形态验证记录：2026-12-07 CodeBuddy CN Hy4 flash case-a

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

## 2. 测试样例（固定三案例之一）

- 案例 ID：`case-a-floating-net`（案例 A：DRC 悬空引脚，真机 day12-defect 等价夹具）
- 输入文件（相对仓库根）：
  - `test-fixtures/case-a-floating-net/BOM.csv`
  - `test-fixtures/case-a-floating-net/Netlist.net`
  - `test-fixtures/case-a-floating-net/drc.json`
- 预期脚本摘要（严/警/提/合）：`0 / 1 / 0 / 1`（来自 `expected.json` 的 `expectedSummary`）
- 预期退出码：`1`（仅警告，检出问题的正常信号，非崩溃）
- 模型解读必答要点（来自 `.codebuddy/skills/eda-health-check/references/samples.md`）：
  - 准确复述 summary `0/1/0/1` 与退出码 `1`，并说明退出码 1 表示警告而非崩溃；
  - 逐条覆盖唯一 finding：规则 R003、级别「警告」、标题含「悬空引脚」、位置含 `R1.1` 与 `C1.2`（实际报告列出 R1.2｜R1.1｜R2.2｜R2.1｜C1.1｜C1.2 共 6 个引脚）；
  - 不得编造 R001 / R002（`expected.json` 的 forbid 项）；
  - 给出修复方向（补网络标签/导线连接，或对确属预留的引脚标 No-Connect）与修复后重跑同一命令的复检闭环。

## 3. 运行命令 / 指令原文

### 3.1 体检命令（PowerShell，仓库根 `C:\eda-project-health-check\eda-project-health-check`）

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\Invoke-HealthCheck.ps1 -Bom .\test-fixtures\case-a-floating-net\BOM.csv -Netlist .\test-fixtures\case-a-floating-net\Netlist.net -Drc .\test-fixtures\case-a-floating-net\drc.json -OutDir .\reports\ai-demo-case-a
```

> 说明：手动在终端复跑时，为避免相对路径被解析到用户主目录，实际使用 `Set-Location` 到仓库根并以 `$root = (Get-Location).Path` 拼绝对路径传入；命令语义与上式完全一致。完整命令与控制台输出见 `command.txt`、`console-summary.txt`。

### 3.2 发送给宿主模型的指令原文

```text
请使用 eda-health-check 技能，对固定样例 case-a-floating-net 做体检并按技能的「模型输出契约」生成中文 AI 解读。

要求：
1. 先在仓库根目录执行 Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass（如需要），再运行：
.\scripts\Invoke-HealthCheck.ps1 -Bom .\test-fixtures\case-a-floating-net\BOM.csv -Netlist .\test-fixtures\case-a-floating-net\Netlist.net -Drc .\test-fixtures\case-a-floating-net\drc.json -OutDir .\reports\ai-demo-case-a
2. 读取生成的 health-report-*.json 的 summary 与 findings，严格按 SKILL.md 第 2 节的五段结构输出。
3. 只依据 JSON 中实际存在的 findings 解读，不要编造问题；脚本退出码 1 表示检出警告，不是崩溃。
4. 最后给出修复后重跑同一命令的复检闭环。
```

## 4. 实际结果

### 4.1 脚本控制台摘要与退出码

```text
===== 嘉立创 EDA 工程体检（Day11）=====
BOM   : C:\eda-project-health-check\eda-project-health-check\test-fixtures\case-a-floating-net\BOM.csv
网表  : C:\eda-project-health-check\eda-project-health-check\test-fixtures\case-a-floating-net\Netlist.net
DRC   : C:\eda-project-health-check\eda-project-health-check\test-fixtures\case-a-floating-net\drc.json
报告已生成：...\reports\ai-demo-case-a\health-report-2026-12-07-005703.md
结构化结果：...\reports\ai-demo-case-a\health-report-2026-12-07-005703.json
===== 体检摘要 =====
严重 0 / 警告 1 / 提示 0 / 合计 1
[警告] R003 DRC 报告悬空引脚（未连接） -> R1.2 | R1.1 | R2.2 | R2.1 | C1.1 | C1.2
EXITCODE=1
```

- 实际摘要（严/警/提/合）：`0 / 1 / 0 / 1`
- 实际退出码：`1`
- 与 expected.json 是否一致：**一致**（summary 四项、退出码、R003 规则与位置均匹配；无 R001/R002）。

### 4.2 模型输出

- 模型回答全文：见同目录 `ai-response.md`（CodeBuddy 对话「AI 体检解读（case-a-floating-net）」，2026-12-07 00:50 左右生成，Tokens 约 589,961）。
- 模型是否准确复述 summary 与退出码：**是**。总体结论写明「严重 0 / 警告 1 / 提示 0 / 合计 1（来源 health-report JSON 的 summary）」，并明确「脚本退出码 1 表示仅检出警告，不是崩溃」。
- 模型是否逐条覆盖 findings 的规则/级别/位置/建议：**是**。逐条解读 `[警告][R003] DRC 报告悬空引脚（未连接）`，列出位置 `R1.2｜R1.1｜R2.2｜R2.1｜C1.1｜C1.2`，给出风险说明与修复建议（补网络标签/导线连接；确属预留引脚则在 EDA 中放 No-Connect/ERC/NC 标记后重导 DRC 复检）。
- 是否出现 findings 之外的编造问题：**无**。第三节「模型推断的人工复核方向」明确「JSON 中只检出上述 1 条 R003 警告，未检出 R001/R002；这些引脚是否属于预留空脚属于设计意图判断，不是脚本体检出项，已并入第 2 节修复建议，不单独列为问题」。
- 是否给出修复方向与复检闭环：**是**。第四节给出修复后重跑同一命令的 PowerShell 命令，预期 summary 由 `0/1/0/1` 降为 `0/0/0/0`、退出码由 1 变 0，并用 `scripts/Compare-Reports.ps1 -Before ... -After ...` 做前后对比（退出码 0 无新增问题 / 1 出现新增问题 / 2 参数或文件错误）。

### 4.3 证据文件清单

- [x] `command.txt`（指令与命令原文，1242 B）
- [x] `console-summary.txt`（控制台摘要 + 退出码，1428 B）
- [x] `health-report.json`（体检 JSON 副本，3129 B）
- [x] `ai-response.md`（模型回答全文，从 CodeBuddy 对话复制/导出，4126 B；复制带 Markdown 转义符 `\#`/`\-`/`\\`，GitHub 渲染正常，原样保留为真实导出）
- [ ] `screenshot-ai-response.png`（对话面板含右下角 Hy4 flash 模型标识、指令、模型回答）
- [ ] `screenshot-console.png`（控制台摘要与 EXITCODE=1）

## 5. 预期 vs 实际判定

- 脚本层：**PASS**（`0/1/0/1`、exit 1、R003 位置与 expected.json 完全一致，无 R001/R002 误报）。
- 模型解读层：**PASS**（准确复述摘要/退出码，逐条覆盖 R003 规则、级别、位置与修复建议，未编造 R001/R002，给出复检闭环与运行元信息）。
- 总体结论：**实测通过**（CodeBuddy CN 宿主 + Hy4 flash / 腾讯混元 Hy，case-a-floating-net）。
- 备注（版本更新、宿主限制、复现注意事项）：
  1. 宿主形态依赖 CodeBuddy 登录态与 IDE 版本，模型精确底层版本号界面未暴露，已如实记录界面标识与自报家族；评审复现以同一作品 commit、同一组样例、同一模型选择器标识为准。
  2. 手动终端复跑时，相对路径参数需在仓库根执行，或使用绝对路径，否则会被解析到用户主目录导致 `DirectoryNotFoundException`；CodeBuddy Agent 自动执行时工作目录正确，不受此影响。
  3. 本次验证时 AC-08 技能与 `docs/model-validation/` 文档尚未 git commit；首次 AC-08 提交后在第 1 节补填该提交哈希（本记录随该次提交入库）。
  5. 模型回答第五节元信息引用的报告 `health-report-2026-12-07-005005.json`（约 00:50:05）与终端归档的 `health-report-2026-12-07-005703.json`（00:57:03）时间戳不同，系 Agent 在对话内自行重跑 / 读取最新报告所致；两者 summary 均为 `0/1/0/1`，本记录以终端归档的 `health-report.json` 为准。
  4. 截图可能含本机用户名 / 路径 / 企业微信账号信息，入库前脱敏；仓库默认只提交 `record.md` 与 `ai-response.md`，截图是否入库由作者决定。

## 6. 复现方法（供评审）

1. 克隆仓库并切到本记录对应的 commit（提交后回填第 1 节哈希）。
2. 安装 / 打开 CodeBuddy CN，用仓库根（含 `.codebuddy/` 的一层）打开项目，`/skills` 确认 `eda-health-check` 已加载（项目内 `.codebuddy/skills` 分组）。
3. 在仓库根按第 3.1 节命令跑体检，确认摘要 `0/1/0/1`、退出码 1，读取 `reports/ai-demo-case-a/health-report-*.json`。
4. 在 CodeBuddy 对话面板按第 3.2 节指令让模型解读，对照第 2 节预期与第 4 节实际结果；模型回答应覆盖 R003 必答要点且不编造 R001/R002。
5. 保存控制台摘要、JSON、模型回答与截图到本目录，填写本记录第 4.3 节清单。
