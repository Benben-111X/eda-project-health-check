<#
.SYNOPSIS
    Day13 测试夹具一键回归：对 test-fixtures\ 下每个案例运行 Invoke-HealthCheck.ps1，
    读取生成的最新报告 JSON，与该案例 expected.json 比对摘要、退出码、必须命中/禁止命中项。

.DESCRIPTION
    纯 Windows PowerShell 5.1 零依赖，不连接 EDA、不需要 Python/Node。
    每个案例显式指定 -Bom/-Netlist/-Drc 三个夹具文件，避免 -InputDir 自动从
    docs\run-logs 抓取最新真机 DRC 造成污染；报告写到该案例目录下的 .run\（可删，不入库）。

    判定维度（全部通过才算该案例 PASS）：
      1) 体检器退出码 == expected.expectedExitCode（严重=2 / 仅警告=1 / 全过=0）
      2) 报告 summary 的 severe/warning/tip/total 与 expected.expectedSummary 一致
      3) mustContain 每条都能在 findings 中找到（rule/level 精确，location/title 子串包含）
      4) forbid 每条都不得出现（rule 精确；若给 titleContains 则同时要求标题包含）

    退出码：全部案例 PASS -> 0；任一 FAIL -> 1；参数/环境错误 -> 2。

.EXAMPLE
    # 在仓库根目录运行（推荐）
    .\tests\Run-Tests.ps1

.EXAMPLE
    # 只跑某个案例（目录名）
    .\tests\Run-Tests.ps1 -Case case-a-floating-net

.EXAMPLE
    # 报告保留在案例 .run 目录（默认即保留，便于人工查看）；加 -Clean 跑完删除
    .\tests\Run-Tests.ps1 -Clean
#>

[CmdletBinding()]
param(
    [string]$Case,
    [switch]$Clean
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path $PSScriptRoot -Parent
$FixturesRoot = Join-Path $RepoRoot 'test-fixtures'
$HealthScript = Join-Path $RepoRoot 'scripts\Invoke-HealthCheck.ps1'

function Write-Info([string]$msg) { Write-Host $msg -ForegroundColor Cyan }
function Write-Ok([string]$msg)   { Write-Host $msg -ForegroundColor Green }
function Write-Bad([string]$msg)  { Write-Host $msg -ForegroundColor Red }
function Write-Warn2([string]$msg){ Write-Host $msg -ForegroundColor Yellow }

if (-not (Test-Path -LiteralPath $HealthScript)) {
    Write-Bad "[错误] 找不到体检器：$HealthScript"
    exit 2
}
if (-not (Test-Path -LiteralPath $FixturesRoot)) {
    Write-Bad "[错误] 找不到测试夹具目录：$FixturesRoot"
    exit 2
}

# 收集案例目录（含 expected.json 的子目录）
$caseDirs = @(Get-ChildItem -LiteralPath $FixturesRoot -Directory | Where-Object {
    Test-Path -LiteralPath (Join-Path $_.FullName 'expected.json')
})
if ($Case) {
    $caseDirs = @($caseDirs | Where-Object { $_.Name -eq $Case })
    if ($caseDirs.Count -eq 0) {
        Write-Bad "[错误] 未找到案例 '$Case'（可用：$((Get-ChildItem -LiteralPath $FixturesRoot -Directory).Name -join ', ')）"
        exit 2
    }
}
if ($caseDirs.Count -eq 0) {
    Write-Bad "[错误] $FixturesRoot 下没有含 expected.json 的案例目录"
    exit 2
}

$script:PassCount = 0
$script:FailCount = 0
$script:FailNames = New-Object System.Collections.Generic.List[string]

foreach ($dir in $caseDirs) {
    $caseName = $dir.Name
    Write-Host ""
    Write-Info "===== 案例：$caseName ====="

    $expPath = Join-Path $dir.FullName 'expected.json'
    try {
        $exp = Get-Content -LiteralPath $expPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        Write-Bad "  [FAIL] expected.json 解析失败：$($_.Exception.Message)"
        $script:FailCount++; [void]$script:FailNames.Add($caseName); continue
    }

    $bomPath = Join-Path $dir.FullName ([string]$exp.input.bom)
    $netPath = Join-Path $dir.FullName ([string]$exp.input.netlist)
    $drcPath = Join-Path $dir.FullName ([string]$exp.input.drc)
    foreach ($p in @($bomPath, $netPath, $drcPath)) {
        if (-not (Test-Path -LiteralPath $p)) {
            Write-Bad "  [FAIL] 缺少夹具文件：$p"
            $script:FailCount++; [void]$script:FailNames.Add($caseName); continue
        }
    }

    $runDir = Join-Path $dir.FullName '.run'
    if (Test-Path -LiteralPath $runDir) { Remove-Item -LiteralPath $runDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $runDir | Out-Null

    # 显式锁定三件套 + 报告输出到 .run；-NoWrite 不使用（我们要读 JSON）
    $argList = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $HealthScript,
        '-Bom', $bomPath, '-Netlist', $netPath, '-Drc', $drcPath,
        '-OutDir', $runDir
    )

    # 子进程解释器：
    #  - Windows（含 PS5.1 与 PS7）：优先用当前进程自身（$PSHOME\powershell.exe 或 pwsh.exe），
    #    找不到再回退 PATH 里的 powershell.exe；
    #  - 非 Windows（Linux/macOS 开发自检）：用当前 pwsh 自身。
    # 注意：PS5.1 没有 $IsWindows 变量，必须用 $env:OS 判断，不能直接引用 $IsWindows。
    $isWin = ($env:OS -eq 'Windows_NT')
    $psExe = $null
    if ($isWin) {
        $candidate = Join-Path $PSHOME 'powershell.exe'
        if (Test-Path -LiteralPath $candidate) { $psExe = $candidate }
        if (-not $psExe) {
            $candidate = Join-Path $PSHOME 'pwsh.exe'
            if (Test-Path -LiteralPath $candidate) { $psExe = $candidate }
        }
        if (-not $psExe) {
            $cmd = Get-Command 'powershell.exe' -ErrorAction SilentlyContinue
            if ($cmd) { $psExe = $cmd.Source }
        }
        if (-not $psExe) { $psExe = 'powershell.exe' }
    } else {
        $candidate = Join-Path $PSHOME 'pwsh'
        if (Test-Path -LiteralPath $candidate) { $psExe = $candidate }
        else { $psExe = 'pwsh' }
    }

    $stdoutPath = Join-Path $runDir 'console.log'
    $proc = Start-Process -FilePath $psExe -ArgumentList $argList `
        -NoNewWindow -Wait -PassThru -RedirectStandardOutput $stdoutPath `
        -RedirectStandardError (Join-Path $runDir 'console.err.log')
    $exitCode = $proc.ExitCode

    # 读最新报告 JSON（体检器每次生成 health-report-<stamp>.json）
    $reportJson = Get-ChildItem -LiteralPath $runDir -Filter 'health-report-*.json' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $reportJson) {
        Write-Bad "  [FAIL] 未生成报告 JSON（见 $stdoutPath）"
        if (Test-Path -LiteralPath (Join-Path $runDir 'console.err.log')) {
            Get-Content -LiteralPath (Join-Path $runDir 'console.err.log') -Raw | ForEach-Object { Write-Host $_ }
        }
        $script:FailCount++; [void]$script:FailNames.Add($caseName); continue
    }

    try {
        $rep = Get-Content -LiteralPath $reportJson.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        Write-Bad "  [FAIL] 报告 JSON 解析失败：$($_.Exception.Message)"
        $script:FailCount++; [void]$script:FailNames.Add($caseName); continue
    }

    $caseOk = $true
    $problems = New-Object System.Collections.Generic.List[string]

    # 1) 退出码
    $expExit = [int]$exp.expectedExitCode
    if ($exitCode -ne $expExit) {
        $caseOk = $false
        [void]$problems.Add("退出码期望 $expExit，实际 $exitCode")
    }

    # 2) 摘要计数
    $s = $rep.summary
    $expSum = $exp.expectedSummary
    $sumChecks = @(
        @{ k = 'severe';  got = [int]$s.severe;  want = [int]$expSum.severe },
        @{ k = 'warning'; got = [int]$s.warning; want = [int]$expSum.warning },
        @{ k = 'tip';     got = [int]$s.tip;     want = [int]$expSum.tip },
        @{ k = 'total';   got = [int]$s.total;   want = [int]$expSum.total }
    )
    foreach ($c in $sumChecks) {
        if ($c.got -ne $c.want) {
            $caseOk = $false
            [void]$problems.Add("摘要 $($c.k) 期望 $($c.want)，实际 $($c.got)")
        }
    }

    # 3) mustContain
    $findings = @($rep.findings)
    foreach ($m in @($exp.mustContain)) {
        $hit = $false
        foreach ($f in $findings) {
            if ("$($f.rule)" -ne [string]$m.rule) { continue }
            if ($m.level -and "$($f.level)" -ne [string]$m.level) { continue }
            if ($m.locationContains -and ("$($f.location)".IndexOf([string]$m.locationContains, [StringComparison]::OrdinalIgnoreCase) -lt 0)) { continue }
            if ($m.titleContains -and ("$($f.title)".IndexOf([string]$m.titleContains, [StringComparison]::OrdinalIgnoreCase) -lt 0)) { continue }
            $hit = $true; break
        }
        if (-not $hit) {
            $caseOk = $false
            [void]$problems.Add("缺少期望命中：$($m.rule)/$($m.level) 标题含「$($m.titleContains)」定位含「$($m.locationContains)」")
        }
    }

    # 4) forbid
    foreach ($b in @($exp.forbid)) {
        foreach ($f in $findings) {
            if ("$($f.rule)" -ne [string]$b.rule) { continue }
            if ($b.titleContains -and ("$($f.title)".IndexOf([string]$b.titleContains, [StringComparison]::OrdinalIgnoreCase) -lt 0)) { continue }
            $caseOk = $false
            [void]$problems.Add("出现禁止命中：$($f.rule)/$($f.level) $($f.title) -> $($f.location)")
        }
    }

    # 打印本案例实际 findings，便于人工核对
    Write-Host "  实际摘要：严重 $($s.severe) / 警告 $($s.warning) / 提示 $($s.tip) / 合计 $($s.total)；退出码 $exitCode"
    foreach ($f in ($findings | Sort-Object @{Expression = { $_.level } }, rule)) {
        Write-Host ("    [{0}] {1} {2} -> {3}" -f $f.level, $f.rule, $f.title, $f.location) -ForegroundColor Gray
    }

    if ($caseOk) {
        Write-Ok "  [PASS] $caseName"
        $script:PassCount++
    } else {
        Write-Bad "  [FAIL] $caseName"
        foreach ($p in $problems) { Write-Bad "         - $p" }
        $script:FailCount++; [void]$script:FailNames.Add($caseName)
    }

    if ($Clean -and (Test-Path -LiteralPath $runDir)) {
        Remove-Item -LiteralPath $runDir -Recurse -Force
    }
}

Write-Host ""
Write-Info "===== 回归汇总 ====="
Write-Host ("通过 {0} 个，失败 {1} 个（共 {2} 个案例）" -f $script:PassCount, $script:FailCount, $caseDirs.Count)
if ($script:FailCount -gt 0) {
    Write-Bad ("失败案例：" + ($script:FailNames -join ', '))
    exit 1
}
Write-Ok "全部案例 PASS。"
exit 0
