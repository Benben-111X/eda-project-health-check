# 固定测试样例与预期（AC-08 同一组样例）

> 本文件是 `SKILL.md` 的参考资料。AC-08 要求「同一作品版本、同一组测试样例」验证模型，因此宿主形态与云端 API 形态都使用这三个离线夹具，不要在验证中途更换样例。
> 脚本摘要 / 退出码以 `test-fixtures/<案例>/expected.json` 为最终准绳；下表为 2026-12-06 在 Windows PowerShell 5.1 实测口径。

## 样例总表

| 案例 ID | 缺陷设计 | 脚本摘要（严/警/提/合） | 退出码 | 主要规则 |
| --- | --- | --- | --- | --- |
| `case-a-floating-net` | 三元件 BOM/网表齐全但引脚未连接，DRC `CHECKFLOATPIN` 报 6 个悬空引脚 | `0/1/0/1` | 1 | R003 警告 |
| `case-b-duplicate-designator` | BOM 中 R1 重复两行、`C?` 未标注、R3 仅 BOM 有；网表有 C1/R2 但 BOM 无 | `1/4/0/5` | 2 | R001 严重 + 警告 |
| `case-c-bom-missing-fields` | R2 缺封装、缺立创/厂商料号、缺数值；网表齐全且已接入、DRC 干净 | `0/2/1/3` | 1 | R002 警告 + 提示 |

## 样例 A：case-a-floating-net（悬空引脚）

- 输入文件（相对仓库根）：
  - `test-fixtures/case-a-floating-net/BOM.csv`
  - `test-fixtures/case-a-floating-net/Netlist.net`
  - `test-fixtures/case-a-floating-net/drc.json`
- 运行命令：

```powershell
.\scripts\Invoke-HealthCheck.ps1 `
  -Bom  .\test-fixtures\case-a-floating-net\BOM.csv `
  -Netlist .\test-fixtures\case-a-floating-net\Netlist.net `
  -Drc  .\test-fixtures\case-a-floating-net\drc.json `
  -OutDir .\reports\ai-demo-case-a
```

- 预期：`summary = { severe:0, warning:1, tip:0, total:1 }`，退出码 `1`；命中 R003 警告，`location` 含 `R1.1`、`C1.2` 等悬空引脚（共 6 个引脚），标题含「悬空引脚」；不得出现 R001/R002。
- 模型解读必答要点：
  1. 这是 R003「DRC 报告悬空引脚（未连接）」，属警告级；
  2. 解释悬空引脚 = 引脚没有接入任何网络，可能导致功能缺失 / 浮空输入；
  3. 修复方向：在 EDA 中补实体导线或在引脚 / 短线上挂同名网络标签，使引脚接入正确网络，再重跑 DRC 与体检；
  4. 复检后预期摘要降到 `0/0/0/0`、退出码 `0`。

## 样例 B：case-b-duplicate-designator（重复位号，严重）

- 输入文件：`test-fixtures/case-b-duplicate-designator/` 下 `BOM.csv` / `Netlist.net` / `drc.json`。
- 运行命令：把样例 A 命令中的 `case-a-floating-net` 替换为 `case-b-duplicate-designator`，`-OutDir .\reports\ai-demo-case-b`。
- 预期：`summary = { severe:1, warning:4, tip:0, total:5 }`，退出码 `2`；R001 严重「BOM 中存在重复位号」（R1 出现多行），另有未标注 `R?`、BOM↔网表位号差集等警告。
- 模型解读必答要点：
  1. 最高优先级是 R001 严重重复位号 R1：同一位号对应多行物料会造成采购 / 贴片 / 网表错乱，必须先改；
  2. 其次说明未标注占位符 `R?/C?` 与 BOM、网表位号差集（一边有、另一边没有）的含义；
  3. 修复方向：在 BOM 中为每个元件分配唯一正式位号、删除重复行、补齐缺失元件或同步网表；
  4. 退出码 `2` 是「检出严重问题」的正常信号，不是脚本崩溃；修复后重跑，严重项应清零。

## 样例 C：case-c-bom-missing-fields（BOM 缺字段）

- 输入文件：`test-fixtures/case-c-bom-missing-fields/` 下三件套。
- 运行命令：替换为 `case-c-bom-missing-fields`，`-OutDir .\reports\ai-demo-case-c`。
- 预期：`summary = { severe:0, warning:2, tip:1, total:3 }`，退出码 `1`；R002 警告「缺少封装（Footprint）」「缺少立创料号 / 厂商料号」，R002 提示「缺少数值 / 型号（Value/Comment）」。
- 模型解读必答要点：
  1. 缺封装会导致无法匹配 PCB 封装 / 贴片，缺料号会影响采购与来料一致性；
  2. 缺数值 / 型号是提示级，影响识别与替代料选择；
  3. 修复方向：在 BOM 补全 Footprint、立创料号（LCSC）/ 厂商料号（MPN）与 Value，注意厂商名只放 Manufacturer 列，不要误填进 MPN 列；
  4. 复检后警告 / 提示应下降，退出码回到 `0`（若仅剩可接受提示需在记录中说明）。

## 模型判定标准（存档时勾选）

- [ ] 准确复述脚本 `summary` 与退出码（与 `expected.json` 一致）。
- [ ] 逐条覆盖 `findings` 中的规则、级别、位置、`suggestion`，未遗漏严重项。
- [ ] 没有编造 `findings` 之外的问题；推断内容明确标注为「人工复核方向」。
- [ ] 给出可执行的修复方向与「修复后重跑同一命令」的复检闭环。
- [ ] 记录了宿主 / 模型名称版本、样例、命令、时间与实际输出（见 `docs/model-validation/host-codebuddy/` 模板）。
