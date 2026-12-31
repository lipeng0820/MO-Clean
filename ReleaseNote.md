<!--
================================================================================
MO-Clean（摩可灵）版本更新日志与版本号判定规范（ReleaseNote & SemVer Protocol）
--------------------------------------------------------------------------------
一、版本号递增判定规则（严格遵循 Semantic Versioning 2.0.0：MAJOR.MINOR.PATCH）
每次准备发版时，AI 助手须对照以下规则自动评估变更级别并向作者推荐下一版本号，
严禁机械地每次固定 +0.1：

1. PATCH 升级（x.y.Z -> x.y.(Z+1)，例如 1.0.0 -> 1.0.1）
   - 触发条件：缺陷修复（Bug Fix）、UI 样式/文案微调、单处链接或小交互优化、
     译文校对、性能小幅调优、打包脚本维护。
   - 判定标准：未引入新的独立功能模块或重大用户可见能力。

2. MINOR 升级（x.Y.z -> x.(Y+1).0，例如 1.0.3 -> 1.1.0）
   - 触发条件：新增显著功能模块或重要用户体验跃升，且保持向下兼容。
   - 典型示例：新增在线热更新机制、新增多国语言体系、重构系统权限统一授权中心、
     新增独立体检/清理模块、新增重要 AI 平台适配等。

3. MAJOR 升级（X.y.z -> (X+1).0.0，例如 1.4.2 -> 2.0.0）
   - 触发条件：架构级重构、全新视觉代际大改版、提高最低 macOS 系统版本要求、
     或存在不兼容的本地数据结构/配置迁移。

4. 预发布标签（可选）：灰度测试版使用 `vX.Y.Z-beta.N`（内置热更新比较器已支持
   正式版 `vX.Y.Z` > `vX.Y.Z-beta.N`）。

二、文档维护规范
1. 每次发版在文件最顶部倒序追加新版本章节，与 Info.plist 的
   CFBundleShortVersionString 及 Git Tag（vX.Y.Z）严格一致。
2. 变更分类统一使用（仅保留非空小节）：
   - ✨ 新增功能 (Added)
   - 🔧 优化改进 (Improved)
   - 🐛 问题修复 (Fixed)
   - 🛡️ 安全与隐私 (Security & Privacy)
   - ⚠️ 破坏性变更 / 升级须知 (Breaking Changes / Upgrade Notes)
3. 同步更新 README.md「版本发布记录」摘要，并在发布 GitHub Release 时附带
   经 Apple 公证的 `.dmg` 安装包与 SHA-256 校验值。
================================================================================
-->

# Release Notes — MO-Clean（摩可灵）

> 本文件记录 **MO-Clean（摩可灵）** 各正式版本的完整更新说明，随后续迭代持续同步维护。

---

## v1.5.0 — 2026-12-31

> **MO-Clean（摩可灵）正式迈入 macOS & Windows 11 双平台时代**：全新推出与 macOS 版界面与功能全面对齐的 **MO-Clean for Windows 11 (x64)**，完整内置六阶段 PowerShell 5.1 安全模式整机健康审计与四条安全铁律；建立 `Shared/parity-manifest.json` 双端同步架构与 GitHub Actions 自动发版流水线；同时彻底修复 macOS 与 Windows 应用内「检查更新」弹窗未解析 Markdown 的显示问题。

### ✨ 新增功能 (Added)

- **全新发布 MO-Clean for Windows 11 (x64)**
  - **1:1 Spatial Liquid Glass 视觉与全功能对齐**：提供深色曜石 / 浅色晨曦玻璃双主题、244px 丝滑折叠侧边栏、9 大核心功能模块、8 国语言实时热切换、可沿 Y 轴拖动防遮挡反馈球与两级克制启动自动更新。
  - **六阶段 Windows 11 安全模式只读审计引擎（严格兼容 PowerShell 5.1）**：
    - **阶段一（基线、空间真相与崩溃初筛）**：采集系统 Build、处理器队列、内存提交率（`Committed` vs `Commit Limit`）、NTFS 隐藏占位（`hiberfil`/`pagefile`/`WinSxS`/`SoftwareDistribution`）、VSS 卷影副本权限边界声明（绝不静默 UAC 提权）及崩溃转储与近 30 天关键事件（`41`/`1001`/`6008`/`4101`/`2004`/`1000`/`1002`）。
    - **阶段二（日志风暴、实时采样与 SSD 写盘大户）**：`Get-WinEvent -ListLog *` 元数据汇总 + 48 小时有界 Top 20 事件源、4 秒 `Get-Counter` CPU/写盘/进程创建速率采样、`Win32_Process.WriteTransferCount` SSD 写盘排行卡片与 SRUM 导出指引。
    - **阶段三（自启服务、计划任务与凌晨 `00:00~06:00` 时间线）**：全面盘点注册表 `Run/RunOnce`、第三方自动服务与 SCM 故障（`7000`/`7009`/`7031`/`7034`）、异常/空壳计划任务、`powercfg` S3/S0 睡眠与唤醒定时器，并还原近 7 天凌晨 6 小时逐时时间线排除异常远控。
    - **阶段四（硬件、RAID 兼容 SMART、电池、驱动与网络冲突）**：如实处理 Intel RST/VMD `BusType = RAID` 下的 SMART 权限边界并给出 `smartctl`/CrystalDiskInfo 复核方案；采集电池健康度、热节流 Event 37、Defender/TPM/Secure Boot/VBS 基线、虚拟显示驱动（`OrayIddDriver`/`GameViewer`）与有线/Wi-Fi/TUN（`Meta Tunnel`）跃点冲突。
    - **阶段五（卡死根因链与 5 大类限时僵尸垃圾）**：生成 Mermaid 因果图证据链，并以 2.5 秒单目录硬超时 + NTFS 符号链接防护安全盘点系统转储、GPU/剪辑缓存、旧更新包坟场（只读锁定 `C:\ProgramData\Package Cache`）、开发包官方清理命令（`npm`/`uv`/`scoop`/`pip`/`pnpm`/`go`）与跨盘核验残留。
    - **阶段六（P0/P1/P2 治理工作台、自动备份与量化验收）**：普通权限项在写入 `backup_YYYYMMDD\` 前置备份后安全执行；需管理员项严禁静默 UAC，透明交付可复制的 PowerShell 5.1 脚本与完整回滚命令；支持治理前后量化对比表与 Markdown 报告导出。
  - **Windows 版 Space Lens + 五层深度卸载与 Claude 全家桶移除**：支持 Sunburst / Treemap 空间透视、真暂停/恢复、Windows 回收站可逆删除；专门适配 Windows 路径清理 `AnthropicClaude`、`Claude-3p`、原生 CLI 多版本与 `.claude*`，主动隔离保护第三方 Cline（`saoudrizwan.claude-dev`）与 CherryStudio。
  - **AI 辅助诊断与零弹窗 DPAPI 密钥库**：支持本机官方 Antigravity ACP（`agy acp --sandbox`）与多模型 API / 本地 Ollama 左右互斥切换，发送前通过 `PrivacyRedactor` 本地脱敏 Windows 路径、主机名、IP 与 SID。
- **跨平台同步演进架构与 Windows CI 自动发版**
  - 新增 `Shared/parity-manifest.json` 与 `Shared/SYNC_PROTOCOL.md`，统一管理 macOS & Windows 版本号、功能映射与同步清单。
  - 新增 `.github/workflows/build-windows.yml`，在 `windows-latest` 自动执行 TypeScript 校验、Vitest 单元测试（含全量 PowerShell 5.1 语法与零静默 UAC 红线检查），并构建 `MO-Clean-<ver>-win-x64-setup.exe` 与免安装便携版 `.zip` 自动附挂至 GitHub Release。

### 🐛 问题修复 (Fixed)

- **修复 macOS 与 Windows 应用内更新日志未解析 Markdown 的问题**
  - macOS `AppUpdateSheet` 将原本的纯文本 `Text(release.releaseNotes)` 升级为内置中英文安全 **`MOMarkdownView`** 渲染组件，并适当拓宽更新面板阅读区（`560pt` × 最高 `260pt` 滚动区），标题、加粗、引用块、列表与行内代码胶囊均清晰呈现。
  - Windows 更新弹窗同步接入 `<MarkdownView />`，双端阅读体验保持一致。

### 🛡️ 安全与隐私 (Security & Privacy)

- **官方双平台安装包与校验（SHA-256）**：
  - **macOS 版（仅用于 Mac）**：`MO-Clean-1.5.0-arm64.dmg`（21.5 MB，Apple Silicon，Apple `Developer ID Application: PENG LI (PQU5QBQ649)` 签名），SHA-256：`6a5d96ab8a1c252729a92d8b92bc7e44461eef6c4bafe0ad1b18ab875ccf32cd`
  - **Windows 11 安装版（推荐）**：`MO-Clean-1.5.0-win-x64-setup.exe`（87.0 MB，标准用户级 NSIS 安装向导 · 零静默 UAC · 含桌面/开始菜单快捷方式与自带卸载程序），SHA-256：`d5e7a85ca508abcce85c223cb64a2ce6ce4626075b6788d05a5d4463b9aaf99a`
  - **Windows 11 便携版（免安装）**：`MO-Clean-1.5.0-win-x64-portable.zip`（120.8 MB，解压即运行 `MO-Clean.exe`），SHA-256：`b7739b495fffe4ed26461a16ba9b5b2d4e88169cee27e919c20514855c2b3226`

---

## v1.4.0 — 2026-12-29

> 推出 **五层证据链深度关联卸载引擎 v2** 与 **「专项深度卸载 · Claude 全家桶（Desktop + Claude Code）」**：用密码学同签名确权与声明式生态注册表取代传统浅层同名扫描，既彻底清退桌面端、后台伴生 App、本地虚拟机镜像（`claudevm.bundle`）与独立 CLI 多版本二进制，又严格隔离保护第三方无辜扩展（如 Cline、CherryStudio），零误杀、全可逆。

### ✨ 新增功能 (Added)

- **通用「五层证据链」深度关联卸载引擎 v2（惠及本机全部 macOS 软件）**
  - **增强型 Bundle DNA 提取**：同步索引主程序 `Info.plist`、内嵌 `PlugIns/*.appex`、`Frameworks/*Helper*.app`、`Library/LoginItems/*.app`、URL Schemes、Apple 签名 `TeamIdentifier` 与 `application-groups`，并新增 `/private/var/db/receipts/*.bom` 系统 PKG 安装清册反查。
  - **同签名后台伴生 App 发现**：自动扫描 `/Applications` 与 `~/Applications` 中与主程序**同 TeamID 且声明为后台/辅助程序（`LSBackgroundOnly` / `LSUIElement`）**的伴生应用（如 `Claude Code URL Handler.app`），同时严格不触碰同厂商其他独立主产品。
  - **变体目录两阶段强证据验真（彻底攻克 `*-3p` / `*-Beta` 等行业漏扫盲区）**：对带后缀的 `Application Support` 变体目录（如 `Claude-3p`）执行两阶段确权——必须通过内嵌可执行体 **Apple TeamID 同签名密码学验证** 或 **专属配置指纹验证** 才纳入清理，并通过跨目录同源继承自动带出对应 `Logs` / `Caches` 变体目录，彻底避免模糊前缀误杀。
  - **LaunchAgents / LaunchDaemons 内容级解析 + 完整系统碎片面补齐**：解析 `.plist` 内部 `Label`、`Program`、`ProgramArguments` 与 `AssociatedBundleIdentifiers`，移入废纸篓前先自动执行 `launchctl bootout` 优雅卸载；新增 `CrashReporter`、`DiagnosticReports`、`SyncedPreferences` 与 `sharedfilelist` 碎片扫描。
- **可扩展「专项深度卸载」框架 & 首套「Claude 全家桶（Desktop + Claude Code）」彻底移除方案**
  - 在「文件清理」顶部新增 **「专项深度卸载」** 入口，即使本机未安装桌面版 `Claude.app`、仅安装了独立 **Claude Code CLI**，也能一键扫描并彻底移除。
  - 完整覆盖官方桌面端、`Claude Code URL Handler.app`、`~/Library/Application Support/Claude-3p`（含 `vm_bundles/claudevm.bundle` 本地虚拟机镜像）、`~/.local/bin/claude`（受控软链接）、`~/.local/share/claude`（多版本原生二进制）、`~/.local/state/claude`、`~/.cache/claude`、`~/Library/Caches/claude-cli-nodejs`、`~/.claude` 与 `~/.claude.json*`。
  - 同步提供客观克制的 **安全与本地 VM 核验摘要**（只读检测 `umber-finch.bin` 痕迹与 `claudevm.bundle` 体积）、包管理器安装源检测（Homebrew Cask / npm / Bun 一键复制官方卸载命令）及 Shell 配置文件只读行号提示（不自动改写用户 `.zshrc`）。
- **四级透明分层确认面板 & 第三方防误杀明示保护**
  - 升级 `AppUninstallReviewSheet` 为四级分层视图（官方应用与伴生组件 → 官方 CLI/变体与缓存 → 官方个人配置与会话历史 → 用户文档与外部备份），每条记录均附带确权依据徽标（如「同签名确权」「CLI 多版本二进制」「Bundle ID 精确匹配」）。
  - 个人配置与会话历史（`~/.claude*`）在普通卸载默认不勾选并提供一键「含配置全选」切换，在 Claude 专项清理模式默认勾选且全部移入系统废纸篓可随时一键还原。
  - 主动识别并隔离保护第三方同名组件——如明确标注 `saoudrizwan.claude-dev` 实为第三方开源多模型扩展 **Cline**（非 Anthropic 官方）以及 **CherryStudio** 内置组件，杜绝按关键词盲删误杀。

### 🔧 优化改进 (Improved)

- **CLI / 虚拟机非 GUI 进程原子保护**：卸载执行前不再仅检测 GUI `.app` 运行态，同步精确匹配 `claude` / `claude-code` / `claudevm` 等底层进程，若正在运行则原子暂缓并支持一键优雅终止后整体移入废纸篓。
- **软链接（Symlink）安全移入废纸篓与原路径一键还原**：将 `FileTrashManager` 与 `TrashedFileRecord.stillInTrash` 升级为 `lstat` 软链接感知，避免移入废纸篓后的悬空 CLI 软链接被误判为空置记录，确保软链接本体（不穿透目标目录）与关联目录均可 100% 完整还原。

### 🛡️ 安全与隐私 (Security & Privacy)

- **官方签名与公证校验**：正式发行包 `MO-Clean-1.4.0-arm64.dmg`（含内嵌 `libimobiledevice 1.4.0` 动态库）经 Apple `Developer ID Application (PQU5QBQ649)` 深度签名并通过 Apple Notary Service 公证装订（Notarization ID: `6983d43a-ceb1-4167-ab0e-8f9c0ac3921a`）。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.4.0-arm64.dmg`：`02823df55f999fe62d8538021d3914bce85e78c06cd2e00a41983657951a5b4f`

---

## v1.3.1 — 2026-12-15

> 全面升级 AI 输出排版与 SSD 写盘取证阅读体验：内置面向中英文优化的原生 Markdown 渲染引擎，彻底消除「问问 AI 能不能删」及全部 AI 回复中的原始标记符号；移除界面冗余的「已持久化保存」提示；重构「SSD 异常写盘深度取证」卡片为条理清晰的可视化分级视图。

### 🐛 问题修复 (Fixed)

- **修复「问问 AI 能不能删」及全应用 AI 回复未解析 Markdown 直接输出原始符号的问题**
  - 在 `GlassDesignSystem` 中新增零依赖原生 SwiftUI Markdown 渲染组件（`MOMarkdownView` + `MOMarkdownParser`），支持标题、对齐编号有序/无序列表、行内代码胶囊（如 `.diag`、`ditto`）、代码块、引用块、Markdown 表格、分割线与链接。
  - 针对中文标点紧邻加粗（如 `**这是什么**：`、`**Antigravity**(及`、`**建议保留，不要直接清理**，`）专门规避标准 CommonMark 边界解析失效问题，并保护 `sqlite3_step`、`OS_dispatch_queue._syncHelper` 等系统下划线符号不被误解析为斜体。
  - 同步覆盖「安全干预工作台（AI 可行性复核）」「AI 辅助诊断（深度报告与上下文追问）」以及「iPhone 体检（逐项问问 AI、深度会诊与追问）」。

### 🔧 优化改进 (Improved)

- **重构「SSD 异常写盘深度取证」界面排版**
  - 精简卡片标题并引入右上角胶囊视图切换器（「7 天写盘排行」/「单进程告警」）与顶部 3 格核心概览 KPI 卡片（持续高写应用 / 7 天累计最高或更新循环异常 / 单进程超限告警），点击概览卡可直接切换视图。
  - **7 天高频写盘排行**：改用排名徽标 + 成因胶囊 + 写入占比热力条 + 右侧等宽列对齐（`7 天累计` / `单日峰值` / `高写 (≥8G)`），主次一目了然。
  - **单进程超限告警**：按进程自动聚合重复告警并展示 `×N` 次数徽标，统一采用易读单位（如 `8.59 GB`、`20s`），默认折叠 `<deduplicated_symbol>` 等底层热点调用栈与归属宿主 ID，点击任意行即可平滑展开深度技术细节。
- **精简 AI 可行性复核页脚信息**：移除面向用户展示的「已持久化保存 / Saved locally」冗余提示，仅保留克制的模型名与时间戳元信息（后台静默缓存能力保持不变）。

### 🛡️ 安全与隐私 (Security & Privacy)

- **官方签名与公证校验**：正式发行包 `MO-Clean-1.3.1-arm64.dmg`（含内嵌 `libimobiledevice 1.4.0` 动态库）经 Apple `Developer ID Application (PQU5QBQ649)` 深度签名并通过 Apple Notary Service 公证装订（Notarization ID: `be1f7c0b-abf5-44a5-8dbd-1ac845edab67`）。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.3.1-arm64.dmg`：`3b6aaa3db58a8db97e3c78ec50692ada8bcba864cec2251a0aa9460af512089a`

---

## v1.3.0 — 2026-12-14

> 推出 **SSD 异常写盘深度取证引擎**：支持按 macOS `Resource Coalition` 自动归并子进程写盘、通用检测 Electron/Squirrel `*.ShipIt` 自动更新每小时写盘死循环、解析单进程写盘超限告警与热点调用栈根因，并将近 7 天持续烧盘大户全链路接入五星平静评分、工作台整改建议与 AI 脱敏上下文。

### ✨ 新增功能 (Added)

- **通用 Electron / Squirrel `*.ShipIt` 自动更新死循环检测**
  - 只读扫描 `~/Library/Caches/*.ShipIt/ShipIt_stderr.log` 与 `ShipItState.plist`，精准识别“长期未重启导致每小时重复重写/解压安装包”的隐蔽烧盘陷阱（当近 24 小时出现 `≥ 4` 次 `install request` 且晚于最近一次安装完成时触发，重启更新完成后自动清零、零误报）。
  - 自动提取当前版本与待装版本（如 `2.38.0 → 2.40.0`）、24h / 7d / 历史累计空转次数与估算日均/累计 SSD 浪费量，并在工作台生成 `P0/P1` 温和退出重启指引（保守默认不勾选，支持手动 `Cmd+Q` 重启或授权执行）。
- **`Resource Coalition` 子进程写盘自动归属合并**
  - 升级 `LogForensicsProbe` 写盘解析器，同时兼容带 Bundle ID 与纯数字 Coalition ID，自动将 `ditto`、`ShipIt`、`bsdtar`、`copy-helper`、`WeTypeInstaller` 等子进程写盘归账至宿主应用，并在「24h SSD 写盘 Top 大户」中以直观胶囊标注子进程贡献（如 `Antigravity · 含 ditto 13.6G`）。
- **单进程写盘超限告警堆栈自动归因 & 近 7 天持续写盘趋势聚合**
  - 解析 `/Library/Logs/DiagnosticReports/*.diag` 单进程 `Event: disk writes` 报告的 `Writes`、`Duration`、`Resource Coalition` 与 `Heaviest stack`，自动识别 **LevelDB/LSM 后台压缩写放大**、**压缩包反复解压/打包**、**自动更新器缓存写入**、**SQLite 高频落盘**、**Mars Xlog 刷盘**、**mmap 索引重建** 等典型写盘模式。
  - 跨近 7 天聚合各应用总写入、高写天数（`≥ 8 GB/天`）、连续高写天数与峰值，自动区分系统正常任务（如 `backupd` / `diskimagesiod`）与第三方持续异常写盘大户，并在「日志与进程」新增 **「SSD 异常写盘深度取证」** 专属液态玻璃卡片。
- **评分、工作台与 AI 取证全链路接入**
  - `CalmRatingEngine` 不再仅查看单日第一名，综合评估活跃更新死循环与近 7 天所有非系统持续写盘大户，同步反映至「硬件与 SSD 寿命」与「日志克制与夜间静谧」维度。
  - `RemediationEngine` 为持续异常写盘大户生成锁定保护的 `P1/P2` 分根因治理建议（区分 LevelDB 写放大、更新器循环与缓存/数据库设置），并同步写入 Markdown 导出报告与 `PrivacyRedactor` AI 脱敏取证 JSON。

### 🐛 问题修复 (Fixed)

- **修复单进程写盘超限告警被误分类为 `"other"` 的缺陷**：此前 `SystemBaselineProbe` 仅凭文件名是否包含 `"disk writes"` 分类，导致 `Antigravity_*.diag`、`ditto_*.diag`、`WeType_*.diag` 等真正的单进程写盘超限报告全部漏计；现通过只读抽检文件前 1.5 KB 头部 `Event: disk writes` 精确识别，并将每日系统汇总 `disk writes_*.diag` 独立归类为 `diskWriteRollup`。

### 🛡️ 安全与隐私 (Security & Privacy)

- **官方签名与公证校验**：正式发行包 `MO-Clean-1.3.0-arm64.dmg`（含内嵌 `libimobiledevice 1.4.0` 动态库）经 Apple `Developer ID Application (PQU5QBQ649)` 深度签名并通过 Apple Notary Service 公证装订（Notarization ID: `106d1c68-f0e9-4a7e-8769-3c8e0f4e60dc`）。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.3.0-arm64.dmg`：`33545e728809fcd2891dcc47e302cc594c41efe8575df6bd9094c3b77918b96a`

---

## v1.2.1 — 2026-12-13

> 修复在线热更新完成后旧版本进程未能自动退出导致新旧双实例同时运行的问题，并在应用内与 FAQ 补全 Google Antigravity 官方 ACP 合规背书与一手直达链接。

### 🐛 问题修复 (Fixed)

- **修复应用内热更新后旧版本无法自动退出、新旧版本并存的缺陷**
  - **根因定位**：旧版热更新进入 `.installing` 阶段时，模态更新弹窗（`AppUpdateSheet`）仍处于展示态且挂有 `.interactiveDismissDisabled(true)`，macOS AppKit 会因此拦截并取消 `NSApp.terminate(nil)`；与此同时，独立热替换脚本在等待超时后未确认旧 PID 退出即继续替换并以 `open -n` 拉起新实例，导致新旧两个 `MO.app` 同时持续运行。
  - **彻底修复**：
    1. 应用端在热替换交接前先刷新 `UserDefaults`、优雅关闭托管的 `AntigravityACPClient` 子进程，并立即解锁与关闭全部活跃模态 Sheet（`isTerminatingForUpdate = true` + `showUpdateSheet = false` + `window.endSheet`），等待 180ms 后调用 `NSApp.terminate(nil)` 并配备确定性退出兜底（`exit(0)` / `_exit(0)`）。
    2. 守护热替换脚本加固为「优雅等待 4s → `SIGTERM`（2s）→ `SIGKILL`（2s）」逐级确认旧 PID 彻底退出后，再执行原子替换（含失败回滚）并以单实例方式 `/usr/bin/open "$TARGET"` 拉起新版，彻底杜绝双实例残留。

### 🔧 优化改进 (Improved)

- **应用内「Google 官方合规依据」快捷气泡与一手背书**：在「AI 辅助诊断」「首次引导 Step 2」及「iPhone 体检」的 Antigravity 接入面板中新增可点击的 **「Google 官方合规依据」** 液态玻璃气泡，清晰说明官方 ACP 许可边界与 MO-Clean 四重安全承诺，并直达 Google 一手官方链接（`antigravity.google/docs/faq`、`antigravity.google/docs/cli/acp`、`antigravity.google/terms`）。

### ⚠️ 升级须知 (Upgrade Notes)

- 本次热更新自动退出修复自 **`v1.2.1` 起生效**：若您当前正从 `v1.1.0` 或 `v1.2.0` 通过应用内热更新升级至 `v1.2.1`，由于执行替换的是旧版更新器，新版打开后若旧窗口仍在，只需手动退出旧窗口一次即可；从 `v1.2.1` 升级至未来所有版本均会干净自动退出并单实例重启。

### 🛡️ 安全与隐私 (Security & Privacy)

- **官方签名与公证校验**：正式发行包 `MO-Clean-1.2.1-arm64.dmg`（含内嵌 `libimobiledevice 1.4.0` 动态库）经 Apple `Developer ID Application (PQU5QBQ649)` 深度签名并通过 Apple Notary Service 公证装订（Notarization ID: `a8d8b52a-5d69-49fa-9708-ac08184c4bea`）。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.2.1-arm64.dmg`：`2ef661a0581c313b4b2b4d7d7da8d4fa5b486800292a4852e24c370e5cb94ccc`

---

## v1.2.0 — 2026-12-13

> 推出 **两级克制启动自动更新 UI** 与 **Google Antigravity 官方合规 ACP 一键接入（Gemini 4 Neon · Extra High）**，并重构 AI 接入页为极简互斥双模式切换体验；同时内置面向开发者与测试验收的本地测试模式及回环 Web 测试面板。

### ✨ 新增功能 (Added)

- **每次启动自动检测更新 + 两级克制提醒 UI**
  - 移除原有 6 小时启动节流，每次冷启动延迟 1.5s 静默查询 GitHub Releases 正式版列表，精确计算本地已落后正式版本数（`versionsBehindCount`），断网或限流时保持静默零打扰。
  - **第一级提醒（落后 1 个版本）**：左侧边栏左下角平滑切换为 **翡翠→晴空液态微光高亮胶囊**（含单次 45° 玻璃扫光与 3.2s 低频柔呼吸光点），**绝不弹窗**。
  - **第二级提醒（落后 ≥ 2 个版本）**：升级为 **鎏金→翡翠高光胶囊** 并在左下角正上方弹性浮现 **非模态液态玻璃引导气泡**（220pt 宽，随侧边栏平滑显隐，绝不遮挡主工作区）；点击「稍后提醒」或 `×` 后持久化记忆该版本，后续启动不再重复弹出气泡，仅保留一级高亮胶囊，直至更新的版本发布。
- **Google Antigravity 官方合规一键接入（`Gemini 4 Neon` · 官方 ACP 协议）**
  - 严格遵循 Google Antigravity 附加服务条款 Section 6（2026-12-01 修订版），通过标准 **Agent Client Protocol（ACP）** stdio JSON-RPC 2.0 驱动本机未修改官方 `agy acp --sandbox`，**绝不读取、复制或接触任何 OAuth 凭证文件**。
  - 强制启用 `plan` 只读规划模式、隔离空工作目录（`~/Library/Caches/MO/acp-workspace`）并自动拒绝任何非预期写权限回调；支持通过 `agy usage --json` 只读展示 Gemini 5h / 周剩余额度，空闲 5 分钟或应用退出自动回收进程。
  - 一键接入后，Mac 深度诊断、逐项「问问 AI 能不能删」、上下文追问及 **iPhone 体检 AI 会诊** 全部自动启用 **Gemini 4 Neon + Extra High**；未安装或未登录时提供克制的官网下载与「打开终端登录 (`agy login`)」引导。
- **全新左右互斥 AI 接入模式切换 UI**
  - 重构「AI 辅助诊断」与「首次引导 → Step 2」配置区为左右并排的 **「本机 Antigravity · 免 Key」** 与 **「API Key / 本地 Ollama」** 双模式卡片：选中态亮透高亮、未选中态柔雅去饱和置灰并保留单行状态摘要；下方仅展示当前激活模式的专属表单，自动记忆切回原 API 提供商与已保存密钥，彻底消除多层横幅堆叠。
- **可选本地测试模式与回环 Web 测试面板（`⌥⌘T` / `--test-mode`）**
  - 正常启动默认完全关闭（零端口监听、零调试 UI）；通过菜单栏 `⌥⌘T` 或 `--test-mode` 启动后，仅在 `127.0.0.1:19820` 开启本地液态玻璃测试控制台，支持一键 Mock 两级更新提示、Antigravity 全接入态、页面导航与 8 国语言排版验收。

### 🛡️ 安全与隐私 (Security & Privacy)

- **Antigravity 零凭证接触与只读边界**：MO-Clean 全程不接触用户 Google / Antigravity OAuth 令牌，绝不对官方运行时打补丁或充当模型代理；所有诊断请求均先经 `PrivacyRedactor` 本地脱敏。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.2.0-arm64.dmg`：`7b12f324c85372fed208b33a5479689da6ecaa5e90383119a62e1f564e4e2be2`

---

## v1.1.0 — 2026-12-12

> 重磅推出独立 **「iPhone 体检」** 模块：内置零外部依赖原生 `libimobiledevice 1.4.0` 通信框架，接入数据线即可在 Mac 端对 iPhone 进行免越狱只读深度体检、可视化存储/电池/硬件诊断、双轨空间减负清理（电脑代劳 + 手机端引导 + 本机旧备份清理）与脱敏 AI 并行深度会诊。

### ✨ 新增功能 (Added)

- **全新独立「iPhone 体检」工作台（零外部依赖 · 即插即用）**
  - 应用内打包自包含 `libimobiledevice 1.4.0`（`arm64`）与 6 枚重定位签名动态库至 `MO.app/Contents/Frameworks/`，无需用户安装 Xcode、Homebrew 或 Python，插上 USB 数据线并解锁信任即可直接体检；侧边栏全 8 国语言同步适配，实时展示 USB 连接状态与健康星级徽标。
- **极简可视化体检报告（存储构成条 + 电池与底层硬件圆环）**
  - **多段存储空间构成条**：直观拆分活跃 App、已卸载僵尸占位 App、媒体分析/书籍/日志、系统数据/未上报项、可回收缓存与真实即时空闲空间；自动标注被 iOS `installd` 跳过动态统计的超大容器（如微信），提示在手机端核对，消除“空间去哪了”盲区。
  - **底层电芯与硬件健康卡片**：原生读取 IORegistry `AppleSmartBattery` 与 `AppleEmbeddedNVMeController` 遥测，展示标称/实测容量（mAh）、循环次数、通电天数、实时与历史峰值温度、Panic / 异常断电（UPO）计数及 NVMe 闪存固件状态，并输出 4 维度反焦虑星级评分与 Markdown 体检报告导出。
  - **稳定性与系统日志透视**：一键抓取并解析设备 `JetsamEvent` 内存强杀（标注 SpringBoard 重启与最大内存占用进程）、`diskwrites_resource` 异常写盘告警、应用崩溃清单与 `Analytics` 电池直方图。
- **双轨空间减负清理与清理后自动复验**
  - **电脑端可代劳清理**：支持批量卸载已卸载占位 App / 闲置活跃 App、预览导出并清理开启文件共享（`UIFileSharingEnabled`）的 App 文档（默认先备份至 `~/Downloads/MO-iPhone-Backup`）、一键清理手机端诊断/崩溃日志、移除过期开发描述文件，以及扫描并将本机 Mac 历史 iOS 本地备份安全移入系统废纸篓；清理完成后自动重新体检并展示真实空间释放对比。
  - **手机端减负指南**：针对电脑端无法直接介入的超级 App 内部缓存、照片库与系统数据，按预计释放收益生成分步操作清单，支持逐项勾选追踪完成度。
- **基础功能与脱敏 AI 进阶会诊并行**
  - 不配置任何大模型即可离线完成 100% 体检与基础清理；接入已配置的 Gemini / OpenAI / uToken.me / Custom / Ollama 后，可在同一页面一键生成 **AI 深度会诊报告**、逐项调用 **「问问 AI 能不能删」**（结果本地持久化缓存）并进行多轮上下文追问。
  - 复用并扩展 `PrivacyRedactor` 生成结构化脱敏 JSON（自动剔除 UDID、设备名、序列号与个人文件名），发送前支持全文预览。
- **持久化诊断日志与内嵌日志查看器**
  - 新增全链路运行日志（自动脱敏 UDID，写入 `~/Library/Logs/MO/iphone-care.log` 且超 2 MB 自动轮转），界面内嵌可折叠 **「诊断日志」** 面板，支持一键刷新、复制与在 Finder 中定位日志文件。

### 🔧 优化改进 (Improved)

- **单会话极速握手与弱链 USB 自动重连容错**
  - 握手与磁盘摘要改用单次 TLS 会话按需读取快速键（绕开整域 `com.apple.disk_usage` 的 60 秒阻塞计算），实测握手耗时降至约 **0.09 秒**；`instproxy` 复用单条长连接，单独隔离超大容器并引入超时自动二分保护，防止单个超级 App 污染同批其他 App 的体积统计。
  - 针对 USB-C 扩展坞常见的瞬时链路重协商（`link change interrupt`），新增扫描中 9.5 秒断连防抖与全阶段 8 秒自动重连断点续扫机制；真正断连时明确提示原因与日志入口，彻底杜绝无提示静默中止。
- **内嵌动态库从内到外签名与公证管线升级**
  - 升级 `scripts/build_and_package_dmg.sh`，自动对 `Contents/Frameworks/*.dylib` 启用 Hardened Runtime 与安全时间戳逐一重签后再签主应用，确保 Apple Notary Service 公证与 Gatekeeper 校验一次通过。

### 🛡️ 安全与隐私 (Security & Privacy)

- **体检阶段 100% 只读**：所有 iPhone 硬件、存储、App 与日志读取均走苹果官方锁定协议只读通道，绝不越狱、不静默删除任何个人数据；所有破坏性操作均需显式二次确认。
- **零设备唯一标识外泄**：运行日志与 AI 脱敏载荷均不输出完整 UDID / ECID / 序列号。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.1.0-arm64.dmg`：`24ec55033d6c22c309ba8cd3b223084a416b98dff57c56300676d3a79b978031`

---

## v1.0.2 — 2026-12-09

> 聚焦完善「文件清理（Space Lens）」中的应用深度卸载能力：新增确定性应用关联文件索引、Spotlight 最后使用时间与启动次数筛选排序，以及系统废纸篓已清空记录自动同步移除。

### ✨ 新增功能 (Added)

- **应用关联数据深度清理与防误删审校（`AppArtifactDiscovery`）**
  - 基于 `Info.plist`、`PlugIns/*.appex` 与原生 `Security.framework` 代码签名 `Team ID` / `application-groups` 进行确定性指纹索引，精准收集应用关联的沙盒容器（`~/Library/Containers`）、组容器（`Group Containers`）、`Application Support`、`Caches`、`HTTPStorages`、`WebKit`、`Preferences`、`Logs`、`LaunchAgents` 与 Darwin 临时目录。
  - **跨应用共享容器保护**：自动识别并排除与其他仍在装应用共享的组容器，杜绝套件误伤；对 `~/Documents`、`~/Movies`、`~/Music`、`~/Pictures` 下的匹配目录归入「用户文档与媒体」分区并**默认保留（不勾选）**，由用户按需复核勾选。
  - 勾选应用点击「关联清理」或点击应用行右侧「查看关联数据与缓存」入口，即可弹出极简审校窗口按需勾选并统一移入系统废纸篓（支持原子防孤立：运行中的应用与关联容器共同暂缓，退出后一并处理）。
- **原生应用使用频率与闲置筛选（Spotlight 遥测）**
  - 原生读取 macOS Spotlight `kMDItemLastUsedDate`（最后使用时间）、`kMDItemUseCount`（启动次数）与系统本地化应用名（如 `微信`、`库乐队`）。
  - 浏览「应用程序」时新增 **`最久未用 ↑`** / **`启动次数 ↑`** 排序与 **`全部 / 90天未用 / 从未打开`** 快捷筛选，辅助快速识别长期闲置应用。

### 🔧 优化改进 (Improved)

- **废纸篓已清空记录自动移除**：在应用启动、切回前台及打开「废纸篓与原路径还原」弹窗时自动清理已在系统中清倒的失效记录，不再堆积无意义的「已被手动清空」历史条目；同步优化还原列表图标与精简文案。
- **沙盒容器权限提示**：未授予「完全磁盘访问」权限导致部分沙盒容器无法深入统计体积时，自动以 `≥` 标识并附带「前往授权」快捷入口。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.0.2-arm64.dmg`：`54542bef3519e5c689f2c5154f4460fd455a0e50671d4d84c869930fd885892b`

---

## v1.0.1 — 2026-12-08

> 聚焦修复「文件清理（Space Lens）」中移除 `/Applications` 应用程序时的 macOS 权限拦截与静默失败问题，引入访达/管理员原生提权移入废纸篓、运行中应用检测与可交互失败引导弹窗。

### 🐛 问题修复 (Fixed)

- **修复扫描「应用程序」后移入回收站无反应的问题**
  - 原先仅调用普通用户态 `FileManager.trashItem`，遇到 App Store / `.pkg` 安装的 `root` 属主应用或未授「App 管理」权限的 `.app` 包时直接触发系统权限拒绝，且报错文案未加 `⚠` 标志导致顶部误显示绿勾、界面看似毫无反应。
  - 现改为异步分层安全移除链路：普通文件继续秒级零打扰移入；遇到权限受限的 `.app` 或 `root` 属主目录，自动通过 **访达（Finder）批量安全移入废纸篓**（需要时拉起 macOS 原生 **Touch ID / 管理员密码** 确认），并精准记录废纸篓目标路径以保持**一键原路径还原**能力（还原 `root` 属主应用时亦支持管理员提权回写）。
- **新增移入前安全预检与可交互失败处理弹窗**
  - 移入前自动识别 **正在运行的 `.app` 应用程序**、**macOS SIP 保护项** 及 **MO 自身本体**（杜绝误删自身）。
  - 若任何项目仍被系统拦截或取消授权，不再静默忽略，而是立即弹出清晰的失败处理清单：逐项标明具体原因，并提供 **「退出运行中的应用并移入回收站」**、**「使用管理员密码移入废纸篓」**、一键直达 **「系统设置 → App 管理 / 自动化」** 及 **「在访达中定位」**。
  - 修复顶部状态提示条样式，所有告警/受限反馈均以醒目琥珀色告警条呈现；移入回收站执行期间在底部按钮显示实时进度指示，防止误触重连。

### 🔧 优化改进 (Improved)

- **完善 Hardened Runtime 授权配置**：为 `MO.entitlements` 补齐 `com.apple.security.automation.apple-events` 权限，并在 `Info.plist` 中新增 `NSAppleEventsUsageDescription` 中文用途说明，确保与访达/终端协作时系统授权弹窗文案清晰规范。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.0.1-arm64.dmg`：`0497738fb60266c82c5329d67d336efe1fc705034e322f89203ae5396673f223`

---

## v1.0.0 — 2026-12-08（首个正式版 / Initial Public Release）

> **系统故障 AI 定位 · AI 深度诊断 · AI 安全修复 · 本地磁盘可视化清理**  
> **MO-Clean（摩可灵）** 首个正式发行版，专为 macOS 15+（Apple Silicon）打造的原生 Swift 6 / SwiftUI 系统故障 AI 诊断修复与本地磁盘清理管家。

### ✨ 新增功能 (Added)

- **全屏品牌开场与「首次引导与授权」统一隐私中心**
  - 原生无标题栏全屏 10 秒品牌开场动画，支持随时重播或一键直达设置；提供「3 步引导 / 全部展开」双模式。
  - **业界最佳实践拖拽授权**：内置可拖拽的真实 `MO.app` 图标卡片、Finder 一键定位、路径复制（`⌘⇧G`）及切回窗口自动刷新，统一收口展示全部 4 项 macOS 隐私授权（**完全磁盘访问**、**App 管理**、**文件和文件夹**、**自动化 · 终端**）。
  - 右下角内置 **MO 官方图标悬浮反馈气泡**：支持**仅沿 Y 轴限位上下拖动**（防止遮挡界面按钮并持久化记忆位置），悬停平滑展开 **X** 与 **邮件** 双入口（邮件自动预填 `【MO问题反馈】` 主题与系统版本模板）。
- **防卡死只读系统体检与反焦虑 5 星健康评估**
  - 60 秒边界采样与只读探测，绝不卡死系统、不修改任何磁盘文件。
  - 五大深度体检板块：**硬件与 SSD 寿命（`smartctl`）**、**异常写盘与日志风暴取证**、**开机常驻与后台服务**、**系统基线与性能压力**、**无主缓存与残留垃圾**。
  - 支持多段 `Powerstats for:` 同进程写盘自动累加合并、精确十进制 GB 口径及**近 7 天 24 小时异常写盘报告切换**。
  - 反焦虑 5 星评分体系（`1.0–5.0 ★`）+ 结合个人使用习惯的「体验差距」温和解读。
- **可视化文件清理（空间透视 / Space Lens）**
  - 同步提供 **Sunburst 环形占比图** 与 **Treemap 矩形树图** 双视图，支持逐层下钻、面包屑导航及全选 / 单选 / 反选 / 清空。
  - 内置系统敏感路径保护清单，支持安全移入 macOS 系统回收站，并持久化记录删除历史以支持**一键原路径还原**。
  - 支持基于 `NSCondition` 的**真线程级暂停 / 原地恢复 / 瞬时中止**，暂停期间 CPU 与 SSD I/O 真实归零。
- **可插拔「AI 辅助诊断」与防误删审校**
  - 原生支持 **Google Gemini**、**OpenAI**、**uToken.me**、**自定义 OpenAI 兼容端点** 及 **本地 Ollama**，切换模型提供商自动精准匹配各自 API Base URL 与模型预设，内置一键「前往官网」快捷入口。
  - 填入 API Key 后提供「测试连通性」呼吸灯视觉引导与在线拉取 Model List 能力。
  - 所有发往云端模型的遥测数据均经 `PrivacyRedactor` 本地脱敏，支持发送前全文预览；支持逐项调用「问问 AI 能不能删」并持久化保存（可随时点「再问 AI 能不能删」刷新）。
- **安全干预工作台与执行回滚中心**
  - **五道防误删阀门**：跨卷应用在位核验、运行进程检测、用户资产隔离、官方包管理器清理指令、备份保险箱归档。
  - 每项清理动作均需独立验证本机 macOS 登录密码，并内置实时流式、可随时 `Ctrl-C` 中断的 PTY 终端控制台；自动生成清理前后对比报告并支持一键回滚。
- **依赖与插件中心**
  - 独立侧边栏管理 `Homebrew`、`smartmontools`、`ollama` 等外部运行依赖，支持完整性扫描、缺失补全、单独/全部更新与卸载；全部就绪时保持侧边栏零冗余徽标，仅缺失或有更新时提醒。
- **原生应用内在线热更新（GitHub Releases）**
  - 支持启动静默检查及左下角版本号 / 菜单栏「检查更新…」一键检测 `GitHub Releases` 最新版本。
  - 应用内实时进度下载 `.dmg`，强制校验 **SHA-256** 与 **Apple Developer ID（`PQU5QBQ649`）签名** 后，自动原子替换应用并重启（无需手动拖放 DMG；遇只读目录时自动优雅降级为打开已验签的精装 DMG）。
- **原生 Liquid Glass 界面与 8 国语言支持**
  - 纯 GPU 动画驱动的零卡顿可折叠侧边栏，支持 **8 国语言**（简体中文、English、日本語、Français、Русский、Español、Deutsch、한국어）及跟随系统自动切换；底部呈现 `MO v1.0.0` 与 `Powered by EZmodel`（点击直达 `https://ezmodel.cloud`）。

### 🛡️ 安全与隐私 (Security & Privacy)

- **启动零钥匙串弹窗**：API 密钥采用本地 **AES-256-GCM 加密保险箱**（`0600` 仅当前用户可读，密钥绑定本机硬件 UUID）静默读取，仅在用户主动点击「保存密钥」或「清空配置」时才与 macOS 系统钥匙串交互。
- **100% 本地只读体检**：所有探测阶段均不写入或删除任何用户文件；零埋点、零遥测上报。

### 💻 运行要求与安装说明 (Requirements & Installation)

- **系统要求**：macOS 15.0 (Sequoia) 或更高版本，Apple Silicon (`arm64`)。
- **签名与公证**：已使用 Apple 官方 `Developer ID Application`（Team ID: `PQU5QBQ649`）签名、开启 Hardened Runtime，并通过 Apple Notary Service 官方公证与离线票据装订（Gatekeeper 直接放行，零“无法验证开发者”警告）。
- **安装方式**：下载 `MO-Clean-1.0.0-arm64.dmg`，双击打开并将 `MO.app` 拖入 `Applications` 文件夹即可使用（双击安装包内网页版 `ReleaseNote.html` 可查看完整更新日志）。
- **可选依赖**：如需读取 SSD 底层 SMART 写入量与健康度，可在 App 内「依赖与插件」一键安装 `smartmontools`。
- **安装包校验（SHA-256）**：
  - `MO-Clean-1.0.0-arm64.dmg`：`fa628ee44672cdd49d31d322b6d68e48aa40d5835b2461522937c5035d1e71cf`

---

<!-- Future versions template:
## v1.0.1 — YYYY-MM-DD

### 🔧 优化改进 (Improved)
- ...

### 🐛 问题修复 (Fixed)
- ...
-->
