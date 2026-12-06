# 形态 A：云端 API 独立模块（可选增强，非 AC-08 必选）

本形态在仓库内新增一个纯 PowerShell 5.1 脚本 `scripts/Invoke-AiDiagnosis.ps1`，读取体检器产出的 JSON 报告，调用 OpenAI 兼容的大模型 Chat Completions 接口，输出结构化中文诊断 Markdown。它的价值是：命令行一键复现、模型名称与版本由接口返回、不依赖 GUI 登录态，便于人工复核与多厂商兼容性加分。

> 结论先行：AC-08 接受 Agent 宿主（形态 B）接入，**不做本形态不影响完赛与 AC-08 达标**；本形态是「可复现性增强 + 多厂商加分」，建议在形态 B 跑通、演示视频录制后，按精力与预算决定是否实施。

## 1. 候选厂商（均为 OpenAI 兼容，国内可直连，以官网当前政策为准）

| 厂商 | 控制台 | 接口 Base URL（OpenAI 兼容） | 备注 |
| --- | --- | --- | --- |
| DeepSeek | https://platform.deepseek.com | `https://api.deepseek.com`（或 `/v1`） | 国内直连、单价低，测试几元内；模型别名以控制台/接口返回为准（如 `deepseek-chat`） |
| 智谱 GLM | https://open.bigmodel.cn | `https://open.bigmodel.cn/api/paas/v4` | 新用户可能有体验额度；模型如 `glm-4-flash` |
| 阿里通义千问 | https://dashscope.console.aliyun.com | `https://dashscope.aliyuncs.com/compatible-mode/v1` | 兼容模式；模型如 `qwen-plus` / `qwen-turbo` |
| 月之暗面 Kimi | https://platform.moonshot.cn | `https://api.moonshot.cn/v1` | 兼容；模型如 `moonshot-v1-8k` |

> 注册、实名认证、充值 / 领取额度、生成 API Key 均由作者本人在厂商官网完成；本仓库不代注册、不代充值。免费额度与价格随时间变化，以注册页与控制台为准。

## 2. 安全要求（强制）

- API Key 只从环境变量读取，例如 `$env:EDA_AI_API_KEY`；脚本参数 `-ApiKey` 仅用于临时调试，不要把 Key 写进脚本、README、日志、截图或 Git。
- 建议在仓库根放 `.env`（已被 `.gitignore` 忽略）由脚本可选读取，但更推荐直接在当前 PowerShell 窗口 `$env:EDA_AI_API_KEY = 'sk-...'`（关闭窗口即失效）。
- 存档记录与截图中的 Key 一律脱敏为 `sk-****`；`docs/model-validation/api/**/secrets/` 与 `reports/` 不入库。
- 不要在公开仓库提交任何真实 Key；若误提交，立即在厂商控制台吊销并重新生成。

## 3. 计划中的脚本契约（实现时遵循）

`scripts/Invoke-AiDiagnosis.ps1`（纯 PS5.1，零第三方模块，用 `Invoke-RestMethod`）：

- 参数：
  - `-ReportJson <path>`：体检器产出的 `health-report-*.json`（必填）。
  - `-Provider <string>`：厂商预设（`deepseek` / `zhipu` / `qwen` / `moonshot` / `custom`），决定默认 Base URL 与模型别名。
  - `-Model <string>`：模型名称 / 版本（必填，如 `deepseek-chat`）。
  - `-ApiKey <string>`：可选；缺省读 `$env:EDA_AI_API_KEY`。
  - `-BaseUrl <string>`：可选，覆盖默认兼容端点。
  - `-OutDir <path>`：默认 `reports/ai-diagnosis`，输出 `<报告名>-ai.md` 与原始响应 JSON。
  - `-TimeoutSec <int>`：默认 60。
- 输入：读取 `ReportJson` 的 `summary` 与 `findings`（只传必要字段，避免把无关大字段发给模型），构造系统提示词（角色：嘉立创 EDA 新手体检解读助手；约束：只依据 findings、不编造、按固定五段结构输出、给复检闭环）。
- 输出：
  - `*-ai.md`：模型中文诊断（结构与 `.codebuddy/skills/eda-health-check/SKILL.md` 第 2 节一致）。
  - `*-ai-response.json`：接口原始响应（含 `model` 实际返回版本、`usage`、`created`），作为模型版本与调用证据。
  - 控制台打印模型实际 `model`、token 用量、输出文件路径；调用失败打印 HTTP 状态与错误体并以非 0 退出码退出。
- 退出码：成功 `0`；参数 / Key / 网络 / 接口错误 `2`（与体检器退出码语义区分，避免混淆）。
- PS5.1 兼容：含中文的 `.ps1` 必须 UTF-8 带 BOM；`Invoke-RestMethod` 处理 JSON 用 `-ContentType 'application/json; charset=utf-8'`，请求体用 `ConvertTo-Json -Depth 10` 并按 UTF-8 字节发送（PS5.1 默认 body 编码可能不是 UTF-8，需 `[System.Text.Encoding]::UTF8.GetBytes($json)` 后传给 `-Body`）。

## 4. 固定样例与运行命令（实现后填写实测）

对三个固定案例先跑体检器产出 JSON（命令见 `docs/model-validation/README.md` 第 4.1 节），再对每个 JSON 调用模型：

```powershell
# 示例（DeepSeek，Key 从环境变量读取；具体参数以实现后的脚本为准）
$env:EDA_AI_API_KEY = 'sk-你的Key'
.\scripts\Invoke-AiDiagnosis.ps1 `
  -ReportJson .\reports\ai-demo-case-a\health-report-*.json `
  -Provider deepseek -Model deepseek-chat `
  -OutDir .\reports\ai-diagnosis-case-a
```

- 同一作品版本（固定 commit）、同一组 case-a/b/c 样例验证；每家厂商分别建记录文件夹。
- 预期：脚本退出码 `0`，生成 `*-ai.md`，模型准确复述 `summary`/退出码、覆盖 findings、不编造；接口响应 `model` 字段记录实际版本。
- 每家厂商的六要素（模型名版本 / 样例 / 预期 / 命令 / 实际结果 / 结论）按 [`_TEMPLATE.md`](_TEMPLATE.md) 存档。

## 5. 多厂商兼容性加分

官网：「鼓励适配全球主流模型厂商，挑战兼容十余家；实测通过的厂商越多，获得的兼容性加分越多。」

- 只统计**实测通过**的厂商，同一家只计一次；未成功调用的不要写入进度表。
- 建议顺序：DeepSeek（便宜直连）→ 智谱 GLM（可能有免费额度）→ 通义 / Kimi；每家复用同一脚本的 `-Provider/-BaseUrl/-Model`，仅切换端点与模型。
- 每新增一家，在 `docs/model-validation/README.md` 第 6 节进度表追加一行，并在 `api/<日期>-<厂商>-<模型>/` 存证。

## 6. 待办（决定实施后再做）

- [ ] 选定厂商并完成注册 / 实名 / 额度 / Key（作者本人操作）。
- [ ] 实现 `scripts/Invoke-AiDiagnosis.ps1`（按第 3 节契约，PS5.1 + UTF-8 BOM）。
- [ ] 本机对 case-a/b/c 实测，保存 MD + 原始响应 JSON + 控制台日志。
- [ ] 按 `_TEMPLATE.md` 填记录，更新 README AC-08 与进度表，提交 push。
- [ ] （可选）追加第二、三家厂商冲兼容性加分。
