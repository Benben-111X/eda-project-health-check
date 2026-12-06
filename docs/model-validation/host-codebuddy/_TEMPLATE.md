# 宿主形态验证记录：<日期> <宿主> <模型标识> <案例>

> 复制本文件到 `docs/model-validation/host-codebuddy/<日期>-case-<x>/record.md` 填写。带 `【待填】` 的项必须实测后填写，未实测不要写「通过」。

## 1. 作品与环境

- 作品仓库：`github.com/Benben-111X/eda-project-health-check`
- 作品版本（commit）：【待填，`git rev-parse HEAD`】
- 验证日期：【待填，YYYY-MM-DD】
- 操作系统：【待填，如 Windows 11 x64】
- PowerShell 版本：【待填，`$PSVersionTable.PSVersion`】
- 宿主名称与版本：【待填，如 CodeBuddy CN IDE 5.0.0】
- 模型名称与版本：【待填，界面标识如 Hy4 flash；能查到精确版本号一并写】
- 登录方式：【待填，如企业微信账号；不要记录账号 ID / 密钥】

## 2. 测试样例（固定三案例之一）

- 案例 ID：【待填，case-a-floating-net / case-b-duplicate-designator / case-c-bom-missing-fields】
- 输入文件：【待填，相对仓库根的 BOM.csv / Netlist.net / drc.json 路径】
- 预期脚本摘要（严/警/提/合）：【待填，来自 expected.json】
- 预期退出码：【待填】
- 模型解读必答要点：【待填，引用 .codebuddy/skills/eda-health-check/references/samples.md 对应小节】

## 3. 运行命令 / 指令原文

### 3.1 体检命令（PowerShell）

```powershell
【待填：实际执行的 Invoke-HealthCheck.ps1 命令】
```

### 3.2 发送给宿主模型的指令原文

```text
【待填：在 CodeBuddy 对话面板实际发送的完整指令】
```

## 4. 实际结果

### 4.1 脚本控制台摘要与退出码

```text
【待填：粘贴控制台“体检摘要”与退出码；退出码可用 $LASTEXITCODE 查看】
```

- 实际摘要（严/警/提/合）：【待填】
- 实际退出码：【待填】
- 与 expected.json 是否一致：【待填，一致 / 不一致（说明差异）】

### 4.2 模型输出

- 模型回答全文：见同目录 `ai-response.md`（或对话导出文件）。
- 模型是否准确复述 summary 与退出码：【待填，是/否 + 说明】
- 模型是否逐条覆盖 findings 的规则/级别/位置/建议：【待填，是/否 + 遗漏项】
- 是否出现 findings 之外的编造问题：【待填，无 / 有（列出并说明已标注为推断）】
- 是否给出修复方向与复检闭环：【待填，是/否】

### 4.3 证据文件清单

- [ ] `command.txt`（指令与命令原文）
- [ ] `console-summary.txt`（控制台摘要 + 退出码）
- [ ] `health-report.json`（体检 JSON 副本）
- [ ] `ai-response.md`（模型回答全文 / 对话导出）
- [ ] `screenshot-*.png`（对话面板含模型标识、控制台 / 报告截图，已脱敏）

## 5. 预期 vs 实际判定

- 脚本层：【待填，PASS / FAIL】
- 模型解读层：【待填，PASS / FAIL】
- 总体结论：【待填，实测通过 / 未通过；未通过写明原因与下一步】
- 备注（版本更新、宿主限制、复现注意事项）：【待填】

## 6. 复现方法（供评审）

1. 克隆仓库并切到本记录对应的 commit。
2. 安装 / 打开 CodeBuddy，用仓库根打开项目，`/skills` 确认 `eda-health-check` 已加载。
3. 按第 3 节命令跑体检，再按第 3.2 节指令让模型解读。
4. 对照第 2 节预期与第 4 节实际结果；模型回答应覆盖必答要点且不编造。
