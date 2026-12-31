<div align="center">

# MO-Clean（摩可灵）

**macOS & Windows 11 双平台 AI 系统故障定位 · 深度健康审计 · 防误删安全修复 · 磁盘清理 · iPhone 深度体检工具**  
**Cross-Platform (macOS 15+ & Windows 11 x64) AI System Forensics, Safe-Mode Audit, Visual Disk Cleaner & iPhone Care**

[![macOS](https://img.shields.io/badge/macOS-15.0%2B%20(Apple%20Silicon)-0071E3?logo=apple&logoColor=white)](#系统要求)
[![Windows](https://img.shields.io/badge/Windows-11%20x64%20(PS%205.1%20Safe--Mode)-0078D6?logo=windows11&logoColor=white)](#windows-11-六阶段安全模式审计)
[![Notarized](https://img.shields.io/badge/Apple-Developer%20ID%20Notarized-15295B?logo=apple&logoColor=white)](#安装与热更新)
[![Languages](https://img.shields.io/badge/i18n-8%20Languages-6366F1)](#8-国语言与优雅交互)
[![Release](https://img.shields.io/badge/Release-v1.5.0-2E6BFF)](./ReleaseNote.md)

[核心 AI 闭环](#系统故障-ai-定位诊断与修复闭环) · [Windows 11 专属引擎](#windows-11-六阶段安全模式审计) · [本地磁盘清理](#本地磁盘可视化清理space-lens) · [iPhone 体检](#iphone-深度体检与双轨空间减负) · [快速安装](#安装与热更新) · [双端同步规范](./Shared/SYNC_PROTOCOL.md) · [版本日志](./ReleaseNote.md)

*Powered by [EZmodel](https://ezmodel.cloud) · 官网：[moe.900820.xyz](https://moe.900820.xyz)*

</div>

---

## 简介：什么是 MO-Clean（摩可灵）？

**MO-Clean（摩可灵）** 是一款支持 **macOS 15+（Apple Silicon 原生 Swift 6 / SwiftUI）** 与 **Windows 11（x64 · PowerShell 5.1 安全模式引擎 + Spatial Liquid Glass 桌面界面）** 的开源系统运维、深度健康审计、可视化清理与 iPhone 体检应用。

与依赖夸张红字制造焦虑或“一键盲删”破坏环境的传统清理工具不同，**MO-Clean（摩可灵）** 在 macOS 与 Windows 双端统一贯彻 **100% 只读边界取证探测 + 本地脱敏 AI 推理审校 + 五道防误删护栏 + 回收站/保险箱双重可逆回滚**，让每一次系统排障和磁盘瘦身都做到**查得清根因、看得懂风险、删得放心、随时可回退**。

---

## Windows 11 六阶段安全模式审计

**MO-Clean for Windows 11 (x64)** 保持与 macOS 版完全一致的 **Spatial Liquid Glass 视觉语言、9 大功能模块与 8 国语言切换**，并针对 Windows 11 底层机制（NTFS、ETW / 事件日志、SCM 服务、计划任务、Intel RST RAID 与双网卡/TUN 路由）深度定制：

- **四条安全铁律编入底层**：
  1. **先出方案，后只读，审批再改**：体检全程严格只读，**绝不静默调用 `Start-Process -Verb RunAs` 弹窗提权**；所有管理员级修复均透明交付可复制的 PowerShell 5.1 脚本与完整回滚命令。
  2. **Windows PowerShell 5.1 严格兼容与防卡死底线**：全量脚本通过单元测试校验（零 `&&`/`||`、零无上限递归、零 `chkdsk /f /r` 或只读期 `sfc/DISM`），单目录 2.5 秒硬超时 + 4 秒实时 `Get-Counter` 采样。
  3. **五道跨盘本地预检 + `backup_YYYYMMDD\` 前置备份**：同时核对 `C:\Program Files`、`D:\`、Scoop、注册表卸载项与 Appx，保护 `User/config/rules/mcp/saves` 及 NTFS 符号链接，优先调用 `npm`/`uv`/`scoop`/`pip`/`pnpm`/`go` 官方清理指令，并在禁用任何服务或计划任务前自动导出快照。
  4. **绝不盲目挪动个人大文件**：不触碰文档、桌面、下载、照片视频或项目源码；对 `C:\ProgramData\Package Cache` 仅作只读锁定提示，严禁盲删。
- **六阶段全景覆盖**：系统基线与 NTFS/VSS 权限边界 → 事件日志刷屏源 / 4s 实时采样 / SSD 写盘大户（附 SRUM 导出指引）→ 自启项 / 崩溃服务 / 空壳计划任务 / 凌晨 `00:00~06:00` 唤醒时间线 → 双 NVMe（如实兼容 Intel RST RAID 模式）/ 电池 / 热节流 Event 37 / 安全基线 / 虚拟显示驱动（`OrayIddDriver`/`GameViewer`）与有线/Wi-Fi/TUN 路由跃点冲突 → 卡死根因链（Mermaid 因果图）与 5 大类限时僵尸垃圾 → 治理前后量化验收对比与 Markdown 报告导出。
- **Windows 版五层深度卸载与 Claude 全家桶移除**：精准覆盖 `%LOCALAPPDATA%\AnthropicClaude`、`%APPDATA%\Claude-3p`、`%USERPROFILE%\.local\share\claude` 与 `.claude*`，同步隔离保护第三方 Cline（`saoudrizwan.claude-dev`）与 CherryStudio，100% 安全移入 Windows 系统回收站。

---

## 系统故障 AI 定位、诊断与修复闭环

当你的 Mac 出现 **「系统数据」莫名暴涨几十 GB、发热掉电、莫名卡顿、SSD 写入量异常飙升或后台进程反复崩溃** 时，MO-Clean（摩可灵）通过三段式 AI 协同闭环精准破局：

```text
[1. 60秒只读取证采样] ──▶ [2. 本地脱敏 AI 深度诊断] ──▶ [3. 五道护栏 + 可逆安全修复]
   定位异常写盘/日志风暴        跨指标关联根因 & 风险研判       问问 AI 能不能删 · 逐项鉴权 · 一键回滚
```

### 1. 系统故障 AI 定位（Fault Localization & Forensic Telemetry）
- **后台异常写盘与 SSD 寿命取证**：自动解析 macOS `/Library/Logs/DiagnosticReports` 中的 `Powerstats`，对同一进程的多段写盘记录自动合并累加，采用精确十进制 GB 口径展示 **近 7 天每日 24 小时 SSD 异常写盘 Top 排行**；配合 `smartctl` 读取 NVMe 磨损百分比、温度、累计写入量（TBW）与异常断电计数。
- **日志风暴与进程失控捕获**：严格只读采样 `/var/db/diagnostics` 统计、`logd` 隔离告警、实时 4 秒有界 `log stream` 速率与 PID `fork` 速率，快速定位空转耗电或疯狂刷日志的故障进程。
- **「系统数据」与常驻服务透视**：精准区分 APFS 真实数据、可清除空间、本地 Time Machine 快照（标注超 48 小时滞留快照）以及 `LaunchAgents / LaunchDaemons` 中的失效或高频重启服务。

### 2. AI 深度诊断（Pluggable AI Deep Diagnostics）
- **跨指标隐藏根因关联**：将只读采集的脱敏系统快照交由大模型进行深度因果推理，识别静态规则难以察觉的联动故障（例如“远控客户端守护进程异常重启 → 引发 `logd` 写盘风暴 → 导致 APFS 快照膨胀与 SSD 磨损加速”），并明确区分**真正影响体验的问题**与**完全不必折腾的正常常驻工具**。
- **多模型平台、官方 Antigravity ACP 与离线本地 AI 全兼容**：采用左右互斥双模式极简切换——本机已安装并登录 **Google Antigravity** 时，可通过 **官方 ACP 协议（`agy acp --sandbox` + `plan` 只读模式，零接触 OAuth 凭证）** 一键免 Key 接入 **`Gemini 4 Neon` + `Extra High`** 并实时查看配额；亦原生支持 **Google Gemini API**、**OpenAI**、**uToken.me**、**OpenRouter**、**自定义 OpenAI 兼容端点** 及 100% 离线的 **本地 Ollama**。

### 3. AI 辅助安全修复（AI-Guided Safe Remediation）
- **逐项「问问 AI 能不能删」**：在「安全干预工作台」中，面对任何未知的缓存目录、数据库、崩溃进程或启动项，都可一键让 AI 用通俗语言解释“它是什么、删了会不会丢数据或破坏环境、建议清理还是保留”；研判结果自动本地持久化，后续可按需点击「再问 AI 能不能删」刷新。
- **五道本地防误删护栏**：自动跨卷核验 `/Applications`、`~/Applications` 与 `/Volumes/*` 已安装软件、检测活跃进程、隔离 `User / Projects / userdata / rules / mcp` 等用户资产、优先采用 `npm / uv / brew` 官方清理指令，并对停用的系统配置文件自动归档至**回滚保险箱**。
- **逐项本机密码核验 + 可中断实时终端**：每执行一项修复前均重新校验本机 Mac 登录密码，在内置 PTY 终端中实时流式输出命令进度，任意时刻可一键 `Ctrl-C` 立刻打断；修复完成后自动复验并生成清理前后对比报告，支持一键瘦身 APFS 本地快照与配置一键还原。

---

## 本地磁盘可视化清理（Space Lens）

针对大文件定位慢、目录层级深、怕误删系统文件的痛点，MO-Clean（摩可灵）内置原生高性能 **Space Lens 文件清理模块**：

- **双视图逐层空间透视**：同步提供 **Sunburst 环形占比图** 与 **Treemap 矩形树图**，直观呈现真实 APFS 物理占用；点击区块逐层下钻，搭配面包屑导航、关键词筛选与按大小/名称/修改时间排序。
- **真线程级「暂停 / 恢复 / 瞬时中止」**：采用基于 `NSCondition` 的底层线程挂起控制，点击 **暂停扫描** 后后台线程立即释放 CPU 与 SSD 读写（零空转），随时原地继续扫描或毫秒级彻底中止。
- **灵活多选与 100% 可逆回收**：支持单选、全选、反选与一键清空，自动锁定 `/System`、`~/Library/Keychains`、`Mail`、`Messages` 等敏感系统路径防止误删；所有删除操作均安全移入 **macOS 系统回收站**（绝不静默粉碎），并持久化记录删除历史，随时支持**一键还原至原路径**。

---

## iPhone 深度体检与双轨空间减负

新增独立 **「iPhone 体检」** 页面，无需越狱、无需安装 Xcode 或 Homebrew，接入 USB 数据线即可在 Mac 上完成专业级只读健康诊断与空间瘦身：

- **内置原生零依赖通信框架**：将重定位签名后的 `libimobiledevice 1.4.0`（`arm64`）完整打包于 `MO.app/Contents/Frameworks`，开箱即插即用；单会话极速键值握手（约 0.09 秒），支持 USB 扩展坞闪断防抖与 8 秒自动重连续扫。
- **极简可视化体检仪表盘**：
  - **多段存储空间构成条**：拆解活跃 App、已卸载僵尸占位 App、媒体分析/日志、系统数据/未上报项、可回收缓存与真实即时空闲，自动识别并提示被 iOS `installd` 跳过动态统计的超大容器（如微信）。
  - **电池电芯与底层硬件圆环**：读取 IORegistry 底层遥测（循环次数、标称与实测满充 mAh、实时与历史峰值温度、Panic / 异常断电计数及 NVMe 闪存状态），并解析设备 `JetsamEvent` 内存强杀与 `diskwrites_resource` 异常写盘告警。
- **双轨空间减负清理**：
  - **电脑端可代劳清理**：批量卸载已卸载残留/闲置 App、导出备份或删除 App 共享文档、清理设备诊断日志、移除过期开发描述文件、以及将 Mac 本机历史 iOS 备份安全移入废纸篓；清理后自动复验并展示前后空间释放对比。
  - **手机端减负指南**：针对无法由电脑代劳的超级 App 缓存与照片库，生成按预计释放空间排序的手机端分步清单。
- **基础功能与脱敏 AI 并行 + 内嵌诊断日志**：零配置即可离线使用全部体检与清理能力；连接任意已配置 AI 模型后，可发送脱敏快照一键获取 **AI 深度会诊**、逐项 **「问问 AI 能不能删」** 与多轮追问；所有诊断步骤实时写入 `~/Library/Logs/MO/iphone-care.log`（自动脱敏 UDID），可在页面内一键查看或打开日志文件。

---

## 为什么选择 MO-Clean（摩可灵）？

| 对比维度 | **MO-Clean（摩可灵）** | 传统商业 macOS 清理工具（如 CleanMyMac / DaisyDisk 等） |
| :--- | :--- | :--- |
| **系统故障 AI 定位与诊断** | **支持**：跨日志、异常写盘、SMART、APFS 快照做 AI 根因关联诊断与上下文追问 | 仅提供静态规则扫描或磁盘占比视图，缺乏故障根因分析 |
| **防误删 AI 审校** | **支持**：逐项「问问 AI 能不能删」+ 五道防误删护栏 + 备份保险箱一键回滚 | 多为黑盒勾选“一键清理”，用户难以判断未知文件归属 |
| **本地磁盘可视化清理** | **支持**：Sunburst + Treemap 双视图、真线程级暂停/续扫、移入回收站并支持一键原路径还原 | 多数仅单一视图，且常缺少内置原路径一键还原记录 |
| **iPhone 深度体检与减负** | **支持**：内置零依赖 `libimobiledevice`、电芯/NVMe/存储/日志全景诊断 + 双轨清理 + 脱敏 AI 会诊 | 通常需单独购买付费手机助手软件 |
| **系统隐私与密钥体验** | **零启动弹窗**：AES-256-GCM 本地加密保险箱 + AI 请求前 PII 强制脱敏预览 + 支持本地离线 Ollama | 部分工具常驻后台守护进程或上传匿名遥测统计 |
| **系统权限引导** | **统一收口 + 拖拽授权**：应用内直接拖拽 `MO.app` 图标至系统设置列表，覆盖 4 项 TCC 权限 | 往往需要用户手动在 Finder 中层层查找应用路径 |
| **分发与更新机制** | **开源免费 · Apple 官方公证** · 每次启动自动检测 GitHub Releases + 两级克制液态微光提醒 + 验签无感热更新 | 付费订阅制，代码闭源 |

---

## 全模块功能一览

| 功能板块 | 核心能力 |
| :--- | :--- |
| **首次引导与授权** | 全屏品牌开场动画 + 统一系统隐私授权中心（可拖拽 `MO.app` 图标直拖系统设置，集中管理完全磁盘访问 / App 管理 / 文件与文件夹 / 自动化 4 项授权）+ 仅沿 Y 轴可拖动防遮挡的 MO 反馈气泡（X + 邮件）。 |
| **依赖与插件** | 独立管理 `Homebrew`、`smartmontools`、`ollama` 的完整性检测、一键安装、单更/全更与卸载；全部就绪时零冗余徽标。 |
| **体检总览** | 反焦虑 5 维度五星体验指数（`1.0–5.0 ★`）与体验差距解读，支持按开发/设计/常驻服务器等个人习惯抑制焦虑提示。 |
| **分板块体检清单** | 硬件与 SSD SMART、存储与 APFS 快照、日志风暴与近 7 天 24h 异常写盘、夜间唤醒与 Launchd 常驻、无主僵尸缓存五大临床视图。 |
| **文件清理** | Space Lens（Sunburst + Treemap）本地磁盘扫描、应用关联数据防误删清理、Spotlight 闲置筛选、真暂停/续扫、移入回收站并一键还原原路径。 |
| **iPhone 体检** | 零依赖内置原生通信驱动、可视化存储条与电池/NVMe 圆环、双轨清理（电脑端批量代劳 + 手机端引导 + 本机旧备份移入废纸篓）、脱敏 AI 并行会诊与持久化诊断日志。 |
| **AI 辅助诊断** | 左右互斥双模式切换：**本机 Antigravity 官方 ACP（免 Key 一键用 Gemini 4 Neon）** 与 **API Key / 本地 Ollama**（Gemini / OpenAI / uToken.me / OpenRouter / Ollama），`Extra High` 推理、脱敏载荷全文预览、深层诊断报告与实时对话追问。 |
| **安全干预工作台** | 五道防误删护栏、逐项「问问 AI 能不能删」、逐项本机密码验证、可随时中断的 PTY 实时控制台。 |
| **执行报告与回滚** | 清理前后系统指标量化对比、APFS 快照一键瘦身、备份保险箱一键恢复、Markdown 报告导出。 |

---

## 8 国语言与优雅交互

- **8 国语言实时热切换**：支持 **简体中文、English、日本語、Français、Русский、Español、Deutsch、한국어** 以及 **Auto（自动跟随系统语言）**，AI 诊断回复亦自动适配所选语种。
- **原生 Liquid Glass 丝滑体验**：纯 Swift 6 / SwiftUI 打造，GPU 驱动零卡顿折叠侧边栏，完美适配深色与浅色模式。

---

## 安全与隐私架构

- **100% 只读体检阶段**：系统诊断与空间扫描全程只读，绝不静默改动或删除任何文件；后台磁盘扫描支持 `NSCondition` 线程级挂起，暂停后零 CPU 与零 SSD 消耗。
- **启动零钥匙串弹窗**：API Key 默认加密存储于应用私有 **AES-256-GCM 本地保险箱**（`~/Library/Application Support/MO/.api_keys.vault`，`0600` 权限，密钥派生绑定本机 `IOPlatformUUID`），启动与切换页面绝不弹出系统钥匙串授权；仅在用户主动点击 **「保存密钥」** 时按需同步至 macOS 钥匙串。
- **发送前强制脱敏预览**：`PrivacyRedactor` 自动替换用户名、主机名、IP、邮箱、iPhone UDID/设备名与自定义敏感关键词，并在发送至任何云端大模型前提供完整脱敏 JSON 预览窗口；也可切换 **本地 Ollama** 实现 100% 离线诊断。
- **Antigravity 官方 ACP 合规接入**：严格遵循 [Google Antigravity 附加服务条款](https://antigravity.google/terms) 与 [Google 官方 FAQ](https://antigravity.google/docs/faq) 规则，通过官方 [ACP 协议（`agy acp --sandbox`）](https://antigravity.google/docs/cli/acp) 驱动本机未修改的官方运行时（强制 `plan` 只读模式、空工作目录隔离、拒绝非预期写权限回调），**零接触任何 OAuth 令牌或登录凭证**。
- **Apple 官方公证与热更新强验签**：正式发行包（含内置 6 枚 `libimobiledevice` 动态库）全部使用 Apple `Developer ID Application (PQU5QBQ649)` 签名、开启 Hardened Runtime 并通过 Apple Notary Service 官方公证与离线装订；应用内热更新每次启动静默检测并支持两级克制提醒，安装前强制核验 **SHA-256 + Developer ID 签名**，杜绝中间人篡改。

---

## 系统要求

### macOS 版
- **操作系统**：macOS 15.0 (Sequoia) 及以上 · **Apple Silicon（M1 / M2 / M3 / M4，`arm64`）**
- **可选扩展插件**（应用内「依赖与插件」一键管理）：`Homebrew`、`smartmontools`、`ollama`

### Windows 版
- **操作系统**：Windows 11（64 位 x64，支持 22H2 / 24H2 / 25H2，兼容内置 Windows PowerShell 5.1 普通权限运行）
- **可选扩展工具**（应用内「依赖与插件」按需安装）：`winget`、`scoop`、`smartmontools`（Intel RST RAID 模式 NVMe SMART 复核）、`ollama`、`libimobiledevice`

---

## 安装与热更新

### macOS：下载官方公证 DMG（推荐）

1. 前往 [GitHub Releases](https://github.com/lipeng0820/MO-Clean/releases/latest) 下载最新版 **`MO-Clean-1.5.0-arm64.dmg`**（Apple 官方公证，双击无安全拦截）。
2. 将左侧 **`MO.app`** 拖入右侧 **`Applications`** 即可完成安装。
3. 每次启动自动静默检测更新；点击左下角 **`MO v1.5.0`** 即可查看完整 Markdown 更新说明并一键验签热更新重启。

### Windows 11：下载安装版 EXE 或免安装便携版 ZIP

1. 前往 [GitHub Releases](https://github.com/lipeng0820/MO-Clean/releases/latest) 下载 **`MO-Clean-1.5.0-win-x64-setup.exe`**（标准用户级 NSIS 安装包，不静默请求 UAC）或 **`MO-Clean-1.5.0-win-x64-portable.zip`**（解压即用）。
2. 从源码运行与构建 Windows 版（Node.js 22+）：

```bash
cd Windows
npm ci
npm run typecheck && npm test && npm run build
npm run dist:exe   # 跨平台生成 Windows 11 安装版 MO-Clean-<ver>-win-x64-setup.exe（macOS 需先 brew install makensis）
```

### 方式二：从源码编译

环境要求：Xcode 16+（Swift 6 + macOS 15+ SDK）。

```bash
git clone https://github.com/lipeng0820/MO-Clean.git
cd MO-Clean

DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project MO.xcodeproj -scheme MO -configuration Release -arch arm64 \
  -derivedDataPath ./build build
```

### 正式签名、公证与精装 DMG 打包

项目内置一键编译、Apple Developer ID 签名、Retina 背景渲染、Markdown→HTML 更新日志生成、Apple 公证装订与 DMG 打包脚本 [`scripts/build_and_package_dmg.sh`](./scripts/build_and_package_dmg.sh)：

```bash
NOTARY_PROFILE="MO-Notary" ./scripts/build_and_package_dmg.sh
```

---

## 项目架构（双端 Monorepo 同步演进）

> 详见 [`Shared/SYNC_PROTOCOL.md`](./Shared/SYNC_PROTOCOL.md) 与 [`Shared/parity-manifest.json`](./Shared/parity-manifest.json)

```text
MO-Clean/
├── Shared/                            # 跨平台同步单一真相源（功能映射表 & 版本同步协议）
├── .github/workflows/
│   └── build-windows.yml              # GitHub Actions windows-latest 自动测试、打包 x64 EXE/ZIP 并挂接 Release
├── Sources/                           # macOS 15+ 原生 Swift 6 / SwiftUI 源码
├── Resources/                         # macOS 图标、Info.plist、权限与开场动画
├── Vendor/libimobiledevice/           # macOS 内置可重定位 arm64 iPhone 驱动
├── Windows/                           # Windows 11 x64（Electron + TypeScript + React + PS 5.1 安全引擎）
│   ├── electron/                      # 6 阶段只读探针、5-Gate 护栏、DPAPI 密钥库、Claude 卸载、ACP/AI 与更新器
│   ├── shared/                        # 跨进程类型与纯算法共享层
│   ├── src/                           # Spatial Liquid Glass UI（9 大模块、8 国语言、Markdown 渲染、Space Lens）
│   └── tests/                         # Vitest 单元测试（含 PowerShell 5.1 语法红线 & 零静默 UAC 自动校验）
├── scripts/                           # macOS 签名、公证、Retina DMG 打包脚本
├── ReleaseNote.md                     # 双端统一更新日志与 SemVer 规范
└── README.md
```

---

## 常见问题 FAQ

<details>
<summary><strong>Q1：macOS「系统数据」占用几十 GB 甚至上百 GB，MO-Clean（摩可灵）能帮我定位和清理吗？</strong></summary>

可以。macOS「系统数据」暴涨通常由 **APFS 本地 Time Machine 快照滞留、后台进程日志风暴（`logd`）、失控的应用历史数据库或大体积残留缓存** 引起。MO-Clean 会先用只读体检精准定位具体元凶，通过 **AI 深度诊断** 给出原因解释，再让你在「安全干预工作台」安全瘦身 APFS 本地快照（绝不触碰外接/NAS 备份）或清理已核验的无主缓存，并用 **Space Lens 文件清理** 逐层可视化排查大文件目录。
</details>

<details>
<summary><strong>Q2：使用 AI 定位与诊断时，我的隐私文件或本机信息会被上传到云端吗？</strong></summary>

不会上传任何个人文件内容。MO-Clean 发往 AI 的仅是结构化系统遥测摘要，且发送前强制经过本地 `PrivacyRedactor` 脱敏（自动替换用户名、主机名、敏感路径及你自定义的脱敏词），并支持在界面中逐字预览完整脱敏 JSON。如果你希望 100% 离线，可直接切换 **本地 Ollama** 模型完成全部诊断。
</details>

<details>
<summary><strong>Q3：用「文件清理」误删了文件怎么办？可以恢复吗？</strong></summary>

完全可以。MO-Clean 的文件清理**绝不直接物理粉碎文件**，所有选中项均安全移入 macOS 系统回收站，并在应用内持久化记录原路径——随时打开右上角「回收站与还原」即可**一键还原至删除前的原始路径**。系统级配置干预亦会自动归档至「回滚保险箱」。
</details>

<details>
<summary><strong>Q4：为什么我在系统设置的「完全磁盘访问权限」里看不到 MO.app？怎么授权最方便？</strong></summary>

这是 macOS TCC 机制的默认行为。在 MO-Clean 的 **「首次引导与授权」** 页面点击「打开设置」后，直接按住页面内的 **MO.app 图标卡片** 拖进系统设置列表并打开开关即可，切回 MO 窗口会自动识别并刷新为「已授权」。
</details>

<details>
<summary><strong>Q5：下载后的 DMG 会触发 macOS「无法验证开发者」或「已损坏」弹窗吗？</strong></summary>

不会。官方 GitHub Releases 发布的 `MO-Clean-1.4.0-arm64.dmg` 均经 Apple 官方 `Developer ID Application (PQU5QBQ649)` 签名、开启 Hardened Runtime 并通过 Apple Notary Service 公证与离线票据装订，macOS Gatekeeper 直接放行。
</details>

<details>
<summary><strong>Q6：后续有新版本需要重新去网页下载并手动拖动 DMG 吗？</strong></summary>

不需要。MO-Clean 内置原生 GitHub Releases 热更新引擎：点击左下角版本号或菜单栏「检查更新…」即可应用内下载、强制校验 SHA-256 与 Apple Developer ID 签名并自动热替换重启；仅在运行于只读磁盘等受限目录时才会自动降级打开已验签的精装 DMG。
</details>

<details>
<summary><strong>Q7：使用「iPhone 体检」需要越狱或额外安装 Homebrew / Xcode 吗？扫描安全吗？</strong></summary>

完全不需要越狱，也无需安装任何外部依赖。MO-Clean 已将签名公证后的 `libimobiledevice 1.4.0` 原生驱动内置于 App 包内，接入数据线解锁并点击「信任此电脑」即可使用。体检阶段 100% 只读，绝不改动手机上的个人照片或聊天记录；电脑端清理均需二次确认，共享文档清理默认先备份至本机 `~/Downloads/MO-iPhone-Backup`。若扫描中途出现 USB 扩展坞闪断，MO-Clean 会自动等待重连并记录脱敏日志至 `~/Library/Logs/MO/iphone-care.log`。
</details>

<details>
<summary><strong>Q8：在 MO-Clean 中一键接入本机 Antigravity 使用 Gemini 4 Neon 安全吗？符合 Google 官方条款吗？</strong></summary>

**完全安全且 100% 符合 Google 官方规则。** Google 官方 [Antigravity FAQ](https://antigravity.google/docs/faq) 明确指出：
> *"Running the unmodified Antigravity harness through its supported interfaces is permitted—including wrapping it with a third-party UI (for example, via Agent Client Protocol), calling it as a tool or subagent from another harness, using the Antigravity CLI in headless mode..."*

MO-Clean 的实现严格落在 Google 官方许可与文档规范内：
1. **标准官方 ACP 协议**：仅以子进程方式调用本机未修改的官方二进制 `agy acp --sandbox`，通过 stdio JSON-RPC 通信（与 Zed、JetBrains、VS Code 官方 ACP 插件完全同源）。
2. **零接触 OAuth 凭证**：MO-Clean 绝不读取、复制或透传任何 OAuth Token 或登录文件；登录认证、模型调用与个人配额完全由本机官方 Antigravity 运行时自行管理。
3. **只读沙箱安全边界**：强制设置 `mode = "plan"`（只读规划模式）、锁定空工作目录 `~/Library/Caches/MO/acp-workspace` 并自动取消任何非预期写权限回调；绝不改装为 API 代理或供多人共享。
4. **个人 Google 账号安全保障**：官方 FAQ 亦明确说明，即便是触犯红线的第三方工具也仅影响 Antigravity 访问权限且提供申诉通道，绝不牵连整个 Google 账号。

**Google 一手官方文档与政策链接（可随时点击核验）：**
- [Google Antigravity 官方 FAQ（第三方软件与 ACP 合规条款原文）](https://antigravity.google/docs/faq)
- [Google Antigravity 官方 ACP Server 指南（`agy acp`）](https://antigravity.google/docs/cli/acp)
- [Google Antigravity 官方编辑器与第三方界面 ACP 集成文档](https://antigravity.google/docs/ide/extensions/acp)
- [Google Antigravity 附加服务条款（Additional Terms of Service）](https://antigravity.google/terms)
- [Agent Client Protocol (ACP) 开放协议规范](https://agentclientprotocol.com)
</details>

---

## 版本发布记录（Release Notes）

> 完整更新记录及后续版本 Semantic Versioning 判定规范见本地文档：[`ReleaseNote.md`](./ReleaseNote.md)

### `v1.5.0`（2026-12-31）

- **正式发布 MO-Clean for Windows 11 (x64)**：以与 macOS 版完全一致的 Spatial Liquid Glass 视觉与 9 大板块架构，完整落地 **Windows 11 六阶段安全模式整机健康审计引擎**、四条安全铁律（严禁静默 UAC、严格兼容 PowerShell 5.1、2.5 秒单目录硬超时与 `backup_YYYYMMDD\` 自动备份）、5-Gate 跨盘预检、透明可复制管理员脚本与完整回滚命令、Space Lens 可视化清理及 Windows 版 **Claude 全家桶五层深度卸载**。
- **建立双端 Monorepo 同步协议与自动化构建流水线**：新增 `Shared/parity-manifest.json`、`Shared/SYNC_PROTOCOL.md` 及 `.github/workflows/build-windows.yml`（`windows-latest` 自动执行 PowerShell 5.1 红线测试并打包 `MO-Clean-<ver>-win-x64-setup.exe` / 便携版 `.zip` 附挂至同一 GitHub Release）。
- **修复 macOS 与 Windows 应用内更新日志未解析 Markdown 的问题**：macOS `AppUpdateSheet` 全面接入原生中英文安全 `MOMarkdownView`（并同步扩宽阅读区），Windows 端同步内置 `<MarkdownView />`，彻底告别原始 Markdown 符号外露。

### `v1.4.0`（2026-12-29）

- **通用五层证据链深度关联卸载引擎 v2**：新增同 Apple TeamID 后台伴生 App 发现、变体目录两阶段密码学/配置指纹确权（精准识别 `Claude-3p` 等带后缀扩展目录及其同源日志）、Launchd plist 内容级解析与 `bootout`、PKG 收据反查、`CrashReporter` / `DiagnosticReports` / `sharedfilelist` 补全，以及 `lstat` 软链接安全回收与还原。
- **「专项深度卸载」& Claude 全家桶（Desktop + Claude Code）彻底清理**：支持独立扫描并分层清除 Claude Desktop、URL Handler、本地 VM 镜像（`claudevm.bundle`）、原生 CLI 多版本二进制与隐藏配置，附带客观隐私自检、包管理器/Shell 只读提示与非 GUI 进程保护；主动隔离保护第三方开源扩展 Cline（`saoudrizwan.claude-dev`）与 CherryStudio 内置组件，零误杀、全可逆。

### `v1.3.1`（2026-12-15）

- **原生 Markdown 渲染全覆盖**：内置中英文标点安全、保护系统下划线符号的原生 SwiftUI Markdown 渲染器，彻底解决「问问 AI 能不能删」、AI 辅助诊断报告及 iPhone 体检 AI 回复中原始 `**` / `` ` `` 符号外露的问题；同时移除 AI 可行性复核页脚冗余的「已持久化保存」提示。
- **「SSD 异常写盘深度取证」UI 重构**：新增顶部 3 格核心概览 KPI 卡片与「7 天写盘排行 / 单进程告警」胶囊视图切换；7 天排行加入写入占比热力条与等宽列对齐；单进程告警按进程聚合 `×N` 次数、统一 GB / 秒级可读单位，并将底层热点调用栈收纳入点击展开抽屉。

### `v1.3.0`（2026-12-14）

- **SSD 异常写盘深度取证引擎**：新增按 `Resource Coalition` 自动归并 `ditto` / `ShipIt` 等子进程写盘、单进程 `Event: disk writes` 告警堆栈自动归因（识别 LevelDB 写放大、更新器解压循环、SQLite 高频落盘等）、通用 `*.ShipIt` 自动更新死循环检测与近 7 天持续写盘大户聚合。
- **全链路接入评分、工作台、AI 取证与界面**：在「日志与进程」新增「SSD 异常写盘深度取证」卡片与子进程归属胶囊，修复单进程写盘超限告警漏分类 Bug，并把持续异常写盘与更新死循环接入五星平静评分、工作台 `P0/P1` 治理项及 AI 脱敏取证 JSON。

### `v1.2.1`（2026-12-13）

- **修复应用内热更新后旧版本无法自动退出、新旧双实例并存的问题**：热更新切换前主动解锁并关闭带 `.interactiveDismissDisabled` 的模态更新面板、释放托管子进程，并增加确定性退出兜底；同时加固热替换守护脚本（优雅等待 → `SIGTERM` → `SIGKILL` 逐级确认旧 PID 彻底退出后再原子替换并以单实例拉起新版）。
- **应用内与文档补全 Google Antigravity 官方合规依据**：在 Antigravity 接入面板新增「Google 官方合规依据」快捷气泡，一键直达 Google 官方 FAQ、ACP 文档与服务条款，清晰呈现官方背书与只读安全边界。

### `v1.2.0`（2026-12-13）

- **两级克制启动自动更新 UI**：每次启动自动静默检测 GitHub Releases 并精确统计落后版本数；落后 1 版在左下角展示液态微光高亮胶囊（零弹窗），落后 ≥ 2 版在左下角正上方平滑浮现非模态液态玻璃提示气泡（支持「稍后提醒」按版本记忆退让，绝不遮挡主工作区）。
- **Google Antigravity 官方合规一键接入（Gemini 4 Neon）**：基于官方 ACP 协议驱动本机未修改 `agy acp --sandbox`（强制 `plan` 只读模式、零接触 OAuth 凭证、支持实时额度展示），Mac 与 iPhone AI 诊断免 Key 一键启用 `Gemini 4 Neon + Extra High`。
- **AI 接入页左右互斥双模式重构 + 本地测试模式**：将「本机 Antigravity · 免 Key」与「API Key / 本地 Ollama」重构为左右并排互斥切换卡（选中高亮、未选中柔雅置灰、下方单模式配置区）；内置可选本地测试模式（`⌥⌘T` / `--test-mode`）与 `127.0.0.1` Web 测试面板。

### `v1.1.0`（2026-12-12）

- **全新独立「iPhone 体检」模块（零外部依赖原生驱动）**：应用内打包重定位 `libimobiledevice 1.4.0`（`arm64`），免越狱即插即用；提供多段存储空间构成条、电池电芯与 NVMe 底层硬件圆环、Jetsam/写盘日志解析、4 维度反焦虑评分与 Markdown 报告导出。
- **双轨空间减负清理 + 脱敏 AI 并行会诊**：支持电脑端批量卸载僵尸占位/闲置 App、导出备份与清理共享文档、清理设备诊断日志与 Mac 本机旧备份（安全移入废纸篓）并自动复验空间变化；同步生成手机端分步减负清单，并支持脱敏载荷 AI 深度会诊、逐项「问问 AI 能不能删」与上下文追问。
- **极速握手、USB 闪断自动重连与内嵌诊断日志**：单会话快速键值握手（约 0.09s）、超大容器隔离与超时二分保护、扫描期 USB 9.5 秒防抖与 8 秒自动重连续扫；新增脱敏运行日志（`~/Library/Logs/MO/iphone-care.log`）与界面内折叠查看器。

### `v1.0.2`（2026-12-09）

- **应用关联数据深度清理（防误删三层分级）**：基于 `Info.plist` + `Security.framework` 代码签名 `application-groups` / Team ID 确定性索引容器、缓存、支持文件、偏好设置与临时目录，自动保护跨应用共享容器；`~/Documents` / `~/Movies` / `~/Music` / `~/Pictures` 匹配目录默认保留供人工复核。
- **Spotlight 应用使用遥测与闲置筛选**：展示本地化应用名、最后使用时间与启动次数，新增 `最久未用 ↑` / `启动次数 ↑` 排序与 `全部 / 90天未用 / 从未打开` 快捷筛选。
- **废纸篓已清空记录自动同步移除**：系统废纸篓清倒后自动移除失效条目，杜绝历史列表堆积。

### `v1.0.1`（2026-12-08）

- **修复「应用程序」移入回收站权限拦截与无反馈问题**：为 `FileTrashManager` 接入访达批量安全移入（原生拉起 Touch ID / 管理员密码）与管理员密码兜底通道，支持还原 `root` 属主应用；新增运行中应用 / SIP / 应用本体安全预检、可交互失败恢复弹窗（一键退出应用重试、管理员移入、直达系统「App 管理 / 自动化」设置）及 `MO.entitlements` Apple Events 授权补全。

### `v1.0.0`（2026-12-08）— 首个正式版

- **系统故障 AI 定位、诊断与修复闭环**：60 秒防卡死只读取证（硬件 SMART + APFS 快照 + 近 7 天 24h 多段聚合写盘取证 + 日志风暴 + 常驻服务 + 僵尸缓存）、多模型 AI 深度诊断（Gemini / OpenAI / uToken.me / Custom / Ollama，切换自动同步 Base URL）、逐项持久化「问问 AI / 再问 AI 能不能删」、五道防误删护栏与 PTY 实时中断控制台。
- **本地磁盘可视化清理（Space Lens）**：Sunburst + Treemap 双视图、真线程级暂停/恢复/瞬时中止、移入系统回收站与持久化一键原路径还原。
- **首次引导与统一授权中心**：内置可拖拽 `MO.app` 图标快速加入系统隐私列表，收口全部 4 项 macOS 隐私权限；右下角可沿 Y 轴限位拖动的官方 MO 图标反馈气泡（X + 邮件自动预填 `【MO问题反馈】`）。
- **原生应用内热更新与 8 国语言**：GitHub Releases 强制验签无缝热更新、精装 Retina DMG（内置网页版 `ReleaseNote.html` 与 MO 卷标图标）、8 国语言实时切换与 `Powered by EZmodel` 官网联动。

---

## 反馈与致谢

- **问题反馈与交流**：[X (@lipeng0820)](https://x.com/lipeng0820) · [发送反馈邮件（lipeng0820@gmail.com）](mailto:lipeng0820@gmail.com?subject=%E3%80%90MO%E9%97%AE%E9%A2%98%E5%8F%8D%E9%A6%88%E3%80%91) · [GitHub Issues](https://github.com/lipeng0820/MO-Clean/issues)
- **技术与品牌支持**：Powered by [**EZmodel**](https://ezmodel.cloud) · 极简 · 极速 · 精准
