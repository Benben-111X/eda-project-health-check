# scripts/

把 Day5 手动敲的 `lceda-pro` 命令固化成可复用 PowerShell 脚本。

## 前置条件

1. 嘉立创 EDA 专业版已安装并启动，且打开了一个工程（或空白编辑器）。
2. 新开一个 PowerShell 窗口，先确认 CLI 可用：

   ```powershell
   lceda-pro doctor
   ```

   返回 `"connected": true` 才算就绪。
3. 所有脚本都在仓库根目录 `eda-project-health-check` 下运行（提示符应停在
   `...\eda-project-health-check>`）。

## 脚本清单

| 脚本 | 作用 | 状态 |
| --- | --- | --- |
| `Get-ActiveSession.ps1` | 列出 EDA 会话，自动挑选一个 alive 会话 ID（优先手动打开的 user 会话） | Day9 已完成 |
| `Export-Bom.ps1` | 自动取会话 → 导出 BOM.csv → 存档 run-log → 复制到 examples | Day9 已完成 |
| `Export-Shot.ps1` | 自动取会话 → 导出原理图截图 sch.png → 存档 run-log → 复制到 examples | Day9 已完成 |
| `Export-Drc.ps1` | 自动取会话 → 保存并等待拓扑计算 → 跑 DRC（明细+布尔）→ 分级统计 → 存档 run-log | Day10 已完成 |
| `Export-Netlist.ps1` | 自动取会话 → 导出 Protel2 网表 .net → 存档 run-log → 复制到 examples | Day10 已完成 |
| `Invoke-HealthCheck.ps1` | **离线体检器**：解析 BOM/网表/DRC 证据，跑 R001–R003 规则，输出中文 Markdown+JSON 报告 | Day11 已完成，Day12 补强 R002 跨文件比对 |
| `Compare-Reports.ps1` | **修复前后报告对比**：读两份体检 JSON，输出已消失/新增/仍存在问题与摘要变化，写 Markdown diff | Day12 已完成 |

## 用法

### 1. 查看当前会话（不带参数）

```powershell
.\scripts\Get-ActiveSession.ps1
```

会打印全部会话表格，并高亮自动选中的 sessionId。

### 2. 只取 sessionId（供其他脚本 / 命令捕获）

```powershell
$sid = .\scripts\Get-ActiveSession.ps1 -AsJson
$sid
```

### 3. 显式指定会话

```powershell
.\scripts\Get-ActiveSession.ps1 -SessionId 你的sessionId
```

### 4. 一键导出 BOM（Export-Bom.ps1）

前置：EDA 已打开含原理图元件的工程，`lceda-pro doctor` 为 `connected:true`。

```powershell
.\scripts\Export-Bom.ps1
```

脚本会自动：取活跃会话 → 调 EDA 导出 `BOM.csv` → 原始返回存到
`docs/run-logs/<时间戳>-export-bom.json` → 把 `BOM.csv` 复制到
`examples/day5-minimal-loop/BOM.csv`，并打印大小与预览。

也可显式指定会话：

```powershell
.\scripts\Export-Bom.ps1 -SessionId 你的sessionId
```

> 说明：脚本通过 `$PSScriptRoot` 定位仓库根，因此在仓库根目录运行即可；
> 若在其他目录运行，脚本仍能找到 `examples/` 与 `docs/run-logs/`。

### 5. 一键导出原理图截图（Export-Shot.ps1）

前置：EDA 已打开含原理图元件的工程，原理图画布可见。

```powershell
.\scripts\Export-Shot.ps1
```

脚本会自动：取活跃会话 → 打开原理图页并 `zoomToAllPrimitives` 让元件入镜 →
截取当前渲染区域为 `sch.png` → 原始返回存到
`docs/run-logs/<时间戳>-export-shot.json` → 把 `sch.png` 复制到
`examples/day5-minimal-loop/sch.png`。

也可显式指定会话：

```powershell
.\scripts\Export-Shot.ps1 -SessionId 你的sessionId
```

> 截图前脚本会自动缩放画布，无需手动调整；若截图里元件不全，可在 EDA 里
> 手动按 `Ctrl+Shift+F`（适应窗口）后重跑。

### 6. 一键 DRC 检查（Export-Drc.ps1）

前置：EDA 已打开含原理图的工程。脚本会先 `sch_Document.save()`，再等待
`-SettleMs`（默认 8000ms，官方建议 8~10 秒）让编辑器完成拓扑计算，然后执行 DRC。

```powershell
.\scripts\Export-Drc.ps1
```

脚本会自动：取活跃会话 → 保存并等待 → 同时取违规明细数组与通过/失败布尔 →
按 `fatalError / error / warning / other` 分级统计 → 原始返回存到
`docs/run-logs/<时间戳>-export-drc.json`，并在控制台打印前 30 条明细。

也可显式指定会话、调整等待时长：

```powershell
.\scripts\Export-Drc.ps1 -SessionId 你的sessionId -SettleMs 10000
```

> 注意：`passed` 布尔只反映是否存在 error 级违规；只有 warning（如未连接引脚
> `CHECKFLOATPIN`）时布尔仍可能为 `true`。体检报告必须以 run-log 里的明细数组为准，
> 不能只看布尔。

### 7. 一键导出网表（Export-Netlist.ps1）

前置：EDA 已打开含原理图的工程。

```powershell
.\scripts\Export-Netlist.ps1
```

脚本会自动：取活跃会话 → 打开原理图页 → `getNetlistFile('Netlist','Protel2')` →
`await f.text()` 读回网表 → 落盘到 EDA 工程目录 → 原始返回存到
`docs/run-logs/<时间戳>-export-netlist.json` → 把 `Netlist.net` 复制到
`examples/day5-minimal-loop/`，并打印网络块数量与尾部预览。

也可显式指定会话或网表类型：

```powershell
.\scripts\Export-Netlist.ps1 -SessionId 你的sessionId -NetlistType Protel2
```

> 若原理图数据不满足网表导出要求（如引脚编号重复），EDA 会返回 `undefined`，
> 脚本会明确报错并提示原因，不会伪造网表。

### 8. 一键工程体检（Invoke-HealthCheck.ps1，Day11）

前置：**不需要打开 EDA**。本脚本只读取已经导出并归档的证据文件（BOM.csv /
Netlist.net / DRC run-log），离线生成中文体检报告，可反复运行、可接入 CI。

先跑内置缺陷样例自测（不依赖 EDA，验证脚本本身能检出问题）：

```powershell
.\scripts\Invoke-HealthCheck.ps1 -Example
```

对 Day5 真实归档三件套体检（自动在 `examples\day5-minimal-loop` 找 BOM/网表，
在 `docs\run-logs` 找最新 DRC run-log）：

```powershell
.\scripts\Invoke-HealthCheck.ps1 -InputDir examples\day5-minimal-loop
```

也可以显式指定三个文件：

```powershell
.\scripts\Invoke-HealthCheck.ps1 `
  -Bom examples\day5-minimal-loop\BOM.csv `
  -Netlist examples\day5-minimal-loop\Netlist.net `
  -Drc docs\run-logs\2026-12-05-124845-export-drc.json
```

报告输出到 `reports\health-report-<yyyy-MM-dd-HHmmss>.md`（人读）和同名 `.json`
（机读）。控制台同时打印分级摘要。退出码：`0` 全过、`1` 仅有警告、`2` 存在严重问题
（便于 CI 判失败）。

首批规则（Day11）：

| 规则 | 检查内容 | 默认级别 |
| --- | --- | --- |
| R001 | 位号重复（BOM 内）、未标注占位符 `R?/C?`、BOM 与网表位号不一致 | 严重/警告 |
| R002 | BOM 缺封装、缺立创/厂商料号、缺数值描述；**同一位号 BOM↔网表封装/立创料号/厂商料号/数值不一致**（Day12 补强） | 警告/提示 |
| R003 | DRC `CHECKFLOATPIN` 悬空引脚、网表中整元件未接入网络 | 警告/提示 |

> **R002 跨文件比对口径（Day12 补强）**：只在 BOM 与网表都存在、且网表解析出元件时执行；
> 按位号把 BOM 行展开后与网表元件逐一匹配。封装比对做归一化（去空白/大小写，`R0603` 与 `0603`
> 视为同一种贴片封装），立创料号/厂商料号/数值仅在「两边都有值且不一致」时报告，任一侧为空则跳过
> （缺字段由上面的行内缺失规则负责，避免误报）；位号差集（BOM 有网表无 / 反之）仍归 R001。
> 数值不一致默认只给「提示」（单位写法差异可能误报），封装与料号不一致给「警告」。

> 说明：体检器是面向学生/新手的「中文解读 + 跨文件一致性」层，不替代 EDA 自带
> DRC/ERC，也不做板厂工艺级 DFM。证据文件更新后重跑即可刷新报告。
> 网表按 GBK 编码读取（真机 `Netlist.net` 为 ANSI/GBK），BOM 按 UTF-8/自动探测。
>
> **Protel2 网表兼容三种情况**：嘉立创专业版真机导出的是 `[ ]` 元件属性段
> （`DESIGNATOR` 等标签独占一行、值在下一行，可能没有 `( )` 网络连接块）；官方文档
> 示例是 `( 网络名 位号-引脚 ... )` 连接块；真机在导线连接后还会出现「`[ ]` 元件段 +
> `( )` 连接块共存」的形态（Day12 实测）。三种情况都能解析：`[ ]` 段提供元件与封装/
> 料号，`( )` 块提供引脚连通关系，二者共存时互不覆盖。若原理图尚未连线，报告显示
> 「网表元件 N 个、网络 0 个」属正常（连通性以 DRC 悬空引脚为准）；只有「元件 0 个且
> 网络 0 个」才提示疑似格式不符。BOM 全为 `R?/C?` 占位而网表已有正式位号时，脚本
> 会跳过位号差集并给一条提示，避免两份文件导出时点不一致造成误报。

### 8.1 Day12 真实缺陷工程对照（修复前 → 修复后）

用同一个真实 EDA 工程（R1/R2/C1 三个 0603 元件）造缺陷并闭环验证，证据归档在
`examples/day12-defect/`（修复前）与 `examples/day12-fixed/`（修复后）：

| 阶段 | 工程状态 | DRC | 体检摘要 |
| --- | --- | --- | --- |
| `day12-defect` | 三元件未连线，6 个引脚悬空 | 1 条 `CHECKFLOATPIN` warning | 严重 0 / 警告 1 / 提示 0（R003 抓出悬空） |
| `day12-fixed` | 导线环把每个元件两引脚短接 | 0 违规 | 严重 0 / 警告 0 / 提示 0 / 合计 0 |

复现命令（在仓库根目录）：

```powershell
.\scripts\Invoke-HealthCheck.ps1 -InputDir examples\day12-defect
.\scripts\Invoke-HealthCheck.ps1 -InputDir examples\day12-fixed
```

> 该对照还抓出并修复了体检器自身一个解析 bug：早期版本在读到 `[ ]` 元件段后会跳过
> `( )` 连接块，导致共存形态下误报「整元件未接入网络」。修复后连接块无条件解析，
> `tests/verify_logic.py` 新增共存样例回归（见 `tests/`）。

### 8.2 修复前后报告对比（Compare-Reports.ps1，Day12 补强）

修复工程后，用 `Compare-Reports.ps1` 把「修复前」和「修复后」两份体检 JSON 做差量对比，
自动列出**已消失（修复见效）/ 新增（修复引入或新暴露）/ 仍存在**三类问题，并输出摘要计数变化，
同时在 `reports\` 写一份中文 Markdown 对比报告。

```powershell
.\scripts\Compare-Reports.ps1 `
  -Before reports\health-report-2026-12-05-182658.json `
  -After  reports\health-report-2026-12-06-113205.json
```

Day12 真机对照预期：修复前 `0/1/0/1`（1 条 R003 悬空）→ 修复后 `0/0/0/0`，
对比结果为「已消失 1 条（R003 悬空引脚）、新增 0 条、仍存在 0 条」，结论「修复闭环达成」。

参数与退出码：

| 参数 | 说明 |
| --- | --- |
| `-Before` | 修复前报告 JSON（必填） |
| `-After` | 修复后报告 JSON（必填） |
| `-OutDir` | Markdown 对比报告输出目录，默认 `reports\` |
| `-NoWrite` | 只在控制台输出，不写 Markdown |

| 退出码 | 含义 |
| --- | --- |
| `0` | 修复后无新增问题（全部消失，或仍有旧问题但无回归） |
| `1` | 修复后出现新增问题（回归，需先排查修复动作） |
| `2` | 参数/文件错误或 JSON 无法解析 |

> 对比指纹为「规则|级别|标题|定位」，定位（位号/引脚）在修复前后保持一致即视为同一条问题；
> 若修复动作改变了定位文本（例如重新标注位号），该问题会被算作「旧的消失 + 新的出现」，
> 属正常现象，人工核对即可。

## 一键回归：test-fixtures 三案例（Day13）

赛事要求「≥3 个可运行测试案例」。`test-fixtures/` 下内置 3 个故意制造缺陷的最小工程，
每个案例含 `BOM.csv` / `Netlist.net` / `drc.json` 三件套与 `expected.json` 预期断言；
`tests/Run-Tests.ps1` 一键对每个案例调用体检器并比对结果，纯 PowerShell 5.1 零依赖，
不需要打开嘉立创 EDA、不需要 Python/Node。

### 运行命令（仓库根目录）

```powershell
# 先在当前窗口放行脚本（只影响本窗口，关闭即失效）
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# 跑全部 3 个案例（推荐）
.\tests\Run-Tests.ps1

# 只跑某个案例（目录名）
.\tests\Run-Tests.ps1 -Case case-a-floating-net

# 跑完删除每个案例的临时报告目录 .run（默认保留，便于人工查看报告）
.\tests\Run-Tests.ps1 -Clean
```

脚本会为每个案例在 `test-fixtures\<案例>\.run\` 生成 `health-report-*.md/.json` 与 `console.log`，
随后读取最新 JSON，比对：① 体检器退出码；② `summary` 的严重/警告/提示/合计；
③ `mustContain` 必须命中的规则/级别/定位/标题；④ `forbid` 不得出现的规则（可限定标题）。
全部 PASS 退出码 `0`，任一 FAIL 退出码 `1`，参数/环境错误退出码 `2`。

### 三个案例与预期结果

| 案例目录 | 故意缺陷 | 预期摘要（严/警/提/合） | 退出码 | 关键命中 |
| --- | --- | --- | --- | --- |
| `case-a-floating-net` | 三元件 BOM/网表齐全但引脚未连接，DRC `CHECKFLOATPIN` 报 6 个悬空引脚（真机 day12-defect 等价夹具） | 0 / 1 / 0 / 1 | 1 | R003 警告「DRC 报告悬空引脚」，定位含 `R1.1`、`C1.2`；不得出现 R001/R002 |
| `case-b-duplicate-designator` | BOM 中 R1 重复两行、`C?` 未标注、R3 仅 BOM 有；网表有 C1/R2 但 BOM 无；DRC 干净 | 1 / 4 / 0 / 5 | 2 | R001 严重「重复位号 R1」；R001 警告「未标注 C?」「BOM 有网表无 R3」「网表有 BOM 无 C1/R2」；不得出现 R002/R003 |
| `case-c-bom-missing-fields` | R2 行缺封装、缺立创/厂商料号、缺数值；网表 R2 字段齐全且已接入网络、DRC 干净 | 0 / 2 / 1 / 3 | 1 | R002 警告「缺封装」「缺料号」、R002 提示「缺数值」（均定位 R2）；不得出现 R001/R003 与跨文件「不一致」 |

> 说明：案例 A 的三件套按 Day12 真机 `examples/day12-defect`（修复前 `0/1/0/1`、R003 六引脚）
> 的结构与字段合成，保证在任何机器上可复现；真机原始证据仍保留在 `examples/day12-defect/`
> 与 `reports/` 的历史报告中。案例 B/C 为针对性构造的最小缺陷夹具。

### 如何新增一个案例

1. 复制一个案例目录为 `test-fixtures/case-d-xxx/`，放入 `BOM.csv`、`Netlist.net`、`drc.json`；
2. 编写 `expected.json`：`input` 指向三件套文件名，`expectedSummary` 写期望计数，
   `expectedExitCode` 写期望退出码，`mustContain` / `forbid` 写断言（`rule` 必填，
   `level` / `locationContains` / `titleContains` 可选，子串匹配、大小写不敏感）；
3. 运行 `.\tests\Run-Tests.ps1 -Case case-d-xxx`，PASS 后再跑全量回归。

## 常见问题

- **`找不到 lceda-pro 命令`**：CLI 不在 PATH。重开 PowerShell；仍不行则重启电脑或在 EDA 安装目录确认 `lceda-pro.exe` 存在。
- **`当前没有任何 EDA 会话`**：EDA 客户端没开，或没有打开任何窗口。先打开 EDA 再运行。
- **`session list 返回 ok=false`**：把完整报错截图发来，先跑 `lceda-pro doctor` 看连接状态。
- **重启 EDA 后 sessionId 变了**：正常现象，脚本每次自动重新获取，不要硬编码旧 ID。
- **`无法加载脚本，因为在此系统上禁止运行脚本`**：PowerShell 执行策略限制。在**当前窗口**临时放行（只影响本窗口，关闭即失效）：

  ```powershell
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
  ```

  然后重新运行脚本。
