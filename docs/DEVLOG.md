# 开发日志 DEVLOG

> 本文件按时间倒序/正序追加每次开发的真实过程。规则：当天做完当天写，不事后补写；报错和踩坑保留，不删。
> 配套证据：命令返回 JSON 存 `docs/run-logs/`，导出产物存 `examples/`。

---

## 2026-12-04 Day1–Day4：环境搭建与 CLI 连接验证（仓库建立前）

- **目标**：装好嘉立创 EDA 专业版，跑通 `lceda-pro` CLI 与编辑器桥接，验证 `invoke` 能在工程内执行 JS。
- **做了什么**：
  1. 从官网下载页安装「嘉立创 EDA 专业版」`lceda-pro-windows-x64-4.1.123.exe`（注意不是右侧标准版，标准版无 CLI）。
  2. PowerShell 执行 `lceda-pro --help`，CLI 主程序版本 `JLCEDA Pro 4.1.100.53085c8e`。
  3. EDA 打开工程后 `lceda-pro doctor`，`connected:true`，`bridgeVersion:4.1.123.e61f456f`；`versionMatch:false` 可忽略（主程序与桥接版本字符串差异，不影响使用）。
  4. `lceda-pro session list` 拿到用户手动新建空白工程的会话（`origin:"user"`，`status:"alive"`）。
  5. `invoke --ext-uuid eda` 执行 `return 1 + 1` → `value:2`；再读 `sys_Environment.getEditorCurrentVersion()` 与 `dmt_Project.getCurrentProjectInfo()`，返回 `version:4.1.123`、`client:true` 与工程 uuid/name。
- **结果**：CLI ↔ EDA 桥接、会话、`invoke` 执行 JS、读取工程信息全部打通。
- **踩坑**：
  - 首次 `doctor` 为 `connected:false`，原因是 EDA 只开了登录窗/未进入编辑器；完全打开工程画布后恢复 `true`。
  - 浏览器在线版（pro.lceda.cn/editor）不支持 CLI 会话与桥接，必须用桌面客户端。
- **下一步**：在真实工程里放元件，用 CLI 导出 BOM 与原理图截图，验证"真实接入"最小闭环。

## 2026-12-04 Day5：CLI 导出 BOM 与原理图截图（最小真实闭环）

- **目标**：证明 CLI 能驱动真实工程产出磁盘文件（BOM CSV + 原理图 PNG），这是比赛"真实接入"的雏形。
- **做了什么**：
  1. GUI 放元件：半离线模式下左侧「常用库」搜具体立创料号（如 C21190）为空；改用顶部菜单「放置(P) → 器件/复用模块(P)...」（Shift+F）打开"立创商城"器件窗口，筛选 0603 封装，放置 1kΩ、10kΩ 电阻与 100nF 电容各 1 个，`Ctrl+S` 保存。
  2. BOM 导出：`invoke` 内 `getProjectsPaths()` 取工程目录 → `getCurrentProjectInfo()` 取原理图页 uuid → `openDocument` 拿 tabId → `sch_ManufactureData.getBomFile('BOM','csv')` → `await f.text()` → `sys_FileSystem.saveFileToFileSystem` 写 `BOM.csv`。
  3. 截图导出：`openDocument` → `zoomToAllPrimitives()` → 等待 2500ms → `getCurrentRenderedAreaImage(tabId)` 拿 blob → 写 `sch.png`。
- **结果**：
  - BOM：`ok:true, saved:true, size:584`，`C:/Users/王瑾瑞/Documents/LCEDA-Pro/projects/BOM.csv`，preview 含 3 行：100nF/C?/C0603/C5137636、1kΩ/R?/R0603/C21190、10kΩ/R?/R0603/C25804。
  - 截图：`ok:true, saved:true, size:41784`，`.../projects/sch.png`。
  - 回执存档：`docs/run-logs/2026-12-04-day5-bom.json`、`docs/run-logs/2026-12-04-day5-shot.json`。
- **踩坑 / 经验**：
  - **导出目录层级**：`getProjectsPaths()[0]` 实测为 `C:/Users/王瑾瑞/Documents/LCEDA-Pro/projects`（国内版目录名是 `LCEDA-Pro`，不是 `EasyEDA-Pro`）；`saveFileToFileSystem` 写到该目录**根下**，而 EDA 自己保存的工程文件夹在 `projects/New Project_2026-12-04_14-16-41/`（含 `.eprj3` 入口、`sch/`、`pcb/`、`panel/`）。验收导出文件要去 `projects` 根目录，不要只进工程子文件夹。
  - **位号带问号**：元件未手动标注时显示 `R?/C?`，BOM 仍正常导出；正式脚本可在放置后用 `SCH_PrimitiveComponent.modify()` 自动写位号。
  - **截图时机**：`zoomToAllPrimitives()` 后需等待约 2.5s 渲染完成再截取，否则可能截到空白/未刷新画面。
  - **会话生命周期**：`origin:"user"` 的会话是用户手动开的，不要对其执行 `session close --destroy`（会关掉用户窗口）；CLI 用 `open` 自建的会话用完才 `--destroy`。
  - `--code` 内 JS 为异步函数体，可直接 `return`/`await`；`--ext-uuid eda` 正式开发必带；路径统一用正斜杠 `/`。
- **下一步**：
  1. Day6 通读比赛完整规则，重点核对知识产权归属、开源协议、是否独家授权。
  2. Day7 报名立项（AI Agent 赛道，暂定「嘉立创 EDA 工程体检助手」/ `eda-project-health-check`），建 GitHub 公开仓库并完成首次 commit，把本日志与 run-logs 提交。
  3. 之后把 BOM/截图导出固化为可复用脚本（`scripts/export_bom.ps1` 等），并开始设计 3 个故意制造缺陷的测试工程。

---

## Day6：比赛官方规则核实（报名立项暂缓，先夯实技术底座）

- **目标**：投入开发前核对赛事硬规则，避免方向跑偏。
- **核实来源**：赛事官网、选题灵感库、CLI for AI 英文/中文文档（整理稿见仓库外 `Day6_官方规则核实.md`、`Day6_规则核对清单.md`）。
- **关键结论**：
  - 报名立项与作品提交为同一截止日 **2027-02-12**；每人仅可报名一次、仅提交一个项目、每个项目仅选一个赛道；须用本人嘉立创账号实名报名。
  - 硬要求：赛事期间新立项原创（不接受已有成品改名换壳）、真实接入嘉立创 EDA CLI 或 `.eprj3` 工程数据（不得预设假结果）、实际可用、GitHub 公开仓库 + 中文 README + 目标验收表 + ≥3 个可运行测试案例、完整演示视频、保留从启动阶段起的真实连续 Commit/PR。
  - 赛道：AI Agent（推荐，须接模型）/ 工具生态（CLI、插件、SDK、MCP、CI 脚本，按需接模型）。本项目首选 AI Agent 赛道，技术底座先按工具生态 CLI 自动化推进，后续再接模型。
  - 激励：特等 10 万×1（附 Offer、现场领奖）、金 2.5 万×2、银 1.5 万×4、铜 5 千×8、优胜 2500×20；前 60% 合格完赛得 150 京东 E 卡或 300 SMT 券二选一；所有完赛者得 100 元彩色 PCB 券。
  - 知识产权：参赛作品知识产权归创作者；参赛者授权主办方免费使用作品图片/视频/资料用于宣传展示；获奖作品若被删除或下架，主办方有权以官方名义重新上架、存档并注明原作者与来源。
- **决策**：用户明确「先不报名立项、按接下来的计划继续做」。同一截止日下晚报不影响资格，但不报名不能正式提交/评奖；为满足「赛事期间新立项 + 从启动起连续提交」，已先建 GitHub 公开仓库并连续 commit，建议 12 月中旬前完成报名立项（实名/电话由本人填写，助手不代填、不代提交）。
- **产物**：`Day6_官方规则核实.md`、`Day6_规则核对清单.md`、`报名立项_填写草稿.md`（草稿已备，待本人填实名/电话并提交）。

## Day8：GitHub 公开仓库建立与 Git 首次连续提交

- **目标**：满足「赛事期间新建 GitHub 公开仓库并保留从项目启动起真实连续 Commit」的硬要求。
- **做了什么**：
  1. GitHub 账号 `Benben-111X`（主邮箱已验证）新建 Public 仓库 `eda-project-health-check`（不勾 README/.gitignore/License，空仓库创建）。
  2. 本机安装 Git for Windows `2.56.1.windows.1`，配置 `user.name` / `user.email`。
  3. 仓库骨架（README 含 AC-01~AC-10 验收表与 TC-01~03 测试案例规划、LICENSE MIT、.gitignore、`docs/DEVLOG.md`、`docs/run-logs/` 两个 Day5 JSON、`examples/day5-minimal-loop/`）解压到 `C:\eda-project-health-check\eda-project-health-check`（Bandizip 多套一层同名目录，纯英文路径不影响 Git，暂不挪动）。
  4. `git init` → 首次 commit `8775155`（6 files, 290 insertions）→ `git remote add origin` → GCM 浏览器授权（页面显示 Authentication Succeeded）→ `git push -u origin main` 成功。
  5. 把 Day5 导出的 `BOM.csv`、`sch.png` 拷入 `examples/day5-minimal-loop/`，第二次 commit `5690710`（2 files, 4 insertions）并 push 成功（`8775155..5690710 main -> main`）。
  6. 网页配置 About 描述与 Topics（`ai-agents`、`cli`、`eda`、`hardware`、`lceda` 等；`easyeda-extension` 待改为 `easyeda`）。
- **踩坑 / 经验**：
  - Git Credential Manager 浏览器授权页绿色按钮一度灰色点不动，最终页面显示 Authentication Succeeded，未改用设备码。
  - 本地新增文件在 GitHub 网页看不到，是因为尚未 `git add/commit/push`；push 后网页才出现对应目录。
  - 本机仓库路径多一层同名目录（`C:\eda-project-health-check\eda-project-health-check`），不影响 Git 与脚本相对路径（脚本用 `$PSScriptRoot` 定位仓库根）。
- **下一步**：把 Day5 手动命令固化为 `scripts/` 可复用 PowerShell 脚本并真机验证，再提交。

## Day9：Day5 手动命令固化为可复用 PowerShell 脚本（三脚本真机通过）

- **目标**：把「手动敲 invoke 导出」沉淀为零基础可重复运行、可被 CI/Agent 调用的脚本，为后续 3 个缺陷测试工程与自动化体检打底座。
- **产物（`scripts/`）**：
  1. `Get-ActiveSession.ps1`：解析 `lceda-pro session list`，自动挑选 `alive` 且 `origin=user` 优先的会话；支持 `-SessionId` 显式指定与 `-AsJson` 只输出 sessionId（供其他脚本捕获）。
  2. `Export-Bom.ps1`：缺省自动调用 `Get-ActiveSession.ps1 -AsJson` 取会话 → 执行 Day5 验证过的 BOM 导出 JS → 完整 JSON 存 `docs/run-logs/<时间戳>-export-bom.json` → 把 `BOM.csv` 复制到 `examples/day5-minimal-loop/`，打印 ok/saved/size/预览。
  3. `Export-Shot.ps1`：同样自动取会话 → 打开原理图页、`zoomToAllPrimitives`、等待渲染、`getCurrentRenderedAreaImage` 截图 → 存 run-log → 复制 `sch.png` 到 examples。
  4. `scripts/README.md`：前置条件、脚本清单、用法、常见问题（执行策略/无会话/ok=false/ID 变化/编码）。
- **真机结果（2026-12-05，Windows PowerShell 5.1，EDA 会话 `480a899d-dd4b-4749-abe0-20c336b75632`）**：
  - `Get-ActiveSession.ps1` 表格模式列出 1 个 alive/user 会话并绿色自动选中；`-AsJson` 模式仅输出纯 sessionId。
  - `Export-Bom.ps1`：`ok:true, saved:true`，EDA 侧 `size:584`，复制到仓库的 `BOM.csv` 为 307 字节；run-log `2026-12-05-113049-export-bom.json`。
  - `Export-Shot.ps1`：`ok:true, saved:true`，`sch.png` 90966 字节（Day5 为 41784，差异来自 EDA 窗口/渲染区域尺寸与缩放，PNG 字节数随画面像素变化，非错误）；run-log `2026-12-05-113411-export-shot.json`。
- **踩坑 / 经验（PS 5.1 兼容，后续所有 .ps1 必须遵守）**：
  - **中文 .ps1 必须存 UTF-8 带 BOM（EF BB BF）**：无 BOM 的 UTF-8 被 PS 5.1 按 GBK 解码，中文注释乱码会引发 `ParserError: UnexpectedToken`（表现为 `} catch {` 附近「意外的标记 }」）。修复方式是给文件前置 BOM 头；修复版 `Get-ActiveSession.ps1` 为 4211 字节（旧无 BOM 版 4208）。
  - **默认执行策略 Restricted 拦截 .ps1**（PSSecurityException / UnauthorizedAccess）：当前窗口临时 `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`（关窗失效，不改全局）。
  - **捕获 CLI 中文输出需临时切 UTF-8**：`[Console]::OutputEncoding=[System.Text.Encoding]::UTF8` 后再 `& lceda-pro ... | Out-String`，`finally` 恢复；否则 run-log 与预览里的中文（如「富捷」）乱码。
  - **584 vs 307 字节之谜**：EDA 返回的 `size` 是内存 Blob 逻辑大小（含编码差异），落盘 CSV 为 UTF-8 实际 307 字节；脚本以复制后磁盘文件 `Get-Item.Length` 为准。Day8 仓库内 `BOM.csv` 307B 并非拷贝出错。
  - 多行命令粘贴会弹「您将粘贴包含多行的文本」警告，点「仍然粘贴」或分单行粘贴；控制台中文标题可能乱码（GBK 控制台），不影响 sessionId 捕获。
  - 脚本用 `$PSScriptRoot` 定位仓库根，不依赖当前工作目录；调用 `Get-ActiveSession.ps1` 用 `&` 并以正则从输出提取 GUID，避免杂散输出污染。
- **下一步**：
  1. 把 `scripts/`、两个 Day9 run-log、更新的 `sch.png` 与本 DEVLOG 一起 commit/push，使 GitHub 网页出现 `scripts/` 目录。
  2. 继续第 1 周清单剩余项；随后进入「3 个缺陷测试工程 + 体检报告」核心开发，并在 12 月中旬前完成报名立项。

## Day10：打通 DRC 检查与 Protel2 网表导出（两脚本真机通过）

- **目标**：在当前「3 个元件未连线」的最小工程上，用 CLI 跑通 `SCH_Drc.check` 与 `SCH_ManufactureData.getNetlistFile`，把 DRC 明细与网表作为 JSON/文件证据归档，为「工程体检助手」的缺陷采集层打底。
- **先核实本机真实签名（`lceda-pro doc api`，优先级高于官方文档示例）**：
  - `eda.sch_Drc.check(strict:boolean, userInterface:boolean, includeVerboseError:boolean)`，三参均 required、`isAsync:true`；`includeVerboseError=true` 返回 DRC 错误条目数组，`false` 直接返回布尔。官方建议 `sch_Document.save()` 后等待 8–10s 拓扑计算再 check。
  - `eda.sch_ManufactureData.getNetlistFile(fileName?:string, netlistType?:ESYS_NetlistType)` 返回 `File | undefined`，`isAsync:true`；官方示例 `getNetlistFile('嘉立创示例_网表','Protel2')`，可配合 `saveFileToFileSystem` 落盘；引脚编号重复等不满足导出要求时会抛错。
- **产物（`scripts/`）**：
  1. `Export-Drc.ps1`：自动取会话 → `sch_Document.save()` → 等待 `$SettleMs`（默认 8000ms）→ 一次 invoke 同时取 `check(true,false,true)` 明细与 `check(true,false,false)` 布尔 → JS 端归一化分级（fatalError/error/warning/other，兼容 `warn`/`warning`/`w` 等写法）→ 原始返回与加工结果存 `docs/run-logs/<时间戳>-export-drc.json` → 控制台打印布尔、分级计数与前 30 条明细。
  2. `Export-Netlist.ps1`：自动取会话 → 打开原理图页 → `getNetlistFile('Netlist','Protel2')` → `await f.text()` → `saveFileToFileSystem` 落盘到 EDA projects 目录 → run-log 存档 → 复制 `Netlist.net` 到 `examples/day5-minimal-loop/`。
  3. `scripts/README.md` 增加第 6/7 节用法。
- **真机结果（2026-12-05，会话 `480a899d-dd4b-4749-abe0-20c336b75632`）**：
  - **DRC**：`passed:False`，明细总数 1，分级 `warning:1 / other:0`；唯一违规 `CHECKFLOATPIN`（未连接引脚），控制台明细 `warning(warn) | CHECKFLOATPIN | R1.2 | R1.1 | R2.2 | R2.1 | C1.1 | C1.2`。run-log：`2026-12-05-122938-export-drc.json`（首跑，type=`warn` 被误归 other）、`2026-12-05-123655-export-drc.json`（分级修复）、`2026-12-05-124405-export-drc.json`（图元显示仍为裸数字的中间版）、`2026-12-05-124845-export-drc.json`（最终修复版，图元完整）。
  - **网表**：`Netlist.net` 2946 字节、`saved:true`、网络块数 7，已复制到 `examples/day5-minimal-loop/Netlist.net`（与 `BOM.csv`、`sch.png` 并列）；文件头 `PROTEL NETLIST 2.0`，含 R1/R2/C1 元件块与立创料号、封装、参数、数据手册链接等属性。
- **踩坑 / 经验（重要，供后续体检报告解析复用）**：
  - **本机 DRC 级别字符串是 `warn` 而非文档常见的 `warning`**：首版脚本只认 `warning`，把唯一一条违规归进 `other`。修复为 `normType()` 小写归一化，兼容 `fatalerror/fatal_error/fatal`、`error/err`、`warning/warn/w`。
  - **`primitives` 真实结构是对象数组，不是字符串数组**：诊断（JS 把原始结构写 `drc-diag.json` 后读回）确认元素为 `{primitiveId, sheet, designator, name}`，其中 `designator` 是位号（`R1/R2/C1`）、`name` 是引脚号（`"1"/"2"`）。早期一次 run-log 曾观察到 `["R?.2",...]` 字符串形态，故脚本对「字符串数组 / JSON 字符串 / 对象数组」三种形态都做兼容；对象形态按 `designator + '.' + name` 拼成可读图元（如 `R1.2`）。曾误取 `p.name` 导致控制台只剩裸引脚号 `2|1|2...`，已修正。
  - **明细对象还带 `net` 字段（网络名）**，已随 run-log 保存，后续可做「网络级」体检报告。
  - **位号口径之谜**：Day5 放置后 DRC 图元曾显示 `R?/C?`（未标注），Day10 保存并导出网表后诊断时 `designator` 已是 `R1/R2/C1`，与网表 `Designator` 一致；说明 EDA 在保存/导出过程中会自动标注位号，并非两套导出口径不一致。
  - **DRC 布尔与文档表述存在差异，以真机为准**：文档称「仅 warning 而无 error 时 `includeVerboseError=false` 可能返回 true」，但本机当前工程仅 1 条 `warn`，`check(true,false,false)` 仍返回 `false`。脚本不依赖该布尔，始终以 `includeVerboseError=true` 的明细数组自行分级，更稳健。
  - **`Netlist.net` 为 GBK/ANSI 编码**：PowerShell 5.1 `Get-Content` 默认按 UTF-8 读取会出现中文乱码（如 `1k惟`、`鐧囪`），但文件字节完好；脚本用 `Copy-Item` 原样归档不做转码，后续解析网表需按 GBK（`[System.Text.Encoding]::GetEncoding('GB2312')`）读取。
  - **诊断技巧**：当 CLI invoke 的 `$raw` 管道捕获为空时，可让 JS 用 `sys_FileSystem.saveFileToFileSystem` 把诊断对象写成 JSON 到 EDA projects 目录，再用 `Get-Content -Raw` 读回，绕开 stdout 捕获问题。
- **下一步**：
  1. 提交 `Export-Drc.ps1`、`Export-Netlist.ps1`、`scripts/README.md`、Day10 三个 DRC run-log、网表 run-log 与 `examples/day5-minimal-loop/Netlist.net`，commit/push。
  2. 进入核心开发：用 CLI 新建 3 个「缺陷测试工程」（未连线/位号重复/封装缺失等），跑 DRC+BOM+网表，产出第一版中文体检报告与跨文件一致性核对。

## Day11：第一版离线体检器 Invoke-HealthCheck.ps1（R001–R003，VM 全量自测通过）

- **目标**：把 Day5/Day10 已归档的 BOM、Protel2 网表、DRC run-log 三类证据解析成结构化数据，先落地最稳的 3 条体检规则，产出第一份中文 `reports/health-report-<时间>.md`。本脚本**不连 EDA、不改工程**，只离线读证据，可反复跑、可接 CI。
- **产物（`scripts/`）**：
  1. `Invoke-HealthCheck.ps1`（UTF-8 带 BOM，PS 5.1 兼容，零第三方依赖）：
     - **BOM 解析**：Tab 分隔 10 列（No/Quantity/Comment/Designator/Footprint/Value/Manufacturer Part/Manufacturer/Supplier Part/Supplier），按表头名取值（不依赖列位置，容忍缺列错位）；同料号合并行的 `Designator` 用逗号列举（如 `R1,R3`），用正则全局抽取合法位号；识别 `R?/C?` 未标注占位符并按占位符归并计数。
     - **网表解析（真机首检后重写）**：主路径按顶层 `[ ]` 元件属性段切分，用状态机按「标签行 → 下一非空普通行取值」配对 `DESIGNATOR/FOOTPRINT/PARTTYPE/VALUE/Supplier Part/Manufacturer Part` 等字段（大小写不敏感、兼容空值标签如 `Reuse Block` 后直接跟下一标签、兼容 `Manufacturer=FOJAN(富捷)` 值内英文括号、忽略段尾孤立 `*`）；无 `[ ]` 段时回退 `( )` 连接块解析（同行 `DESIGNATOR` 元件块 + 网络块，并从引脚反推元件集合）。GBK/ANSI 编码读取（UTF-8 严格解码失败回退 GB2312）。
     - **DRC 解析**：兼容 Export-Drc.ps1 加工版（`value.violations[].primitivesText/primitives`）与 CLI 原始版（`primitives` 字符串数组 / 对象数组 `{designator,name}`），取最新 `*export-drc.json`。
     - **规则引擎**：R001 位号重复/未标注/BOM↔网表不一致（严重/警告）；R002 BOM 缺封装/缺料号/缺数值（警告/提示）；R003 DRC `CHECKFLOATPIN` 悬空引脚 + 网表整元件未接入网络（警告/提示）。
     - **报告**：输出 `reports/health-report-<yyyy-MM-dd-HHmmss>.md`（总体结论、严重/警告/提示计数、输入概览、按级别排序的问题明细含定位/说明/修复建议、规则边界）与同名 `.json`（机读）；控制台打印摘要；退出码 0 全过 / 1 仅警告 / 2 有严重（CI 判失败）。
     - **`-Example` 内置缺陷样例**：在临时目录生成「重复 R1 + 未标注 C? + 缺封装/料号 R3 + 网表缺 R3/多 C1,R2 + DRC 悬空引脚」的最小证据，无需 EDA 即可自测；`-InputDir` 自动在 `examples/day5-minimal-loop` 找 BOM/网表、在 `docs/run-logs` 找最新 DRC；也可用 `-Bom/-Netlist/-Drc` 显式指定，`-NoWrite` 只打印不落盘。
  2. `tests/verify_logic.py`：VM 侧无 PowerShell 时的等价逻辑断言（缺陷样例 8 项命中、正常样例 0 误报），仅开发自检用，用户本机以 `.ps1` 为准。
  3. `scripts/README.md` 增加脚本清单行与第 8 节用法（含规则表、退出码、编码说明）。
- **VM 验证（pwsh 7.4.6 真实运行，非仅静态检查）**：
  - AST 解析零语法错误；`-Example` 端到端跑出「严重 1 / 警告 7 / 合计 8」，8 条问题与预期逐条一致，退出码 2；生成的 Markdown 报告结构完整、中文正常。
  - 用 Day5 真实未标注态 BOM（`C?/R?` 三行）单独体检，正确归并报出 `C?`、`R?` 两处未标注（退出码 1）。
  - Python 等价断言：缺陷样例 ALL PASS、正常样例 ALL PASS；真机首检修复后新增「高保真方括号样例」（GBK 编码、`[ ]` 三段、空值标签、厂商名含括号、无网络块、六引脚 DRC），三套样例合计 ALL PASS。
- **真机首检与网表解析修复（2026-12-05 13:17 首检 → 13:56 复测通过）**：
  - **首检现象**：用户本机 PS 5.1 用 `-InputDir examples\day5-minimal-loop` 对真实三件套首检，摘要「严重 0 / 警告 3 / 合计 3」（R?、C? 未标注 + R003 六引脚悬空），但报告「输入概览」显示 Protel2 网表「元件 0 个、网络 0 个」，与网表文件实际含 R1/R2/C1 矛盾。
  - **根因（读用户回传的 `Get-Content Netlist.net -Raw` 全文截图定位）**：嘉立创专业版真机导出的 `Netlist.net` 是 `PROTEL NETLIST 2.0` 头 + 3 个 `[ ]` 元件属性段，标签独占一行、值在下一行（`DESIGNATOR` 与中段 `Designator` 大小写混合且段内重复），全文没有 `( )` 网络连接块（当前工程只放元件、未连线，DRC 六脚全悬空印证）。修复前解析器只按圆括号深度切顶层块、且要求 `DESIGNATOR` 与值同一行，因此一个元件都没解析到。
  - **修复（PS 三处 + Python 同步）**：① `Parse-Netlist` 重写为 `[ ]` 属性段状态机主路径 + `( )` 连接块兜底，结果新增 `BlockFormat`、元件对象新增 `ManufacturerPart/Value`；② 4.3 BOM↔网表交叉核对增加「BOM 全为 `R?/C?` 占位（正式位号 0）而网表有正式位号」保护：跳过位号差集（否则会把 R1/R2/C1 误报成「网表有 BOM 无」），改发一条 R001 提示说明两份文件导出时点/标注状态不一致、建议重新标注后重导；③ 报告概览网表统计区分「元件>0 且网络=0（未连线/属性格式，正常）」与「元件=0 且网络=0（疑似解析失败）」两种措辞。
  - **VM 回归（pwsh 7.4.6 重装后真实运行）**：AST 零错误；`-Example` 仍为「严重 1 / 警告 7 / 合计 8」、退出码 2、报告落临时目录且不污染仓库 `reports/`；高保真方括号样例（GBK 网表 + 全占位 BOM + 六引脚 DRC）跑出「严重 0 / 警告 3 / 提示 1 / 合计 4」，JSON 网表 `components=3、nets=0、designators=[R2,C1,R1]`，新增 BOM 全占位提示、无误报差集、DRC 悬空命中且不重复提示整元件未接入；`tests/verify_logic.py` 三套样例 ALL PASS；脚本最终 41640 字节、UTF-8 BOM（`efbb bf`）。
  - **用户本机复测（PS 5.1，13:56）**：IWR 覆盖后 `dir` 显示 41640 字节，重跑真实三件套摘要「严重 0 / 警告 3 / 提示 1 / 合计 4」，四条逐条命中（R?、C?、R003 六引脚、BOM 全占位提示定位 C1/R1/R2），新报告概览正确显示「网表元件 3 个，网络 0 个（未解析到网络连接块；若原理图尚未连线则属正常，连通性以 DRC 为准）」。
- **踩坑 / 经验（供后续脚本复用）**：
  - **PowerShell 变量大小写不敏感，参数名与解析结果变量同名会互相覆盖**：参数 `-Bom` 与解析结果 `$bom` 是同一个变量，`$bom = Parse-Bom $Bom` 后入参路径被解析对象覆盖，导致下一次 `Parse-Bom $Bom` 收到对象报「Path 为 null」。修复：解析结果统一加 `Data` 后缀（`$bomData/$netData/$drcData`），参数路径保持 `$Bom/$Netlist/$Drc`。
  - **`$env:TEMP` 在 Linux pwsh 为空**：`Join-Path $env:TEMP ...` 报 null；改为 `$env:TEMP ?? $env:TMP ?? [IO.Path]::GetTempPath()` 跨平台兜底（Windows 本机 `$env:TEMP` 正常，不影响用户）。
  - **网表存在两种 Protel2 形态**：真机落盘是 `PROTEL NETLIST 2.0` + `DESIGNATOR/FOOTPRINT/PARTTYPE` 属性块（GBK），官方英文文档示例是 `(网络名 位号-引脚 ...)` 连接块；解析器必须两种都兼容，且连接块形态要能反推元件集合，否则 BOM↔网表核对会因「网表元件数 0」误报全部位号缺失。
  - **BOM 按表头名取值而非固定列序号**：样例数据行若漏写一列会整体错位，按 `$h['Designator']` 等表头名取值可免疫；这也是真机 BOM 列序稳定但仍建议按名取的原因。
  - **BOM 数据行号口径统一为「不含表头的序号」**（首条数据=1），避免重复位号提示与缺字段提示行号差 1。
  - **未标注占位符按文本归并**：同一 `R?` 出现多行时只报一条并注明数量，避免报告刷屏。
- **Day11 收尾（待提交）**：用户本机复测通过后，把 `Invoke-HealthCheck.ps1`、`scripts/README.md`、`docs/DEVLOG.md`、`tests/verify_logic.py` 与 `reports/` 下修复后的正确报告（`health-report-2026-12-05-135621.md/.json`）一并 `git add -A` 提交推送；首检错误报告 `health-report-2026-12-05-131701.*`（网表 0 元件的旧解析产物）不入库，DEVLOG 已留存根因与修复过程。
- **下一步（Day12）**：
  1. 用 CLI 新建/改造 1 个故意缺陷工程（位号重复或未标注、缺封装/料号、悬空引脚），导出三件套后跑体检，验证检出率与「修复建议 → 改 EDA → 重导 → 复检」闭环；随后推进 TC-02（BOM↔原理图/网表一致性，已部分实现）与 TC-03（缺封装/料号，R002 已覆盖 BOM 侧，待补网表封装比对）。
  2. 顺带核对 `Export-Netlist.ps1` 日志「网络块数 7」的计数口径（真机文件无 `( )` 网络段，疑似正则数到属性值内括号如 `FOJAN(富捷)`），改为按 `( )` 顶层块或 `[ ]` 段精确计数。
  3. 体检报告纳入 `reports/` 目录并随 Git 提交；README 验收表 AC-07 从 ⬜ 推进到 🚧/✅（待真实缺陷工程人工核对）。

## Day12：真实缺陷工程三件套验证 + Export-Netlist 四轮修复（修复前基线已立）

- **目标**：不再只靠 `-Example` 合成样例，用真实 EDA 工程（当前空白工程 `New Project_2026-12-04_14-16-41`，导出到独立目录 `examples/day12-defect/`，不覆盖 Day5 证据）造/复用故意缺陷，导出 BOM/网表/DRC 三件套跑体检，验证真实检出率与「修复 → 重导 → 复检」闭环，并补强脚本。
- **缺陷工程基线（修复前，2026-12-05 18:26 锁定）**：原理图仅放 R1（1kΩ）、R2（10kΩ）、C1（100nF）三个 0603 元件、未连线；EDA 已自动标注为正式位号且 BOM 料号/封装齐全（C2907002 / C2906982 / C5137636，封装 R0603/C0603），因此 R001（未标注/重复）、R002（缺料号/封装）在本基线**不命中（验证不误报）**；DRC `CHECKFLOATPIN` 报 6 个悬空引脚（R1.1/R1.2/R2.1/R2.2/C1.1/C1.2），R003 命中。
- **三件套归档（`examples/day12-defect/`，`dir` 目视确认）**：`BOM.csv` 307 B（14:31，EDA 侧 size 584 为含表头/换行的原始字节，磁盘副本为脚本处理后 307 B，差异同 Day5 已解释）、`drc.json` 357 B（18:19，从 `docs/run-logs/2026-12-05-181905-export-drc.json` 手动 `Copy-Item` 归档；Export-Drc.ps1 无 `-OutDir`，只写 run-logs）、`Netlist.net` 2946 B（18:26，Export-Netlist.ps1 复制，`saved:True`、网络连接块 0、元件属性段 3）。
- **体检结果（`reports/health-report-2026-12-05-182658.md/.json`）**：严重 0 / 警告 1 / 提示 0 / 合计 1，仅 `[警告] R003 DRC 报告悬空引脚（未连接） -> R1.2 | R1.1 | R2.2 | R2.1 | C1.1 | C1.2`。源码核对 `Invoke-HealthCheck.ps1` 4.5 节：网表侧整元件未接入网络的 R003 提示仅在「该元件无引脚进网络块且 DRC 未报该位号」时发出，DRC 已报 R1/R2/C1 时网表侧 3 条整元件提示被抑制，不重复刷屏；报告概览网表元件 3 个、网络 0 个（方括号属性段形态，连通性以 DRC 为准）。
- **Export-Netlist.ps1 四轮修复（VM 侧，最终 7532 B、UTF-8 BOM，CDN `https://aka.doubaocdn.com/s/H9SVPaqaef`，用户本机 IWR 覆盖后真机成功）**：
  1. **计数口径错误（第一轮）**：旧 `txt.match(/\(/g)` 数全文所有左括号，把属性值内 `FOJAN(富捷)`、`-55℃~+125℃` 等括号误计为网络块（真机无 `( )` 连接块却报「网络块数 7」）。改为状态机：方括号 `[ ]` 元件属性段深度内跳过圆括号，仅顶层 `( )` 块计 `netBlocks`，另按 `[` 计 `compBlocks`。
  2. **JS 内嵌英文双引号被 PS 原生 argv 吞掉（第二轮，作废）**：引入 `c==='"'` 字面双引号，而脚本以 `--code $js` 裸传变量，PS 5.1 向原生 exe 传参时内嵌 `"` 被当作 argv 定界符吃掉，JS 在第一个 `"` 处断裂，CLI 回 `FUNCTION_NOT_FOUND`（message 把整段 JS 当 function 名）。铁律：本批脚本 `--code` 内 JS 必须 0 个英文双引号（需要字符判断用 `String.fromCharCode(34)` 或避免）。
  3. **`//` 行注释在压单行后吞掉 return（第三轮，作废）**：脚本第 90 行把 JS 所有换行替换为空格再传参，而 JS 块内用了 `//` 行注释；`//` 只认换行结束，换行被压没后第一行 `//` 把其后全部代码（含计数循环与 `return {...}`）注释掉。EDA 实际执行到 `saveFileToFileSystem` 即结束、async 函数无 return，CLI 回 `{ok:true,value:null}`，脚本 `$v` 为 null、`$v.saved` 非 true、跳过复制且摘要全空。`node --check` 未抓到（注释掉 return 后包一层 async 函数仍语法合法）。
  4. **最终修复（第四轮，真机通过）**：JS 块内所有注释改为 `/* */` 块注释（正文也避免出现字面 `//` 字样，防朴素扫描误判），并修掉第二处漏网 `// 元件属性段数`；`$v = $envelope.value` 后新增 `if ($null -eq $v)` 守卫，invoke 成功但 value 为空时明确 `Write-Error` 并 `exit 1`（提示常见原因：压单行后 `//` 吞 return）；复制失败的外层 else 分支补 `exit 1`，不再静默走到摘要并 exit 0 假装成功。校验：`head -c 3` 确认 `efbb bf`、`wc -c`=7532；Python 提取 `$js` 块断言英文双引号=0；模拟 PS 压缩（`\r?\n`→空格）后先剥 `/* */` 再查残留 `//`=0、`return {dir:dir` 为活代码且位于所有块注释闭合之后；`node --check`（包 async 函数）通过。
- **待办（Day12 剩余）**：① 在 EDA 内修复 6 个悬空引脚（推荐导线真实连线，重导后应出现 `( )` 网络块并顺带验证连接块解析路径；或用无连接标记 NC 快速消除，注意 NC 后 DRC 干净但网表仍无网络块，4.5 节可能对 R1/R2/C1 各出一条信息级 R003 提示，属正常）；② 修复后导出到独立 `examples/day12-fixed/`（BOM/网表/DRC 三件套 + 手动归档 drc.json），复检预期连线方案 0 警告 0 提示，形成「修复前 1 警告 → 修复后 0」对照；③ R002 网表封装↔BOM 封装跨文件比对、报告前后 diff 等脚本补强（#13）；④ Day12 证据（三件套、182658 报告 md/json、截图、本 DEVLOG 段、清单状态、README 案例）git commit/push。

### Day12 收尾（2026-12-06）：导线短接修复闭环 + 体检器共存形态解析 bug 修复

- **真机修复操作（用户在 EDA GUI 完成）**：在原理图内用导线（快捷键 W）以 U 形/矩形环把 R1、R2、C1 各自的两个引脚短接（R1/R2 为绿色 U 形环、C1 为红色矩形环，红/绿仅为选中/导线显示色差异），Ctrl+S 保存。`Export-Drc.ps1` 两轮（run-log `2026-12-06-101337`、`2026-12-06-105132`）均 `passed:True`、`violationCount=0`、fatalError/error/warning/other 全 0，`CHECKFLOATPIN` 消失，证明导线端点确实吸附引脚、连接有效。
- **修复后三件套（`examples/day12-fixed/`）**：`BOM.csv` 307 B（10:39，三元件正式位号与料号封装不变，连线不影响 BOM）；`Netlist.net` 3183 B（10:43，`saved:True`、网络连接块 3、元件属性段 3；尾部标准 Protel2 `( )` 块：`$1N4`=R1-1/R1-2、`$1N6`=R2-1/R2-2、`$1N5`=C1-1/C1-2，块内器件型号带 `-1/-2` 引脚后缀，解析目标是行首 `位号-引脚`）；`drc.json` 160 B（10:51，0 违规，从 `docs/run-logs/2026-12-06-105132-export-drc.json` 手动归档）。
- **首检暴露体检器自身 bug（高价值发现）**：`Invoke-HealthCheck.ps1 -InputDir examples\day12-fixed` 生成 `reports/health-report-2026-12-06-112157.md/.json`，摘要严重 0/警告 0/**提示 3**/合计 3，三条均为 `[提示] R003 网表中该元件没有任何引脚接入网络 -> R2 / R1 / C1`。但网表尾部确有 3 个连接块、DRC 0 违规，属误报而非工程缺陷。
- **根因（Parse-Netlist 共存形态漏解析）**：`Parse-Netlist` 主路径先扫 `[ ]` 方括号元件属性段填充 `$components`，命中后 `if ($components.Count -gt 0) { $result.BlockFormat='component-block' }`，而 `( )` 圆括号连接块扫描与解析整段放在 `else` 分支内，导致「`[ ]` 元件段 + `( )` 连接块共存」（真机修复后新形态）时 `$nets` 恒为空；4.5 节用 `$Net.Nets` 构建 `connectedPins`，`$nets` 空则 R1/R2/C1 均不在 connectedPins，且 DRC 已无 `CHECKFLOATPIN` 明细（`$drcFloatDes` 空），第 568 行条件成立，误报 3 条整元件未接入。Python 版 `tests/verify_logic.py` 的 `parse_net` 同构：第 87–88 行 `if comps: return comps, nets` 提前返回，跳过 `( )` 块解析。
- **修复（PS + Python 双改，VM 三重验证）**：
  1. PS `Parse-Netlist`：把 `( )` 圆括号块扫描/连接块引脚解析从 `else` 提为与 `[ ]` 解析并列的**无条件步骤**；`( )` 内若出现同行 `DESIGNATOR` 元件块，仅当 `[ ]` 主路径未解析到该位号时才补充（保留 `[ ]` 段更完整的封装/料号/数值，不被覆盖）；「无元件时从连接块引脚反推元件集合」保留在 `$components.Count -eq 0` 分支；`BlockFormat` 改为有元件记 `component-block`、仅连接块记 `net-block`。
  2. Python `parse_net`：删除 `if comps: return comps, nets` 提前返回，`( )` 块无条件解析，`DESIGNATOR` 块同样只补缺失位号。
  3. `tests/verify_logic.py` 新增 `FIXED_NET`（`SQUARE_NET` 三段 `[ ]` 元件段 + `$1N4/$1N6/$1N5` 三连接块，复刻 day12-fixed 尾部）与 `FIXED_DRC`（0 违规），断言 `parse_net` 返回 comps={R1,R2,C1}、nets=3、`$1N4=['R1.2','R1.1']`、`[ ]` 段字段不被覆盖、`run_rules` 不产生任何 R003。
  4. 验证：`python3 tests/verify_logic.py` 全量 ALL PASS（含新增共存样例）；pwsh 7.4.6 AST `SYNTAX_OK`；`-Example` 基线不变（严重 1/警告 7/提示 0/合计 8、退出码 2）；用复刻 day12-fixed 三件套（正式位号 BOM + 共存网表 + 0 违规 DRC）跑修复版 PS，结果 **严重 0/警告 0/提示 0/合计 0、退出码 0**，报告概览「网表元件 3 个，网络 3 个」。
- **用户本机复检（2026-12-06 11:32，真机闭环）**：IWR 覆盖 `scripts/Invoke-HealthCheck.ps1`（41796 B，CDN `https://aka.doubaocdn.com/s/m5j3iB4emt`），`dir` 核对字节数一致；重跑 `.\scripts\Invoke-HealthCheck.ps1 -InputDir examples\day12-fixed` 生成 `reports/health-report-2026-12-06-113205.md/.json`，摘要 **严重 0 / 警告 0 / 提示 0 / 合计 0**，控制台「未发现首批规则覆盖的问题」。至此形成完整对照：修复前 day12-defect（DRC 6 引脚悬空、R003 警告 1）→ 修复后 day12-fixed（DRC 0 违规、体检 0/0/0/0），且体检器自身在真实共存形态下完成一次 bug 修复与回归。
- **Day12 剩余**：① R002 网表封装↔BOM 封装跨文件比对、报告前后两次 diff（#13，拿到真实前后对照证据后做）；② 把 day12-defect/day12-fixed 两套三件套、三份体检报告（182015/182658/112157/113205）、Day12 run-logs、本 DEVLOG 段、`tests/verify_logic.py`、修复版 `Invoke-HealthCheck.ps1`、清单状态与 README 案例一并 `git add -A` 提交推送，刷新 GitHub 确认 6 commits；③ 演示视频与 ≥3 测试案例在 Day13–14 及之后。

### Day12 补强（2026-12-06）：R002 跨文件一致性比对 + Compare-Reports 报告 diff

- **背景**：Day12 主线闭环（commit `1853c8b`，真机 day12-defect→day12-fixed 修复闭环、共存形态 bug 修复）后，按计划补两项补强：① R002 从「BOM 行内字段缺失」扩展到「BOM↔网表同一位号封装/料号/数值一致性」；② 新增独立报告对比脚本，把修复前后两份体检 JSON 做差量，量化「消失/新增/仍存在」。
- **R002 跨文件比对（`Invoke-HealthCheck.ps1` + `tests/verify_logic.py` 双改）**：
  1. PS 新增 `Normalize-CompareValue`：去空白、转大写；封装按 `^[A-Z]{1,4}(\d{4,5})$` 去掉 R/C/L/D 等贴片前缀只留尺寸（`R0603` 与 `0603` 归一化为同一封装），括号备注只取主体；料号/数值仅做空白与大小写归一化（`100nF` 与 `100NF` 视为相同）。
  2. `Invoke-Rules` 在 R002 行内缺失检查之后新增跨文件块：仅当 `$Bom.Exists -and $Net.Exists -and $Net.ComponentCount -gt 0` 时执行；先把 BOM 行按 `Designators` 展开成「位号→首个非空字段」映射（合并行/重复行补齐空字段），再遍历网表元件，按位号匹配。封装/立创料号/厂商料号「两边都有值且归一化后不等」发 R002 警告，数值不一致发 R002 提示；任一侧为空跳过（缺字段归行内缺失规则），位号差集仍归 R001，避免重复与占位态误报。
  3. `RuleMeta` R002 标题改为「BOM 字段缺失 / 网表-BOM 不一致」，`Render-Markdown` 第四节规则边界与脚本头注释同步补充跨文件口径。
  4. Python `run_rules` 同步实现 `bom_by_des` 展开与四项比对，新增 `norm_cmp`；`parse_net` 的圆括号 `DESIGNATOR` 元件块补充 part/name/supp/mfr/val 字段、连接块反推元件补全空字段，与 PS 对齐。
  5. `tests/verify_logic.py` 新增 `CROSS_BOM/CROSS_NET/CROSS_DRC` 样例：R1 封装 BOM=R0603 vs 网表=0805（归一化后仍不同，命中警告）、R2 立创料号 C2906982 vs C9999999（命中警告）、C1 数值 100nF vs 100NF（归一化等价，不得误报）；断言两条命中、四条不应命中。
- **Compare-Reports.ps1（新增，纯 PS5.1 零依赖，UTF-8 BOM，10068 B）**：
  - 参数 `-Before`/`-After`（必填）、`-OutDir`（默认 `reports\`）、`-NoWrite`；读两份 `health-report-*.json` 的 `summary` 与 `findings`，按指纹 `规则|级别|标题|定位` 分集合，输出「已消失（修复见效）/新增（回归）/仍存在」三类，控制台彩色列表 + 摘要计数变化（严重/警告/提示/合计增减），并写 `reports\health-diff-<时间戳>.md`。
  - 退出码：`0` 修复后无新增（全消失或仍有旧问题）、`1` 出现新增问题（回归）、`2` 参数/文件错误或 JSON 解析失败。注意 `$ErrorActionPreference='Stop'` 下 `Write-Error` 会抛异常使 `exit 2` 不执行，故错误分支改用 `Write-Host -ForegroundColor Red` 后 `exit 2`。
  - 真机 Day12 对照命令（用户本机）：`.\scripts\Compare-Reports.ps1 -Before reports\health-report-2026-12-05-182658.json -After reports\health-report-2026-12-06-113205.json`，预期「已消失 1 条 R003 悬空、新增 0、仍存在 0」，结论「修复闭环达成」。
- **VM 验证（pwsh 7.4.6，环境被重置后重新下载 deb 装回 `/usr/bin/pwsh`）**：
  - `python3 tests/verify_logic.py` 全量 ALL PASS（缺陷/正常/方括号/共存/R002 跨文件五组）。
  - PS `Invoke-HealthCheck.ps1` AST `SYNTAX_OK`；`-Example` 基线不变（严重 1/警告 7/提示 0/合计 8、退出码 2，跨文件比对未污染合成样例——样例网表为连接块反推元件、字段全空，跳过比对）。
  - PS 跨文件不一致样例（`/tmp/d12cross`）：命中 R1 封装、R2 料号两条警告，C1 归一化等价不误报，退出码 1。
  - PS 真机一致共存样例（正式位号 BOM + `FIXED_NET` 三 `[ ]` 段+三 `( )` 块 + 0 违规 DRC）：报告「网表元件 3 个、网络 3 个」，摘要 0/0/0/0、退出码 0，证明新规则对真机一致数据不误报。
  - `Compare-Reports.ps1` AST `SYNTAX_OK`；三组构造场景：修复闭环（消失 1，exit 0）、回归（新增 1，exit 1）、无变化（仍存在 1，exit 0）；缺文件 exit 2；Markdown diff 报告表格与三类明细渲染正常。
- **待用户本机执行**：IWR 覆盖 `Invoke-HealthCheck.ps1`（新 47559 B）、`tests/verify_logic.py`（新 20960 B）、`scripts/README.md`，新增 `scripts/Compare-Reports.ps1`，覆盖 `docs/DEVLOG.md`；先重跑 `day12-fixed` 体检确认仍 0/0/0/0（新规则不误报），再用 Compare-Reports 对比 182658→113205 出真机 diff，最后 `git add -A` 提交推送（提交信息由助手拟）。

### Day13（2026-12-06）：≥3 个可运行测试案例 + 一键回归 Run-Tests.ps1

- **背景**：赛事硬要求「GitHub 公开仓库 + 中文 README + 目标验收表 + ≥3 个可运行测试案例（README 写安装步骤、运行命令、各案例预期结果）」。Day11–12 已完成体检器与报告 diff，Day13 补齐可复现的自动化测试夹具与一键回归，把「人工跑真机」升级为「一条命令回归」。
- **新增 `test-fixtures/` 三案例（每案例 BOM.csv / Netlist.net / drc.json / expected.json）**：
  1. `case-a-floating-net`：按 Day12 真机 `examples/day12-defect`（修复前 0/1/0/1、R003 六引脚 R1.1/R1.2/R2.1/R2.2/C1.1/C1.2）结构与字段合成的等价夹具——三元件 BOM/网表齐全且字段一致，网表仅 `[ ]` 元件段无连接块，DRC `CHECKFLOATPIN` 报 6 悬空引脚。预期 `0/1/0/1`、退出码 1，仅 R003 警告，禁止 R001/R002。
  2. `case-b-duplicate-designator`：BOM 中 R1 跨两行重复（R001 严重）、`C?` 未标注（警告）、R3 仅 BOM 有（警告）；网表连接块含 C1/R2 但 BOM 无（两条警告）；DRC 0 违规。预期 `1/4/0/5`、退出码 2，命中 R001 严重 1 + 警告 4，禁止 R002/R003。
  3. `case-c-bom-missing-fields`：R2 行缺封装、缺立创/厂商料号、缺数值（R002 警告×2 + 提示×1），网表 R2 字段齐全且有 `( )` 连接块、DRC 干净。预期 `0/2/1/3`、退出码 1，禁止 R001/R003 与跨文件「不一致」。
- **新增 `tests/Run-Tests.ps1`（纯 PS5.1 零依赖，UTF-8 BOM）**：
  - 扫描 `test-fixtures/*/expected.json`，对每案例用 `Start-Process` 起子进程跑 `scripts/Invoke-HealthCheck.ps1`，显式 `-Bom/-Netlist/-Drc` 锁定夹具三件套（关键：不用 `-InputDir`，否则体检器会回退读 `docs/run-logs` 最新真机 DRC 造成串扰），`-OutDir` 指向案例 `.run/`（不用 `-NoWrite`，否则无 JSON 可读），跑完取该目录最新 `health-report-*.json`。
  - 四维断言：退出码（严重=2/仅警告=1/全过=0）、`summary` 四项精确相等、`mustContain`（rule/level 精确，location/title 子串、大小写不敏感）、`forbid`（rule 精确，可限定 titleContains）。控制台打印每案例实际摘要与 findings，彩色 PASS/FAIL 汇总；全过 exit 0、任一失败 exit 1、参数/环境错误 exit 2；支持 `-Case <目录名>` 单跑、`-Clean` 跑完删 `.run`。
  - 跨平台：Windows 子进程用 `powershell.exe`（用户本机 PS5.1 目标环境），非 Windows（VM 开发自检 pwsh）用 `$PSHOME/pwsh` 自身，同一脚本两端可跑。
- **VM 验证（pwsh 7.4.6，环境重置后重新下载 deb 装回）**：
  - 两脚本 AST 均 `OK`；`pwsh -File tests/Run-Tests.ps1` 三案例全 PASS（A `0/1/0/1` exit1、B `1/4/0/5` exit2、C `0/2/1/3` exit1），汇总「通过 3 个，失败 0 个」exit 0。
  - `-Case` 单跑 exit 0；`-Clean` 后 `.run` 删除；未知案例 exit 2。
  - 负向自检：临时把案例 A 期望 warning 改成 99，Runner 正确判 FAIL 并 exit 1（摘要不符），还原后复跑全绿，证明断言非「假绿」。
  - `python3 tests/verify_logic.py` 仍 ALL PASS（未改 Python 自检，PS Runner 为用户本机主回归）。
- **踩坑记录**：① 案例 C 初版 R2 行把厂商名 `FOJAN(富捷)` 误填进「Manufacturer Part」列（Tab 数错位/手数列失误），与网表 MPN `FRC0603F1002TS` 触发 R002 跨文件厂商料号不一致，被 `forbid` 正确捕获；改用 Python 按 10 列精确构造后，MPN 留空、Manufacturer 填厂商名，仅命中行内缺失。② Linux 无 `powershell.exe`，首跑 `Start-Process` 报「No such file or directory」，故加 `$IsWindows` 分支。③ 含中文 `.ps1` 必须 UTF-8 BOM，否则 PS5.1 按 GBK 解码乱码 ParserError（已用 `printf '\xEF\xBB\xBF'` 加 BOM 并 `head -c 3` 确认 `efbb bf`）。
- **文档同步**：`scripts/README.md` 新增「一键回归：test-fixtures 三案例（Day13）」章节（运行命令、三案例预期表、新增案例步骤）；本 DEVLOG 追加本段。
- **待用户本机执行**：IWR 下载新增 `tests/Run-Tests.ps1` 与 `test-fixtures/` 全部 12 个文件（或解压 Day13 夹具包），在仓库根目录 `Set-ExecutionPolicy -Scope Process Bypass` 后运行 `.\tests\Run-Tests.ps1`，确认三案例全 PASS 并截图；随后 `git add -A` 提交推送（提交信息由助手拟）。

### Day14（2026-12-06）：README 最终通读 + 本机三案例复跑 + 演示视频脚本

- **README 修订（用户本机提交 `de71386`，1 file +120/-46）**：把 Day13 后的仓库状态同步到验收表与快速开始——AC-05/06/07/09 标 ✅，AC-08/10 标 ⬜；补「路径 A 离线一键回归 / 路径 B 真机体检」双路径、三案例预期表、目录结构、MIT 许可与诚实限制；统一赛事话题 `#嘉立创EDA AI生态热身赛` 与长话题 `#嘉立创EDA CLI API AI硬件开发工具生态热身赛`。
- **本机复跑**：Windows PowerShell 5.1 仓库根 `.\tests\Run-Tests.ps1` 三案例 3/3 PASS（case-a `0/1/0/1` exit1、case-b `1/4/0/5` exit2、case-c `0/2/1/3` exit1），与 README 预期一致；随后 `git add -A`、commit `de71386`、push 到 origin/main 成功。
- **演示视频脚本**：产出 `Day14_演示视频脚本分镜.md`（S1–S10 分镜、官网视频三要求对照、异常处理、简介模板、2.5 分钟保底裁剪版），预留 S7.5 模型解读段待 AC-08 完成后补录。
- **支线（环境热身，非作品功能）**：用 CodeBuddy CN IDE（5.0.0，WeCom 登录，模型 Hy4 flash）安装官方 `easyeda/easyeda-cli-skill` 到 `C:\Users\王瑾瑞\.codebuddy\skills\easyeda-cli`，对本机 EDA 4.1.126 跑 `doctor` 全绿（connected:true/versionMatch:true），经 Agent 生成官网 555 呼吸灯练习工程 `555_Breathing_LiPo`（仅原理图）。排查「画布看不到长连线」：Agent 两轮自查确认连接方式为「引脚引出约 20 mil 实体短线 + 同名网络标签」，DRC 严格模式 true、违规列表 []、SW1.3/SW1.4 已显式 No-Connect；网络标签是 EDA 合法电气连接方式（前提是标签挂在导线/引脚上，同名标签被网表引擎视为同一网络），肉眼无长导线不等于漏连。验证记录存档于仓库外 `CodeBuddy_555热身_验证记录.md`，合规边界：官方练习仅作环境旁证，不计入本作品 AC-08。

### Day15（2026-12-06）：AC-08 启动——宿主技能骨架 + 可复现记录模板（先 B 后 A）

- **背景**：AC-08 为 AI Agent 赛道硬要求，官网口径（2026-12-06 重新 fetch 活动页确认）：AI Agent 赛道须接入模型，支持云端 API / Agent 宿主 / 本地模型；须提供可复现运行记录，至少验证一家厂商，每家注明模型名称及版本并附测试样例、预期结果、运行命令；同一作品版本同一组样例验证不同厂商只统计实测通过者；鼓励多厂商兼容性加分。用户在「云端 API（A）/ CodeBuddy 宿主（B）/ 先 B 后 A（C）」中尚未最终拍板，助手按最稳的 C 路线先做不依赖 API Key 的 B 部分，A 留作可选增强（已向用户说明：只做 B 合规，A 非必选，仅增强可复现性与加分）。
- **新增宿主技能 `.codebuddy/skills/eda-health-check/`（CodeBuddy/WorkBuddy 兼容 SKILL.md）**：
  1. `SKILL.md`：frontmatter `name/description`（触发场景覆盖 EDA 体检、报告解读、R001-R003、三案例回归）；规定先确认仓库根与 PS5.1 执行策略；工作流 A 离线三案例回归、工作流 B 体检器产出 JSON→读 `summary/findings`→按固定五段结构（总体结论/逐条解读/模型推断复核方向/复检闭环/运行元信息）输出；固定三案例样例与预期；AC-08 存档要求；只读本地、密钥不入库、不夸大替代 EDA DRC 等边界；常见问题（策略拦截、路径、退出码 1/2 非崩溃、模型与 JSON 不一致、技能未加载）。
  2. `references/samples.md`：固化 case-a/b/c 的输入命令、摘要/退出码、模型必答要点与存档勾选清单，保证「同一作品版本同一组样例」。
- **新增 `docs/model-validation/` 记录体系**：
  1. `README.md`：AC-08 六要素（模型名版本/样例/预期/命令/实际结果/结论）、B/A 两形态对比、固定样例总表、复现步骤、合规安全、厂商/宿主验证进度表（待实测填）。
  2. `host-codebuddy/README.md`：项目级（随仓库）与用户级（`~/.codebuddy/skills`）两种安装、`/skills` 自检、可直接复制的 case-a 指令（b/c 替换案例名）、每样例 6 类证据清单、模型版本记录口径、常见问题；`_TEMPLATE.md` 为宿主验证记录模板（环境/commit/样例/命令/实际结果/预期判定/复现方法）。
  3. `api/README.md`：云端 API 可选增强说明（DeepSeek/智谱/通义/Kimi 兼容端点与注册口径）、Key 仅环境变量读取与脱敏、计划中的 `scripts/Invoke-AiDiagnosis.ps1` 契约（PS5.1 零依赖 `Invoke-RestMethod`、UTF-8 BOM、body 按 UTF-8 字节发送、退出码 0/2）、多厂商加分顺序；`_TEMPLATE.md` 为 API 验证记录模板。
- **`.gitignore` 补强**：忽略 `docs/model-validation/**/secrets/`、`reports/`、模型验证运行时产物（`health-report.json`/`ai-response.json`/`screenshot-*.png`/`console-summary.txt`/`command.txt`），脱敏后的 `record.md`、`ai-response.md` 可手动保留；`.env`/`secrets/` 原有规则保留。
- **README 同步**：顶部状态改 Day15；第 5 层 Agent 层由 ⬜ 改 🚧（技能与模板就绪、待宿主实测）；环境要求区分宿主免 Key 与 API 需 Key；目录结构补 `.codebuddy/` 与 `docs/model-validation/`；AC-08 行改 🚧 进行中；新增「路径 C：AI 模型解读（AC-08，宿主形态，无需 API Key）」；限制第 3 条与下一阶段改为「宿主实测留证 + 可选 API 模块」。
- **待用户本机执行（B 路线闭环）**：① 用 CodeBuddy 打开仓库根，`/skills` 确认 `eda-health-check`；② 按 `docs/model-validation/host-codebuddy/README.md` 第 3 节依次跑 case-a/b/c 并让模型解读；③ 每案例按 `_TEMPLATE.md` 建记录文件夹，存命令/控制台/JSON/模型回答/截图（脱敏）；④ 回填 `docs/model-validation/README.md` 进度表与 README AC-08 状态；⑤ `git add -A` 提交推送。A 路线（云端 API）待用户决定是否注册厂商拿 Key 后再实现 `Invoke-AiDiagnosis.ps1`。

### Day15 续（2026-12-07）：B 宿主形态三案例实测通过，AC-08 宿主形态闭环

- **环境（本机实测）**：Windows 11 家庭版 中文版（`Win32_OperatingSystem.Caption`）、Windows PowerShell 5.1.26100.9818、git 2.56.1.windows.1；CodeBuddy CN IDE（图形对话面板，首启界面 5.0.0，精确 IDE 版本以「帮助/关于」为准），WeCom 登录；模型选择器界面标识 `Hy4 flash`（限免，倍率 0.00x），模型自报腾讯混元 Hy（Tencent Hunyuan Hy），宿主界面未暴露更精确底层版本号，按宿主形态如实记录。
- **技能加载**：CodeBuddy 打开仓库根（含 `.codebuddy/` 的一层）并信任作者后，图形面板 `/skills` 在「项目内（.codebuddy/skills）」分组识别 `eda-health-check`（用户级另有官方 `easyeda-cli`，互不影响）；无需用户级复制或重载。
- **三案例脚本层（终端，全绝对路径参数，Tee 落盘）**：
  1. `case-a-floating-net`：摘要 `0/1/0/1`、退出码 `1`，唯一 finding `[警告][R003]` 悬空引脚 `R1.2|R1.1|R2.2|R2.1|C1.1|C1.2`，与 `expected.json` 一致；
  2. `case-b-duplicate-designator`：摘要 `1/4/0/5`、退出码 `2`，`[严重][R001]` 重复位号 R1 + 4 条警告（R2/C1 网表有 BOM 缺、C? 未标注、R3 BOM 有网表缺），与 `expected.json` 一致；
  3. `case-c-bom-missing-fields`：摘要 `0/2/1/3`、退出码 `1`，`[警告][R002]` R2 缺封装、缺立创/厂商料号 + `[提示][R002]` R2 缺数值，与 `expected.json` 一致，无 R001/R003 及跨文件「不一致」误报。
- **三案例模型解读层（CodeBuddy 图形面板，固定指令 + 五段契约）**：每案例模型均准确复述 summary 与退出码（并说明 exit 1/2 是警告/严重态而非崩溃）、逐条覆盖 findings 的规则/级别/位置/修复建议、未编造 `expected.json` forbid 项、给出修复后重跑同一命令的复检闭环与运行元信息（宿主/模型/报告路径/时间/Tokens）；判定模型解读层 PASS。三案例均为「脚本层 + 模型解读层」双 PASS，总体实测通过。
- **证据入库**：`docs/model-validation/host-codebuddy/2026-12-07-case-{a,b,c}/` 各含 `command.txt`（体检命令 + 模型指令原文 + 宿主模型日期）、`console-summary.txt`（控制台摘要 + EXITCODE）、`health-report.json`（终端归档报告副本）、`record.md`（六要素验证记录，含环境/预期/实际/判定/复现方法）、`ai-response.md`（模型回答全文导出，复制带 Markdown 转义符 `\#`/`\-`/`\\`，GitHub 渲染正常，原样保留为真实导出）。截图 `screenshot-ai-response.png`/`screenshot-console.png` 含本机用户名/路径/企业微信信息，按 `.gitignore` 默认不入库，本地留存。
- **口径与备注**：① 模型回答元信息引用的报告时间戳（case-a 00:50:05、case-b 01:06:11、case-c 01:18:21）与终端归档报告（00:57:03、01:06:08、01:18:20）存在数秒至数分钟差异，系 Agent 在对话内自行重跑/读取最新报告所致，两者 summary 一致，记录以终端归档 `health-report.json` 为准；② 手动终端复跑须先 `Set-Location` 仓库根并用 `$root=(Get-Location).Path` 拼绝对路径，否则相对路径会被解析到用户主目录导致 `DirectoryNotFoundException`，且异常残留的 `$LASTEXITCODE=0` 不可信，须以正常跑完打印的 `EXITCODE=` 为准；③ `.gitignore` 收窄为仅忽略 `reports/`、`ai-response.json`、`screenshot-*.png`，放行证据目录五件套。
- **文档同步**：`docs/model-validation/README.md` 形态表与第 6 节进度表把 B 宿主 CodeBuddy CN + Hy4 flash 三案例标为 ✅ 实测通过；根 `README.md` 顶部状态、第 5 层 Agent 层、AC-08 验收行、限制第 3 条与下一阶段同步为「宿主形态已达标」。
- **遗留 / 可选增强**：① 三份 `record.md` 第 1 节 commit 哈希在首次 AC-08 提交后回填并二次提交；② 可选零 Key 多厂商兼容性加分：用 CodeBuddy 内置 Deepseek-V4.1-Flash / GLM-5.4 以同一 commit、同一组 case-a/b/c 复跑并各自建记录目录（是否消耗额度/需订阅以界面为准）；③ 可选 A 路线云端 API 独立模块（`scripts/Invoke-AiDiagnosis.ps1` 尚未实现，需用户本人注册厂商并配置环境变量 Key，助手不接触明文 Key）；④ 演示视频补录 S7.5 模型解读段。
