\# AI 体检解读（case-c-bom-missing-fields）



\## 一、总体结论

\- 体检摘要：严重 0 / 警告 2 / 提示 1 / 合计 3（来源：health-report JSON 的 summary）

\- 一句话判断：脚本退出码 `1` 表示\*\*检出警告，不是崩溃\*\*；3 条问题全部集中在 BOM 第 2 行位号 R2 的字段缺失（封装、料号为警告，数值为提示），无严重项，建议在投产前补全 BOM 字段。本次结果与 `test-fixtures\\case-c-bom-missing-fields\\expected.json` 的 `0/2/1/3`、exit 1 一致。



\## 二、问题逐条解读（按严重程度排序）



\### \[警告]\[R002] BOM 行缺少封装（Footprint）

\- 位置：R2

\- 脚本证据：BOM 第 2 行（）没有封装字段，无法判断 PCB 封装与采购规格。

\- 为什么有风险：BOM 中 R2 这行没有封装信息，就无法从 BOM 判断该元件对应的 PCB 封装与采购规格，装配与备料时容易选错。脚本只确认“缺封装”这一事实，未指定应填哪种封装，具体值需按设计确定。

\- 修复建议：在 EDA 元件属性中补全封装（如 0603/R0603/SOT-23），重新导出 BOM。操作指引：在嘉立创 EDA 中打开 R2 的元件属性，填写与原理图/PCB 一致的封装，保存后重新导出 BOM 再体检。此处仅给操作方向，未替你修改工程。



\### \[警告]\[R002] BOM 行缺少立创料号 / 厂商料号

\- 位置：R2

\- 脚本证据：BOM 第 2 行（）既无立创商城料号（Supplier Part）也无厂商料号（Manufacturer Part），后续采购与替代料核对困难。

\- 为什么有风险：没有任何料号时，采购无法凭 BOM 唯一定位到具体器件，替代料核对也缺少依据。脚本未判定 R2 应选哪个具体型号，需按设计/采购要求补。

\- 修复建议：优先在立创商城元件库中选择带 LCSC 料号的器件；若为自定义器件，至少补厂商料号（MPN）。操作指引：在 EDA 中为 R2 绑定带 LCSC 料号的库元件，或在其属性/物料信息中补上 MPN，保存后重新导出 BOM。



\### \[提示]\[R002] BOM 行缺少数值/型号（Value/Comment）

\- 位置：R2

\- 脚本证据：BOM 第 2 行没有 Value/Comment 描述，难以区分同封装不同参数的元件。

\- 为什么有风险：缺少数值/型号描述时，同封装但参数不同的元件在 BOM 上难以区分，容易混料。脚本只给出“难以区分”的提示，未给出本应填写的参数值。

\- 修复建议：补全元件参数值（如 100nF、1kΩ、10kΩ）。操作指引：在 EDA 中补全 R2 的 Value/Comment 字段（按实际电阻值），保存后重新导出 BOM。



\## 三、模型推断的人工复核方向（非脚本检出）

\- 无。JSON 中只检出上述 3 条 R002 问题，未检出 R001/R003，也没有“跨文件不一致”条目；封装/料号/数值具体应填什么属于设计与采购信息，已归入第 2 节对应修复建议，不额外列为检出问题。



\## 四、复检闭环

\- 修复后重跑命令（与 B1 相同；新开 PowerShell 窗口先临时放行）：



```powershell

Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

.\\scripts\\Invoke-HealthCheck.ps1 -Bom .\\test-fixtures\\case-c-bom-missing-fields\\BOM.csv -Netlist .\\test-fixtures\\case-c-bom-missing-fields\\Netlist.net -Drc .\\test-fixtures\\case-c-bom-missing-fields\\drc.json -OutDir .\\reports\\ai-demo-case-c

```



\- 预期：R2 行的封装、立创/厂商料号、数值/型号全部补全并重新导出 BOM 后，`summary` 由 `0/2/1/3` 降为 `0/0/0/0`、退出码由 `1` 变为 `0`；若仍有条目，核对新报告中 `location` 是否仍为 R2 及残留字段类型。

\- 前后对比（`-Before` 为本次报告，`-After` 自动取最新报告）：



```powershell

$after = Get-ChildItem .\\reports\\ai-demo-case-c\\health-report-\*.json | Sort-Object Name | Select-Object -Last 1

.\\scripts\\Compare-Reports.ps1 -Before .\\reports\\ai-demo-case-c\\health-report-2026-12-07-011821.json -After $after.FullName

```



`Compare-Reports.ps1` 退出码：`0` = 无新增问题，`1` = 出现新增问题（回归），`2` = 参数/文件错误。



\## 五、运行元信息（供 AC-08 可复现记录）

\- 宿主：CodeBuddy IDE（版本未在本次会话中提供）

\- 模型名称与版本：Tencent Hunyuan Hy（会话未提供更精确的界面标识/版本号）

\- 输入样例：`case-c-bom-missing-fields`（`test-fixtures\\case-c-bom-missing-fields\\` 下 `BOM.csv` / `Netlist.net` / `drc.json`）；报告 JSON：`reports\\ai-demo-case-c\\health-report-2026-12-07-011821.json`

\- 运行命令：



```powershell

Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

.\\scripts\\Invoke-HealthCheck.ps1 -Bom .\\test-fixtures\\case-c-bom-missing-fields\\BOM.csv -Netlist .\\test-fixtures\\case-c-bom-missing-fields\\Netlist.net -Drc .\\test-fixtures\\case-c-bom-missing-fields\\drc.json -OutDir .\\reports\\ai-demo-case-c

```



\- 生成时间：2026-12-07 01:18:21 +08:00（报告 `generatedAt`；本次解读约 01:18:28 +08:00）

