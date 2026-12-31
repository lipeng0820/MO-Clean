# MO-Clean（摩可灵）跨平台同步演进规范（macOS & Windows）

> `@vibe-sync:parity` — 供后续所有迭代与 AI Vibe Coding 自动感知的跨平台同步协议。

## 1. 单一仓库双端共进（Monorepo）

```text
MO/
├── Shared/
│   ├── parity-manifest.json        # 双端功能、模块、版本与安全护栏单一真相源
│   └── SYNC_PROTOCOL.md            # 本同步协议
├── Sources/                        # macOS 15+ 原生版（Swift 6 / SwiftUI / arm64）
├── Resources/Info.plist            # macOS 版本号真相源
├── Windows/                        # Windows 11 原生体验版（Electron + TypeScript + React + PowerShell 5.1 安全引擎）
│   ├── electron/                   # 6 阶段只读审计引擎、5-Gate 护栏、安全干预、DPAPI 密钥库、ACP/LLM、更新器
│   ├── src/                        # Spatial Liquid Glass UI（9 大板块、8 国语言、Markdown 渲染、Space Lens）
│   └── tests/                      # Vitest 单元测试（含 PowerShell 5.1 语法红线 & 零静默 UAC 自动审计）
└── .github/workflows/
    └── build-windows.yml           # windows-latest 自动测试、编译 x64 安装包与便携版并附挂 GitHub Release
```

## 2. 每次新增功能或发版的强制同步清单

1. **版本统一号（SemVer）**：同步更新 4 处版本号：
   - `Shared/parity-manifest.json` (`unifiedVersion`)
   - `Resources/Info.plist` (`CFBundleShortVersionString` & `CFBundleVersion`) + `MO.xcodeproj/project.pbxproj`
   - `Windows/package.json` (`version`)
   - `ReleaseNote.md`（倒序顶部追加，清晰标注 `macOS` / `Windows` 各自与共通变更）
2. **双端功能映射**：新增任何核心能力（如专项深度卸载生态、AI 提供商、体检维度、护栏规则或交互细节）时，先在 `Shared/parity-manifest.json` 登记映射，再按 OS 原生特性分别适配：
   - **macOS 特性**：APFS 快照、`logd` / `Powerstats` / `Resource Coalition`、`launchd`、`smartctl`、内置 `libimobiledevice`、Apple Notary 公证与热替换。
   - **Windows 特性**：NTFS / VSS 卷影副本、Windows 事件日志通道 & `Get-Counter`、`Win32_Service` / 计划任务 / 注册表启动项、Intel RST RAID 兼容 SMART、`powercfg` 电池与夜间唤醒、5-Gate 跨盘预检、透明可复制管理员 PowerShell 脚本（严禁静默 UAC 弹窗）与 `backup_YYYYMMDD\` 自动备份。
3. **统一发版产物与官网自动联动**：
   - 同一个 GitHub Release Tag（如 `v1.5.0`）同时附带：
     - `MO-Clean-<ver>-arm64.dmg`（macOS Apple Developer ID 签名/公证版）
     - `MO-Clean-<ver>-win-x64-setup.exe`（Windows 11 x64 标准安装版，支持在本机 macOS 通过 `npm run dist:exe` + `makensis` 交叉打包，亦支持 Windows/CI 构建）
     - `MO-Clean-<ver>-win-x64-portable.zip`（Windows 11 x64 免安装便携版）
   - 官网 `MO-Clean-Web` 通过 Cloudflare Worker `/api/release` 自动解析同一 Release 下的 macOS `.dmg` 与 Windows `.exe`/`.zip` 及各自 SHA-256，无需手动改链接。
