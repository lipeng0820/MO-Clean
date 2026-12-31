<div align="center">

<img src="./docs/images/mo-icon.png" alt="MO-Clean Logo" width="84" height="84" />

# MO-Clean（摩可灵）

**给 Mac、Windows 与 iPhone 一场宁静的 AI 深度体检**  
*Calm, AI-Powered System Forensics, Reversible Disk Cleaner & iPhone Care for macOS & Windows 11*

[![macOS](https://img.shields.io/badge/macOS-15.0%2B%20(Apple%20Silicon)-0071E3?style=flat-square&logo=apple&logoColor=white)](#快速下载与安装)
[![Windows](https://img.shields.io/badge/Windows-11%20x64%20(EXE%20%7C%20Portable)-0078D6?style=flat-square&logo=windows11&logoColor=white)](#快速下载与安装)
[![Release](https://img.shields.io/badge/Release-v1.5.0-1FBA8A?style=flat-square)](https://github.com/lipeng0820/MO-Clean/releases/latest)
[![Languages](https://img.shields.io/badge/i18n-8%20Languages-6366F1?style=flat-square)](#安全隐私与多语言)
[![Website](https://img.shields.io/badge/Website-moe.900820.xyz-29A3F0?style=flat-square)](https://moe.900820.xyz)

[产品官网](https://moe.900820.xyz) · [下载 macOS DMG](https://github.com/lipeng0820/MO-Clean/releases/download/v1.5.0/MO-Clean-1.5.0-arm64.dmg) · [下载 Windows EXE](https://github.com/lipeng0820/MO-Clean/releases/download/v1.5.0/MO-Clean-1.5.0-win-x64-setup.exe) · [界面预览](#实机界面预览) · [核心能力](#核心能力) · [常见问题](#常见问题-faq) · [版本日志](./ReleaseNote.md)

<br />

<img src="./docs/images/hero-banner.png" alt="MO-Clean macOS & Windows 11 双平台界面展示" width="100%" />

*Powered by [EZmodel](https://ezmodel.cloud) · 极简 · 极速 · 精准*

</div>

---

## 什么是 MO-Clean（摩可灵）？

**MO-Clean（摩可灵）** 是一款完全免费、开源的跨平台系统运维与深度清理工具，同步支持 **macOS 15+（Apple Silicon 原生 Swift 6 / SwiftUI）** 与 **Windows 11（x64 · PowerShell 5.1 安全模式引擎）**，并内置 **免越狱 iPhone 体检** 能力。

名字致敬《机器人总动员（WALL-E）》中专注洁净的小机器人 **M-O**——中文名 **「摩可灵」** 寓意 **摩（轻拭拂尘，只读取证不拖慢电脑）· 可（五道护栏，删除可还原、配置可回滚）· 灵（AI 深度洞察，跨指标直击卡顿与写盘真凶）**。

> **反焦虑原则**：MO 不靠夸张红字制造焦虑，也不追求刻意刷满 `5.0 ★`。体检全程 **100% 只读**，只治理真正影响流畅度与 SSD 寿命的短板，保留你工作与娱乐所需的正常常驻工具。

---

## 实机界面预览

双端采用统一的 **Spatial Liquid Glass（空间液态玻璃）** 视觉语言、9 大同步业务板块与深色曜石 / 浅色晨曦双外观：

<table>
  <tr>
    <td width="50%" align="center">
      <img src="./docs/images/mac-overview.jpg" alt="MO-Clean macOS 体检总览" width="100%" />
      <br />
      <sub><strong>macOS 15+ 原生版</strong> · 五星平静体验指数与 APFS 空间分布</sub>
    </td>
    <td width="50%" align="center">
      <img src="./docs/images/win-overview.jpg" alt="MO-Clean Windows 11 体检总览" width="100%" />
      <br />
      <sub><strong>Windows 11 x64 版</strong> · 六阶段安全模式审计与双 NVMe 空间基线</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="./docs/images/mac-spacelens.jpg" alt="Space Lens 可视化空间清理" width="100%" />
      <br />
      <sub><strong>Space Lens 文件清理</strong> · Sunburst / Treemap 双视图与五层深度卸载</sub>
    </td>
    <td width="50%" align="center">
      <img src="./docs/images/win-logs.jpg" alt="SSD 写盘大户与日志风暴取证" width="100%" />
      <br />
      <sub><strong>SSD 写盘与日志取证</strong> · 实时写盘速率、进程 Spawn 采样与刷屏源排行</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="./docs/images/mac-ai.jpg" alt="双模式 AI 辅助诊断" width="100%" />
      <br />
      <sub><strong>双模式 AI 辅助诊断</strong> · 本机 Antigravity 官方 ACP 免 Key / API / 离线 Ollama</sub>
    </td>
    <td width="50%" align="center">
      <img src="./docs/images/win-workbench.jpg" alt="安全干预工作台与透明回滚脚本" width="100%" />
      <br />
      <sub><strong>安全干预工作台</strong> · 逐项「问问 AI」+ 透明 PowerShell 5.1 脚本与完整回滚</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="./docs/images/mac-iphone.jpg" alt="iPhone 深度体检与双轨减负" width="76%" />
  <br />
  <sub><strong>iPhone 深度体检</strong> · 免越狱读取电芯健康与存储盲区，电脑代劳 + 手机端双轨减负</sub>
</p>

---

## 核心能力

### 1. 60 秒只读取证 + 双端深度适配

体检阶段严格只读，绝不改动或删除任何文件，针对 macOS 与 Windows 11 底层特性分别深度优化：

| 审计维度 | macOS 15+ 原生版（Swift 6） | Windows 11 x64 版（PowerShell 5.1 安全模式） |
| :--- | :--- | :--- |
| **磁盘与隐藏空间** | APFS 真实数据、可清除空间、超 48h 滞留 Time Machine 本地快照 | NTFS 分区余量、`hiberfil` / `pagefile` / `WinSxS` / `SoftwareDistribution`、VSS 权限边界声明 |
| **写盘与日志取证** | 近 7 天 `Powerstats` 合并、`Resource Coalition` 子进程归属、`*.ShipIt` 更新死循环检测 | `Get-WinEvent -ListLog *` 通道统计、4 秒 `Get-Counter` 实时采样、SSD 写盘大户与 `SRUM` 导出指引 |
| **硬件、电池与网络** | NVMe SMART 磨损/温度/TBW、内存压缩与 Swap 压力 | 双 NVMe（如实兼容 Intel RST/VMD RAID 模式）、笔记本电池循环、热节流 Event 37、虚拟显示驱动与 Wi-Fi/有线/TUN 跃点冲突 |
| **常驻服务与夜间唤醒** | `LaunchAgents` / `LaunchDaemons` 空壳服务与睡眠唤醒日志 | 注册表 `Run`、第三方自启服务 + SCM 崩溃统计、空壳计划任务、近 7 天凌晨 `00:00~06:00` 逐时时间线 |
| **防卡死与权限底线** | 60 秒防卡死有界探针、可拖拽图标一键完成 4 项 TCC 授权 | 严禁静默 UAC 提权（`asInvoker`）、全脚本兼容 PS 5.1、单目录 2.5 秒硬超时、严禁盲删 `Package Cache` |

### 2. 双模式 AI 根因诊断 & 逐项「问问 AI 能不能删」
- **跨指标根因推理**：将本地脱敏后的结构化遥测交由大模型做因果关联，看穿「崩溃服务 → 日志风暴 → 磁盘膨胀与发热」的深层链条，并支持多轮上下文追问。
- **双模式自由切换**：本机已装 **Google Antigravity** 时，通过官方 ACP 协议（`agy acp --sandbox` + 只读 `plan` 模式，零接触 OAuth 凭证）一键免 Key 接入 **Gemini 4 Neon**；亦可切换至 **uToken.me（应用内注册新用户赠 \$1 体验金）**、**Google Gemini**、**OpenAI**、**OpenRouter** 或 **100% 离线的本地 Ollama**。
- **看不懂就先问 AI**：工作台内每一项缓存、自启服务或计划任务都支持一键 **「问问 AI 能不能删」**，以排版清晰的 Markdown 白话解释作用、影响与建议。

### 3. 五道防误删护栏 & 双重可逆修复
- **五道本地跨盘预检**：核验全盘已装应用（Mac `/Applications` & `/Volumes/*`，Windows `C:`/`D:`/Scoop/注册表/Appx）、避让活跃占用进程与符号链接、保护 `User / config / rules / mcp / saves` 等个人资产、优先调用 `brew / npm / uv / scoop / pip` 官方清理命令。
- **透明授权与完整回滚**：Mac 端逐项本机密码校验并归档至回滚保险箱；Windows 端普通权限项自动备份至 `backup_YYYYMMDD\` 后安全执行，管理员级修复**绝不静默弹窗 UAC**，透明交付可复制的 **PowerShell 5.1 脚本 + 完整回滚命令** 供审阅执行。

### 4. Space Lens 可视化清理 & 五层深度卸载（含 Claude 全家桶）
- **Sunburst 环形图 ↔ Treemap 矩形图**逐层下钻，支持真暂停（CPU/读写立即归零）与 100% 可逆的废纸篓 / 回收站原路径还原。
- **五层证据链深度卸载 & Claude 全家桶彻底清除**：双端均支持精准清理官方桌面端、变体/VM 目录（`Claude-3p`）、原生 CLI 多版本与会话配置，同时主动隔离保护第三方开源扩展 **Cline（`saoudrizwan.claude-dev`）** 与 **CherryStudio** 内置组件，零误杀、全可逆。

### 5. 免越狱 iPhone 深度体检
- **macOS 端**内置签名公证的 `libimobiledevice 1.4.0` 零依赖原生驱动，插线 0.09 秒读取电池循环/实测容量、NVMe 与存储构成条，提供电脑批量代劳 + 手机端分步瘦身清单与脱敏 AI 会诊。
- **Windows 端**自动检测 Apple Mobile Device 服务与本地 `MobileSync` 历史整机备份（常占 C 盘数十 GB），支持安全移入回收站释放空间并同步给出手机端减负步骤。

---

## 快速下载与安装

前往 [**GitHub Releases (v1.5.0)**](https://github.com/lipeng0820/MO-Clean/releases/latest) 或 [**产品官网 moe.900820.xyz**](https://moe.900820.xyz) 免费下载：

| 平台 | 推荐安装包 | 大小 | 系统要求与安装方式 |
| :--- | :--- | :---: | :--- |
| **macOS** | [**`MO-Clean-1.5.0-arm64.dmg`**](https://github.com/lipeng0820/MO-Clean/releases/download/v1.5.0/MO-Clean-1.5.0-arm64.dmg) | `21.5 MB` | macOS 15.0+（Apple Silicon M1–M4），打开 DMG 将 `MO.app` 拖入 `Applications` 即可。 |
| **Windows 11（推荐）** | [**`MO-Clean-1.5.0-win-x64-setup.exe`**](https://github.com/lipeng0820/MO-Clean/releases/download/v1.5.0/MO-Clean-1.5.0-win-x64-setup.exe) | `87.0 MB` | Windows 11 64 位（22H2–25H2），双击运行安装向导，标准用户级安装，零强制 UAC。 |
| **Windows 11（便携）** | [**`MO-Clean-1.5.0-win-x64-portable.zip`**](https://github.com/lipeng0820/MO-Clean/releases/download/v1.5.0/MO-Clean-1.5.0-win-x64-portable.zip) | `120.8 MB` | 免安装便携版，解压后直接运行 `MO-Clean.exe`。 |

> **自动检查更新**：双端每次启动均静默查询 GitHub Releases 并采用两级克制提醒（绝不打断工作）；点击左下角 **`MO v1.5.0`** 即可浏览完整 **Markdown 格式更新日志** 并校验升级。

<details>
<summary><strong>开发者：从源码编译与双端打包指令</strong></summary>

#### 编译 macOS 版（Xcode 16+ / Swift 6）
```bash
git clone https://github.com/lipeng0820/MO-Clean.git
cd MO-Clean

# Release 编译
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project MO.xcodeproj -scheme MO -configuration Release -arch arm64 \
  -derivedDataPath ./build build

# 一键签名、公证与精装 DMG 打包
NOTARY_PROFILE="MO-Notary" ./scripts/build_and_package_dmg.sh
```

#### 编译与打包 Windows 11 版（Node.js 22+）
```bash
cd Windows
npm ci
npm run typecheck && npm test && npm run build

# 生成标准 Windows 安装版 MO-Clean-<ver>-win-x64-setup.exe（macOS 需先 brew install makensis）
npm run dist:exe
```

</details>

---

## 为什么选择 MO-Clean？

| 对比维度 | **MO-Clean（摩可灵）** | 传统商业系统清理工具 |
| :--- | :--- | :--- |
| **平台覆盖** | **macOS 15+ & Windows 11 x64 双端同步** + iPhone 深度体检 | 往往只支持单一平台，手机工具需另行付费 |
| **AI 故障根因诊断** | **支持**：双模式 AI（本机 Antigravity ACP 免 Key / API / 本地 Ollama）+ 逐项「问问 AI」 | 仅静态规则扫描，看不清卡顿与烧盘根因 |
| **防误删与可逆性** | **五道护栏 + 废纸篓/回收站还原 + 回滚保险箱**；Windows 零静默 UAC + 透明回滚脚本 | 黑盒“一键清理”，误删与系统改动难以追溯 |
| **磁盘可视化清理** | **Sunburst + Treemap 双视图**、真暂停、五层深度卸载（含 Claude 全家桶） | 多为单一视图，常遗漏 `*-3p` 变体或误杀第三方扩展 |
| **隐私与价格** | **100% 免费开源** · 零广告零后台常驻 · 发送前强制本地脱敏预览 | 付费订阅制、闭源、常驻后台守护进程 |

---

## 安全隐私与多语言

- **8 国语言实时热切换**：原生支持 **简体中文、English、日本語、Français、Русский、Español、Deutsch、한국어** 及 **Auto（跟随系统）**，AI 诊断回复同步跟随所选语言。
- **零弹窗本地加密密钥库**：macOS 使用绑定本机 `IOPlatformUUID` 的 **AES-256-GCM 私有保险箱**，Windows 使用系统原生 **DPAPI (`safeStorage`)**，启动与切换页面绝不弹出密码提示框。
- **发送前强制脱敏预览**：`PrivacyRedactor` 在本地自动替换用户名、主机名、IP、邮箱、Windows SID、iPhone UDID 与自定义敏感词，发送至云端模型前可逐字预览完整脱敏 JSON，亦可随时切换本地 **Ollama** 离线运行。
- **Antigravity 官方 ACP 合规接入**：严格遵循 [Google Antigravity FAQ](https://antigravity.google/docs/faq) 与 [官方 ACP 文档](https://antigravity.google/docs/cli/acp)，仅驱动本机未修改的 `agy acp --sandbox`（`plan` 只读模式），零接触 OAuth 凭证。

---

## 双端同步仓库结构

> 跨平台同步演进协议见 [`Shared/SYNC_PROTOCOL.md`](./Shared/SYNC_PROTOCOL.md) 与 [`Shared/parity-manifest.json`](./Shared/parity-manifest.json)

```text
MO-Clean/
├── Shared/                    # 双端版本号、9 大模块映射与安全红线单一真相源
├── Sources/                   # macOS 15+ 原生 Swift 6 / SwiftUI 源码
├── Resources/ & Vendor/       # macOS 图标、开场动画与内置 libimobiledevice 1.4.0
├── Windows/                   # Windows 11 x64（Electron + TypeScript + React + PS 5.1 安全引擎）
│   ├── electron/              # 6 阶段只读探针、5-Gate 护栏、DPAPI 密钥库、Claude 卸载与更新器
│   ├── src/                   # Spatial Liquid Glass UI（9 大板块、8 国语言、Markdown、Space Lens）
│   ├── build/ & scripts/      # NSIS 安装向导（installer.nsi）与跨平台 EXE 打包脚本
│   └── tests/                 # Vitest 单元测试（含全量 PS 5.1 语法与零静默 UAC 自动审计）
├── docs/images/               # 双端实机展示图库
├── scripts/                   # macOS 签名、公证与 Retina DMG 打包脚本
└── ReleaseNote.md             # 双端统一版本更新日志与 SemVer 规范
```

---

## 常见问题 FAQ

<details>
<summary><strong>Q1：Mac「系统数据」或 Windows C 盘莫名爆满几十 GB，MO-Clean 能定位和清理吗？</strong></summary>

可以。macOS 常见元凶为滞留的 APFS 本地快照、`logd` 写盘风暴与应用缓存；Windows 11 常见元凶为膨胀日志/崩溃转储、GPU/剪辑渲染缓存、旧更新包坟场与开发包缓存。MO-Clean 会先用只读体检精准定位来源并交由 AI 解释原因，再通过五道防误删护栏温和释放空间，绝不盲目挪动你的个人文档或项目文件。
</details>

<details>
<summary><strong>Q2：Windows 11 版启动会弹 UAC 管理员弹窗吗？会不会误删安装在 D 盘的软件或游戏？</strong></summary>

都不会。MO-Clean for Windows 11 严格遵守四条安全铁律：安装与启动均声明 `asInvoker`（普通用户权限），**严禁任何静默 UAC 提权**；涉及禁用系统服务、调整网卡跃点或 `DISM` 维护时，会在界面透明提供可复制的 PowerShell 5.1 脚本与完整回滚命令由你审阅执行。清理前会自动跨 `C:`、`D:`、Scoop、注册表卸载项与 Appx 交叉核验，并对 `C:\ProgramData\Package Cache` 锁定只读，杜绝误删。
</details>

<details>
<summary><strong>Q3：使用 AI 诊断时，我的隐私文件或本机信息会被上传吗？</strong></summary>

绝不上传任何个人文件内容。发往模型的仅是结构化系统摘要，且发送前经本地 `PrivacyRedactor` 自动打码用户名、主机名、IP、SID 与 iPhone UDID，并提供全文 JSON 预览；也可以直接切换本地 **Ollama** 完成 100% 离线诊断。
</details>

<details>
<summary><strong>Q4：用「文件清理」或「深度卸载」删错了可以恢复吗？</strong></summary>

完全可以。双端均绝不物理粉碎文件——所有选中项均安全移入 macOS 废纸篓或 Windows 系统回收站并记录原路径，随时支持恢复；系统自启与服务修改前亦会自动写入回滚保险箱（Windows 导出至 `backup_YYYYMMDD\`）。
</details>

<details>
<summary><strong>Q5：在 MO-Clean 中一键接入本机 Antigravity 使用 Gemini 4 Neon 合规安全吗？</strong></summary>

完全安全且符合 [Google Antigravity 官方 FAQ](https://antigravity.google/docs/faq) 与 [官方 ACP 指南](https://antigravity.google/docs/cli/acp)。MO-Clean 仅调用本机未修改的 `agy acp --sandbox`（强制 `plan` 只读模式、空工作目录隔离、拒绝非预期写回调），零接触 OAuth 凭证，仅限个人本机单用户使用。
</details>

---

## 近期版本演进

> 完整历史版本记录与 SemVer 规范见 [`ReleaseNote.md`](./ReleaseNote.md)

- **`v1.5.0`（2026-12-31）**：正式推出 **MO-Clean for Windows 11 (x64)**（含标准 NSIS `.exe` 安装包与便携版 `.zip`），落地六阶段 PowerShell 5.1 安全模式审计、四条安全铁律、Windows 版 Claude 全家桶五层深度卸载与双端同步架构；修复 macOS 与 Windows 应用内更新日志 Markdown 渲染。
- **`v1.4.0`（2026-12-29）**：推出通用五层证据链深度关联卸载引擎 v2 与「专项深度卸载 · Claude 全家桶」，同签名确权清理 `Claude-3p` 与 CLI 多版本，隔离保护第三方 Cline 与 CherryStudio。
- **`v1.3.1`（2026-12-15）**：内置中英文安全原生 Markdown 渲染引擎全覆盖 AI 回复、移除冗余「已持久化保存」提示、重构 SSD 写盘深度取证卡片。
- **`v1.3.0`（2026-12-14）**：推出 SSD 异常写盘深度取证引擎（`Resource Coalition` 子进程写盘归并 + `*.ShipIt` 更新死循环检测 + 单进程堆栈归因）。
- **`v1.2.0` – `v1.2.1`（2026-12-13）**：双模式 AI 辅助诊断（本机 Antigravity 官方 ACP 免 Key 接入 Gemini 4 Neon vs API / Ollama）与两级克制启动自动更新。

---

## 反馈与致谢

- **官网**：[moe.900820.xyz](https://moe.900820.xyz) · [moe.cutcut.top](https://moe.cutcut.top) · [moe.lee.sd](https://moe.lee.sd)
- **交流与反馈**：[X (@lipeng0820)](https://x.com/lipeng0820) · [反馈邮件（lipeng0820@gmail.com）](mailto:lipeng0820@gmail.com?subject=%E3%80%90MO%E9%97%AE%E9%A2%98%E5%8F%8D%E9%A6%88%E3%80%91) · [GitHub Issues](https://github.com/lipeng0820/MO-Clean/issues)
- **技术与品牌支持**：Powered by [**EZmodel**](https://ezmodel.cloud)
