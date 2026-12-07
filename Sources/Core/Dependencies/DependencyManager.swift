import Foundation
import AppKit

// MARK: - Dependency Lifecycle Models

public enum DependencyKind: String, Codable, Sendable {
    case prerequisite
    case recommended
    case optional

    public func label(_ isChinese: Bool) -> String {
        switch self {
        case .prerequisite: return isChinese ? "前置包管理器" : "Prerequisite"
        case .recommended:  return isChinese ? "核心推荐插件" : "Recommended"
        case .optional:     return isChinese ? "可选增强插件" : "Optional"
        }
    }
}

public enum DependencyInstallSource: Equatable, Sendable {
    case homebrewManaged(version: String)
    case externalStandalone(version: String)
    case missing

    public var isReady: Bool {
        switch self {
        case .homebrewManaged, .externalStandalone:
            return true
        case .missing:
            return false
        }
    }

    public var isHomebrewManaged: Bool {
        if case .homebrewManaged = self { return true }
        return false
    }

    public var versionText: String? {
        switch self {
        case .homebrewManaged(let v), .externalStandalone(let v):
            return v.isEmpty ? nil : v
        default:
            return nil
        }
    }
}

public struct ManagedDependency: Identifiable, Equatable, Sendable {
    public let id: String
    public let nameZH: String
    public let nameEN: String
    public let brewFormula: String?
    public let binaryName: String?
    public let kind: DependencyKind
    public let roleZH: String
    public let roleEN: String
    public let fallbackZH: String
    public let fallbackEN: String
    public var source: DependencyInstallSource
    public var binaryPath: String?
    public var availableUpdateVersion: String?

    public var isInstalled: Bool { source.isReady }
    public var hasUpdateAvailable: Bool {
        guard let latest = availableUpdateVersion, !latest.isEmpty else { return false }
        return source.isHomebrewManaged
    }

    /// True if this item counts toward core completeness (Optional plugins like Ollama do not penalize cloud API users).
    public var countsForCoreCompleteness: Bool {
        kind == .prerequisite || kind == .recommended
    }
}

public struct NativeSystemTool: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let path: String?
    public let roleZH: String
    public let roleEN: String
    public let isSystemBuiltin: Bool

    public var isAvailable: Bool { path != nil }
}

public struct DependencyAuditSnapshot: Sendable {
    public let dependencies: [ManagedDependency]
    public let builtinTools: [NativeSystemTool]
    public let devCacheTools: [NativeSystemTool]
    public let homebrewPath: String?
    public let xcodeCLTInstalled: Bool
    public let checkedUpdatesAt: Date?

    public var coreTotalCount: Int {
        dependencies.filter(\.countsForCoreCompleteness).count
    }

    public var coreReadyCount: Int {
        dependencies.filter { $0.countsForCoreCompleteness && $0.isInstalled }.count
    }

    public var completenessPercent: Int {
        guard coreTotalCount > 0 else { return 100 }
        return Int(round(Double(coreReadyCount) / Double(coreTotalCount) * 100.0))
    }

    public var missingRecommendedFormulas: [String] {
        dependencies.compactMap { dep in
            guard dep.kind == .recommended, !dep.isInstalled, let f = dep.brewFormula else { return nil }
            return f
        }
    }

    public var outdatedBrewFormulas: [String] {
        dependencies.compactMap { dep in
            guard dep.hasUpdateAvailable, let f = dep.brewFormula else { return nil }
            return f
        }
    }

    public var homebrewManagedFormulas: [String] {
        dependencies.compactMap { dep in
            guard dep.source.isHomebrewManaged, let f = dep.brewFormula else { return nil }
            return f
        }
    }

    public var missingCoreCount: Int {
        dependencies.filter { $0.countsForCoreCompleteness && !$0.isInstalled }.count
    }
}

// MARK: - Live Streaming Non-Root Process Runner (for Homebrew CLI lifecycle)

public final class StreamingBrewRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var activeProcess: Process?
    private var cancelled: Bool = false

    public init() {}

    public func cancel() {
        lock.lock()
        cancelled = true
        let proc = activeProcess
        lock.unlock()

        if let proc, proc.isRunning {
            proc.interrupt()
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.8) {
                if proc.isRunning { proc.terminate() }
            }
        }
    }

    private func resetCancelledFlag() {
        lock.lock()
        cancelled = false
        lock.unlock()
    }

    public func run(
        executable: String,
        args: [String],
        extraEnv: [String: String] = [:],
        onLine: @escaping @Sendable (String) -> Void
    ) async -> (exitCode: Int32, cancelled: Bool) {
        resetCancelledFlag()

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = args

                var env = ProcessInfo.processInfo.environment
                env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
                env["HOMEBREW_NO_EMOJI"] = "1"
                env["HOMEBREW_NO_ENV_HINTS"] = "1"
                for (k, v) in extraEnv { env[k] = v }
                proc.environment = env

                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = pipe

                let lineAcc = LineAccumulator(onLine: onLine)
                pipe.fileHandleForReading.readabilityHandler = { handle in
                    let chunk = handle.availableData
                    if chunk.isEmpty {
                        handle.readabilityHandler = nil
                        return
                    }
                    lineAcc.feed(chunk)
                }

                self.lock.lock()
                self.activeProcess = proc
                self.lock.unlock()

                proc.terminationHandler = { finishedProc in
                    pipe.fileHandleForReading.readabilityHandler = nil
                    let rem = pipe.fileHandleForReading.readDataToEndOfFile()
                    if !rem.isEmpty { lineAcc.feed(rem) }
                    lineAcc.flush()

                    self.lock.lock()
                    let wasCancelled = self.cancelled
                    self.activeProcess = nil
                    self.lock.unlock()

                    continuation.resume(returning: (finishedProc.terminationStatus, wasCancelled))
                }

                do {
                    try proc.run()
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    onLine("⚠ Launch failed: \(error.localizedDescription)")
                    self.lock.lock()
                    self.activeProcess = nil
                    self.lock.unlock()
                    continuation.resume(returning: (-1, false))
                }
            }
        }
    }
}

private final class LineAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private let onLine: @Sendable (String) -> Void

    init(onLine: @escaping @Sendable (String) -> Void) {
        self.onLine = onLine
    }

    func feed(_ data: Data) {
        lock.lock()
        buffer.append(data)
        var lines: [String] = []
        while let nl = buffer.firstIndex(of: 0x0A) {
            let sub = buffer.prefix(upTo: nl)
            buffer.removeSubrange(buffer.startIndex...nl)
            if let str = String(data: sub, encoding: .utf8) {
                let clean = str.replacingOccurrences(of: "\r", with: "").trimmingCharacters(in: .newlines)
                if !clean.isEmpty { lines.append(clean) }
            }
        }
        lock.unlock()
        for l in lines { onLine(l) }
    }

    func flush() {
        lock.lock()
        let leftover = String(decoding: buffer, as: UTF8.self)
            .replacingOccurrences(of: "\r", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        buffer.removeAll()
        lock.unlock()
        if !leftover.isEmpty { onLine(leftover) }
    }
}

// MARK: - Dependency Inspector & Homebrew Update Checker

public enum DependencyInspector {
    public static let officialHomebrewInstallCommand =
        #"/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)""#

    public static func inspectAll(checkUpdates: Bool = false) async -> DependencyAuditSnapshot {
        let brewPath = SafeShellRunner.which("brew")
        let smartPath = SafeShellRunner.which("smartctl")
        let ollamaPath = SafeShellRunner.which("ollama")

        async let cltRes = SafeShellRunner.run("/usr/bin/xcode-select", args: ["-p"], timeout: 3)
        async let brewVerTask: String? = {
            guard let brewPath else { return nil }
            let out = await SafeShellRunner.run(brewPath, args: ["--version"], timeout: 5).stdout
            return parseFirstVersion(from: out)
        }()

        // Query Homebrew installed versions for managed formulas in one fast call
        async let brewManagedVersionsTask: [String: String] = {
            guard let brewPath else { return [:] }
            let res = await SafeShellRunner.run(
                brewPath,
                args: ["list", "--formula", "--versions", "smartmontools", "ollama"],
                timeout: 6,
                environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"]
            )
            var map: [String: String] = [:]
            for line in res.stdout.components(separatedBy: .newlines) {
                let parts = line.split(separator: " ", omittingEmptySubsequences: true)
                if parts.count >= 2 {
                    map[String(parts[0])] = String(parts[1])
                }
            }
            return map
        }()

        // Query outdated Homebrew formulas only when explicitly requested (or fast local cache check)
        async let outdatedMapTask: [String: String] = {
            guard checkUpdates, let brewPath else { return [:] }
            let res = await SafeShellRunner.run(
                brewPath,
                args: ["outdated", "--formula", "--json=v2"],
                timeout: 25
            )
            return parseBrewOutdatedJSON(res.stdout)
        }()

        async let smartExternalVerTask: String? = {
            guard let smartPath else { return nil }
            let out = await SafeShellRunner.run(smartPath, args: ["--version"], timeout: 3).stdout
            return parseFirstVersion(from: out)
        }()

        async let ollamaExternalVerTask: String? = {
            guard let ollamaPath else { return nil }
            let res = await SafeShellRunner.run(ollamaPath, args: ["--version"], timeout: 3)
            let combined = res.stdout + "\n" + res.stderr
            return parseFirstVersion(from: combined)
        }()

        let cltInstalled = (await cltRes).exitCode == 0
        let brewVersion = await brewVerTask
        let brewManaged = await brewManagedVersionsTask
        let outdatedMap = await outdatedMapTask
        let smartExtVer = await smartExternalVerTask
        let ollamaExtVer = await ollamaExternalVerTask

        // 1. Homebrew Prerequisite
        let brewSource: DependencyInstallSource = brewPath != nil
            ? .externalStandalone(version: brewVersion ?? "")
            : .missing

        let homebrewDep = ManagedDependency(
            id: "homebrew",
            nameZH: "Homebrew 包管理器",
            nameEN: "Homebrew Package Manager",
            brewFormula: nil,
            binaryName: "brew",
            kind: .prerequisite,
            roleZH: "MO 用于一键安装、检测更新（单更/全更）与安全卸载 CLI 诊断插件的官方基础设施。",
            roleEN: "macOS package manager powering MO's 1-click install, single/batch upgrade, and clean uninstall of CLI plugins.",
            fallbackZH: "未安装时 MO 仍可依赖 macOS 原生工具完成约 90% 的体检项；安装后可一键补全所有硬件探针。",
            fallbackEN: "MO still completes ~90% of diagnostics using built-in macOS tools; installing Homebrew unlocks 1-click plugin management.",
            source: brewSource,
            binaryPath: brewPath,
            availableUpdateVersion: nil
        )

        // 2. smartmontools (smartctl)
        let smartSource: DependencyInstallSource = {
            if let v = brewManaged["smartmontools"] {
                return .homebrewManaged(version: v)
            }
            if smartPath != nil {
                return .externalStandalone(version: smartExtVer ?? "")
            }
            return .missing
        }()

        let smartDep = ManagedDependency(
            id: "smartmontools",
            nameZH: "smartmontools (smartctl)",
            nameEN: "smartmontools (smartctl)",
            brewFormula: "smartmontools",
            binaryName: "smartctl",
            kind: .recommended,
            roleZH: "精准读取内置 NVMe SSD 的真实磨损度（Wear %）、盘体温度（°C）、累计写入 TBW、通电时长与异常关机计数。",
            roleEN: "Reads exact internal NVMe SSD wear %, temperature, cumulative TBW written, power-on hours, and unsafe shutdown count.",
            fallbackZH: "缺失时自动降级为系统自带 diskutil（仅返回 SMART Verified 布尔值，无法读取磨损度与写入总量）。",
            fallbackEN: "Gracefully falls back to built-in diskutil (boolean SMART status only, without wear % or TBW telemetry).",
            source: smartSource,
            binaryPath: smartPath,
            availableUpdateVersion: outdatedMap["smartmontools"]
        )

        // 3. Ollama (Optional Local AI)
        let ollamaSource: DependencyInstallSource = {
            if let v = brewManaged["ollama"] {
                return .homebrewManaged(version: v)
            }
            if ollamaPath != nil {
                return .externalStandalone(version: ollamaExtVer ?? "")
            }
            return .missing
        }()

        let ollamaDep = ManagedDependency(
            id: "ollama",
            nameZH: "Ollama 本地大模型引擎",
            nameEN: "Ollama Local LLM Runtime",
            brewFormula: "ollama",
            binaryName: "ollama",
            kind: .optional,
            roleZH: "支持 100% 离线、零数据出境地在本地 Mac 运行开源大模型参与深度日志取证（使用云端 Gemini 4 Neon API 则无需安装）。",
            roleEN: "Runs open-source LLMs 100% offline on your Mac for private log analysis (optional if you use cloud APIs like Gemini 4 Neon).",
            fallbackZH: "不影响任何体检与云端 AI 辅助诊断功能；需要纯离线推理时可随时在此一键安装。",
            fallbackEN: "Does not affect audits or cloud AI diagnostics; install anytime if you want local offline inference.",
            source: ollamaSource,
            binaryPath: ollamaPath,
            availableUpdateVersion: outdatedMap["ollama"]
        )

        // Transparent inventory of macOS Built-In System Tools (0 install needed)
        let builtins: [NativeSystemTool] = [
            makeTool("diskutil", path: "/usr/sbin/diskutil", zh: "APFS 卷宗与磁盘健康基线", en: "APFS volumes & disk baseline", builtin: true),
            makeTool("tmutil", path: "/usr/bin/tmutil", zh: "时间机器本地快照审计与安全瘦身", en: "Time Machine snapshot audit & thinning", builtin: true),
            makeTool("pmset", path: "/usr/bin/pmset", zh: "温度降频、凌晨唤醒与电源断言", en: "Thermal throttling, wakeups & assertions", builtin: true),
            makeTool("log", path: "/usr/bin/log", zh: "系统统一日志统计与刷屏取证", en: "Unified log statistics & flood forensics", builtin: true),
            makeTool("sysctl", path: "/usr/sbin/sysctl", zh: "机型、核心、内存与 Swap 指标", en: "Hardware model, cores, RAM & Swap", builtin: true),
            makeTool("launchctl", path: "/bin/launchctl", zh: "僵尸自启项与后台守护进程审计", en: "LaunchAgent & daemon audit", builtin: true),
            makeTool("csrutil / fdesetup", path: "/usr/bin/csrutil", zh: "SIP 与 FileVault 安全基线检查", en: "SIP & FileVault security baseline", builtin: true),
            makeTool("networksetup", path: "/usr/sbin/networksetup", zh: "有线/Wi-Fi 网卡优先级核查", en: "Ethernet / Wi-Fi service order check", builtin: true)
        ]

        // Auto-detected developer cache tools (never required to install)
        let devTools: [NativeSystemTool] = [
            NativeSystemTool(
                name: "npm",
                path: SafeShellRunner.which("npm"),
                roleZH: "仅本机已装时自动调用官方 CLI 安全清理 npm 缓存",
                roleEN: "Auto-detected only if installed; delegates npm cache cleanup safely",
                isSystemBuiltin: false
            ),
            NativeSystemTool(
                name: "uv",
                path: SafeShellRunner.which("uv"),
                roleZH: "仅本机已装时自动调用官方 CLI 安全清理 Python uv 缓存",
                roleEN: "Auto-detected only if installed; delegates Python uv cache cleanup safely",
                isSystemBuiltin: false
            )
        ]

        return DependencyAuditSnapshot(
            dependencies: [homebrewDep, smartDep, ollamaDep],
            builtinTools: builtins,
            devCacheTools: devTools,
            homebrewPath: brewPath,
            xcodeCLTInstalled: cltInstalled,
            checkedUpdatesAt: checkUpdates ? Date() : nil
        )
    }

    /// Launches macOS Terminal with the official Homebrew installer command (requires interactive TTY password).
    @MainActor
    public static func openOfficialHomebrewInstallerInTerminal() {
        let script = """
        tell application "Terminal"
            activate
            do script "\(officialHomebrewInstallCommand.replacingOccurrences(of: "\"", with: "\\\""))"
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var err: NSDictionary?
            appleScript.executeAndReturnError(&err)
            if err != nil {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(officialHomebrewInstallCommand, forType: .string)
                if let url = URL(string: "https://brew.sh") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    @MainActor
    public static func copyHomebrewInstallCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(officialHomebrewInstallCommand, forType: .string)
    }

    public static func triggerXcodeCLTInstall() {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
        proc.arguments = ["--install"]
        try? proc.run()
    }

    private static func makeTool(_ name: String, path: String, zh: String, en: String, builtin: Bool) -> NativeSystemTool {
        NativeSystemTool(
            name: name,
            path: FileManager.default.isExecutableFile(atPath: path) ? path : nil,
            roleZH: zh,
            roleEN: en,
            isSystemBuiltin: builtin
        )
    }

    private static func parseFirstVersion(from text: String) -> String? {
        let pattern = #"\b\d+\.\d+(?:\.\d+)?\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if let match = regex.firstMatch(in: text, range: range),
           let swiftRange = Range(match.range, in: text) {
            return String(text[swiftRange])
        }
        return nil
    }

    private static func parseBrewOutdatedJSON(_ jsonText: String) -> [String: String] {
        guard let data = jsonText.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formulae = obj["formulae"] as? [[String: Any]] else {
            return [:]
        }
        var result: [String: String] = [:]
        for f in formulae {
            if let name = f["name"] as? String,
               let current = f["current_version"] as? String {
                result[name] = current
            }
        }
        return result
    }
}
