\# AI 体检解读（case-b-duplicate-designator）



\## 一、总体结论

\- 体检摘要：严重 1 / 警告 4 / 提示 0 / 合计 5（来源：health-report JSON 的 summary）

\- 一句话判断：脚本退出码 `2` 表示\*\*检出严重问题，不是崩溃\*\*；必须优先修复严重项「BOM 中存在重复位号 R1」，再处理 4 条位号差集/未标注警告。本次结果与 `test-fixtures\\case-b-duplicate-designator\\expected.json` 的 `1/4/0/5`、exit 2 一致。



\## 二、问题逐条解读（按严重程度排序）



\### \[严重]\[R001] BOM 中存在重复位号

\- 位置：R1

\- 脚本证据：位号 R1 在 BOM 的 BOM 第 1 行、BOM 第 2 行 出现多次。

\- 为什么有风险：同一个位号 R1 对应了两行 BOM 记录，就无法唯一确定某个 BOM 条目对应板上的哪一个元件，采购与装配都可能出现混淆。脚本只确认“重复位号”这一事实，未判定哪一行是正确的，因此不替你指定保留哪一行。

\- 修复建议：在 EDA 原理图中检查是否有两个元件被标成同一个位号；用「工具 → 标注/重新标注」或手动改成唯一编号后重新导出 BOM。操作指引：在嘉立创 EDA 原理图中搜索 R1，确认实际是两个元件还是一个被重复导出，重新标注使位号唯一，保存后重新导出 BOM 再体检。此处仅给操作方向，未替你修改工程。



\### \[警告]\[R001] BOM 中存在未标注位号（R?/C?）

\- 位置：C?

\- 脚本证据：BOM 位号列出现未标注占位符「C?」，说明该元件尚未分配正式位号。

\- 为什么有风险：占位符 `C?` 不是正式位号，BOM 中的这一行无法与原理图/网表中的具体元件一一对应。脚本未说明该元件应分配成哪个编号，需按设计意图决定。

\- 修复建议：在 EDA 中执行重新标注（或手动给元件分配 R1/C1 等唯一位号），保存后重新导出 BOM。操作指引：在原理图定位该未标注电容，执行重新标注或手动赋唯一位号，避免与已存在的位号冲突。



\### \[警告]\[R001] BOM 有位号但网表中缺失

\- 位置：R3

\- 脚本证据：位号 R3 出现在 BOM，但 Protel2 网表的元件块中找不到。常见原因：该元件未连接任何引脚、未保存，或网表导出时未包含。

\- 为什么有风险：BOM 要采购 R3，但网表里没有它，说明两份文件对“板上有哪些元件”不一致。脚本只列出三种常见原因，未判定本机属于哪一种，因此不能断言具体成因。

\- 修复建议：在 EDA 中确认该元件已放置并保存，重新导出网表；若为纯机械/结构件可在 BOM 备注说明。操作指引：在原理图确认 R3 是否存在且已连接，保存后重新导出网表；若确为不需要电气连接的结构件，在 BOM 中备注说明其用途。



\### \[警告]\[R001] 网表有位号但 BOM 中缺失

\- 位置：R2

\- 脚本证据：位号 R2 出现在网表元件块，但 BOM 中找不到。常见原因：BOM 导出后又改动了原理图，或该元件被排除在 BOM 之外。

\- 为什么有风险：网表中有 R2 就意味着电路连接用到了它，但 BOM 中没有对应采购条目，可能导致漏采。脚本未判定是“改动后未重导”还是“被有意排除”。

\- 修复建议：重新导出 BOM 并核对；确认该元件是否应采购、是否需要补进 BOM。操作指引：在原理图确认 R2 是否需要装配，若需要则重新导出 BOM 使其包含 R2；若为有意排除，记录排除理由。



\### \[警告]\[R001] 网表有位号但 BOM 中缺失

\- 位置：C1

\- 脚本证据：位号 C1 出现在网表元件块，但 BOM 中找不到。常见原因：BOM 导出后又改动了原理图，或该元件被排除在 BOM 之外。

\- 为什么有风险：与 R2 同类——网表用到的 C1 在 BOM 中缺项，存在漏采风险。脚本未判定具体原因，需按设计意图确认。

\- 修复建议：重新导出 BOM 并核对；确认该元件是否应采购、是否需要补进 BOM。操作指引：在原理图确认 C1 是否需要装配，若需要则重新导出 BOM 使其包含 C1；若为有意排除，记录排除理由。



\## 三、模型推断的人工复核方向（非脚本检出）

\- 无。JSON 中只检出上述 5 条 R001 问题，未检出 R002/R003；`C?` 应改成什么编号、R3/R2/C1 的差集属于脚本列出的哪种常见原因，均属设计意图判断，已归入第 2 节对应修复建议，不额外列为检出问题。



\## 四、复检闭环

\- 修复后重跑命令（与 B1 相同；新开 PowerShell 窗口先临时放行）：



```powershell

Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

.\\scripts\\Invoke-HealthCheck.ps1 -Bom .\\test-fixtures\\case-b-duplicate-designator\\BOM.csv -Netlist .\\test-fixtures\\case-b-duplicate-designator\\Netlist.net -Drc .\\test-fixtures\\case-b-duplicate-designator\\drc.json -OutDir .\\reports\\ai-demo-case-b

```



\- 预期：重复 R1 改唯一、`C?` 重新标注、BOM/网表位号差集消除并重新导出两份文件后，`summary` 由 `1/4/0/5` 降为 `0/0/0/0`、退出码由 `2` 变为 `0`；若仍有条目，逐条核对新报告 `location` 中残留的位号。

\- 前后对比（`-Before` 为本次报告，`-After` 自动取最新报告）：



```powershell

$after = Get-ChildItem .\\reports\\ai-demo-case-b\\health-report-\*.json | Sort-Object Name | Select-Object -Last 1

.\\scripts\\Compare-Reports.ps1 -Before .\\reports\\ai-demo-case-b\\health-report-2026-12-07-010611.json -After $after.FullName

```



`Compare-Reports.ps1` 退出码：`0` = 无新增问题，`1` = 出现新增问题（回归），`2` = 参数/文件错误。



\## 五、运行元信息（供 AC-08 可复现记录）

\- 宿主：CodeBuddy IDE（版本未在本次会话中提供）

\- 模型名称与版本：Tencent Hunyuan Hy（会话未提供更精确的界面标识/版本号）

\- 输入样例：`case-b-duplicate-designator`（`test-fixtures\\case-b-duplicate-designator\\` 下 `BOM.csv` / `Netlist.net` / `drc.json`）；报告 JSON：`reports\\ai-demo-case-b\\health-report-2026-12-07-010611.json`

\- 运行命令：



```powershell

Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

.\\scripts\\Invoke-HealthCheck.ps1 -Bom .\\test-fixtures\\case-b-duplicate-designator\\BOM.csv -Netlist .\\test-fixtures\\case-b-duplicate-designator\\Netlist.net -Drc .\\test-fixtures\\case-b-duplicate-designator\\drc.json -OutDir .\\reports\\ai-demo-case-b

```



\- 生成时间：2026-12-07 01:06:11 +08:00（报告 `generatedAt`；本次解读约 01:06:18 +08:00）

