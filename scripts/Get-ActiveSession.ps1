<#
.SYNOPSIS
    列出嘉立创 EDA（JLCEDA Pro）当前所有会话，并可选返回一个可用会话 ID。

.DESCRIPTION
    调用 `lceda-pro session list`，解析统一 JSON 信封。
    - 不带参数：打印全部会话（表格），并在最后打印选中的会话 ID。
    - 带 -SessionId：校验该会话是否存在且 alive，存在则原样返回。
    - 带 -AsJson：只输出选中会话的 sessionId（纯字符串），方便被其他脚本捕获。

    选择规则（自动模式）：
      1. 优先 origin = user（你在 EDA 窗口里手动打开的会话）；
      2. 其次 origin = cli（脚本/命令行 open 出来的会话）；
      3. 只选 status = alive；
      4. 同优先级取列表中第一个。

.EXAMPLE
    # 查看所有会话
    .\scripts\Get-ActiveSession.ps1

.EXAMPLE
    # 只拿到一个可用 sessionId（供其他脚本 $sid = ... 捕获）
    $sid = .\scripts\Get-ActiveSession.ps1 -AsJson

.EXAMPLE
    # 显式指定会话（不自动挑选）
    .\scripts\Get-ActiveSession.ps1 -SessionId 72e5fbd1-b000-4201-8949-53ed4a52137e
#>

[CmdletBinding()]
param(
    [string]$SessionId,
    [switch]$AsJson
)

$ErrorActionPreference = 'Stop'

# 1. 确认 CLI 可执行文件在 PATH 中
$cli = Get-Command lceda-pro -ErrorAction SilentlyContinue
if (-not $cli) {
    Write-Error "找不到 lceda-pro 命令。请确认嘉立创 EDA 专业版已安装，且安装目录已加入 PATH（安装后重开 PowerShell 再试）。"
    exit 1
}

# 2. 调用 session list，拿到原始 JSON 文本
$raw = & lceda-pro session list 2>&1 | Out-String
if ([string]::IsNullOrWhiteSpace($raw)) {
    Write-Error "lceda-pro session list 没有返回任何内容，请确认 EDA 客户端已启动。"
    exit 1
}

# 3. 解析 JSON（CLI 输出是统一信封 { ok, value, logs, durationMs }）
try {
    $envelope = $raw | ConvertFrom-Json
} catch {
    Write-Error "无法解析 lceda-pro 返回的 JSON。原始输出如下：`n$raw"
    exit 1
}

if (-not $envelope.ok) {
    Write-Error "session list 返回 ok=false。错误信息：$($envelope.error | ConvertTo-Json -Compress)"
    exit 1
}

$sessions = @($envelope.value)
if ($sessions.Count -eq 0) {
    Write-Error "当前没有任何 EDA 会话。请先打开嘉立创 EDA 专业版（打开一个工程或空白编辑器），再运行本脚本。"
    exit 1
}

# 4. 显式指定 SessionId 的情况：校验存在且 alive
if ($SessionId) {
    $target = $sessions | Where-Object { $_.sessionId -eq $SessionId } | Select-Object -First 1
    if (-not $target) {
        Write-Error "在会话列表中找不到 $SessionId 。请用不带参数的方式运行本脚本，查看当前真实 sessionId（重启 EDA 后 ID 会变）。"
        exit 1
    }
    if ($target.status -ne 'alive') {
        Write-Error "会话 $SessionId 当前状态为 $($target.status)，不是 alive，无法使用。"
        exit 1
    }
    if ($AsJson) {
        Write-Output $target.sessionId
    } else {
        $target | Format-List sessionId, status, origin, renderId, path, title
        Write-Host "选中会话：$($target.sessionId)" -ForegroundColor Green
    }
    exit 0
}

# 5. 自动挑选：alive 优先，origin=user 优先
$alive = @($sessions | Where-Object { $_.status -eq 'alive' })
if ($alive.Count -eq 0) {
    Write-Error "存在 $($sessions.Count) 个会话，但没有一个是 alive。请在 EDA 里重新打开工程后再试。"
    exit 1
}

$picked = $alive | Where-Object { $_.origin -eq 'user' } | Select-Object -First 1
if (-not $picked) {
    $picked = $alive | Select-Object -First 1
}

# 6. 输出
if (-not $AsJson) {
    Write-Host "===== 当前 EDA 会话列表（共 $($sessions.Count) 个）=====" -ForegroundColor Cyan
    $sessions | Format-Table sessionId, status, origin, renderId, title -AutoSize
    Write-Host "自动选中：$($picked.sessionId)  [$($picked.origin)/$($picked.status)]" -ForegroundColor Green
    Write-Host "标题：$($picked.title)"
    if ($picked.path) { Write-Host "工程路径：$($picked.path)" }
} else {
    # 纯字符串输出，便于 $sid = .\Get-ActiveSession.ps1 -AsJson 捕获
    Write-Output $picked.sessionId
}

exit 0
