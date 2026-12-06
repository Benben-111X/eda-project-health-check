<#
.SYNOPSIS
    自动取活跃 EDA 会话，调用嘉立创 EDA CLI 导出原理图网表（Protel2），存档 run-log、落盘 .net 并复制到仓库 examples。

.DESCRIPTION
    流程：
      1. 若未传 -SessionId，自动调用同目录 Get-ActiveSession.ps1 -AsJson 取一个 alive 会话；
      2. 打开当前原理图页，调用 sch_ManufactureData.getNetlistFile('Netlist','Protel2') 得到 File；
      3. await f.text() 读回网表文本，并用 sys_FileSystem.saveFileToFileSystem 落盘到 EDA 工程目录；
      4. 把 CLI 完整 JSON 返回保存到 docs/run-logs/<时间戳>-export-netlist.json；
      5. 把 .net 文件复制到 examples/day5-minimal-loop/Netlist.net；
      6. 打印文件名、大小、顶层网络连接块数、元件属性段数与尾部预览（Day12 修正：不再把属性值内括号误计为网络块）。

    前置：EDA 专业版已打开工程（含原理图），`lceda-pro doctor` 为 connected:true。

.EXAMPLE
    # 最简用法：自动取会话、导出网表、存档、复制
    .\scripts\Export-Netlist.ps1

.EXAMPLE
    # 显式指定会话与网表格式（默认 Protel2）
    .\scripts\Export-Netlist.ps1 -SessionId 480a899d-dd4b-4749-abe0-20c336b75632 -NetlistType Protel2
#>

[CmdletBinding()]
param(
    [string]$SessionId,
    [string]$OutDir,
    [string]$RunLogDir,
    [string]$NetlistType = 'Protel2',
    [string]$NetlistName = 'Netlist',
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

# ---------- 2. 构造网表导出 JS（打开页 -> getNetlistFile -> 读文本 -> 落盘，压成单行传参） ----------
$js = @'
const dirs=await eda.sys_FileSystem.getProjectsPaths();
const dir=dirs[0].replace(/\\/g,'/');
const p=await eda.dmt_Project.getCurrentProjectInfo();
const pageUuid=p.data[0].schematic.page[0].uuid;
const tabId=await eda.dmt_EditorControl.openDocument(pageUuid);
await new Promise(r=>setTimeout(r,WAIT_MS));
const f=await eda.sch_ManufactureData.getNetlistFile(NET_NAME,NET_TYPE);
if(!f){return {ok:false,reason:'getNetlistFile 返回 undefined（原理图数据可能不满足网表导出要求，如引脚编号重复）'};}
const txt=await f.text();
const savePath=dir+'/'+f.name;
const saved=await eda.sys_FileSystem.saveFileToFileSystem(savePath,new Blob([txt],{type:'text/plain'}),undefined,true);
/* 统计 Protel2 两种形态：[ ] 元件属性段 与 顶层 ( ) 网络连接块。本 JS 经 PS5.1 以 --code 裸传，严禁英文双引号；且脚本会把换行压成空格，双斜杠行注释会吞掉其后全部代码（含 return），故此处只能用块注释。方括号段内圆括号是属性值（如 FOJAN(富捷)），不计网络块。 */
let netBlocks=0,parDepth=0,sqDepth=0;
for(let i=0;i<txt.length;i++){const c=txt[i];
  if(c==='['){sqDepth++;continue;}
  if(c===']'){if(sqDepth>0){sqDepth--;}continue;}
  if(sqDepth>0){continue;}
  if(c==='('){parDepth++;if(parDepth===1){netBlocks++;}}
  else if(c===')'){if(parDepth>0){parDepth--;}}
}
/* 元件属性段数（按 [ 计） */
const compBlocks=(txt.match(/\[/g)||[]).length;
return {dir:dir,pageUuid:pageUuid,name:f.name,size:f.size,saved:saved,netBlocks:netBlocks,compBlocks:compBlocks,preview:txt.slice(-600)};
'@
$js = $js -replace 'WAIT_MS', "$WaitMs"
$js = $js -replace 'NET_NAME', ("'" + $NetlistName + "'")
$js = $js -replace 'NET_TYPE', ("'" + $NetlistType + "'")
$js = ($js -replace "`r?`n", ' ').Trim()

# ---------- 3. 调用 CLI invoke（临时用 UTF-8 解码子进程输出，避免中文乱码） ----------
Write-Host "正在调用 EDA 导出网表（约需数秒，请勿关闭 EDA 窗口）..." -ForegroundColor Cyan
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
if ($null -eq $v) {
    Write-Error "invoke 成功但 value 为空：JS 可能没有 return（常见原因：压成单行后 // 注释吞掉了 return）。原始返回：`n$raw"
    exit 1
}
if ($v.ok -eq $false) {
    Write-Error "EDA 侧网表导出失败：$($v.reason)"
    exit 1
}

# ---------- 4. 原始返回存档到 docs/run-logs ----------
New-Item -ItemType Directory -Force -Path $RunLogDir | Out-Null
$stamp = Get-Date -Format 'yyyy-MM-dd-HHmmss'
$logPath = Join-Path $RunLogDir "$stamp-export-netlist.json"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($logPath, $raw, $utf8NoBom)
Write-Host "run-log 已保存：$logPath" -ForegroundColor Green

# ---------- 5. 把 EDA 导出的 .net 复制进仓库 examples ----------
if ($v.saved -eq $true -and $v.dir -and $v.name) {
    $src = Join-Path $v.dir $v.name
    if (Test-Path -LiteralPath $src) {
        New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
        $dst = Join-Path $OutDir $v.name
        Copy-Item -LiteralPath $src -Destination $dst -Force
        $fi = Get-Item -LiteralPath $dst
        Write-Host "网表已复制到仓库：$dst（$($fi.Length) 字节）" -ForegroundColor Green
    } else {
        Write-Warning "EDA 报告 saved=true，但在磁盘上找不到源文件：$src"
    }
} else {
    Write-Warning "EDA 未报告 saved=true，跳过复制。返回 value：$($v | ConvertTo-Json -Compress)"
    exit 1
}

# ---------- 6. 摘要 ----------
Write-Host ""
Write-Host "===== 网表导出完成 =====" -ForegroundColor Green
Write-Host "EDA 目录 : $($v.dir)"
Write-Host "文件名   : $($v.name)  大小: $($v.size)  saved: $($v.saved)  网络连接块: $($v.netBlocks)  元件属性段: $($v.compBlocks)"
if ([int]$v.netBlocks -eq 0 -and [int]$v.compBlocks -gt 0) {
    Write-Host "提示     : 未发现 ( ) 网络连接块，但有 $($v.compBlocks) 个 [ ] 元件属性段——这是未连线工程的正常 Protel2 形态，连通性以 DRC 悬空引脚为准。" -ForegroundColor Yellow
}
if ($v.preview) {
    Write-Host "网表尾部预览（最后 600 字符）："
    Write-Host $v.preview
}
exit 0
