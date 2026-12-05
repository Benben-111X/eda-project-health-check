<#
.SYNOPSIS
    自动取活跃 EDA 会话，调用嘉立创 EDA CLI 对当前原理图截图（sch.png），并存档 run-log、复制到仓库 examples。

.DESCRIPTION
    流程：
      1. 若未传 -SessionId，自动调用同目录 Get-ActiveSession.ps1 -AsJson 取一个 alive 会话；
      2. 通过 `lceda-pro invoke --ext-uuid eda` 在 EDA 内执行 Day5 已验证的截图 JS：
         打开原理图页 -> zoomToAllPrimitives 让所有元件入镜 -> 等待渲染 -> 截取当前渲染区域；
      3. 把 CLI 完整 JSON 返回保存到 docs/run-logs/<时间戳>-export-shot.json；
      4. 把 EDA 导出的 sch.png 复制到 examples/day5-minimal-loop/sch.png；
      5. 打印成功摘要。

    前置：EDA 专业版已打开含原理图元件的工程，原理图画布可见，`lceda-pro doctor` 为 connected:true。

.EXAMPLE
    .\scripts\Export-Shot.ps1

.EXAMPLE
    .\scripts\Export-Shot.ps1 -SessionId 480a899d-dd4b-4749-abe0-20c336b75632
#>

[CmdletBinding()]
param(
    [string]$SessionId,
    [string]$OutDir,
    [string]$RunLogDir,
    [int]$WaitMs = 2500
)

$ErrorActionPreference = 'Stop'

# 仓库根目录 = 本脚本所在 scripts 目录的上一级（不依赖当前工作目录）
$RepoRoot = Split-Path $PSScriptRoot -Parent
if (-not $OutDir)    { $OutDir    = Join-Path $RepoRoot 'examples\day5-minimal-loop' }
if (-not $RunLogDir) { $RunLogDir = Join-Path $RepoRoot 'docs\run-logs' }

# ---------- 1. 取得 sessionId ----------
if (-not $SessionId) {
    $getSession = Join-Path $PSScriptRoot 'Get-ActiveSession.ps1'
    if (-not (Test-Path -LiteralPath $getSession)) {
        Write-Error "找不到同目录的 Get-ActiveSession.ps1：$getSession"
        exit 1
    }
    $sidRaw = & $getSession -AsJson
    $m = [regex]::Match(($sidRaw | Out-String), '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    if (-not $m.Success) {
        Write-Error "未能从 Get-ActiveSession.ps1 输出中解析 sessionId。原始输出：`n$sidRaw"
        exit 1
    }
    $SessionId = $m.Value
}
Write-Host "使用会话：$SessionId" -ForegroundColor Cyan

# ---------- 2. 构造截图 JS（Day5 真机验证版，压成单行传参） ----------
$js = @'
const p=await eda.dmt_Project.getCurrentProjectInfo();
const pageUuid=p.data[0].schematic.page[0].uuid;
const tabId=await eda.dmt_EditorControl.openDocument(pageUuid);
await eda.dmt_EditorControl.zoomToAllPrimitives();
await new Promise(r=>setTimeout(r,WAIT_MS));
const blob=await eda.dmt_EditorControl.getCurrentRenderedAreaImage(tabId);
const dirs=await eda.sys_FileSystem.getProjectsPaths();
const dir=dirs[0].replace(/\\/g,'/');
const savePath=dir+'/sch.png';
const saved=await eda.sys_FileSystem.saveFileToFileSystem(savePath,blob,undefined,true);
return {saved:saved,size:blob.size,path:savePath};
'@
$js = $js -replace 'WAIT_MS', "$WaitMs"
$js = ($js -replace "`r?`n", ' ').Trim()

# ---------- 3. 调用 CLI invoke（临时用 UTF-8 解码子进程输出，避免中文乱码） ----------
Write-Host "正在调用 EDA 截取原理图（约需数秒，请勿关闭 EDA 窗口）..." -ForegroundColor Cyan
$oldEnc = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    $raw = & lceda-pro invoke --session $SessionId --ext-uuid eda --code $js | Out-String
} finally {
    [Console]::OutputEncoding = $oldEnc
}

if ([string]::IsNullOrWhiteSpace($raw)) {
    Write-Error "lceda-pro invoke 没有返回任何内容。请先运行 lceda-pro doctor 确认 connected:true。"
    exit 1
}

try {
    $envelope = $raw | ConvertFrom-Json
} catch {
    Write-Error "无法解析 invoke 返回的 JSON。原始输出：`n$raw"
    exit 1
}

if (-not $envelope.ok) {
    Write-Error "invoke 返回 ok=false。错误：$($envelope.error | ConvertTo-Json -Compress)"
    exit 1
}

$v = $envelope.value

# ---------- 4. 原始返回存档到 docs/run-logs ----------
New-Item -ItemType Directory -Force -Path $RunLogDir | Out-Null
$stamp = Get-Date -Format 'yyyy-MM-dd-HHmmss'
$logPath = Join-Path $RunLogDir "$stamp-export-shot.json"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($logPath, $raw, $utf8NoBom)
Write-Host "run-log 已保存：$logPath" -ForegroundColor Green

# ---------- 5. 把 EDA 导出的 sch.png 复制进仓库 examples ----------
if ($v.saved -eq $true -and $v.path) {
    $src = $v.path
    if (Test-Path -LiteralPath $src) {
        New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
        $fileName = Split-Path $src -Leaf
        $dst = Join-Path $OutDir $fileName
        Copy-Item -LiteralPath $src -Destination $dst -Force
        $fi = Get-Item -LiteralPath $dst
        Write-Host "截图已复制到仓库：$dst（$($fi.Length) 字节）" -ForegroundColor Green
    } else {
        Write-Warning "EDA 报告 saved=true，但在磁盘上找不到源文件：$src"
    }
} else {
    Write-Warning "EDA 未报告 saved=true，跳过复制。返回 value：$($v | ConvertTo-Json -Compress)"
}

# ---------- 6. 摘要 ----------
Write-Host ""
Write-Host "===== 原理图截图完成 =====" -ForegroundColor Green
Write-Host "EDA 路径 : $($v.path)"
Write-Host "大小     : $($v.size)  saved: $($v.saved)"
exit 0
