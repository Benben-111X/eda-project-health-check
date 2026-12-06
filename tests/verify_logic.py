#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Day11 体检器逻辑等价验证（VM 侧无 PowerShell 时使用）。
用与 Invoke-HealthCheck.ps1 相同的解析/规则，对内置缺陷样例与正常样例断言命中。
仅用于开发自检，不参与用户本机运行；用户本机跑 .ps1 为准。
"""
import re, sys, json, tempfile, os

def parse_bom(text):
    text = text.replace('\\t', '\t')  # 兼容样例里误写的字面 \t
    lines = [l for l in text.splitlines() if l.strip()]
    delim = '\t' if '\t' in lines[0] else ','
    headers = [h.strip() for h in lines[0].split(delim)]
    rows = []
    all_des = []
    unlabeled = []
    for i, line in enumerate(lines[1:], start=2):
        cells = [c.strip() for c in line.split(delim)]
        h = {headers[c]: (cells[c] if c < len(cells) else '') for c in range(len(headers))}
        des_raw = h.get('Designator') or h.get('Designators') or ''
        # 与 PS Get-Designators 对齐：全局抽取所有合法位号（逗号/空格分隔均可）
        des = re.findall(r'(?<![A-Za-z0-9_])([A-Za-z]{1,4}\d{1,5})(?![0-9])', des_raw.upper())
        # 兜底：若上面因边界未命中，再用宽松模式抓一次（覆盖 R1,R3 这类合并列）
        if not des:
            des = re.findall(r'([A-Za-z]{1,4}\d{1,5})', des_raw.upper())
        all_des += des
        if re.search(r'[A-Za-z]{1,4}\s*[?*]', des_raw) and not des:
            unlabeled.append(des_raw)
        rows.append(dict(line=i, des_raw=des_raw, des=des,
                         fp=h.get('Footprint',''), val=h.get('Value',''),
                         supp=h.get('Supplier Part',''), mfr=h.get('Manufacturer Part','')))
    return rows, all_des, unlabeled

NET_LABELS = {
    'DESIGNATOR','FOOTPRINT','PARTTYPE','DESCRIPTION','COMPONENT KIND','ADD INTO BOM',
    'CONVERT TO PCB','DEVICE','PCB LAYER','SYMBOL','UNIQUE ID','NAME','REUSE BLOCK',
    'GROUP ID','CHANNEL ID','LCSC PART NAME','SUPPLIER PART','MANUFACTURER',
    'MANUFACTURER PART','SUPPLIER FOOTPRINT','JLCPCB PART CLASS','DATASHEET','SUPPLIER',
    '3D MODEL TITLE','TYPE','VALUE','TOLERANCE','POWER(WATTS)','VOLTAGE-SUPPLY(MAX)',
    'TEMPERATURE COEFFICIENT','OPERATING TEMPERATURE'
}
NET_TARGET = {
    'DESIGNATOR':'Designator','FOOTPRINT':'Footprint','PARTTYPE':'PartType','NAME':'Name',
    'SUPPLIER PART':'SupplierPart','MANUFACTURER PART':'ManufacturerPart','VALUE':'Value'
}

def _norm_label(s):
    return re.sub(r'\s+', ' ', s.strip().upper())

def _parse_component_block(block):
    fields, pending = {}, None
    for raw in block.splitlines():
        ln = raw.strip()
        if not ln:
            continue
        lab = _norm_label(ln)
        if lab in NET_LABELS:
            pending = NET_TARGET.get(lab)  # 非目标标签 -> None（清空待赋值，兼容空值标签）
            continue
        if pending is not None:
            fields[pending] = ln
            pending = None
    return fields

def parse_net(text):
    comps, nets = {}, {}
    # 主路径：真机嘉立创 Protel2 元件属性段 [ ... ]（标签行/值行交替，通常无网络块）
    sq, depth, start = [], 0, -1
    for i, ch in enumerate(text):
        if ch == '[':
            if depth == 0: start = i
            depth += 1
        elif ch == ']':
            depth -= 1
            if depth == 0 and start >= 0:
                sq.append(text[start+1:i]); start = -1
    for b in sq:
        f = _parse_component_block(b)
        m = re.match(r'^\s*([A-Za-z]{1,4}\d{1,5})\s*$', f.get('Designator', ''))
        if not m:
            continue
        d = m.group(1).upper()
        comps[d] = dict(fp=f.get('Footprint',''), part=f.get('PartType',''),
                        name=f.get('Name',''), supp=f.get('SupplierPart',''),
                        mfr=f.get('ManufacturerPart',''), val=f.get('Value',''))
    # 圆括号 ( ... ) 块无条件解析：真机 Protel2 会同时导出 [ ] 元件属性段与 ( ) 网络连接块
    # （Day12 修复后实测共存），不能在已有 [ ] 元件段时直接 return 漏掉网络块。
    depth, start = 0, -1
    blocks = []
    for i, ch in enumerate(text):
        if ch == '(':
            if depth == 0: start = i
            depth += 1
        elif ch == ')':
            depth -= 1
            if depth == 0 and start >= 0:
                blocks.append(text[start+1:i]); start = -1
    for b in blocks:
        m = re.search(r'(?im)^\s*DESIGNATOR\s+([A-Za-z]{1,4}\d{1,5})\s*$', b)
        if m:
            d = m.group(1).upper()
            # [ ] 主路径已解析到的位号保留更完整字段，仅补充缺失位号
            if d not in comps:
                fp = re.search(r'(?im)^\s*FOOTPRINT\s+(.+?)\s*$', b)
                part = re.search(r'(?im)^\s*PARTTYPE\s+(.+?)\s*$', b)
                name = re.search(r'(?im)^\s*NAME\s+(.+?)\s*$', b)
                supp = re.search(r'(?im)^\s*(?:SUPPLIER\s+PART|LCSC)\s+(.+?)\s*$', b)
                comps[d] = dict(fp=fp.group(1).strip() if fp else '',
                                part=part.group(1).strip() if part else '',
                                name=name.group(1).strip() if name else '',
                                supp=supp.group(1).strip() if supp else '',
                                mfr='', val='')
            continue
        ls = [x.strip() for x in b.splitlines() if x.strip()]
        if ls:
            pins = []
            for ln in ls[1:]:
                pm = re.search(r'([A-Za-z]{1,4}\d{1,5})\s*-\s*([A-Za-z0-9]+)', ln)
                if pm: pins.append(pm.group(1).upper()+'.'+pm.group(2))
            if pins:
                nets.setdefault(ls[0], []).extend(pins)
    # 无 DESIGNATOR 元件块时，从连接块引脚反推元件集合（字段留空，不参与跨文件比对）
    if not comps and nets:
        for pins in nets.values():
            for p in pins:
                d = p.split('.')[0]
                comps.setdefault(d, dict(fp='', part='', name='', supp='', mfr='', val=''))
    return comps, nets

def norm_cmp(v, kind='text'):
    """与 PS Normalize-CompareValue 对齐：去空白/大写；封装去掉 R/C 等前缀只留尺寸。"""
    if v is None:
        return ''
    s = re.sub(r'\s+', '', str(v).strip().upper())
    if kind == 'footprint':
        s = re.sub(r'^[A-Z]{1,4}(\d{4,5})$', r'\1', s)
        s = re.split(r'[(\[]', s)[0]
    return s

def parse_drc(obj):
    v = obj.get('value',{}).get('violations') or obj.get('violations') or (obj if isinstance(obj,list) else [])
    out=[]
    for x in v:
        prims=[]
        for p in x.get('primitives',[]):
            if isinstance(p,str): prims.append(p)
            elif isinstance(p,dict) and p.get('designator'): prims.append(f"{p['designator']}.{p.get('name','')}")
        out.append(dict(rule=x.get('rule'), type=x.get('type'), prims=prims,
                        text=x.get('primitivesText') or ' | '.join(prims)))
    return out

def run_rules(bom_rows, bom_des, bom_un, net_comps, net_nets, drc_viol):
    f=[]
    # R001 BOM 内部重复
    g={}
    for r in bom_rows:
        for d in r['des']: g.setdefault(d,[]).append(r['line'])
    for d,locs in g.items():
        if len(set(locs))>1: f.append(('R001','严重',f'重复位号 {d}'))
    for u in bom_un: f.append(('R001','警告',f'未标注 {u}'))
    # BOM vs 网表（BOM 全为 R?/C? 占位时跳过差集，改提示，避免误报）
    bs=set(bom_des); ns=set(net_comps)
    if not bs and bom_un:
        f.append(('R001','提示','BOM 尚未标注正式位号，暂无法与网表逐位号核对'))
    else:
        for d in bs-ns: f.append(('R001','警告',f'BOM有网表无 {d}'))
        for d in ns-bs: f.append(('R001','警告',f'网表有BOM无 {d}'))
    # R002
    for r in bom_rows:
        loc=','.join(r['des']) or f"行{r['line']}"
        if not r['fp']: f.append(('R002','警告',f'缺封装 {loc}'))
        if not r['supp'] and not r['mfr']: f.append(('R002','警告',f'缺料号 {loc}'))
        if not r['val']: f.append(('R002','提示',f'缺数值 {loc}'))
    # R002 跨文件：BOM 与网表同一位号的封装/料号/数值一致性（位号差集归 R001）
    bom_by_des = {}
    for r in bom_rows:
        for d in r['des']:
            if d not in bom_by_des:
                bom_by_des[d] = dict(fp=r['fp'], supp=r['supp'], mfr=r['mfr'], val=r['val'])
            else:
                cur = bom_by_des[d]
                for k in ('fp','supp','mfr','val'):
                    if not cur[k] and r[k]: cur[k] = r[k]
    for d in sorted(net_comps):
        if d not in bom_by_des:
            continue
        b, n = bom_by_des[d], net_comps[d]
        bf, nf = norm_cmp(b['fp'], 'footprint'), norm_cmp(n.get('fp',''), 'footprint')
        if bf and nf and bf != nf:
            f.append(('R002','警告',f'BOM与网表封装不一致 {d}'))
        bs, ns = norm_cmp(b['supp']), norm_cmp(n.get('supp',''))
        if bs and ns and bs != ns:
            f.append(('R002','警告',f'BOM与网表立创料号不一致 {d}'))
        bm, nm = norm_cmp(b['mfr']), norm_cmp(n.get('mfr',''))
        if bm and nm and bm != nm:
            f.append(('R002','警告',f'BOM与网表厂商料号不一致 {d}'))
        bv, nv = norm_cmp(b['val']), norm_cmp(n.get('val',''))
        if bv and nv and bv != nv:
            f.append(('R002','提示',f'BOM与网表数值不一致 {d}'))
    # R003 DRC
    for v in drc_viol:
        if v['rule'].upper()=='CHECKFLOATPIN':
            f.append(('R003','警告',f"悬空 {v['text']}"))
    # 网表整元件无引脚（DRC 已报悬空的元件不重复提示，与 PS 版 drcFloatDes 去重一致）
    connected=set()
    for pins in net_nets.values():
        for p in pins: connected.add(p.split('.')[0])
    drc_float=set()
    for v in drc_viol:
        if v['rule'].upper()=='CHECKFLOATPIN':
            for p in v['prims']:
                dd=p.split('.')[0]
                if dd: drc_float.add(dd.upper())
    for d in net_comps:
        if d not in connected and d not in drc_float:
            f.append(('R003','提示',f'整元件未接入网络 {d}'))
    return f

DEFECT_BOM = """No.	Quantity	Comment	Designator	Footprint	Value	Manufacturer Part	Manufacturer	Supplier Part	Supplier
1	1	1kΩ	R1	R0603	1kΩ	FRC0603F1001TS	FOJAN	C21190	LCSC
2	1	1kΩ	R1	R0603	1kΩ	FRC0603F1001TS	FOJAN	C21190	LCSC
3	1	100nF	C?	C0603	100nF	FCC0603B104K500CT	FOJAN	C5137636	LCSC
4	1	10kΩ	R3		10kΩ				
"""
DEFECT_NET = """PROTEL NETLIST 2.0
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
"""
DEFECT_DRC = {"ok":True,"value":{"passed":False,"violations":[
 {"rule":"CHECKFLOATPIN","type":"warn","primitivesText":"R2.2 | R2.1 | C1.1",
  "primitives":[{"designator":"R2","name":"2"},{"designator":"R2","name":"1"},{"designator":"C1","name":"1"}]}]}}

GOOD_BOM = """No.	Quantity	Comment	Designator	Footprint	Value	Manufacturer Part	Manufacturer	Supplier Part	Supplier
1	2	1kΩ	R1,R3	R0603	1kΩ	FRC0603F1001TS	FOJAN(富捷)	C21190	LCSC
2	1	10kΩ	R2	R0603	10kΩ	FRC0603F1002TS	FOJAN(富捷)	C25804	LCSC
3	1	100nF	C1	C0603	100nF	FCC0603B104K500CT	FOJAN(富捷)	C5137636	LCSC
"""
GOOD_NET = """PROTEL NETLIST 2.0
(
R1
R1-1 0603WAF1001T5E-1 Input
R1-2 0603WAF1001T5E-2 Input
)
(
R2
R2-1 0603WAF1002T5E-1 Input
R2-2 0603WAF1002T5E-2 Input
)
(
R3
R3-1 0603WAF1001T5E-1 Input
R3-2 0603WAF1001T5E-2 Input
)
(
C1
C1-1 CC0603KRX7R9BB104-1 Passive
C1-2 CC0603KRX7R9BB104-2 Passive
)
(
VCC
R1-1 0603WAF1001T5E-1 Input
R3-1 0603WAF1001T5E-1 Input
)
(
GND
R1-2 0603WAF1001T5E-2 Input
R2-1 0603WAF1002T5E-1 Input
R3-2 0603WAF1001T5E-2 Input
C1-2 CC0603KRX7R9BB104-2 Passive
)
(
MID
R2-2 0603WAF1002T5E-2 Input
C1-1 CC0603KRX7R9BB104-1 Passive
)
"""
GOOD_DRC = {"ok":True,"value":{"passed":True,"violations":[]}}

# 真机形态：嘉立创专业版 Protel2 导出，[ ] 元件属性段（标签行/值行交替），无 ( ) 网络块；
# 模拟 GBK 中文（Python 字符串直接写 UTF-8 即可，PS 侧 Read-TextAuto 会回退 GB2312）、
# Manufacturer 值内含英文括号、空值标签（Reuse Block 后直接 Group ID）、段尾 *、DESIGNATOR 出现两次。
SQUARE_BOM = """No.	Quantity	Comment	Designator	Footprint	Value	Manufacturer Part	Manufacturer	Supplier Part	Supplier
1	1	1kΩ	R?	R0603	1kΩ	FRC0603F1001TS	FOJAN(富捷)	C2907002	LCSC
2	1	10kΩ	R?	R0603	10kΩ	FRC0603F1002TS	FOJAN(富捷)	C2906982	LCSC
3	1	100nF	C?	C0603	100nF	FCC0603B104K500CT	FOJAN(富捷)	C5137636	LCSC
"""
SQUARE_NET = """PROTEL NETLIST 2.0
[
DESIGNATOR
R1
FOOTPRINT
R0603
PARTTYPE
FRC0603F1001TS
DESCRIPTION
1kΩ 1% 100mW 75V
Component kind
Standard
Add into BOM
yes
Convert to PCB
yes
Device
FRC0603F1001TS
PCB Layer
Default
Symbol
FRC0603F1001TS
Designator
R1
Unique ID
gge1
Name
1kΩ
Reuse Block
Group ID
Channel ID
LCSC Part Name
1kΩ 1% 100mW
Supplier Part
C2907002
Manufacturer
FOJAN(富捷)
Manufacturer Part
FRC0603F1001TS
Supplier Footprint
0603
Value
1kΩ
*
]
[
DESIGNATOR
R2
FOOTPRINT
R0603
PARTTYPE
FRC0603F1002TS
Symbol
FRC0603F1002TS
Designator
R2
Unique ID
gge2
Name
10kΩ
Supplier Part
C2906982
Manufacturer
FOJAN(富捷)
Manufacturer Part
FRC0603F1002TS
Supplier Footprint
0603
Value
10kΩ
*
]
[
DESIGNATOR
C1
FOOTPRINT
C0603
PARTTYPE
FCC0603B104K500CT
Symbol
FCC0603B104K500CT
Designator
C1
Unique ID
gge3
Name
100nF
Supplier Part
C5137636
Manufacturer
FOJAN(富捷)
Manufacturer Part
FCC0603B104K500CT
Supplier Footprint
0603
Value
100nF
*
]
"""
SQUARE_DRC = {"ok":True,"value":{"passed":False,"violations":[
 {"rule":"CHECKFLOATPIN","type":"warn","primitivesText":"R1.2 | R1.1 | R2.2 | R2.1 | C1.1 | C1.2",
  "primitives":[{"designator":"R1","name":"2"},{"designator":"R1","name":"1"},
                 {"designator":"R2","name":"2"},{"designator":"R2","name":"1"},
                 {"designator":"C1","name":"1"},{"designator":"C1","name":"2"}]}]}}

# Day12 修复后真机形态：[ ] 元件属性段与 ( ) 网络连接块共存（导线环短接，3 个网络）。
# 复刻 examples/day12-fixed/Netlist.net 尾部，用于回归“共存形态不得漏解析网络块、不得误报整元件未接入”。
FIXED_NET = SQUARE_NET + """(
$1N4
R1-2 FRC0603F1001TS-2 Passive
R1-1 FRC0603F1001TS-1 Passive
)
(
$1N6
R2-2 FRC0603F1002TS-2 Passive
R2-1 FRC0603F1002TS-1 Passive
)
(
$1N5
C1-1 FCC0603B104K500CT-1 Passive
C1-2 FCC0603B104K500CT-2 Passive
)
"""
FIXED_DRC = {"ok":True,"value":{"passed":True,"violations":[]}}

# Day12 补强 R002 跨文件比对：同一位号 BOM 与网表字段不一致。
# R1 封装 BOM=R0603 网表=0805（归一化后仍不同）；R2 立创料号不同；C1 数值写法不同（100NF vs 100nF 归一化相同，不应报）。
CROSS_BOM = """No.	Quantity	Comment	Designator	Footprint	Value	Manufacturer Part	Manufacturer	Supplier Part	Supplier
1	1	1kΩ	R1	R0603	1kΩ	FRC0603F1001TS	FOJAN	C2907002	LCSC
2	1	10kΩ	R2	R0603	10kΩ	FRC0603F1002TS	FOJAN	C2906982	LCSC
3	1	100nF	C1	C0603	100nF	FCC0603B104K500CT	FOJAN	C5137636	LCSC
"""
CROSS_NET = """PROTEL NETLIST 2.0
[
DESIGNATOR
R1
FOOTPRINT
0805
PARTTYPE
FRC0603F1001TS
Supplier Part
C2907002
Manufacturer Part
FRC0603F1001TS
Value
1kΩ
*
]
[
DESIGNATOR
R2
FOOTPRINT
R0603
PARTTYPE
FRC0603F1002TS
Supplier Part
C9999999
Manufacturer Part
FRC0603F1002TS
Value
10kΩ
*
]
[
DESIGNATOR
C1
FOOTPRINT
C0603
PARTTYPE
FCC0603B104K500CT
Supplier Part
C5137636
Manufacturer Part
FCC0603B104K500CT
Value
100NF
*
]
"""
CROSS_DRC = {"ok":True,"value":{"passed":True,"violations":[]}}

def check(name, bom, net, drc, expect_substrings, forbid=()):
    br,bd,bu = parse_bom(bom)
    nc,nn = parse_net(net)
    dv = parse_drc(drc)
    findings = run_rules(br,bd,bu,nc,nn,dv)
    joined = '\n'.join(f"{a}|{b}|{c}" for a,b,c in findings)
    print(f"\n=== {name} ===")
    for f in findings: print(" ", f)
    ok = True
    for s in expect_substrings:
        if s not in joined:
            print(f"  ❌ 期望命中但未找到: {s}"); ok=False
    for s in forbid:
        if s in joined:
            print(f"  ❌ 不应命中但出现: {s}"); ok=False
    print("  RESULT:", "PASS" if ok else "FAIL")
    return ok

allok=True
allok &= check("缺陷样例", DEFECT_BOM, DEFECT_NET, DEFECT_DRC,
    ["R001|严重|重复位号 R1","R001|警告|未标注 C?","R001|警告|BOM有网表无 R3",
     "R001|警告|网表有BOM无 C1","R001|警告|网表有BOM无 R2",
     "R002|警告|缺封装 R3","R002|警告|缺料号 R3","R003|警告|悬空 R2.2"],
    forbid=[])
allok &= check("正常样例", GOOD_BOM, GOOD_NET, GOOD_DRC, [],
    forbid=["R001","R002","R003"])

# 真机方括号元件段样例：解析器必须识别 R1/R2/C1 与封装/料号；BOM 全占位时只给提示不误报差集
print("\n=== 真机方括号样例 ===")
sq_br, sq_bd, sq_bu = parse_bom(SQUARE_BOM)
sq_nc, sq_nn = parse_net(SQUARE_NET)
sq_dv = parse_drc(SQUARE_DRC)
print("  网表元件:", sorted(sq_nc.keys()), "网络:", len(sq_nn))
for d in sorted(sq_nc):
    print("   ", d, sq_nc[d])
sq_findings = run_rules(sq_br, sq_bd, sq_bu, sq_nc, sq_nn, sq_dv)
for f in sq_findings: print("  ", f)
sq_joined = '\n'.join(f"{a}|{b}|{c}" for a,b,c in sq_findings)
if set(sq_nc.keys()) != {'R1','R2','C1'}:
    print("  ❌ 网表元件位号解析错误"); allok=False
if sq_nc.get('R1',{}).get('fp') != 'R0603' or sq_nc.get('R1',{}).get('supp') != 'C2907002':
    print("  ❌ R1 封装/料号解析错误"); allok=False
if sq_nc.get('C1',{}).get('fp') != 'C0603' or sq_nc.get('C1',{}).get('supp') != 'C5137636':
    print("  ❌ C1 封装/料号解析错误"); allok=False
if len(sq_nn) != 0:
    print("  ❌ 无连线工程不应解析出网络块"); allok=False
if "R001|提示|BOM 尚未标注正式位号" not in sq_joined:
    print("  ❌ 缺少 BOM 全占位提示"); allok=False
for bad in ["网表有BOM无 R1","网表有BOM无 R2","网表有BOM无 C1"]:
    if bad in sq_joined:
        print(f"  ❌ 不应误报: {bad}"); allok=False
if "R003|警告|悬空" not in sq_joined:
    print("  ❌ 缺少 DRC 悬空警告"); allok=False
if "整元件未接入网络" in sq_joined:
    print("  ❌ DRC 已报悬空的元件不应重复提示整元件未接入"); allok=False
print("  RESULT:", "PASS" if allok else "FAIL")

# Day12 修复后共存形态：[ ] 元件段 + ( ) 连接块，DRC 0 违规。
# 必须同时解析出 3 个元件与 3 个网络，且不得误报“整元件未接入网络”。
print("\n=== 真机共存样例（元件段+连接块，修复后） ===")
fx_br, fx_bd, fx_bu = parse_bom(SQUARE_BOM)
fx_nc, fx_nn = parse_net(FIXED_NET)
fx_dv = parse_drc(FIXED_DRC)
print("  网表元件:", sorted(fx_nc.keys()), "网络:", len(fx_nn), sorted(fx_nn.keys()))
fx_findings = run_rules(fx_br, fx_bd, fx_bu, fx_nc, fx_nn, fx_dv)
for f in fx_findings: print("  ", f)
fx_joined = '\n'.join(f"{a}|{b}|{c}" for a,b,c in fx_findings)
if set(fx_nc.keys()) != {'R1','R2','C1'}:
    print("  ❌ 共存形态元件位号解析错误"); allok=False
if len(fx_nn) != 3:
    print("  ❌ 共存形态应解析出 3 个网络连接块，实际", len(fx_nn)); allok=False
if fx_nn.get('$1N4') != ['R1.2','R1.1']:
    print("  ❌ $1N4 引脚解析错误:", fx_nn.get('$1N4')); allok=False
if fx_nc.get('R1',{}).get('fp') != 'R0603' or fx_nc.get('R1',{}).get('supp') != 'C2907002':
    print("  ❌ 共存形态 [ ] 段字段被连接块覆盖/丢失"); allok=False
if "整元件未接入网络" in fx_joined:
    print("  ❌ 已进网络的元件不应误报整元件未接入"); allok=False
if "R003" in fx_joined:
    print("  ❌ 修复后 DRC 0 违规且全部进网，不应出现任何 R003"); allok=False
print("  RESULT:", "PASS" if allok else "FAIL")

# Day12 补强 R002 跨文件比对：BOM↔网表同一位号封装/料号/数值不一致必须命中；
# 归一化后等价的写法（R0603 vs 0603、100nF vs 100NF）不得误报。
print("\n=== R002 跨文件比对样例（封装/料号不一致） ===")
cr_br, cr_bd, cr_bu = parse_bom(CROSS_BOM)
cr_nc, cr_nn = parse_net(CROSS_NET)
cr_dv = parse_drc(CROSS_DRC)
cr_findings = run_rules(cr_br, cr_bd, cr_bu, cr_nc, cr_nn, cr_dv)
for f in cr_findings: print("  ", f)
cr_joined = '\n'.join(f"{a}|{b}|{c}" for a,b,c in cr_findings)
for s in ["R002|警告|BOM与网表封装不一致 R1", "R002|警告|BOM与网表立创料号不一致 R2"]:
    if s not in cr_joined:
        print(f"  ❌ 期望命中但未找到: {s}"); allok=False
for bad in ["BOM与网表封装不一致 R2", "BOM与网表封装不一致 C1",
            "BOM与网表立创料号不一致 R1", "BOM与网表数值不一致 C1"]:
    if bad in cr_joined:
        print(f"  ❌ 不应误报: {bad}"); allok=False
print("  RESULT:", "PASS" if allok else "FAIL")

print("\n==== 总结果:", "ALL PASS" if allok else "HAS FAILURE", "====")
sys.exit(0 if allok else 1)
