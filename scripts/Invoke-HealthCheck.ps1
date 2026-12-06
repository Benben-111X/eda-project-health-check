<#
.SYNOPSIS
    嘉立创 EDA 工程体检助手（Day11 第一版）：解析 BOM / Protel2 网表 / DRC run-log，
    执行首批中文体检规则，输出 Markdown 体检报告与结构化 JSON。

.DESCRIPTION
    本脚本不连接 EDA、不修改工程，只读取已由 Export-Bom / Export-Netlist / Export-Drc
    导出并归档的证据文件，因此可在没有打开 EDA 的情况下反复运行、可接入 CI。

    首批规则（Day11 起，Day12 补强 R002 跨文件比对）：
      R001 位号重复 / 未标注（BOM 与网表交叉核对，严重/警告）
      R002 BOM 关键字段缺失（封装 / 立创料号 / 数值，警告/提示）+ BOM↔网表同一位号封装/料号/数值不一致（警告/提示）
      R003 悬空引脚 / 未连接网络（DRC CHECKFLOATPIN + 网表连接块交叉核对，警告）

    输入文件（均可通过参数显式指定；缺省在 -InputDir 下按文件名自动发现）：
      -Bom      BOM.csv（Tab 分隔，EDA 导出；相同料号会合并，Designator 形如 "R1,R3"）
      -Netlist  Netlist.net（Protel2，GBK/ANSI 编码）
      -Drc      DRC run-log JSON（Export-Drc.ps1 产物，含 value.violations）

    输出：
      reports/health-report-<yyyy-MM-dd-HHmmss>.md   中文报告（人读）
      reports/health-report-<yyyy-MM-dd-HHmmss>.json  结构化结果（机读）

.EXAMPLE
    # 1) 内置样例自测（不依赖 EDA，验证脚本本身能检出缺陷）
    .\scripts\Invoke-HealthCheck.ps1 -Example

.EXAMPLE
    # 2) 对 Day5 真实归档三件套体检（自动在 examples\day5-minimal-loop 与 docs\run-logs 找文件）
    .\scripts\Invoke-HealthCheck.ps1 -InputDir examples\day5-minimal-loop

.EXAMPLE
    # 3) 显式指定三个文件
    .\scripts\Invoke-HealthCheck.ps1 -Bom examples\day5-minimal-loop\BOM.csv `
        -Netlist examples\day5-minimal-loop\Netlist.net `
        -Drc docs\run-logs\2026-12-05-124845-export-drc.json
#>

[CmdletBinding()]
param(
    [string]$Bom,
    [string]$Netlist,
    [string]$Drc,
    [string]$InputDir,
    [string]$OutDir,
    [switch]$Example,
    [switch]$NoWrite
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path $PSScriptRoot -Parent
# 记录用户是否显式指定了 -OutDir；-Example 自测默认把报告写到临时目录，避免污染仓库 reports/
$OutDirExplicit = [bool]$OutDir
if (-not $OutDir) { $OutDir = Join-Path $RepoRoot 'reports' }

# 严重级别排序（数字越小越严重）
$script:LevelOrder = @{ '严重' = 0; '警告' = 1; '提示' = 2 }

# 规则元数据（报告与 JSON 共用）
$script:RuleMeta = @{
    'R001' = @{ Title = '位号重复 / 未标注'; Category = '位号完整性'; DefaultLevel = '严重' }
    'R002' = @{ Title = 'BOM 字段缺失 / 网表-BOM 不一致'; Category = 'BOM 完整性'; DefaultLevel = '警告' }
    'R003' = @{ Title = '悬空引脚 / 未连接网络'; Category = '电气连接'; DefaultLevel = '警告' }
}

# ---------------------------------------------------------------------------
# 工具函数
# ---------------------------------------------------------------------------
function Read-TextAuto {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    # 优先 UTF-8（带/不带 BOM），失败再按 GB2312（Protel2 网表真机为 GBK）
    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false, $true)
        return $utf8.GetString($bytes)
    } catch {
        $gbk = [System.Text.Encoding]::GetEncoding('GB2312')
        return $gbk.GetString($bytes)
    }
}

function Get-Field {
    param([hashtable]$Row, [string[]]$Names)
    foreach ($n in $Names) {
        if ($Row.ContainsKey($n)) {
            $v = $Row[$n]
            if ($null -ne $v -and "$v".Trim() -ne '') { return "$v".Trim() }
        }
    }
    return ''
}

function Add-Finding {
    param(
        [System.Collections.ArrayList]$List,
        [string]$Rule, [string]$Level, [string]$Title,
        [string]$Location, [string]$Detail, [string]$Suggestion
    )
    $meta = $script:RuleMeta[$Rule]
    [void]$List.Add([pscustomobject]@{
        rule       = $Rule
        category   = if ($meta) { $meta.Category } else { '' }
        level      = $Level
        title      = $Title
        location   = $Location
        detail     = $Detail
        suggestion = $Suggestion
    })
}

# 从位号字符串里抽取所有合法位号（字母前缀 + 数字，如 R1、C12、U3）；
# 未标注占位符 R? / C? / R* 等不匹配，交由“未标注”规则处理。
function Get-Designators {
    param([string]$Text)
    $out = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrWhiteSpace($Text)) { return $out }
    foreach ($m in [regex]::Matches($Text, '(?<![A-Za-z0-9_])([A-Za-z]{1,4}\d{1,5})(?![0-9])')) {
        $out.Add($m.Groups[1].Value.ToUpper())
    }
    return $out
}

# 封装/料号/数值归一化，用于 BOM↔网表跨文件比对：
# 去空白、转大写、统一常见封装写法（R0603 与 0603 视为同一种贴片封装；C0603 同理）。
# 仅用于“两边都有值”时判断是否一致；空值不参与比对（缺字段由 R002 行内缺失规则负责）。
function Normalize-CompareValue {
    param([string]$Value, [string]$Kind = 'text')
    if ($null -eq $Value) { return '' }
    $s = "$Value".Trim().ToUpper()
    $s = $s -replace '\s+', ''
    if ($Kind -eq 'footprint') {
        # 去掉贴片封装前缀字母（R/C/L/D 等），只保留尺寸数字，如 R0603->0603、C0603->0603
        $s = $s -replace '^[A-Z]{1,4}(\d{4,5})$', '$1'
        # 0603 与 0603(1608) 这类括号备注只保留主体
        $s = ($s -split '[(\[]')[0]
    }
    return $s
}

# ---------------------------------------------------------------------------
# 1) 解析 BOM（Tab 分隔；兼容逗号/分号分隔的位号列）
# ---------------------------------------------------------------------------
function Parse-Bom {
    param([string]$Path)
    $result = [pscustomobject]@{
        Exists = $false; Path = $Path; Rows = @(); Designators = @();
        Unlabeled = @(); ParseError = $null
    }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $result }
    $text = Read-TextAuto $Path
    if ([string]::IsNullOrWhiteSpace($text)) { $result.ParseError = 'BOM 文件为空'; return $result }
    $result.Exists = $true

    $lines = $text -split "`r?`n" | Where-Object { $_.Trim() -ne '' }
    if ($lines.Count -lt 2) { $result.ParseError = 'BOM 只有表头或没有数据行'; return $result }

    # 表头按 Tab 切；若整份文件没有 Tab（个别导出为逗号），退化为逗号切分
    $headerDelim = "`t"
    if ($lines[0] -notmatch "`t") { $headerDelim = ',' }
    $headers = $lines[0] -split [regex]::Escape($headerDelim) | ForEach-Object { $_.Trim() }

    $rows = New-Object System.Collections.ArrayList
    $allDes = New-Object System.Collections.Generic.List[string]
    $unlabeled = New-Object System.Collections.Generic.List[string]

    for ($i = 1; $i -lt $lines.Count; $i++) {
        $cells = $lines[$i] -split [regex]::Escape($headerDelim)
        $h = @{}
        for ($c = 0; $c -lt $headers.Count; $c++) {
            $val = if ($c -lt $cells.Count) { $cells[$c].Trim() } else { '' }
            $h[$headers[$c]] = $val
        }
        $desRaw = Get-Field $h @('Designator', 'Designators', '位号', 'Reference', 'Ref')
        $footprint = Get-Field $h @('Footprint', '封装', 'Package')
        $value = Get-Field $h @('Value', 'Comment', '数值', '值', 'Description')
        $supplierPart = Get-Field $h @('Supplier Part', 'Supplier Part Number', '立创料号', 'LCSC', 'SupplierPart')
        $mfrPart = Get-Field $h @('Manufacturer Part', 'Manufacturer Part Number', '厂商料号', 'MPN')
        $mfr = Get-Field $h @('Manufacturer', '厂商', '品牌')
        $qty = Get-Field $h @('Quantity', 'Qty', '数量')

        $desList = Get-Designators $desRaw
        foreach ($d in $desList) { $allDes.Add($d) }
        # 未标注占位：原始位号列里出现 R? / C? / U? / R* 等，且抽不出合法位号
        if ($desRaw -match '[A-Za-z]{1,4}\s*[?*]' -and $desList.Count -eq 0) {
            $unlabeled.Add($desRaw)
        }

        [void]$rows.Add([pscustomobject]@{
            Line          = $i          # 数据行号（不含表头，首条数据=1）
            Quantity      = $qty
            DesignatorRaw = $desRaw
            Designators   = @($desList)
            Footprint     = $footprint
            Value         = $value
            SupplierPart  = $supplierPart
            ManufacturerPart = $mfrPart
            Manufacturer  = $mfr
        })
    }

    $result.Rows = @($rows)
    $result.Designators = @($allDes)
    $result.Unlabeled = @($unlabeled)
    return $result
}

# ---------------------------------------------------------------------------
# 2) 解析 Protel2 网表（GBK；元件属性块 + 网络连接块）
# ---------------------------------------------------------------------------
function Parse-Netlist {
    param([string]$Path)
    $result = [pscustomobject]@{
        Exists = $false; Path = $Path; Components = @{}; Nets = @{};
        NetCount = 0; ComponentCount = 0; ParseError = $null; BlockFormat = 'unknown'
    }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $result }
    $text = Read-TextAuto $Path
    if ([string]::IsNullOrWhiteSpace($text)) { $result.ParseError = '网表文件为空'; return $result }
    $result.Exists = $true

    $components = @{}
    $nets = @{}

    # 归一化标签：大写、压缩连续空白，便于大小写/空格不敏感匹配（真机标签为 Designator / DESIGNATOR 混用）
    function Normalize-NetLabel([string]$s) {
        if ($null -eq $s) { return '' }
        return (($s.Trim().ToUpper()) -replace '\s+', ' ')
    }

    # 真机（嘉立创专业版 Protel2 导出）元件属性段内出现的全部属性标签，用于状态机识别“标签行/值行”。
    # 命中任意标签即视为一个字段起点；目标字段在 $targetLabels 中记录键名，其余标签仅用于清空待赋值状态。
    $allLabels = @(
        'DESIGNATOR','FOOTPRINT','PARTTYPE','DESCRIPTION','COMPONENT KIND','ADD INTO BOM',
        'CONVERT TO PCB','DEVICE','PCB LAYER','SYMBOL','UNIQUE ID','NAME','REUSE BLOCK',
        'GROUP ID','CHANNEL ID','LCSC PART NAME','SUPPLIER PART','MANUFACTURER',
        'MANUFACTURER PART','SUPPLIER FOOTPRINT','JLCPCB PART CLASS','DATASHEET','SUPPLIER',
        '3D MODEL TITLE','TYPE','VALUE','TOLERANCE','POWER(WATTS)','VOLTAGE-SUPPLY(MAX)',
        'TEMPERATURE COEFFICIENT','OPERATING TEMPERATURE'
    )
    $targetLabels = @{
        'DESIGNATOR'        = 'Designator'
        'FOOTPRINT'         = 'Footprint'
        'PARTTYPE'          = 'PartType'
        'NAME'              = 'Name'
        'SUPPLIER PART'     = 'SupplierPart'
        'MANUFACTURER PART' = 'ManufacturerPart'
        'VALUE'             = 'Value'
    }

    # 从一段元件属性文本（[ ] 内部）按“标签独占一行、值在下一行”解析单个元件
    function Parse-ComponentBlock([string]$block) {
        $fields = @{}
        $pending = $null
        foreach ($rawLine in ($block -split "`r?`n")) {
            $ln = $rawLine.Trim()
            if ($ln -eq '') { continue }
            $lab = Normalize-NetLabel $ln
            if ($allLabels -contains $lab) {
                # 遇到标签行：若该标签是目标字段则等待下一行取值，否则清空待赋值（空值标签的情况）
                $pending = if ($targetLabels.ContainsKey($lab)) { $targetLabels[$lab] } else { $null }
                continue
            }
            if ($null -ne $pending) {
                # 普通值行（非标签），赋给待赋值字段；同一字段多次出现（如 DESIGNATOR 出现两次）以最后一次为准
                $fields[$pending] = $ln
                $pending = $null
            }
            # 孤立行（如段尾的 “*”）直接忽略
        }
        return $fields
    }

    # 按顶层方括号 [ ... ] 切元件属性段（真机 Protel2 元件段形态；深度计数兼容嵌套）
    $sqBlocks = New-Object System.Collections.Generic.List[string]
    $depth = 0; $start = -1
    for ($i = 0; $i -lt $text.Length; $i++) {
        $ch = $text[$i]
        if ($ch -eq '[') { if ($depth -eq 0) { $start = $i }; $depth++ }
        elseif ($ch -eq ']') {
            $depth--
            if ($depth -eq 0 -and $start -ge 0) {
                $sqBlocks.Add($text.Substring($start + 1, $i - $start - 1))
                $start = -1
            }
        }
    }

    foreach ($b in $sqBlocks) {
        $f = Parse-ComponentBlock $b
        $desRaw = if ($f.ContainsKey('Designator')) { $f['Designator'] } else { '' }
        # 位号必须是 字母前缀+数字（R1/C1/U12），避免把乱码或空值当位号
        $mDes = [regex]::Match($desRaw, '^\s*([A-Za-z]{1,4}\d{1,5})\s*$')
        if (-not $mDes.Success) { continue }
        $des = $mDes.Groups[1].Value.ToUpper()
        $components[$des] = [pscustomobject]@{
            Designator        = $des
            Footprint         = if ($f.ContainsKey('Footprint')) { $f['Footprint'] } else { '' }
            PartType          = if ($f.ContainsKey('PartType')) { $f['PartType'] } else { '' }
            Name              = if ($f.ContainsKey('Name')) { $f['Name'] } else { '' }
            SupplierPart      = if ($f.ContainsKey('SupplierPart')) { $f['SupplierPart'] } else { '' }
            ManufacturerPart  = if ($f.ContainsKey('ManufacturerPart')) { $f['ManufacturerPart'] } else { '' }
            Value             = if ($f.ContainsKey('Value')) { $f['Value'] } else { '' }
        }
    }

    # 圆括号 ( ... ) 块解析：真机嘉立创专业版 Protel2 导出会同时包含 [ ] 元件属性段与 ( ) 网络连接块
    # （Day12 修复后实测：3 个 [ ] 段 + 3 个 ( ) 短接网络块共存），因此这里必须无条件执行，
    # 不能放在 “没有 [ ] 段才走” 的 else 分支里，否则共存形态下网络块被漏解析、R003 误报整元件未接入。
    $blocks = New-Object System.Collections.Generic.List[string]
    $depth = 0; $start = -1
    for ($i = 0; $i -lt $text.Length; $i++) {
        $ch = $text[$i]
        if ($ch -eq '(') { if ($depth -eq 0) { $start = $i }; $depth++ }
        elseif ($ch -eq ')') {
            $depth--
            if ($depth -eq 0 -and $start -ge 0) {
                $blocks.Add($text.Substring($start + 1, $i - $start - 1))
                $start = -1
            }
        }
    }

    foreach ($b in $blocks) {
        # 元件块：含 DESIGNATOR 字段（同行 “DESIGNATOR R1” 形态，大小写不敏感）。
        # 仅当 [ ] 主路径未解析到该位号时才补充，避免覆盖 [ ] 段里更完整的封装/料号/数值。
        $mDes = [regex]::Match($b, '(?im)^\s*DESIGNATOR\s+([A-Za-z]{1,4}\d{1,5})\s*$')
        if ($mDes.Success) {
            $des = $mDes.Groups[1].Value.ToUpper()
            if (-not $components.ContainsKey($des)) {
                $fp = [regex]::Match($b, '(?im)^\s*FOOTPRINT\s+(.+?)\s*$')
                $part = [regex]::Match($b, '(?im)^\s*PARTTYPE\s+(.+?)\s*$')
                $name = [regex]::Match($b, '(?im)^\s*NAME\s+(.+?)\s*$')
                $supp = [regex]::Match($b, '(?im)^\s*(?:SUPPLIER\s+PART|LCSC)\s+(.+?)\s*$')
                $components[$des] = [pscustomobject]@{
                    Designator        = $des
                    Footprint         = if ($fp.Success) { $fp.Groups[1].Value.Trim() } else { '' }
                    PartType          = if ($part.Success) { $part.Groups[1].Value.Trim() } else { '' }
                    Name              = if ($name.Success) { $name.Groups[1].Value.Trim() } else { '' }
                    SupplierPart      = if ($supp.Success) { $supp.Groups[1].Value.Trim() } else { '' }
                    ManufacturerPart  = ''
                    Value             = ''
                }
            }
            continue
        }

        # 网络连接块：首行是网络名，其余行是 “位号-引脚 器件-引脚类型”
        $lines = $b -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
        if ($lines.Count -ge 1) {
            $netName = $lines[0]
            $pins = New-Object System.Collections.Generic.List[string]
            foreach ($ln in $lines[1..($lines.Count - 1)]) {
                $pm = [regex]::Match($ln, '([A-Za-z]{1,4}\d{1,5})\s*-\s*([A-Za-z0-9]+)')
                if ($pm.Success) { $pins.Add(($pm.Groups[1].Value.ToUpper() + '.' + $pm.Groups[2].Value)) }
            }
            if ($pins.Count -gt 0) {
                if (-not $nets.ContainsKey($netName)) { $nets[$netName] = New-Object System.Collections.Generic.List[string] }
                foreach ($p in $pins) { $nets[$netName].Add($p) }
            }
        }
    }

    # 若网表只有连接块（无 DESIGNATOR 元件属性块，例如官方英文文档的简化 Protel2 形态），
    # 则从所有网络引脚的位号反推元件集合，保证 BOM↔网表交叉核对仍可进行。
    if ($components.Count -eq 0 -and $nets.Count -gt 0) {
        foreach ($netName in $nets.Keys) {
            foreach ($pin in $nets[$netName]) {
                $d = ($pin -split '\.', 2)[0]
                if ($d -and -not $components.ContainsKey($d)) {
                    $components[$d] = [pscustomobject]@{
                        Designator        = $d
                        Footprint         = ''
                        PartType          = ''
                        Name              = ''
                        SupplierPart      = ''
                        ManufacturerPart  = ''
                        Value             = ''
                    }
                }
            }
        }
    }

    # 块格式标记：两种形态共存时优先记 component-block（元件段信息更全），仅连接块记 net-block
    if ($components.Count -gt 0) { $result.BlockFormat = 'component-block' }
    elseif ($nets.Count -gt 0) { $result.BlockFormat = 'net-block' }

    $result.Components = $components
    $result.Nets = $nets
    $result.ComponentCount = $components.Count
    $result.NetCount = $nets.Count
    return $result
}

# ---------------------------------------------------------------------------
# 3) 解析 DRC run-log（Export-Drc.ps1 产物；兼容 value.violations 与顶层数组）
# ---------------------------------------------------------------------------
function Parse-Drc {
    param([string]$Path)
    $result = [pscustomobject]@{
        Exists = $false; Path = $Path; Violations = @(); ParseError = $null
    }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $result }
    $text = Read-TextAuto $Path
    if ([string]::IsNullOrWhiteSpace($text)) { $result.ParseError = 'DRC run-log 为空'; return $result }
    $result.Exists = $true

    try { $json = $text | ConvertFrom-Json } catch { $result.ParseError = "DRC JSON 解析失败：$($_.Exception.Message)"; return $result }

    $violations = $null
    if ($json.value -and $json.value.violations) { $violations = $json.value.violations }
    elseif ($json.violations) { $violations = $json.violations }
    elseif ($json -is [System.Array]) { $violations = $json }
    if ($null -eq $violations) { $violations = @() }

    $list = New-Object System.Collections.ArrayList
    foreach ($v in @($violations)) {
        $rule = [string]$v.rule
        $type = [string]$v.type
        if (-not $type) { $type = [string]$v.rawType }
        $net = [string]$v.net
        $primText = [string]$v.primitivesText
        $prims = @()
        if ($v.primitives) {
            foreach ($p in @($v.primitives)) {
                if ($p -is [string]) { $prims += $p }
                elseif ($p.designator) { $prims += ("{0}.{1}" -f $p.designator, $p.name) }
                elseif ($p.name) { $prims += [string]$p.name }
            }
        }
        if (-not $primText -and $prims.Count -gt 0) { $primText = ($prims -join ' | ') }
        [void]$list.Add([pscustomobject]@{
            Rule = $rule; Type = $type; Net = $net; Primitives = @($prims); PrimitiveText = $primText
        })
    }
    $result.Violations = @($list)
    return $result
}

# ---------------------------------------------------------------------------
# 4) 规则引擎
# ---------------------------------------------------------------------------
function Invoke-Rules {
    param($Bom, $Net, $Drc, [System.Collections.ArrayList]$Findings)

    # ---- R001 位号重复 / 未标注 ------------------------------------------
    # 4.1 BOM 内部重复位号（同一位号出现在多行，或同一行 Designator 列重复）
    $bomDesGroups = @{}
    foreach ($row in $Bom.Rows) {
        foreach ($d in $row.Designators) {
            if (-not $bomDesGroups.ContainsKey($d)) { $bomDesGroups[$d] = New-Object System.Collections.Generic.List[string] }
            $bomDesGroups[$d].Add("BOM 第 $($row.Line) 行")
        }
    }
    foreach ($d in ($bomDesGroups.Keys | Sort-Object)) {
        $locs = @($bomDesGroups[$d] | Select-Object -Unique)
        if ($locs.Count -gt 1) {
            Add-Finding $Findings 'R001' '严重' 'BOM 中存在重复位号' $d `
                ("位号 {0} 在 BOM 的 {1} 出现多次。" -f $d, ($locs -join '、')) `
                '在 EDA 原理图中检查是否有两个元件被标成同一个位号；用「工具 → 标注/重新标注」或手动改成唯一编号后重新导出 BOM。'
        }
    }

    # 4.2 BOM 未标注占位符（R? / C?）；按占位符文本归并，同类只报一条并注明数量
    $unlabeledGroups = @{}
    foreach ($u in $Bom.Unlabeled) {
        if (-not $unlabeledGroups.ContainsKey($u)) { $unlabeledGroups[$u] = 0 }
        $unlabeledGroups[$u]++
    }
    foreach ($u in ($unlabeledGroups.Keys | Sort-Object)) {
        $cnt = $unlabeledGroups[$u]
        $detail = if ($cnt -gt 1) {
            "BOM 位号列出现 $cnt 处未标注占位符「$u」，说明这些元件尚未分配正式位号。"
        } else {
            "BOM 位号列出现未标注占位符「$u」，说明该元件尚未分配正式位号。"
        }
        Add-Finding $Findings 'R001' '警告' 'BOM 中存在未标注位号（R?/C?）' $u $detail `
            '在 EDA 中执行重新标注（或手动给元件分配 R1/C1 等唯一位号），保存后重新导出 BOM。'
    }

    # 4.3 BOM 与网表位号交叉核对（两边都存在时才比，避免缺文件误报）
    if ($Bom.Exists -and $Net.Exists -and $Net.ComponentCount -gt 0) {
        $bomSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($d in $Bom.Designators) { [void]$bomSet.Add($d) }
        $netSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($d in $Net.Components.Keys) { [void]$netSet.Add($d) }

        # BOM 没有任何正式位号、但存在 R?/C? 占位：说明 BOM 导出时元件尚未重新标注，
        # 与网表的正式位号（R1/R2/C1）无法逐位号对应。此时不做“网表有 BOM 无”差集警告（会误报），
        # 改为一条提示，说明为何本轮不做位号一致性核对。
        $bomUnlabeledOnly = ($bomSet.Count -eq 0 -and $Bom.Unlabeled.Count -gt 0)
        if ($bomUnlabeledOnly) {
            $netDesList = @($netSet | Sort-Object)
            Add-Finding $Findings 'R001' '提示' 'BOM 尚未标注正式位号，暂无法与网表逐位号核对' ($netDesList -join ', ') `
                ("BOM 中 {0} 处位号仍是占位符（R?/C?），而网表已含正式位号（{1}）。两份文件导出时点/标注状态不一致，直接比对会产生误报，故本轮跳过位号差集核对。" -f $Bom.Unlabeled.Count, ($netDesList -join '、')) `
                '在 EDA 中执行「工具 → 标注/重新标注」（或手动分配 R1/C1 等唯一位号），保存后重新导出 BOM 与网表，再运行本体检器做位号一致性核对。'
        }
        else {
            foreach ($d in $bomSet) {
                if (-not $netSet.Contains($d)) {
                    Add-Finding $Findings 'R001' '警告' 'BOM 有位号但网表中缺失' $d `
                        "位号 $d 出现在 BOM，但 Protel2 网表的元件块中找不到。常见原因：该元件未连接任何引脚、未保存，或网表导出时未包含。" `
                        '在 EDA 中确认该元件已放置并保存，重新导出网表；若为纯机械/结构件可在 BOM 备注说明。'
                }
            }
            foreach ($d in $netSet) {
                if (-not $bomSet.Contains($d)) {
                    Add-Finding $Findings 'R001' '警告' '网表有位号但 BOM 中缺失' $d `
                        "位号 $d 出现在网表元件块，但 BOM 中找不到。常见原因：BOM 导出后又改动了原理图，或该元件被排除在 BOM 之外。" `
                        '重新导出 BOM 并核对；确认该元件是否应采购、是否需要补进 BOM。'
                }
            }
        }
    }

    # ---- R002 BOM 关键字段缺失 ------------------------------------------
    if ($Bom.Exists) {
        foreach ($row in $Bom.Rows) {
            $loc = if ($row.Designators.Count -gt 0) { ($row.Designators -join ',') } else { "BOM 第 $($row.Line) 行（位号列：$($row.DesignatorRaw)）" }
            if (-not $row.Footprint) {
                Add-Finding $Findings 'R002' '警告' 'BOM 行缺少封装（Footprint）' $loc `
                    "BOM 第 $($row.Line) 行（$($row.Value)）没有封装字段，无法判断 PCB 封装与采购规格。" `
                    '在 EDA 元件属性中补全封装（如 0603/R0603/SOT-23），重新导出 BOM。'
            }
            if (-not $row.SupplierPart -and -not $row.ManufacturerPart) {
                Add-Finding $Findings 'R002' '警告' 'BOM 行缺少立创料号 / 厂商料号' $loc `
                    "BOM 第 $($row.Line) 行（$($row.Value)）既无立创商城料号（Supplier Part）也无厂商料号（Manufacturer Part），后续采购与替代料核对困难。" `
                    '优先在立创商城元件库中选择带 LCSC 料号的器件；若为自定义器件，至少补厂商料号（MPN）。'
            }
            if (-not $row.Value) {
                Add-Finding $Findings 'R002' '提示' 'BOM 行缺少数值/型号（Value/Comment）' $loc `
                    "BOM 第 $($row.Line) 行没有 Value/Comment 描述，难以区分同封装不同参数的元件。" `
                    '补全元件参数值（如 100nF、1kΩ、10kΩ）。'
            }
        }
    }

    # ---- R002 跨文件：BOM 与网表同一位号的封装 / 料号 / 数值一致性 -------
    # 仅在 BOM、网表都存在且网表解析出元件时执行；位号差集（BOM 有网表无 / 反之）已由 R001 覆盖，
    # 这里只比对“同一位号两边都有”的字段。任一侧字段为空则跳过该项（缺失由上面的行内规则负责），
    # 避免把“网表连接块反推元件、没有封装字段”误判成不一致。
    if ($Bom.Exists -and $Net.Exists -and $Net.ComponentCount -gt 0) {
        # 把 BOM 行按位号展开：一个 BOM 行可能合并多个位号（如 R1,R3），逐位号记录首个非空字段
        $bomByDes = @{}
        foreach ($row in $Bom.Rows) {
            foreach ($d in $row.Designators) {
                if (-not $bomByDes.ContainsKey($d)) {
                    $bomByDes[$d] = [pscustomobject]@{
                        Footprint        = $row.Footprint
                        SupplierPart     = $row.SupplierPart
                        ManufacturerPart = $row.ManufacturerPart
                        Value            = $row.Value
                        Line             = $row.Line
                    }
                }
                else {
                    # 合并行/重复行：补齐此前为空的字段
                    $cur = $bomByDes[$d]
                    if (-not $cur.Footprint -and $row.Footprint) { $cur.Footprint = $row.Footprint }
                    if (-not $cur.SupplierPart -and $row.SupplierPart) { $cur.SupplierPart = $row.SupplierPart }
                    if (-not $cur.ManufacturerPart -and $row.ManufacturerPart) { $cur.ManufacturerPart = $row.ManufacturerPart }
                    if (-not $cur.Value -and $row.Value) { $cur.Value = $row.Value }
                }
            }
        }

        foreach ($d in ($Net.Components.Keys | Sort-Object)) {
            if (-not $bomByDes.ContainsKey($d)) { continue }   # 位号差集归 R001
            $b = $bomByDes[$d]
            $n = $Net.Components[$d]

            # 封装：BOM Footprint vs 网表 Footprint（R0603 与 0603 归一化后视为相同）
            $bFp = Normalize-CompareValue $b.Footprint 'footprint'
            $nFp = Normalize-CompareValue $n.Footprint 'footprint'
            if ($bFp -and $nFp -and $bFp -ne $nFp) {
                Add-Finding $Findings 'R002' '警告' 'BOM 与网表封装不一致' $d `
                    "位号 $d 的封装在 BOM 中为「$($b.Footprint)」，在网表元件块中为「$($n.Footprint)」，两者不一致，可能导致 PCB 封装与采购规格对不上。" `
                    '在 EDA 中核对该元件的封装属性，统一后重新导出 BOM 与网表再复检。'
            }

            # 立创料号：BOM Supplier Part vs 网表 Supplier Part
            $bSupp = Normalize-CompareValue $b.SupplierPart
            $nSupp = Normalize-CompareValue $n.SupplierPart
            if ($bSupp -and $nSupp -and $bSupp -ne $nSupp) {
                Add-Finding $Findings 'R002' '警告' 'BOM 与网表立创料号不一致' $d `
                    "位号 $d 的立创料号在 BOM 中为「$($b.SupplierPart)」，在网表中为「$($n.SupplierPart)」，请确认是否为同一器件/同一版本。" `
                    '核对 EDA 元件的 Supplier Part（立创料号），统一后重新导出两份文件。'
            }

            # 厂商料号：BOM Manufacturer Part vs 网表 Manufacturer Part
            $bMfr = Normalize-CompareValue $b.ManufacturerPart
            $nMfr = Normalize-CompareValue $n.ManufacturerPart
            if ($bMfr -and $nMfr -and $bMfr -ne $nMfr) {
                Add-Finding $Findings 'R002' '警告' 'BOM 与网表厂商料号不一致' $d `
                    "位号 $d 的厂商料号在 BOM 中为「$($b.ManufacturerPart)」，在网表中为「$($n.ManufacturerPart)」。" `
                    '核对元件 Manufacturer Part（MPN），统一后重新导出。'
            }

            # 数值/型号：BOM Value vs 网表 Value（归一化去空白/大小写；1kΩ 与 1KΩ 视为相同）
            $bVal = Normalize-CompareValue $b.Value
            $nVal = Normalize-CompareValue $n.Value
            if ($bVal -and $nVal -and $bVal -ne $nVal) {
                Add-Finding $Findings 'R002' '提示' 'BOM 与网表数值/型号不一致' $d `
                    "位号 $d 的数值在 BOM 中为「$($b.Value)」，在网表中为「$($n.Value)」，请确认参数是否一致。" `
                    '核对元件 Value/Comment 与网表 Value，统一后重新导出。'
            }
        }
    }

    # ---- R003 悬空引脚 / 未连接网络 -------------------------------------
    # 4.4 DRC CHECKFLOATPIN（真机已验证规则名）
    if ($Drc.Exists) {
        foreach ($v in $Drc.Violations) {
            $ruleUp = "$($v.Rule)".ToUpper()
            $typeUp = "$($v.Type)".ToLower()
            if ($ruleUp -eq 'CHECKFLOATPIN' -or $ruleUp -match 'FLOAT|UNCONNECT|OPENPIN') {
                $loc = if ($v.PrimitiveText) { $v.PrimitiveText } elseif ($v.Primitives.Count -gt 0) { ($v.Primitives -join ' | ') } else { '（DRC 未给出图元）' }
                Add-Finding $Findings 'R003' '警告' 'DRC 报告悬空引脚（未连接）' $loc `
                    ("DRC 规则 {0}（级别 {1}）报告未连接引脚：{2}。" -f $v.Rule, $v.Type, $loc) `
                    '在原理图中把这些引脚接到正确网络（导线/网络标签/电源标志）；若确为预留空脚，可在 EDA 中放置“无连接标记（No ERC/NC）”消除告警。'
            }
            elseif ($typeUp -in @('error', 'fatalerror', 'fatal')) {
                Add-Finding $Findings 'R003' '严重' "DRC 严重/错误级违规：$($v.Rule)" $loc `
                    ("DRC 规则 {0}（级别 {1}）：{2}" -f $v.Rule, $v.Type, $loc) `
                    '先按 EDA 底部 DRC 面板的定位信息修复该错误，再重新导出 DRC 复检。'
            }
        }
    }

    # 4.5 网表连接块交叉核对：元件引脚在网表中从未出现在任何网络（可能悬空）
    if ($Net.Exists -and $Net.ComponentCount -gt 0) {
        $connectedPins = @{}
        foreach ($netName in $Net.Nets.Keys) {
            foreach ($pin in $Net.Nets[$netName]) {
                $parts = $pin -split '\.', 2
                if ($parts.Count -eq 2) {
                    $d = $parts[0].ToUpper(); $p = $parts[1]
                    if (-not $connectedPins.ContainsKey($d)) { $connectedPins[$d] = New-Object System.Collections.Generic.HashSet[string] }
                    [void]$connectedPins[$d].Add($p)
                }
            }
        }
        # 仅当 DRC 没有给出该元件的悬空明细时，才用网表做补充提示，避免重复刷屏
        $drcFloatDes = @{}
        if ($Drc.Exists) {
            foreach ($v in $Drc.Violations) {
                if ("$($v.Rule)".ToUpper() -eq 'CHECKFLOATPIN') {
                    foreach ($p in $v.Primitives) {
                        $d = ($p -split '\.', 2)[0]
                        if ($d) { $drcFloatDes[$d.ToUpper()] = $true }
                    }
                }
            }
        }
        foreach ($d in ($Net.Components.Keys | Sort-Object)) {
            $comp = $Net.Components[$d]
            # 网表元件块不直接给引脚总数；这里只提示“整个元件没有任何引脚进入网络块”
            if (-not $connectedPins.ContainsKey($d) -and -not $drcFloatDes.ContainsKey($d)) {
                Add-Finding $Findings 'R003' '提示' '网表中该元件没有任何引脚接入网络' $d `
                    "元件 $d（$($comp.Name) / $($comp.PartType)）出现在网表元件块，但没有任何引脚出现在网络连接块中，可能整颗元件未连线。" `
                    '在原理图中检查该元件是否漏接；若为有意预留，可忽略本提示。'
            }
        }
    }
}

# ---------------------------------------------------------------------------
# 5) 报告渲染
# ---------------------------------------------------------------------------
function Render-Markdown {
    param($Bom, $Net, $Drc, $Findings, [string]$GeneratedAt, [string]$InputSummary)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# 嘉立创 EDA 工程体检报告')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("- 生成时间：$GeneratedAt")
    [void]$sb.AppendLine("- 体检器：`scripts/Invoke-HealthCheck.ps1`（Day11 第一版，规则 R001–R003）")
    [void]$sb.AppendLine("- 输入：$InputSummary")
    [void]$sb.AppendLine('')

    $sev = @($Findings | Where-Object level -eq '严重').Count
    $warn = @($Findings | Where-Object level -eq '警告').Count
    $tip = @($Findings | Where-Object level -eq '提示').Count
    $verdict = if ($sev -gt 0) { '不通过：存在严重问题，建议修复后复检' }
               elseif ($warn -gt 0) { '基本可用：存在警告项，建议处理' }
               else { '通过：未发现首批规则覆盖的问题' }
    [void]$sb.AppendLine('## 一、总体结论')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("**$verdict**")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("| 严重 | 警告 | 提示 | 合计 |")
    [void]$sb.AppendLine("| --- | --- | --- | --- |")
    [void]$sb.AppendLine("| $sev | $warn | $tip | $($Findings.Count) |")
    [void]$sb.AppendLine('')

    [void]$sb.AppendLine('## 二、输入数据概览')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("| 数据源 | 是否读取 | 关键统计 |")
    [void]$sb.AppendLine("| --- | --- | --- |")
    $bomStat = if ($Bom.Exists) { "BOM 行 $($Bom.Rows.Count)，位号 $($Bom.Designators.Count) 个，未标注 $($Bom.Unlabeled.Count) 处" } else { '未提供 / 未找到' }
    $netStat = if ($Net.Exists) {
        $s = "网表元件 $($Net.ComponentCount) 个，网络 $($Net.NetCount) 个"
        if ($Net.ComponentCount -gt 0 -and $Net.NetCount -eq 0) {
            $s += '（未解析到网络连接块；若原理图尚未连线则属正常，连通性以 DRC 为准）'
        }
        elseif ($Net.ComponentCount -eq 0 -and $Net.NetCount -eq 0) {
            $s += '（未解析到元件/网络，请确认网表为 Protel2 格式）'
        }
        $s
    } else { '未提供 / 未找到' }
    $drcStat = if ($Drc.Exists) { "DRC 违规 $($Drc.Violations.Count) 条" } else { '未提供 / 未找到' }
    [void]$sb.AppendLine("| BOM | $(if($Bom.Exists){'是'}else{'否'}) | $bomStat |")
    [void]$sb.AppendLine("| Protel2 网表 | $(if($Net.Exists){'是'}else{'否'}) | $netStat |")
    [void]$sb.AppendLine("| DRC run-log | $(if($Drc.Exists){'是'}else{'否'}) | $drcStat |")
    if ($Bom.ParseError) { [void]$sb.AppendLine("") ; [void]$sb.AppendLine("> BOM 解析异常：$($Bom.ParseError)") }
    if ($Net.ParseError) { [void]$sb.AppendLine("") ; [void]$sb.AppendLine("> 网表解析异常：$($Net.ParseError)") }
    if ($Drc.ParseError) { [void]$sb.AppendLine("") ; [void]$sb.AppendLine("> DRC 解析异常：$($Drc.ParseError)") }
    [void]$sb.AppendLine('')

    [void]$sb.AppendLine('## 三、问题明细（按严重程度排序）')
    [void]$sb.AppendLine('')
    if ($Findings.Count -eq 0) {
        [void]$sb.AppendLine('未发现问题。注意：本报告仅覆盖 Day11 首批 3 条规则，不替代 EDA 自带 DRC/ERC 与板厂 DFM 检查。')
    } else {
        $sorted = $Findings | Sort-Object @{Expression = { $script:LevelOrder[$_.level] } }, rule
        $idx = 0
        foreach ($f in $sorted) {
            $idx++
            [void]$sb.AppendLine("### $idx. [$($f.level)] $($f.rule) $($f.title)")
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine("- **定位**：$($f.location)")
            [void]$sb.AppendLine("- **说明**：$($f.detail)")
            [void]$sb.AppendLine("- **修复建议**：$($f.suggestion)")
            [void]$sb.AppendLine('')
        }
    }

    [void]$sb.AppendLine('## 四、规则覆盖与边界')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('- **R001 位号重复 / 未标注**：BOM 内部重复、BOM 占位符 R?/C?、BOM 与网表位号不一致。')
    [void]$sb.AppendLine('- **R002 BOM 字段缺失 / 跨文件不一致**：BOM 行缺封装、缺立创/厂商料号、缺数值；同一位号在 BOM 与网表中的封装、立创/厂商料号、数值不一致（封装按 R0603=0603 归一化比对）。')
    [void]$sb.AppendLine('- **R003 悬空引脚 / 未连接网络**：DRC `CHECKFLOATPIN` 明细 + 网表连接块交叉核对。')
    [void]$sb.AppendLine('- 本工具是面向学生/新手的「中文解读与跨文件一致性」层，不替代 EDA 自带 DRC/ERC，也不做板厂工艺级 DFM。')
    [void]$sb.AppendLine('- 报告由脚本基于归档证据离线生成；证据文件更新后重跑即可刷新报告。')
    [void]$sb.AppendLine('')
    return $sb.ToString()
}

# ---------------------------------------------------------------------------
# 6) 主流程
# ---------------------------------------------------------------------------
# 6.1 内置样例（-Example）：在临时目录生成正常 + 缺陷两套最小证据，验证脚本
if ($Example) {
    $tempBase = if ($env:TEMP) { $env:TEMP } elseif ($env:TMP) { $env:TMP } else { [System.IO.Path]::GetTempPath() }
    $sampleDir = Join-Path $tempBase "eda-healthcheck-example-$(Get-Date -Format 'yyyyMMddHHmmss')"
    New-Item -ItemType Directory -Force -Path $sampleDir | Out-Null

    # 缺陷样例：BOM 含重复位号 R1、未标注 C?、缺封装/料号；网表缺 R3；DRC 有悬空引脚
    $bomText = @"
No.`tQuantity`tComment`tDesignator`tFootprint`tValue`tManufacturer Part`tManufacturer`tSupplier Part`tSupplier
1`t1`t1kΩ`tR1`tR0603`t1kΩ`tFRC0603F1001TS`tFOJAN(富捷)`tC21190`tLCSC
2`t1`t1kΩ`tR1`tR0603`t1kΩ`tFRC0603F1001TS`tFOJAN(富捷)`tC21190`tLCSC
3`t1`t100nF`tC?`tC0603`t100nF`tFCC0603B104K500CT`tFOJAN(富捷)`tC5137636`tLCSC
4`t1`t10kΩ`tR3`t`t10kΩ`t`t`t`t
"@
    $netText = @"
PROTEL NETLIST 2.0
(
R1
R1-1 0603WAF1001T5E-1 Input
R1-2 0603WAF1001T5E-2 Input
)
(
C1
C1-1 CC0603KRX7R9BB104-1 Passive
C1-2 CC0603KRX7R9BB104-2 Passive
)
(
R2
R2-1 0603WAF1002T5E-1 Input
R2-2 0603WAF1002T5E-2 Input
)
(
VCC
R1-1 0603WAF1001T5E-1 Input
)
(
GND
R1-2 0603WAF1001T5E-2 Input
C1-2 CC0603KRX7R9BB104-2 Passive
)
"@
    $drcText = @'
{
  "ok": true,
  "value": {
    "passed": false,
    "violationCount": 1,
    "counts": { "fatalError": 0, "error": 0, "warning": 1, "other": 0 },
    "violations": [
      { "rule": "CHECKFLOATPIN", "type": "warn", "net": "", "primitivesText": "R2.2 | R2.1 | C1.1",
        "primitives": [ { "designator": "R2", "name": "2" }, { "designator": "R2", "name": "1" }, { "designator": "C1", "name": "1" } ] }
    ]
  }
}
'@
    $bomPath = Join-Path $sampleDir 'BOM.csv'
    $netPath = Join-Path $sampleDir 'Netlist.net'
    $drcPath = Join-Path $sampleDir 'drc.json'
    [System.IO.File]::WriteAllText($bomPath, $bomText, (New-Object System.Text.UTF8Encoding($true)))
    [System.IO.File]::WriteAllText($netPath, $netText, [System.Text.Encoding]::GetEncoding('GB2312'))
    [System.IO.File]::WriteAllText($drcPath, $drcText, (New-Object System.Text.UTF8Encoding($false)))

    Write-Host "已生成内置缺陷样例到：$sampleDir" -ForegroundColor Cyan
    $Bom = $bomPath; $Netlist = $netPath; $Drc = $drcPath
    $ExampleMode = $true
    # 自测报告默认随样例写到临时目录；仅当用户显式 -OutDir 时才写到指定位置
    if (-not $OutDirExplicit) { $OutDir = $sampleDir }
}

# 6.2 缺省文件发现：-InputDir 或 examples\day5-minimal-loop；DRC 从 docs\run-logs 取最新
if (-not $ExampleMode -and -not $Bom -and -not $Netlist -and -not $Drc) {
    if (-not $InputDir) { $InputDir = Join-Path $RepoRoot 'examples\day5-minimal-loop' }
    if ($InputDir -and (Test-Path -LiteralPath $InputDir)) {
        if (-not $Bom) {
            $f = Get-ChildItem -LiteralPath $InputDir -Filter 'BOM*.csv' -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($f) { $Bom = $f.FullName }
        }
        if (-not $Netlist) {
            $f = Get-ChildItem -LiteralPath $InputDir -Filter '*.net' -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($f) { $Netlist = $f.FullName }
        }
    }
    if (-not $Drc) {
        $logDir = Join-Path $RepoRoot 'docs\run-logs'
        if (Test-Path -LiteralPath $logDir) {
            $f = Get-ChildItem -LiteralPath $logDir -Filter '*export-drc.json' -File -ErrorAction SilentlyContinue |
                 Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($f) { $Drc = $f.FullName }
        }
    }
}

# 6.3 解析
Write-Host "===== 嘉立创 EDA 工程体检（Day11）=====" -ForegroundColor Cyan
# 注意：解析结果变量名不能用 $bom/$net/$drc，因为 PowerShell 变量大小写不敏感，
# 会与参数 $Bom/$Netlist/$Drc 冲突并覆盖入参路径，故统一加 Data 后缀。
$bomData = Parse-Bom $Bom
$netData = Parse-Netlist $Netlist
$drcData = Parse-Drc $Drc

Write-Host ("BOM      : {0}" -f $(if ($bomData.Exists) { $bomData.Path } else { '未提供/未找到' }))
Write-Host ("网表     : {0}" -f $(if ($netData.Exists) { $netData.Path } else { '未提供/未找到' }))
Write-Host ("DRC      : {0}" -f $(if ($drcData.Exists) { $drcData.Path } else { '未提供/未找到' }))

# 6.4 规则引擎
$findings = New-Object System.Collections.ArrayList
Invoke-Rules -Bom $bomData -Net $netData -Drc $drcData -Findings $findings

# 6.5 报告
$now = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
$stamp = Get-Date -Format 'yyyy-MM-dd-HHmmss'
$inputSummary = ("BOM={0}; 网表={1}; DRC={2}" -f `
    $(if ($bomData.Exists) { Split-Path $bomData.Path -Leaf } else { '无' }), `
    $(if ($netData.Exists) { Split-Path $netData.Path -Leaf } else { '无' }), `
    $(if ($drcData.Exists) { Split-Path $drcData.Path -Leaf } else { '无' }))
$md = Render-Markdown -Bom $bomData -Net $netData -Drc $drcData -Findings $findings -GeneratedAt $now -InputSummary $inputSummary

$sev = @($findings | Where-Object level -eq '严重').Count
$warn = @($findings | Where-Object level -eq '警告').Count
$tip = @($findings | Where-Object level -eq '提示').Count

# 6.6 写文件（除非 -NoWrite）
$mdPath = $null; $jsonPath = $null
if (-not $NoWrite) {
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    $mdPath = Join-Path $OutDir "health-report-$stamp.md"
    $jsonPath = Join-Path $OutDir "health-report-$stamp.json"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($mdPath, $md, $utf8NoBom)
    $reportObj = [pscustomobject]@{
        generatedAt = $now
        input = [pscustomobject]@{ bom = $bomData.Path; netlist = $netData.Path; drc = $drcData.Path }
        summary = [pscustomobject]@{ severe = $sev; warning = $warn; tip = $tip; total = $findings.Count }
        bom = [pscustomobject]@{ rows = $bomData.Rows.Count; designators = $bomData.Designators; unlabeled = $bomData.Unlabeled }
        netlist = [pscustomobject]@{ components = $netData.ComponentCount; nets = $netData.NetCount; componentDesignators = @($netData.Components.Keys) }
        drc = [pscustomobject]@{ violationCount = $drcData.Violations.Count; violations = $drcData.Violations }
        findings = @($findings)
    }
    $json = $reportObj | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($jsonPath, $json, $utf8NoBom)
    Write-Host ""
    Write-Host "报告已生成：$mdPath" -ForegroundColor Green
    Write-Host "结构化结果：$jsonPath" -ForegroundColor Green
}

# 6.7 控制台摘要
Write-Host ""
Write-Host "===== 体检摘要 =====" -ForegroundColor Cyan
Write-Host ("严重 {0} / 警告 {1} / 提示 {2} / 合计 {3}" -f $sev, $warn, $tip, $findings.Count)
foreach ($f in ($findings | Sort-Object @{Expression = { $script:LevelOrder[$_.level] } }, rule)) {
    $color = if ($f.level -eq '严重') { 'Red' } elseif ($f.level -eq '警告') { 'Yellow' } else { 'Gray' }
    Write-Host ("[{0}] {1} {2} -> {3}" -f $f.level, $f.rule, $f.title, $f.location) -ForegroundColor $color
}
if ($findings.Count -eq 0) { Write-Host "未发现首批规则覆盖的问题。" -ForegroundColor Green }

# 退出码：有严重问题返回 2（便于 CI 判失败），仅警告返回 1，全过返回 0
if ($sev -gt 0) { exit 2 }
elseif ($warn -gt 0) { exit 1 }
else { exit 0 }
