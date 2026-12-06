# AC-08 模型接入与可复现运行记录

> 对应赛事要求（AI Agent 赛道硬性项 AC-08）：**接入至少一家大模型厂商并保留可复现运行记录**。
> 官网原文要点：AI Agent 赛道须接入模型；支持通过云端 API、Agent 宿主或本地模型接入；使用模型的作品须提供可复现的运行记录，至少验证一家厂商；每家通过验证的厂商均须注明模型名称及版本，并附测试样例、预期结果及运行命令；同一作品版本和同一组测试样例验证不同厂商，只统计实测通过的厂商，同一家厂商只计一次；鼓励适配全球主流模型厂商，实测通过越多兼容性加分越多。

本目录把「模型接入」拆成两条互补形态，共用同一组固定样例（`test-fixtures/case-a/b/c`）与同一份体检 JSON，避免重复造轮子。

## 1. 两条接入形态

| 形态 | 目录 | 接入方式 | 是否需要 API Key | 可复现强度 | 状态 |
| --- | --- | --- | --- | --- | --- |
| **B：Agent 宿主（CodeBuddy / WorkBuddy）** | [`host-codebuddy/`](host-codebuddy/) | 把体检器封装为 `.codebuddy/skills/eda-health-check/` 技能，由宿主内模型调用脚本并解读报告 | 否（使用已登录宿主账号） | 中：依赖宿主 GUI / 登录 / 模型版本，靠对话导出 + 截图 + 报告存档 | ✅ 已实测：CodeBuddy CN + Hy4 flash（腾讯混元 Hy），case-a/b/c 脚本层与模型解读层均 PASS（2026-12-07，见 `host-codebuddy/2026-12-07-case-*/record.md`） |
| **A：云端 API 独立模块** | [`api/`](api/) | 纯 PowerShell 调用 OpenAI 兼容接口，读体检 JSON 输出中文诊断 MD | 是（厂商 API Key，仅从环境变量读取） | 高：命令行一键复现，模型名 / 版本 / 样例 / 命令 / 实际输出全部入库 | 待选定厂商、注册拿 Key 后实现并实测 |

> 推荐推进顺序（C 组合）：先完成 B 零成本拿到「Agent 驱动体检」的完整闭环与演示素材；再补 A 的云端 API 模块作为命令行可复现硬证据；后续可用同一组样例追加第二、三家厂商冲兼容性加分。

## 2. 固定测试样例（同一作品版本、同一组样例）

三个离线夹具无需 EDA、无需联网，位于 `test-fixtures/`，预期以各自 `expected.json` 为准：

| 样例 | 摘要（严/警/提/合） | 退出码 | 验证的模型能力 |
| --- | --- | --- | --- |
| `case-a-floating-net` | 0/1/0/1 | 1 | 准确解读 R003 悬空引脚并给修复方向 |
| `case-b-duplicate-designator` | 1/4/0/5 | 2 | 优先识别 R001 严重重复位号，区分严重/警告 |
| `case-c-bom-missing-fields` | 0/2/1/3 | 1 | 解读 R002 缺封装/料号/数值并给补全建议 |

模型解读的「通过」判定：准确复述脚本 `summary` 与退出码、逐条覆盖 `findings` 的规则/级别/位置/建议、不编造脚本未检出的问题、给出复检闭环。不要求模型输出逐字一致。

## 3. 每家厂商 / 每个宿主必须记录的六要素

每验证一家（或一个宿主模型），在对应子目录新建 `<日期>-<厂商或宿主>-<模型>/` 文件夹，至少包含：

1. **模型名称及版本**：如 `deepseek-chat`（DeepSeek 当前模型别名，实际以厂商控制台/接口返回 `model` 字段为准）、`glm-4-flash` 等；宿主形态记录 IDE 版本 + 界面模型标识（如 CodeBuddy `Hy4 flash`），能查到精确底层版本号一并记录。
2. **测试样例**：使用第 2 节固定三案例，写明案例 ID 与输入文件。
3. **预期结果**：脚本摘要 / 退出码（来自 `expected.json`）+ 模型解读必答要点（见 `.codebuddy/skills/eda-health-check/references/samples.md`）。
4. **运行命令**：实际执行的体检命令 + 模型调用命令（API 形态）或宿主内发送的指令原文（宿主形态）。
5. **实际结果**：脚本控制台摘要、生成的 JSON/MD 报告、模型输出全文（或对话导出）、截图。
6. **结论与时间**：是否实测通过（PASS/FAIL）、验证日期、作品 Git commit 哈希（`git rev-parse HEAD`）、操作者环境（Windows 版本 / PS 版本）。

可直接复制 [`host-codebuddy/_TEMPLATE.md`](host-codebuddy/_TEMPLATE.md) 与 [`api/_TEMPLATE.md`](api/_TEMPLATE.md) 填写。

## 4. 复现步骤总览

### 4.1 先跑确定性体检（两种形态共用）

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# 一键回归三案例（确认体检器本身正常，应 3/3 PASS）
.\tests\Run-Tests.ps1

# 或对单个案例产出 JSON/MD 报告（以 case-a 为例）
.\scripts\Invoke-HealthCheck.ps1 `
  -Bom  .\test-fixtures\case-a-floating-net\BOM.csv `
  -Netlist .\test-fixtures\case-a-floating-net\Netlist.net `
  -Drc  .\test-fixtures\case-a-floating-net\drc.json `
  -OutDir .\reports\ai-demo-case-a
```

### 4.2 宿主形态（B）

见 [`host-codebuddy/README.md`](host-codebuddy/README.md)：安装技能到 CodeBuddy、`/skills` 确认、发送固定指令、导出对话与截图、按模板存档。

### 4.3 云端 API 形态（A）

见 [`api/README.md`](api/README.md)：选厂商、注册拿 Key、设置环境变量、运行 `scripts/Invoke-AiDiagnosis.ps1`（待实现）、按模板存档。

## 5. 合规与安全

- **API Key 严禁入库**：只从环境变量（如 `EDA_AI_API_KEY`）读取；`.gitignore` 已忽略 `.env`、`reports/`、`docs/model-validation/**/secrets/` 等；存档记录中 Key 一律脱敏为 `sk-****`。
- **真实可复现**：只记录实测通过的厂商 / 宿主；未实际调用成功的不要写进「已验证厂商」清单。同一作品版本、同一组样例验证多家时，分别建记录文件夹。
- **不夸大能力**：模型只做解读与建议，确定性检查以脚本 JSON 为准；不声称模型自动改板或替代 EDA 官方 DRC/ERC。
- **话题与提交**：AC-08 记录随仓库公开（脱敏后），演示视频中展示真实输入与可核验结果；README 与视频简介保留统一话题 `#嘉立创EDA AI生态热身赛`。

## 6. 验证进度表（随实测更新）

| 形态 | 厂商 / 宿主 | 模型名称与版本 | 样例 | 实测日期 | 结果 | 记录目录 |
| --- | --- | --- | --- | --- | --- | --- |
| B 宿主 | CodeBuddy CN（图形对话面板） | 界面标识 `Hy4 flash`（限免，倍率 0.00x）；模型自报 Tencent Hunyuan Hy，底层精确版本宿主未暴露 | case-a/b/c | 2026-12-07 | ✅ 实测通过（脚本层 + 模型解读层双 PASS，三案例 0/1/0/1、1/4/0/5、0/2/1/3 与退出码 1/2/1 均一致） | [`host-codebuddy/2026-12-07-case-a/`](host-codebuddy/2026-12-07-case-a/)、[`case-b/`](host-codebuddy/2026-12-07-case-b/)、[`case-c/`](host-codebuddy/2026-12-07-case-c/) |
| A API | （待选，如 DeepSeek） | 待填 | case-a/b/c | 待填 | ⬜ 待实测（可选增强，不影响 B 形态达标） | `api/` |
| A API | （可选第二家，如智谱 GLM） | 待填 | case-a/b/c | 待填 | ⬜ 待实测 | `api/` |

> 说明：B 形态已满足 AC-08「至少验证一家厂商 / 宿主并保留可复现运行记录」。CodeBuddy 模型选择器另内置 Deepseek-V4.1-Flash、GLM-5.4 等模型，后续可用同一作品 commit、同一组 case-a/b/c 样例切换模型复跑，分别新建记录目录，作为「同一作品版本、同一组样例验证不同厂商」的兼容性加分；是否消耗额度 / 需订阅以宿主界面为准。
