<#
.SYNOPSIS
    嘉立创 EDA 工程体检助手 —— 修复前后报告对比（Day12 补强）。

.DESCRIPTION
    读取 Invoke-HealthCheck.ps1 生成的两份 health-report-*.json（通常是“修复前”与“修复后”），
    对比摘要（严重/警告/提示/合计）与问题明细，输出：
      - 摘要变化（修复前 -> 修复后）
      - 已消失的问题（修复前有、修复后无，代表被修复）
      - 新增的问题（修复后出现、修复前无，代表修复引入或新暴露）
      - 仍存在的问题（两份都有，需继续处理）
    同时输出一份中文 Markdown 对比报告（-OutDir，默认 reports\）。

    问题明细按 “规则|级别|标题|定位” 生成稳定指纹；同一问题在两份报告中定位一致即视为同一条。
    本脚本只读 JSON、不连接 EDA、不修改工程，可反复运行、可接入 CI。

.PARAMETER Before
    修复前报告 JSON 路径（必填）。

.PARAMETER After
    修复后报告 JSON 路径（必填）。

.PARAMETER OutDir
    Markdown 对比报告输出目录，默认仓库 reports\。

.PARAMETER NoWrite
    只在控制台输出，不写 Markdown 文件。

.EXAMPLE
    # 对比 Day12 修复前（day12-defect，0/1/0/1）与修复后（day12-fixed，0/0/0/0）
    .\scripts\Compare-Reports.ps1 `
        -Before reports\health-report-2026-12-05-182658.json `
        -After  reports\health-report-2026-12-06-113205.json

.NOTES
    退出码：0 = 修复后无新增问题（允许仍存在旧问题，或全部消失）；
            1 = 修复后出现新增问题（回归）；
            2 = 参数/文件错误或 JSON 无法解析。
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Before,
    [Parameter(Mandatory = $true)][string]$After,
    [string]$OutDir,
    [switch]$NoWrite
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path $PSScriptRoot -Parent
if (-not $OutDir) { $OutDir = Join-Path $RepoRoot 'reports' }

# 严重级别排序（数字越小越严重），用于对比报告内排序
$script:LevelOrder = @{ '严重' = 0; '警告' = 1; '提示' = 2 }

function Read-ReportJson {
    param([string]$Path, [string]$Role)
    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Host "[错误] 找不到${Role}报告：$Path" -ForegroundColor Red
        exit 2
    }
    try {
        $obj = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch {
        Write-Host "[错误] ${Role}报告 JSON 解析失败：$Path；$($_.Exception.Message)" -ForegroundColor Red
        exit 2
    }
    if ($null -eq $obj.summary) {
        Write-Host "[错误] ${Role}报告缺少 summary 字段，可能不是 Invoke-HealthCheck.ps1 产物：$Path" -ForegroundColor Red
        exit 2
    }
    return $obj
}

# 生成问题稳定指纹：规则|级别|标题|定位（定位含位号/引脚，修复前后应保持一致）
function Get-FindingKey {
    param($F)
    $rule = "$($F.rule)".Trim()
    $level = "$($F.level)".Trim()
    $title = "$($F.title)".Trim()
    $loc = "$($F.location)".Trim()
    return ("{0}|{1}|{2}|{3}" -f $rule, $level, $title, $loc)
}

function Get-FindingView {
    param($F)
    [pscustomobject]@{
        rule       = "$($F.rule)"
        level      = "$($F.level)"
        title      = "$($F.title)"
        location   = "$($F.location)"
        detail     = "$($F.detail)"
        suggestion = "$($F.suggestion)"
        key        = (Get-FindingKey $F)
    }
}

$beforeObj = Read-ReportJson -Path $Before -Role '修复前'
$afterObj  = Read-ReportJson -Path $After  -Role '修复后'

$beforeFindings = @($beforeObj.findings | ForEach-Object { Get-FindingView $_ })
$afterFindings  = @($afterObj.findings  | ForEach-Object { Get-FindingView $_ })

$beforeMap = @{}
foreach ($f in $beforeFindings) { if (-not $beforeMap.ContainsKey($f.key)) { $beforeMap[$f.key] = $f } }
$afterMap = @{}
foreach ($f in $afterFindings) { if (-not $afterMap.ContainsKey($f.key)) { $afterMap[$f.key] = $f } }

$resolved = New-Object System.Collections.ArrayList   # 修复前有、修复后无
$added    = New-Object System.Collections.ArrayList   # 修复后有、修复前无
$kept     = New-Object System.Collections.ArrayList   # 两份都有
foreach ($k in $beforeMap.Keys) {
    if ($afterMap.ContainsKey($k)) { [void]$kept.Add($beforeMap[$k]) }
    else { [void]$resolved.Add($beforeMap[$k]) }
}
foreach ($k in $afterMap.Keys) {
    if (-not $beforeMap.ContainsKey($k)) { [void]$added.Add($afterMap[$k]) }
}

# 摘要对比
$bs = $beforeObj.summary
$as = $afterObj.summary
function Format-Sum { param($s) "严重 $($s.severe) / 警告 $($s.warning) / 提示 $($s.tip) / 合计 $($s.total)" }

$delta = [pscustomobject]@{
    severe = [int]$as.severe - [int]$bs.severe
    warning = [int]$as.warning - [int]$bs.warning
    tip = [int]$as.tip - [int]$bs.tip
    total = [int]$as.total - [int]$bs.total
}
function Format-Delta {
    param([int]$d)
    if ($d -eq 0) { return '0' }
    if ($d -gt 0) { return "+$d" }
    return "$d"
}

# 控制台输出
Write-Host "===== 体检报告修复前后对比 =====" -ForegroundColor Cyan
Write-Host ("修复前：{0}" -f $Before)
Write-Host ("        {0}" -f (Format-Sum $bs))
Write-Host ("修复后：{0}" -f $After)
Write-Host ("        {0}" -f (Format-Sum $as))
Write-Host ("变化  ：严重 {0} / 警告 {1} / 提示 {2} / 合计 {3}" -f `
    (Format-Delta $delta.severe), (Format-Delta $delta.warning), (Format-Delta $delta.tip), (Format-Delta $delta.total))
Write-Host ""
Write-Host ("已消失（修复见效）：{0} 条" -f $resolved.Count) -ForegroundColor Green
foreach ($f in ($resolved | Sort-Object @{Expression = { $script:LevelOrder[$_.level] } }, rule)) {
    Write-Host ("  [-] [{0}] {1} {2} -> {3}" -f $f.level, $f.rule, $f.title, $f.location) -ForegroundColor Green
}
Write-Host ("新增（修复引入/新暴露）：{0} 条" -f $added.Count) -ForegroundColor Yellow
foreach ($f in ($added | Sort-Object @{Expression = { $script:LevelOrder[$_.level] } }, rule)) {
    Write-Host ("  [+] [{0}] {1} {2} -> {3}" -f $f.level, $f.rule, $f.title, $f.location) -ForegroundColor Yellow
}
Write-Host ("仍存在（需继续处理）：{0} 条" -f $kept.Count) -ForegroundColor Gray
foreach ($f in ($kept | Sort-Object @{Expression = { $script:LevelOrder[$_.level] } }, rule)) {
    Write-Host ("  [=] [{0}] {1} {2} -> {3}" -f $f.level, $f.rule, $f.title, $f.location) -ForegroundColor Gray
}

# 结论
if ($added.Count -gt 0) {
    $verdict = '存在新增问题（回归），请先排查修复动作是否引入新缺陷。'
    $exitCode = 1
}
elseif ($resolved.Count -gt 0 -and $kept.Count -eq 0) {
    $verdict = '修复闭环达成：修复前问题全部消失，且无新增问题。'
    $exitCode = 0
}
elseif ($resolved.Count -gt 0) {
    $verdict = '部分问题已修复，仍有旧问题待处理，且无新增问题。'
    $exitCode = 0
}
else {
    $verdict = '修复前后问题集合一致（无消失、无新增）；若工程确有改动，请确认两份报告是否对应同一工程状态。'
    $exitCode = 0
}
Write-Host ""
Write-Host $verdict -ForegroundColor Cyan

# Markdown 对比报告
if (-not $NoWrite) {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    $stamp = Get-Date -Format 'yyyy-MM-dd-HHmmss'
    $mdPath = Join-Path $OutDir "health-diff-$stamp.md"
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# 体检报告修复前后对比')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("- 生成时间：$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    [void]$sb.AppendLine("- 修复前：``$Before``")
    [void]$sb.AppendLine("- 修复后：``$After``")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 一、摘要对比')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| 阶段 | 严重 | 警告 | 提示 | 合计 |')
    [void]$sb.AppendLine('| --- | --- | --- | --- | --- |')
    [void]$sb.AppendLine(("| 修复前 | {0} | {1} | {2} | {3} |" -f $bs.severe, $bs.warning, $bs.tip, $bs.total))
    [void]$sb.AppendLine(("| 修复后 | {0} | {1} | {2} | {3} |" -f $as.severe, $as.warning, $as.tip, $as.total))
    [void]$sb.AppendLine(("| 变化 | {0} | {1} | {2} | {3} |" -f `
        (Format-Delta $delta.severe), (Format-Delta $delta.warning), (Format-Delta $delta.tip), (Format-Delta $delta.total)))
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("**结论：$verdict**")
    [void]$sb.AppendLine('')

    function Append-Section {
        param([string]$Title, [string]$Mark, [System.Collections.ArrayList]$List, [string]$EmptyText)
        [void]$sb.AppendLine("## $Title（$($List.Count) 条）")
        [void]$sb.AppendLine('')
        if ($List.Count -eq 0) {
            [void]$sb.AppendLine($EmptyText)
            [void]$sb.AppendLine('')
            return
        }
        $idx = 0
        foreach ($f in ($List | Sort-Object @{Expression = { $script:LevelOrder[$_.level] } }, rule)) {
            $idx++
            [void]$sb.AppendLine("### $idx. $Mark [$($f.level)] $($f.rule) $($f.title)")
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine("- **定位**：$($f.location)")
            if ($f.detail) { [void]$sb.AppendLine("- **说明**：$($f.detail)") }
            if ($f.suggestion) { [void]$sb.AppendLine("- **修复建议**：$($f.suggestion)") }
            [void]$sb.AppendLine('')
        }
    }

    Append-Section '二、已消失的问题（修复见效）' '[-]' $resolved '无。'
    Append-Section '三、新增的问题（修复引入 / 新暴露）' '[+]' $added '无。'
    Append-Section '四、仍存在的问题（需继续处理）' '[=]' $kept '无。'

    [void]$sb.AppendLine('> 对比口径：按「规则|级别|标题|定位」生成指纹，定位一致视为同一条；摘要与明细均来自 Invoke-HealthCheck.ps1 生成的 JSON。')
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($mdPath, $sb.ToString(), $utf8NoBom)
    Write-Host "对比报告已生成：$mdPath" -ForegroundColor Green
}

exit $exitCode
