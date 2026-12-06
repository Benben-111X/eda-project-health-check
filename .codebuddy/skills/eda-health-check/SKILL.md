---
name: eda-health-check
description: 嘉立创 EDA 工程体检助手。当用户要对嘉立创 EDA 专业版导出的 BOM / 网表 / DRC 做中文体检、解读体检报告、按 R001-R003 规则定位位号重复/缺封装/悬空引脚等问题、或在本仓库运行三案例一键回归时使用。本技能调用仓库内纯 PowerShell 5.1 脚本（零第三方依赖），并由当前大模型把结构化体检 JSON 转成新手可读的中文诊断与修复建议。
---

# eda-health-check（嘉立创 EDA 工程体检助手 · Agent 技能）

本技能把仓库 `eda-project-health-check` 的确定性体检器（PowerShell 5.1，零依赖）封装成可被 CodeBuddy / WorkBuddy 等兼容 `SKILL.md` 的 Agent 调用的技能。

- **确定性检查由脚本完成**：R001 位号重复 / 未标注 / BOM↔网表位号差集；R002 缺封装 / 缺料号 / 缺数值与跨文件一致性；R003 悬空引脚。模型只负责**解读、归类、生成修复建议与追问回答**，不得编造脚本未输出的问题。
- **模型不替代 EDA 自带 DRC/ERC**，也不替代人工复核；结论以脚本生成的 JSON / Markdown 报告为准。
- 本技能为参赛作品 `eda-project-health-check` 的 AI Agent 层（AC-08）宿主接入形态之一；云端 API 独立模块见 `docs/model-validation/api/`。

## 0. 先确认仓库根与运行环境

1. 找到仓库根目录（含 `scripts/Invoke-HealthCheck.ps1`、`tests/Run-Tests.ps1`、`test-fixtures/` 的目录），下文记为 `$Repo`。若当前工作目录不是仓库根，先 `cd` 到仓库根。
2. 运行环境为 Windows PowerShell 5.1（桌面版）。若当前是 PowerShell 7（`pwsh`）也可运行，但 README 的实测口径是 PS 5.1。
3. 每个新的 PowerShell 窗口先临时放行脚本（只影响本窗口，关闭即失效，不改全局执行策略）：

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

4. 离线回归与三案例不需要打开嘉立创 EDA、不需要联网、不需要 Python；只有「真机工程体检」才需要 EDA 桌面端与 CLI 桥接。

## 1. 两条标准工作流

### 工作流 A：离线三案例回归（评审 / 自检首选，约 10 秒）

在 `$Repo` 根目录执行：

```powershell
.\tests\Run-Tests.ps1
```

预期（Windows PowerShell 5.1，2026-12-06 实测 3/3 PASS）：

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
- 只跑单个案例：`.\tests\Run-Tests.ps1 -Case case-a-floating-net`；跑完清理临时报告加 `-Clean`。
- 若 FAIL：先读 `test-fixtures\<案例>\.run\` 下的报告与 `expected.json`，不要修改夹具去迎合错误结果；把实际摘要 / 退出码 / 命中项与 `expected.json` 逐项对比，定位是脚本缺陷还是夹具问题。

### 工作流 B：对真实 / 夹具工程做体检并由模型解读

#### B1. 跑体检器，产出 JSON + Markdown 报告

对离线夹具（以 case-a 为例，可替换为 case-b / case-c）：

```powershell
.\scripts\Invoke-HealthCheck.ps1 `
  -Bom  .\test-fixtures\case-a-floating-net\BOM.csv `
  -Netlist .\test-fixtures\case-a-floating-net\Netlist.net `
  -Drc  .\test-fixtures\case-a-floating-net\drc.json `
  -OutDir .\reports\ai-demo-case-a
```

对真机采集目录（先按 `scripts/README.md` 用 Export-Bom / Export-Netlist / Export-Drc 导出三件套）：

```powershell
.\scripts\Invoke-HealthCheck.ps1 `
  -InputDir <采集目录> `
  -Drc <采集目录>\drc.json `
  -OutDir .\reports\ai-demo-real
```

> 注意：`-InputDir` 只自动发现 `BOM*.csv` 与 `*.net`；DRC 必须显式 `-Drc` 指定，否则缺省取 `docs\run-logs` 下最新的 `*export-drc.json`，可能不是当前工程。

体检器退出码：有严重问题 `2`；仅警告 `1`；全部通过 `0`。退出码非 0 不代表脚本崩溃，而是「检出问题」的正常信号，解读时不要当成命令失败。

#### B2. 读取结构化 JSON

报告 JSON 位于 `-OutDir` 下，文件名形如 `health-report-<时间戳>.json`。关键字段：

- `summary`：`severe` / `warning` / `tip` / `total`。
- `findings[]`：每条含 `rule`（R001/R002/R003）、`category`、`level`（严重/警告/提示）、`title`、`location`、`detail`、`suggestion`。
- `bom`：`rows` / `designators` / `unlabeled`；`netlist`：`components` / `nets` / `componentDesignators`；`drc`：`violationCount` / `violations`。

用 PowerShell 读取并打印摘要（避免一次性刷屏）：

```powershell
$j = Get-Content .\reports\ai-demo-case-a\health-report-*.json -Raw -Encoding UTF8 | ConvertFrom-Json
$j.summary
$j.findings | Select-Object rule, level, title, location, suggestion | Format-List
```

#### B3. 模型解读（本技能的 AI 层）

拿到 `findings` 后，按第 2 节「模型输出契约」生成中文诊断。模型必须：

1. 先给一句话总体结论（严重/警告/提示各多少、是否可投产前修复）。
2. 按严重程度从高到低逐条解释：这是什么问题、为什么对新手有风险、脚本给出的修复建议是什么、在嘉立创 EDA 里大致怎么改（仅作操作指引，不声称已替用户改板）。
3. 区分「脚本确定检出」与「模型推断」：凡 `findings` 里没有的问题，只能作为「建议人工复核方向」，明确标注为推断，不得写成已检出。
4. 末尾给一个可执行的复检闭环：改完后重跑同一命令，对比 `summary` 与退出码，确认问题消失且未引入新问题（可用 `scripts/Compare-Reports.ps1` 对比前后两份 JSON/MD）。

## 2. 模型输出契约（固定结构，便于存档与评审复现）

每次 AI 解读统一使用以下 Markdown 结构（标题与小节顺序不要变）：

```markdown
# AI 体检解读（<工程名 / 案例名>）

## 一、总体结论
- 体检摘要：严重 X / 警告 Y / 提示 Z / 合计 N（来源：health-report JSON 的 summary）
- 一句话判断：……（是否建议投产前修复、优先修哪条）

## 二、问题逐条解读（按严重程度排序）
### [级别][规则] <title>
- 位置：<location>
- 脚本证据：<detail 原文要点>
- 为什么有风险：<模型解释，不得超出 findings 事实>
- 修复建议：<suggestion 原文 + 必要的 EDA 操作指引>

## 三、模型推断的人工复核方向（非脚本检出）
- <仅当确有必要时列出；没有则写“无”，并说明这是推断而非检出>

## 四、复检闭环
- 修复后重跑命令：<与 B1 相同的命令>
- 预期：summary 下降、退出码由 2/1 变为 0（或仅剩可接受项）；可用 Compare-Reports.ps1 对比。

## 五、运行元信息（供 AC-08 可复现记录）
- 宿主：CodeBuddy / WorkBuddy（填写实际 IDE 与版本）
- 模型名称与版本：<界面显示的模型标识，如 Hy4 flash；若可在 /model 或设置中查到更精确版本号一并记录>
- 输入样例：<案例名或工程路径 + 报告 JSON 文件名>
- 运行命令：<实际执行的体检命令>
- 生成时间：<本地时间>
```

## 3. 固定测试样例（AC-08 验证用，同一组样例不要随意更换）

AC-08 要求「同一作品版本、同一组测试样例」验证模型。宿主形态固定使用以下三个离线夹具（无需 EDA、无需 Key）：

| 样例 | 输入命令（-Bom/-Netlist/-Drc） | 脚本预期摘要 / 退出码 | 模型解读必须覆盖的要点 |
| --- | --- | --- | --- |
| `case-a-floating-net` | `test-fixtures\case-a-floating-net\` 下三件套 | `0/1/0/1`，exit 1 | R003 悬空引脚（R1.1、C1.2 等 6 个），解释未连接引脚风险与补线/网络标签方法 |
| `case-b-duplicate-designator` | `test-fixtures\case-b-duplicate-designator\` 下三件套 | `1/4/0/5`，exit 2 | R001 严重重复位号 R1，优先处理；另有未标注 `R?` 与 BOM↔网表位号差集 |
| `case-c-bom-missing-fields` | `test-fixtures\case-c-bom-missing-fields\` 下三件套 | `0/2/1/3`，exit 1 | R002 缺封装/缺料号警告 + 缺数值提示，说明投产前补全 BOM 字段 |

每个样例的「预期结果」以 `test-fixtures\<案例>\expected.json` 为准；模型解读的正确性以「是否准确复述脚本检出的规则、级别、位置与建议，且未编造额外问题」为判定标准，而不是要求模型输出逐字相同。

## 4. 可复现运行记录（AC-08 存档要求）

每次在宿主中完成一个样例的模型解读后，按 `docs/model-validation/host-codebuddy/` 下的模板存档：

1. 记录宿主与模型：IDE 名称 / 版本、模型界面标识与可查到的精确版本、登录方式（不记录任何账号密钥）。
2. 记录样例、实际运行命令、脚本摘要与退出码、模型输出全文（或导出的对话记录）。
3. 记录预期 vs 实际：脚本摘要是否与 `expected.json` 一致；模型是否覆盖必含要点、有无编造。
4. 截图：CodeBuddy 对话面板（含模型标识、命令、模型回答）、体检控制台摘要、生成的报告文件。
5. 把对话导出 / 截图 / 报告 JSON 放入 `docs/model-validation/host-codebuddy/<日期>-<案例>/`（运行时大文件与密钥不要入库；是否入库由作者决定，仓库默认只提交脱敏后的记录）。

## 5. 边界与安全

- **只读与本地**：本技能只读取用户指定的 BOM/网表/DRC 与报告，不自动修改 EDA 工程、不删除文件；任何写操作（如生成报告到 `reports/`）仅限 `-OutDir` 指定目录。
- **密钥**：宿主形态使用已登录的 CodeBuddy 账号，不在本技能内要求 API Key；若改用云端 API 模块（`docs/model-validation/api/`），Key 只从环境变量读取，严禁写入仓库、日志或对话存档。
- **不夸大**：不得声称模型「自动修复了 PCB」「替代 EDA DRC」或「保证投产无问题」；模型输出是新手解读与建议，最终以 EDA 官方检查与人工复核为准。
- **合规**：本技能是参赛作品自身的 Agent 层；官方 `easyeda-cli-skill` 仅用于驱动 EDA 画板，二者相互独立，不要把官方练习产物当作本作品的功能证据。

## 6. 常见问题

- **`Set-ExecutionPolicy` 报错 / 脚本被策略拦截**：先执行第 0 节的 `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`，并确认在仓库根目录。
- **`找不到 Invoke-HealthCheck.ps1`**：当前目录不是仓库根；用 `Get-Location` 确认，`cd` 到含 `scripts\` 的目录。
- **体检退出码是 1 或 2，是不是失败了？**：不是。`2`=检出严重问题、`1`=仅警告、`0`=全过；这是脚本设计的 CI 退出码，模型解读照常进行。
- **模型回答与 JSON 不一致**：以 JSON / Markdown 报告为准，要求模型重新读取 `findings` 后再答；不要采信模型凭记忆给出的位号或数量。
- **CodeBuddy 未加载本技能**：确认技能目录为 `.codebuddy\skills\eda-health-check\SKILL.md`（不要多套一层目录），在 CodeBuddy 中用 `/skills` 查看是否列出；必要时新开一个会话。
