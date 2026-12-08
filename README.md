<div align="center">

# MO-Clean（摸可零）

**摸清根因 · 可逆清理 · 零焦虑**  
**Calm Forensic System Diagnostics, Visual Space Lens & Safe Remediation for macOS**

[![macOS](https://img.shields.io/badge/macOS-15.0%2B%20(Sequoia)-0071E3?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)](https://www.swift.org/)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI%20Liquid%20Glass-15295B)](https://developer.apple.com/xcode/swiftui/)
[![Architecture](https://img.shields.io/badge/Arch-Apple%20Silicon%20(arm64)-10B981)](#系统要求)
[![Release](https://img.shields.io/badge/Release-v1.0.0-2E6BFF)](./ReleaseNote.md)

*Powered by [EZmodel](https://ezmodel.cloud)*

</div>

---

## 为什么做 MO-Clean（摸可零）？

大多数 macOS 清理工具要么靠夸张的红字警告制造焦虑，要么在你不了解文件归属的情况下“一键盲删”，轻则破坏开发环境与登录态，重则误删不可恢复的数据。

**MO-Clean（摸可零）** 遵循 **「反焦虑原则」** —— 不追求强迫症式地刷满 5.0★，而是帮你：

1. **摸清根因**：用严格只读、防卡死的边界取证探测，揪出真正拖慢系统或损耗 SSD 寿命的后台异常写盘、日志风暴与无主缓存；
2. **可逆清理**：文件清理默认移入 macOS 系统回收站并支持一键还原至原路径，深度清理配备五道防误删阀门、备份保险箱与实时可中断终端；
3. **零焦虑体验**：原生 Swift 6 / SwiftUI 打造，结合可插拔的本地/云端 AI 脱敏审校，让每一项操作都透明、克制、可控。

---

## 核心功能一览

| 模块 | 能力说明 |
| :--- | :--- |
| **首次引导与授权** | 全屏品牌开场动画 + 统一系统隐私授权中心（内置可拖拽 `MO.app` 图标直拖系统设置，收口完全磁盘访问 / App 管理 / 文件与文件夹 / 自动化 4 项授权）+ 可沿 Y 轴自由拖动的 MO 反馈气泡。 |
| **依赖与插件中心** | 集中管理 `Homebrew`、`smartmontools`、`ollama` 等外部运行依赖，支持完整性检查、缺失一键补全、单更 / 全更、卸载与实时终端日志（全部就绪时零冗余提示）。 |
| **体检总览 & 5 星评分** | 5 维度反焦虑健康指数（`1.0–5.0 ★`）与体验差距分析，支持按个人工作流偏好（开发/设计/办公等）抑制误报。 |
| **分板块深度体检单** | 覆盖 **硬件与 SSD SMART**、**近 7 天 24h 异常写盘取证（多段进程自动合并）**、**常驻后台服务**、**系统基线压力** 与 **残留垃圾** 五大板块，100% 只读防卡死。 |
| **可视化文件清理（Space Lens）** | **Sunburst 环形图** + **Treemap 矩形树图** 逐层钻取磁盘占用；支持全选 / 单选 / 反选、**真线程级暂停 / 恢复 / 瞬时中止**、安全移入系统回收站与持久化一键原路径还原。 |
| **AI 辅助诊断** | 支持 **Google Gemini**、**OpenAI**、**uToken.me**、**自定义 OpenAI 兼容端点** 及 **本地 Ollama**；切换自动同步 Base URL，支持 `Extra High` 推理强度、在线拉取模型列表、脱敏载荷预览与持久化「问问 AI / 再问 AI 能不能删」。 |
| **安全干预工作台** | 五道防误删护栏（跨卷在位核验、进程检测、用户资产隔离、官方清理命令、备份归档）+ 逐项独立 Mac 密码验证 + 可随时 `Ctrl-C` 中断的 PTY 实时执行台。 |
| **执行报告与回滚** | 清理前后系统指标对比（释放空间、异常写盘改善等）与备份保险箱一键恢复。 |
| **应用内在线热更新** | 直连 GitHub Releases API，下载新版 `.dmg` 后强制校验 SHA-256 与 Apple Developer ID（`PQU5QBQ649`）签名，一键无缝替换重启（无需手动拖 DMG），支持只读路径自动兜底。 |
| **8 国语言实时切换** | 内置简体中文、English、日本語、Français、Русский、Español、Deutsch、한국어 及跟随系统自动适配。 |

---

## 安全与隐私架构

- **100% 只读体检**：系统扫描与文件占用分析阶段绝不修改或删除任何文件；后台扫描支持 `NSCondition` 线程级挂起，暂停后 CPU 与 SSD I/O 即刻归零。
- **零启动弹窗加密存储**：API Key 默认保存在应用私有的 **AES-256-GCM 本地加密保险箱**（`~/Library/Application Support/MO/.api_keys.vault`，`0600` 权限，密钥绑定本机 `IOPlatformUUID`），启动与切换页面绝不触发 macOS 钥匙串弹窗；仅在用户主动点击 **「保存密钥」** 时按需同步至系统钥匙串。
- **AI 请求前强制脱敏**：`PrivacyRedactor` 在数据离开本机前自动替换本机用户名、主机名、敏感目录路径及自定义关键词，并提供完整的脱敏 JSON 预览窗口。
- **零第三方追踪**：无遥测统计、无后台静默上传、无捆绑守护进程。

---

## 系统要求

- **操作系统**：macOS 15.0 (Sequoia) 及以上
- **处理器架构**：Apple Silicon (`arm64`)
- **可选依赖**（均可在 App 内「依赖与插件」一键安装/管理）：
  - `Homebrew`（插件包管理）
  - `smartmontools`（读取 NVMe / SSD 底层 SMART 写入量与健康寿命）
  - `ollama`（完全离线的本地 AI 诊断推理）

---

## 安装与使用

### 方式一：直接下载安装包（推荐）

1. 前往本仓库的 [Releases](../../releases) 页面，下载最新版的 **`MO-Clean-1.0.0-arm64.dmg`**。
2. 双击打开 `.dmg`，将 **`MO.app`** 拖入 **`Applications`** 文件夹。
3. 首次启动后可按「首次引导」授予完全磁盘访问权限（可选，用于读取系统诊断日志与 Time Machine 状态）。

### 方式二：从源码编译

环境要求：Xcode 16+（支持 Swift 6 与 macOS 15+ SDK）。

```bash
git clone https://github.com/lipeng0820/MO-Clean.git
cd MO-Clean

# 命令行编译 Release 版本
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project MO.xcodeproj -scheme MO -configuration Release -arch arm64 \
  -derivedDataPath ./build build
```

编译产物位于：`./build/Build/Products/Release/MO.app`。

### 签名、公证与打包 DMG

项目内置了一键构建、Apple Developer 签名、公证与 DMG 打包脚本 [`scripts/build_and_package_dmg.sh`](./scripts/build_and_package_dmg.sh)：

```bash
# 自动检测本机 Developer ID Application 证书并打包签名 DMG（产物输出至 ./dist/）
./scripts/build_and_package_dmg.sh

# 指定签名证书与公证 Profile（可选）
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="MO-Notary" \
  ./scripts/build_and_package_dmg.sh
```

---

## 项目结构

```text
MO-Clean/
├── MO.xcodeproj/                    # Xcode 工程配置
├── Resources/
│   ├── Assets.xcassets/             # 应用图标与 EZmodel 矢量品牌资源
│   ├── Media/MO_Intro_10s.mp4       # 全屏品牌开场视频
│   ├── Info.plist                   # 应用元数据与版本号 (CFBundleShortVersionString)
│   └── MO.entitlements              # 非沙盒系统诊断权限声明
├── Sources/
│   ├── App/                         # 应用入口、GPU 侧边栏与全局状态机 (MOApp, MOAppState)
│   ├── Core/
│   │   ├── AI/                      # 脱敏引擎、多模型客户端与零弹窗本地加密保险箱
│   │   ├── Dependencies/            # Homebrew / smartmontools / ollama 生命周期管理
│   │   ├── Models/                  # 体检快照与干预模型
│   │   ├── Probes/                  # 硬件、日志取证、常驻服务、垃圾检测与空间扫描器
│   │   ├── Remediation/             # 五道防误删护栏与清理编排引擎
│   │   ├── SafeRunner/              # 可中断 PTY 执行器与超时防护子进程封装
│   │   ├── Scoring/                 # 反焦虑 5 星评分引擎
│   │   ├── Updates/                 # GitHub Releases 验签热更新与 DMG 兜底引擎
│   │   └── i18n/                    # 8 国语言实时本地化架构
│   ├── DesignSystem/                # Liquid Glass 玻璃质感组件库
│   └── Features/                    # 8 大独立业务视图模块
├── scripts/
│   └── build_and_package_dmg.sh     # 自动化编译、签名、公证与 DMG 制作脚本
├── ReleaseNote.md                   # 完整本地版本更新日志（随迭代持续维护）
└── README.md
```

---

## 版本发布记录（Release Notes）

> 完整历史版本与更新维护规范请查阅本地文档：[`ReleaseNote.md`](./ReleaseNote.md)

### `v1.0.0`（2026-12-08）— 首个正式版

- **首次引导与统一权限中心**：可拖拽 `MO.app` 图标快速加入系统隐私列表，统一收口完全磁盘访问 / App 管理 / 文件与文件夹 / 自动化 4 项授权；右下角支持 Y 轴限位拖动的官方 MO 图标反馈气泡（X + 邮件）。
- **核心体检**：防卡死只读全盘体检、反焦虑 5 星评分、近 7 天 24h 异常写盘取证（含同进程多段 `Powerstats` 自动聚合与精确十进制 GB 口径）。
- **文件清理**：Space Lens 双视图可视化（Sunburst + Treemap）、真线程级「暂停 / 恢复 / 瞬时中止」、安全移入系统回收站与持久化一键原路径还原。
- **AI 辅助诊断**：接入 Gemini / OpenAI / uToken.me / Custom / Local Ollama，切换自动同步 Base URL，内置脱敏预览、连通性呼吸灯引导、本地 AES-256-GCM 零弹窗密钥存储及持久化「问问 AI / 再问 AI 能不能删」。
- **安全干预、依赖管理与在线热更新**：五道防误删护栏、逐项密码验证 + PTY 实时中断终端、独立「依赖与插件」中心，以及基于 GitHub Releases + Apple Developer ID 强制验签的应用内无缝热更新。
- **界面与 8 国语言**：原生 Liquid Glass GPU 丝滑侧边栏、支持中/英/日/法/俄/西/德/韩 8 国语言实时切换、左下角 `MO v1.0.0`（点击检查更新）+ `Powered by EZmodel` 官网联动。

---

## 致谢

<p>
  Powered by <a href="https://ezmodel.cloud"><strong>EZmodel</strong></a> · 极简 · 极速 · 精准
</p>
