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
