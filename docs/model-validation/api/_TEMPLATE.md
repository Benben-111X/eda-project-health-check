# 云端 API 形态验证记录：<日期> <厂商> <模型> <案例>

> 复制本文件到 `docs/model-validation/api/<日期>-<厂商>-<模型>/record.md` 填写。仅记录实测调用成功的厂商；Key 一律脱敏。

## 1. 作品与环境

- 作品仓库：`github.com/Benben-111X/eda-project-health-check`
- 作品版本（commit）：【待填，`git rev-parse HEAD`】
- 验证日期：【待填】
- 操作系统 / PowerShell：【待填，如 Windows 11 / PS 5.1】
- 厂商：【待填，如 DeepSeek / 智谱 GLM / 通义 / Kimi】
- 模型名称与版本：【待填，请求参数 model 与响应体 `model` 字段都记录；如 `deepseek-chat`（响应实际版本以返回为准）】
- 接口 Base URL：【待填，如 `https://api.deepseek.com`】
- API Key：`sk-****`（脱敏，仅记录是否从环境变量 `EDA_AI_API_KEY` 读取，不写真实值）

## 2. 测试样例（固定三案例之一）

- 案例 ID：【待填】
- 体检报告 JSON：【待填，`reports/ai-demo-case-x/health-report-*.json`】
- 预期脚本摘要 / 退出码：【待填，来自 expected.json】
- 模型解读必答要点：【待填，引用 `.codebuddy/skills/eda-health-check/references/samples.md`】

## 3. 运行命令

### 3.1 体检命令（生成报告 JSON）

```powershell
【待填】
```

### 3.2 模型调用命令

```powershell
# Key 从环境变量读取，不要把真实 Key 写进命令历史之外的任何文件
$env:EDA_AI_API_KEY = 'sk-****'
.\scripts\Invoke-AiDiagnosis.ps1 -ReportJson <报告.json> -Provider <厂商> -Model <模型> -OutDir <输出目录>
```

## 4. 实际结果

- 接口 HTTP 状态 / 错误体（若失败）：【待填】
- 响应 `model` 实际版本：【待填】
- `usage`（prompt/completion/total tokens）：【待填】
- 脚本退出码：【待填，成功 0 / 失败 2】
- 生成的诊断 MD：见同目录 `ai-diagnosis.md`（复制自脚本输出）。
- 原始响应 JSON：见同目录 `ai-response.json`（复制自脚本输出，已确认无 Key）。
- 模型解读质量判定：
  - 准确复述 summary 与退出码：【待填，是/否】
  - 逐条覆盖 findings 规则/级别/位置/建议：【待填，是/否 + 遗漏】
  - 无编造问题、推断已标注：【待填，是/否】
  - 给出修复方向与复检闭环：【待填，是/否】

## 5. 预期 vs 实际判定

- 脚本体检层：【待填，PASS/FAIL】
- 模型调用与解读层：【待填，PASS/FAIL】
- 总体结论：【待填，实测通过 / 未通过；未通过写明原因】
- 备注（价格、额度、限流、兼容性、与其他厂商差异）：【待填】

## 6. 复现方法（供评审）

1. 克隆仓库并切到本记录对应 commit；按 `api/README.md` 注册厂商、设置 `$env:EDA_AI_API_KEY`。
2. 先跑第 3.1 节体检命令生成 JSON，再跑第 3.2 节模型调用命令。
3. 对照第 2 节预期与第 4 节实际结果；检查 `ai-diagnosis.md` 与 `ai-response.json`。
4. 同一作品版本、同一组 case-a/b/c 样例；若验证多家，每家单独建文件夹。
