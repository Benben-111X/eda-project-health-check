<#
.SYNOPSIS
    自动取活跃 EDA 会话，调用嘉立创 EDA CLI 对当前原理图执行 DRC 检查，存档 run-log 并打印分级摘要。

.DESCRIPTION
    流程：
      1. 若未传 -SessionId，自动调用同目录 Get-ActiveSession.ps1 -AsJson 取一个 alive 会话；
      2. 先 sch_Document.save() 保存，再等待 -SettleMs（官方建议 8000~10000ms）让编辑器完成拓扑计算；
      3. 一次 invoke 内同时调用：
           sch_Drc.check(true, false, true)  -> 违规明细数组
           sch_Drc.check(true, false, false) -> 仅通过/失败布尔
         并在 JS 内按 type 分级统计 fatalError / error / warning / other；
      4. 把 CLI 完整 JSON 返回保存到 docs/run-logs/<时间戳>-export-drc.json；
      5. 打印违规总数、布尔结论与前若干条明细（规则/级别/涉及图元）。

    说明（来自本机 doc api 签名）：
      - includeVerboseError=false 时只返回布尔；只有 warning（如未连接引脚 CHECKFLOATPIN）
        而无 error 时布尔仍可能为 true，因此必须看明细数组自行分级，不能只信布尔。
      - 本脚本不修改工程，只做检查与只读存档。

    前置：EDA 专业版已打开工程（含原理图），`lceda-pro doctor` 为 connected:true。

.EXAMPLE
    # 最简用法：自动取会话、保存、等待、DRC、存档
    .\scripts\Export-Drc.ps1

.EXAMPLE
    # 显式指定会话，并把等待时间调到 10 秒
    .\scripts\Export-Drc.ps1 -SessionId 480a899d-dd4b-4749-abe0-20c336b75632 -SettleMs 10000
#>

[CmdletBinding()]
param(
    [string]$SessionId,
    [string]$RunLogDir,
    [int]$SettleMs = 8000,
    [int]$PreviewCount = 30
)

$ErrorActionPreference = 'Stop'

# 仓库根目录 = 本脚本所在 scripts 目录的上一级（不依赖当前工作目录）
$RepoRoot = Split-Path $PSScriptRoot -Parent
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

# ---------- 2. 构造 DRC 检查 JS（save -> 等待 -> 明细 + 布尔，压成单行传参） ----------
$js = @'
await eda.sch_Document.save();
await new Promise(r=>setTimeout(r,SETTLE_MS));
const verbose=await eda.sch_Drc.check(true,false,true);
const passed=await eda.sch_Drc.check(true,false,false);
const list=Array.isArray(verbose)?verbose:[];
const count={fatalError:0,error:0,warning:0,other:0};
function normType(t){
  t=String(t==null?'':t).toLowerCase();
  if(t==='fatalerror'||t==='fatal_error'||t==='fatal'){return 'fatalError';}
  if(t==='error'||t==='err'){return 'error';}
  if(t==='warning'||t==='warn'||t==='w'){return 'warning';}
  return 'other';
}
const violations=list.map(function(v){
  const rawType=String(v.type||'');
  const t=normType(rawType);
  if(t==='fatalError'){count.fatalError++;}
  else if(t==='error'){count.error++;}
  else if(t==='warning'){count.warning++;}
  else {count.other++;}
  let prim=[];
  try{
    let raw=v.primitives;
    if(typeof raw==='string'){
      const s=raw.trim();
      if(s.charAt(0)==='['){try{raw=JSON.parse(s);}catch(e){raw=s;}}
      if(typeof raw==='string'){raw=raw.split(/[|,;]+/);}
    }
    if(!Array.isArray(raw)){raw=raw==null?[]:[raw];}
    prim=raw.map(function(p){
      if(p==null){return '';}
      if(typeof p==='string'){return p;}
      const d=p.designator?String(p.designator):'';
      const n=(p.name!==undefined&&p.name!==null)?String(p.name):'';
      if(d&&n){return d+'.'+n;}
      return d||n||(p.primitiveId?String(p.primitiveId):'');
    }).filter(Boolean);
  }catch(e){prim=[];}
  return {rule:v.rule||'',type:t,rawType:rawType,message:v.message||'',net:v.net||'',primitives:prim,primitivesText:prim.join(' | ')};
});
return {passed:passed,violationCount:list.length,counts:count,violations:violations};
'@
$js = $js -replace 'SETTLE_MS', "$SettleMs"
$js = ($js -replace "`r?`n", ' ').Trim()

# ---------- 3. 调用 CLI invoke（临时用 UTF-8 解码子进程输出，避免中文乱码） ----------
Write-Host "正在保存原理图并执行 DRC（等待 $SettleMs ms 拓扑计算，请勿关闭 EDA 窗口）..." -ForegroundColor Cyan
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
$logPath = Join-Path $RunLogDir "$stamp-export-drc.json"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($logPath, $raw, $utf8NoBom)
Write-Host "run-log 已保存：$logPath" -ForegroundColor Green

# ---------- 5. 分级摘要 ----------
Write-Host ""
Write-Host "===== DRC 检查完成 =====" -ForegroundColor Green
Write-Host "布尔结论 passed（仅看是否有 error 级）: $($v.passed)"
Write-Host "违规明细总数: $($v.violationCount)"
if ($v.counts) {
    Write-Host ("分级统计 -> fatalError: {0}  error: {1}  warning: {2}  other: {3}" -f `
        $v.counts.fatalError, $v.counts.error, $v.counts.warning, $v.counts.other)
}

$violations = @($v.violations)
if ($violations.Count -gt 0) {
    Write-Host ""
    Write-Host "前 $PreviewCount 条明细（规则 / 级别 / 涉及图元）：" -ForegroundColor Yellow
    $i = 0
    foreach ($item in $violations) {
        if ($i -ge $PreviewCount) { Write-Host "...... 其余 $($violations.Count - $PreviewCount) 条见 run-log"; break }
        $prim = [string]$item.primitivesText
        if (-not $prim) {
            $prim = (@($item.primitives) | ForEach-Object { [string]$_ }) -join ' | '
        }
        if (-not $prim) { $prim = '(无图元名)' }
        $typeLabel = if ($item.rawType -and $item.rawType -ne $item.type) { "$($item.type)($($item.rawType))" } else { $item.type }
        $netLabel = if ($item.net) { " [$($item.net)]" } else { '' }
        Write-Host ("[{0}] {1} | {2}{3} | {4}" -f ($i + 1), $typeLabel, $item.rule, $netLabel, $prim)
        $i++
    }
} else {
    Write-Host "没有返回任何违规明细（violationCount=0）。" -ForegroundColor Green
}

Write-Host ""
Write-Host "提示：warning（如未连接引脚）不影响 passed 布尔，但属于体检助手要收集的真实缺陷，已全部存入 run-log。"
exit 0
