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
