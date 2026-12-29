import Foundation
import Observation
import AppKit
import Darwin

@MainActor
@Observable
public final class MOAppState {
    // Navigation & UI
    public var selectedSection: MOSection = .onboarding
    public var isSidebarVisible: Bool = true
    public var selectedAuditTab: AuditSubTab = .hardware
    public var selectedWorkbenchItemID: String?

    // Onboarding, Intro Video & Readiness
    public var hasCompletedIntroVideo: Bool = false {
        didSet { UserDefaults.standard.set(hasCompletedIntroVideo, forKey: "mo.intro.video.v1.completed") }
    }
    public var hasAcknowledgedBackupNotice: Bool = false {
        didSet { UserDefaults.standard.set(hasAcknowledgedBackupNotice, forKey: "mo.backup.notice.ack") }
    }
    public var onboardingStep: Int = 0 // 0, 1, 2
    public var onboardingAllInOneMode: Bool = false

    public var smartctlPath: String?
    public var homebrewPath: String?
    public var hasFullDiskAccess: Bool = false
    public var appPathCopiedNotice: Bool = false
    public var detectedOllamaModels: [String] = []
    public var fetchedModels: [String] = [] {
        didSet { saveCurrentProviderProfile() }
    }
    public var isFetchingModels: Bool = false
    public var fetchModelsStatus: String?
    public var isTestingAIConnection: Bool = false
    public var aiConnectionStatus: String?
    public var verifiedConnectionSignature: String = "" {
        didSet { UserDefaults.standard.set(verifiedConnectionSignature, forKey: "mo.llm.verified.sig") }
    }
    public var providerProfiles: [String: PersistedProviderProfile] = [:]
    public var savedAIFeasibilityNotes: [String: PersistedAIFeasibilityRecord] = [:] {
        didSet { persistAIFeasibilityNotes() }
    }
    private var isRestoringPersistedState: Bool = false
    public var isInstallingSmartctl: Bool = false
    public var dependencyInstallLogs: [String] = []
    public var dependencySnapshot: DependencyAuditSnapshot? = nil
    public var isCheckingDependencies: Bool = false
    public var isCheckingDependencyUpdates: Bool = false
    public var activeDependencyOpLabel: String? = nil
    public var activeDependencyTargetID: String? = nil
    public var dependencyStatusBanner: String? = nil
    private let brewRunner = StreamingBrewRunner()

    // User Preferences & AI Config
    public var intentProfile: UserIntentProfile = UserIntentProfile() {
        didSet { persistIntent() }
    }
    public var llmConfig: LLMConfiguration = LLMConfiguration() {
        didSet {
            persistLLMConfig()
            saveCurrentProviderProfile()
        }
    }
    public var whitelistedIDs: Set<String> = [] {
        didSet { persistWhitelist() }
    }

    // Audit Lifecycle
    public var isAuditing: Bool = false
    public var auditProgress: Double = 0.0
    public var auditPhaseText: String = ""
    public var currentSnapshot: AuditSnapshot?
    public var preExecutionSnapshot: AuditSnapshot?
    public var comparison: BeforeAfterComparison?
    private var auditTask: Task<Void, Never>?

    // Workbench & Per-Action Auth / Live Execution
    public var interventions: [InterventionItem] = []
    public var executionLogs: [ExecutionLogEntry] = []
    public var backupVault: [BackupVaultRecord] = []

    // Active Per-Action Auth & Live Streaming Sheet State
    public var pendingQueue: [InterventionItem] = []
    public var currentQueueIndex: Int = 0
    public var activeAuthItem: InterventionItem?
    public var showAuthExecSheet: Bool = false
    public var isExecutingAction: Bool = false
    public var activeStreamLines: [String] = []
    public var activeAuthError: String?
    public var activeExecOutcome: ExecutionOutcome = .pending
    private let ptyExecutor = LivePTYExecutor()
    private let dependencyExecutor = LivePTYExecutor()

    // AI Forensics State
    public var isRunningAI: Bool = false
    public var aiDeepReport: String = ""
    public var aiErrorMessage: String?
    public var aiChatMessages: [AIChatMessage] = []
    public var showPayloadPreview: Bool = false

    // File Cleaner & Space Lens State
    public var diskScanPreset: DiskScanPreset = .home
    public var customScanURL: URL? = nil
    public var diskRootNode: DiskNode? = nil
    public var currentDiskPath: String = ""
    public var selectedFilePaths: Set<String> = []
    public var isScanningDisk: Bool = false
    public var isDiskScanPaused: Bool = false
    public var diskScanProgress: DiskScanProgress? = nil
    public var diskStatusMessage: String? = nil
    public var isMovingToTrash: Bool = false
    public var isPreparingUninstallPlan: Bool = false
    public var activeUninstallPlan: AppUninstallPlan? = nil
    public var detectedEcosystems: [EcosystemQuickStatus] = []
    public var trashFailureBatch: TrashFailureBatch? = nil
    public var trashedFileRecords: [TrashedFileRecord] = [] {
        didSet { persistTrashedFiles() }
    }
    private var diskScanTask: Task<Void, Never>?
    private var activeDiskScanControl: DiskScanControlToken?
    private var diskScanGeneration: Int = 0

    // In-App GitHub Releases Hot-Updater (Option A)
    public let updater = AppUpdater()

    // Standalone iPhone Care State (Plan A — Bundled libimobiledevice + Parallel AI)
    public var iphoneConnectionState: IPhoneConnectionState = .disconnected
    public var iphoneSnapshot: IPhoneAuditSnapshot? = nil
    public var iphonePreCleanupSnapshot: IPhoneAuditSnapshot? = nil
    public var iphoneCleanupDelta: IPhoneCleanupDelta? = nil
    public var macLocalIOSBackups: [MacLocalIOSBackup] = []
    public var isScanningIPhone: Bool = false
    public var iphoneScanProgress: Double = 0.0
    public var iphoneScanPhaseZH: String = ""
    public var iphoneScanPhaseEN: String = ""
    public var iphoneScanError: String? = nil
    public var selectedIPhoneCleanupIDs: Set<String> = []
    public var completedIPhoneGuidedIDs: Set<String> = []
    public var isExecutingIPhoneCleanup: Bool = false
    public var iphoneCleanupProgressText: String = ""
    public var iphoneCleanupLogs: [IPhoneCleanupLogEntry] = []
    public var isRunningIPhoneAI: Bool = false
    public var iphoneAIDeepReport: String = ""
    public var iphoneAIError: String? = nil
    public var iphoneAIChatMessages: [AIChatMessage] = []
    public var iphoneItemAINotes: [String: PersistedAIFeasibilityRecord] = [:] {
        didSet { persistIPhoneItemAINotes() }
    }
    public var askingIPhoneItemID: String? = nil
    public var showIPhoneAIPayloadPreview: Bool = false
    public var iphoneUSBStabilityNotice: String? = nil
    public var iphoneDebugLogs: [String] = []
    public var showIPhoneDebugLogs: Bool = false
    private let iphoneMonitor = IPhoneDeviceMonitor()
    private var iphoneScanTask: Task<Void, Never>?
    private var iphoneDisconnectDebounceTask: Task<Void, Never>?
    private var userCancelledIPhoneScan: Bool = false
    private var activeIPhoneScanUDID: String?

    // Compliant Google Antigravity Local ACP State
    public var antigravityStatus: AntigravityConnectionStatus = .unknown
    public var isAntigravityMocked: Bool = false
    /// Remembers the user's most recently used API / Ollama provider so toggling between
    /// "Local Antigravity (ACP)" and "API Key / Ollama" restores their exact API provider seamlessly.
    public var lastAPIProvider: LLMProviderType = .gemini {
        didSet {
            if !isRestoringPersistedState && !lastAPIProvider.usesLocalACPHarness {
                UserDefaults.standard.set(lastAPIProvider.rawValue, forKey: "mo.llm.lastAPIProvider")
            }
        }
    }

    // Local UI Test Mode & Loopback Web Test Panel (Off by default; opt-in via --test-mode or ⌥⌘T)
    public var isTestModeActive: Bool = false
    public var testServerPort: UInt16 = 19820
    public var testPanelError: String? = nil
    private var testHarnessServer: MOTestHarnessServer? = nil

    public var testPanelURL: URL {
        URL(string: "http://127.0.0.1:\(testServerPort)/")!
    }

    public init() {
        loadPersistedState()
        Task {
            await refreshReadiness()
        }
        Task {
            await refreshAntigravityStatus()
        }
        startIPhoneMonitoring()
        updater.scheduleSilentStartupCheck()
        checkLaunchTestModeArguments()
    }

    // MARK: - Compliant Google Antigravity (Official ACP) Lifecycle

    public func refreshAntigravityStatus(force: Bool = false) async {
        if isAntigravityMocked && !force { return }
        if force { isAntigravityMocked = false }

        guard let bin = AntigravityACPClient.findAGYBinaryPath() else {
            antigravityStatus = .notInstalled
            return
        }
        antigravityStatus = .connecting(binaryPath: bin)
        let probed = await AntigravityACPClient.shared.probeAndAuthenticate(timeout: 20)
        // Guard in case test mode injected a mock while probe was in flight
        if isAntigravityMocked && !force { return }
        antigravityStatus = probed

        if case .ready(let info) = probed, llmConfig.provider == .antigravityACP {
            if !info.availableModels.isEmpty {
                fetchedModels = info.availableModels
            }
            verifiedConnectionSignature = connectionSignature(apiKey: "")
        }
    }

    public func connectAntigravityNeonPreset() async {
        let l10n = LocalizationManager.shared
        // If tester has mocked a ready Antigravity state in Test Mode, switch cleanly without clobbering the mock
        if isAntigravityMocked, case .ready(let info) = antigravityStatus {
            switchLLMProvider(to: .antigravityACP)
            llmConfig.model = "gemini-4-neon"
            llmConfig.reasoningEffort = .extraHigh
            fetchedModels = info.availableModels
            verifiedConnectionSignature = connectionSignature(apiKey: "")
            aiConnectionStatus = l10n.t(
                "✓ 已通过官方 ACP 接入 Antigravity（\(info.tierName) · gemini-4-neon · Extra High ★）",
                "✓ Connected via Official Antigravity ACP (\(info.tierName) · gemini-4-neon · Extra High ★)"
            )
            return
        }

        isAntigravityMocked = false
        // Always switch active mode to Antigravity so the Left Card highlights immediately
        // and the dedicated Antigravity panel underneath shows exact ready / login / install guidance.
        switchLLMProvider(to: .antigravityACP)
        llmConfig.model = "gemini-4-neon"
        llmConfig.reasoningEffort = .extraHigh

        guard let bin = AntigravityACPClient.findAGYBinaryPath() else {
            antigravityStatus = .notInstalled
            verifiedConnectionSignature = ""
            aiConnectionStatus = nil
            return
        }

        antigravityStatus = .connecting(binaryPath: bin)
        aiConnectionStatus = l10n.t("正在通过官方 ACP 协议握手本机 Antigravity…", "Connecting to local Antigravity via official ACP…")

        let probed = await AntigravityACPClient.shared.probeAndAuthenticate(timeout: 22)
        antigravityStatus = probed

        switch probed {
        case .ready(let info):
            fetchedModels = info.availableModels
            if !info.availableModels.contains("gemini-4-neon"), let first = info.availableModels.first {
                llmConfig.model = first
            }
            verifiedConnectionSignature = connectionSignature(apiKey: "")
            aiConnectionStatus = l10n.t(
                "✓ 已通过官方 ACP 接入 Antigravity（\(info.tierName) · \(llmConfig.model) · \(llmConfig.reasoningEffort.shortLabel)）",
                "✓ Connected via Official Antigravity ACP (\(info.tierName) · \(llmConfig.model) · \(llmConfig.reasoningEffort.shortLabel))"
            )
        case .notAuthenticated:
            verifiedConnectionSignature = ""
            aiConnectionStatus = l10n.t(
                "⚠ 本机 Antigravity 尚未登录，请点击上方「打开终端登录 (agy login)」后重试。",
                "⚠ Antigravity is not signed in. Click Sign In (agy login) above and retry."
            )
        case .error(_, let msg):
            verifiedConnectionSignature = ""
            aiConnectionStatus = "⚠ \(msg)"
        case .notInstalled:
            verifiedConnectionSignature = ""
            aiConnectionStatus = l10n.t("⚠ 未检测到本机 Antigravity CLI（agy）。", "⚠ Antigravity CLI (agy) not found.")
        default:
            break
        }
    }

    public func openAntigravityTerminalLogin() {
        AntigravityACPClient.launchOfficialTerminalLogin(binaryPath: antigravityStatus.binaryPath)
    }

    // MARK: - Local UI Test Mode & Loopback Web Test Panel

    private func checkLaunchTestModeArguments() {
        let args = CommandLine.arguments
        let envFlag = ProcessInfo.processInfo.environment["MO_TEST_MODE"] == "1"
        guard envFlag || args.contains("--test-mode") else { return }

        if let portArg = args.first(where: { $0.hasPrefix("--test-port=") }),
           let parsed = UInt16(portArg.replacingOccurrences(of: "--test-port=", with: "")),
           parsed >= 1024 {
            testServerPort = parsed
        }
        startTestMode(openBrowser: false)
    }

    public func startTestMode(openBrowser: Bool = true) {
        if isTestModeActive, testHarnessServer != nil {
            if openBrowser { openTestPanelInBrowser() }
            return
        }
        let server = MOTestHarnessServer(port: testServerPort, appState: self)
        do {
            try server.start()
            testHarnessServer = server
            isTestModeActive = true
            testPanelError = nil
            if openBrowser {
                openTestPanelInBrowser()
            }
        } catch {
            testPanelError = error.localizedDescription
            isTestModeActive = false
        }
    }

    public func stopTestMode() {
        testHarnessServer?.stop()
        testHarnessServer = nil
        isTestModeActive = false
        testPanelError = nil
        resetAllTestMocks()
    }

    public func toggleTestMode(openBrowser: Bool = true) {
        if isTestModeActive {
            stopTestMode()
        } else {
            startTestMode(openBrowser: openBrowser)
        }
    }

    public func openTestPanelInBrowser() {
        NSWorkspace.shared.open(testPanelURL)
    }

    public func resetAllTestMocks() {
        updater.clearMockUpdateState()
        isAntigravityMocked = false
        isSidebarVisible = true
        Task {
            await refreshAntigravityStatus(force: true)
            await updater.checkForUpdates(userInitiated: false)
        }
    }

    // MARK: - Readiness & Full Dependency Lifecycle Management

    public var isDependencyBusy: Bool {
        activeDependencyOpLabel != nil
    }

    public func refreshReadiness(checkUpdates: Bool = false) async {
        isCheckingDependencies = true
        if checkUpdates { isCheckingDependencyUpdates = true }

        let snap = await DependencyInspector.inspectAll(checkUpdates: checkUpdates)
        dependencySnapshot = snap
        homebrewPath = snap.homebrewPath
        smartctlPath = snap.dependencies.first(where: { $0.id == "smartmontools" })?.binaryPath
        refreshSystemPermissions()

        let models = await LLMClient.detectLocalOllamaModels()
        detectedOllamaModels = models
        if llmConfig.provider == .ollama, let first = models.first, !models.contains(llmConfig.model) {
            llmConfig.model = first
        }

        if checkUpdates {
            let l10n = LocalizationManager.shared
            let outdated = snap.outdatedBrewFormulas.count
            dependencyStatusBanner = outdated > 0
                ? l10n.t("检测到 \(outdated) 个可更新的 Homebrew 插件，支持单独更新或全部更新", "\(outdated) Homebrew plugin update(s) available — upgrade individually or all at once")
                : l10n.t("✓ 依赖完整性与版本检查完成：当前托管插件均为最新版本", "✓ Completeness & version check done — all managed plugins are up to date")
        }
        isCheckingDependencies = false
        isCheckingDependencyUpdates = false
    }

    public func installSmartmontoolsViaHomebrew() async {
        await installBrewFormula("smartmontools")
    }

    public func installBrewFormula(_ formula: String) async {
        guard let brew = homebrewPath, !isDependencyBusy else { return }
        let l10n = LocalizationManager.shared
        isInstallingSmartctl = (formula == "smartmontools")
        activeDependencyTargetID = formula
        activeDependencyOpLabel = l10n.t("正在安装 \(formula)…", "Installing \(formula)…")
        dependencyStatusBanner = nil
        dependencyInstallLogs = ["$ \(brew) install \(formula)"]

        let res = await brewRunner.run(
            executable: brew,
            args: ["install", formula],
            extraEnv: ["HOMEBREW_NO_AUTO_UPDATE": "1"]
        ) { line in
            Task { @MainActor in
                self.dependencyInstallLogs.append(line)
            }
        }

        activeDependencyOpLabel = nil
        activeDependencyTargetID = nil
        isInstallingSmartctl = false

        if res.cancelled {
            dependencyStatusBanner = l10n.t("已中止安装 \(formula)（你可随时重新点击补全）", "Installation of \(formula) cancelled — resume anytime")
        } else if res.exitCode == 0 {
            dependencyStatusBanner = l10n.t("✓ 已成功安装 \(formula)", "✓ Successfully installed \(formula)")
        } else {
            dependencyStatusBanner = l10n.t("⚠ 安装 \(formula) 返回退出码 \(res.exitCode)，请查看下方终端日志", "⚠ Installing \(formula) exited with \(res.exitCode) — check logs below")
        }
        await refreshReadiness(checkUpdates: false)
    }

    public func installAllMissingRecommendedDependencies() async {
        guard let brew = homebrewPath, !isDependencyBusy else { return }
        let l10n = LocalizationManager.shared
        let missing = dependencySnapshot?.missingRecommendedFormulas ?? (smartctlPath == nil ? ["smartmontools"] : [])
        guard !missing.isEmpty else {
            dependencyStatusBanner = l10n.t("✓ 所有核心推荐插件均已安装完整", "✓ All recommended plugins are already installed")
            return
        }

        activeDependencyTargetID = "__all__"
        activeDependencyOpLabel = l10n.t("正在一键补全 \(missing.count) 项缺失依赖…", "Installing \(missing.count) missing plugin(s)…")
        isInstallingSmartctl = missing.contains("smartmontools")
        dependencyInstallLogs = ["$ \(brew) install \(missing.joined(separator: " "))"]

        let res = await brewRunner.run(
            executable: brew,
            args: ["install"] + missing,
            extraEnv: ["HOMEBREW_NO_AUTO_UPDATE": "1"]
        ) { line in
            Task { @MainActor in
                self.dependencyInstallLogs.append(line)
            }
        }

        activeDependencyOpLabel = nil
        activeDependencyTargetID = nil
        isInstallingSmartctl = false

        if res.cancelled {
            dependencyStatusBanner = l10n.t("已中止自动补全（可在侧边栏「依赖与插件」随时续装）", "Auto-install interrupted — resume anytime in Dependencies & Plugins")
        } else if res.exitCode == 0 {
            dependencyStatusBanner = l10n.t("✓ 缺失的核心依赖已全部补全就绪", "✓ All missing recommended plugins are now installed")
        } else {
            dependencyStatusBanner = l10n.t("⚠ 自动补全退出码 \(res.exitCode)，请查看下方实时日志", "⚠ Batch install exited with \(res.exitCode) — see live console")
        }
        await refreshReadiness(checkUpdates: false)
    }

    public func upgradeBrewFormula(_ formula: String) async {
        guard let brew = homebrewPath, !isDependencyBusy else { return }
        let l10n = LocalizationManager.shared
        activeDependencyTargetID = formula
        activeDependencyOpLabel = l10n.t("正在更新 \(formula)…", "Upgrading \(formula)…")
        dependencyInstallLogs = ["$ \(brew) upgrade \(formula)"]

        let res = await brewRunner.run(
            executable: brew,
            args: ["upgrade", formula],
            extraEnv: ["HOMEBREW_NO_AUTO_UPDATE": "1"]
        ) { line in
            Task { @MainActor in
                self.dependencyInstallLogs.append(line)
            }
        }

        activeDependencyOpLabel = nil
        activeDependencyTargetID = nil

        if res.cancelled {
            dependencyStatusBanner = l10n.t("已中止更新 \(formula)", "Upgrade of \(formula) cancelled")
        } else if res.exitCode == 0 {
            dependencyStatusBanner = l10n.t("✓ \(formula) 已更新至最新版本", "✓ \(formula) upgraded to latest version")
        } else {
            dependencyStatusBanner = l10n.t("⚠ 更新 \(formula) 退出码 \(res.exitCode)", "⚠ Upgrading \(formula) exited with \(res.exitCode)")
        }
        await refreshReadiness(checkUpdates: true)
    }

    public func upgradeAllBrewDependencies() async {
        guard let brew = homebrewPath, !isDependencyBusy else { return }
        let l10n = LocalizationManager.shared
        let targets: [String] = {
            if let snap = dependencySnapshot, !snap.outdatedBrewFormulas.isEmpty {
                return snap.outdatedBrewFormulas
            }
            return dependencySnapshot?.homebrewManagedFormulas ?? []
        }()
        guard !targets.isEmpty else {
            dependencyStatusBanner = l10n.t("当前没有需要通过 Homebrew 更新的托管插件", "No Homebrew-managed plugins to upgrade right now")
            return
        }

        activeDependencyTargetID = "__all__"
        activeDependencyOpLabel = l10n.t("正在更新索引并升级全部 \(targets.count) 项插件…", "Updating Homebrew & upgrading \(targets.count) plugin(s)…")
        dependencyInstallLogs = ["$ \(brew) update && \(brew) upgrade \(targets.joined(separator: " "))"]

        let upd = await brewRunner.run(executable: brew, args: ["update"]) { line in
            Task { @MainActor in self.dependencyInstallLogs.append(line) }
        }
        if upd.cancelled {
            activeDependencyOpLabel = nil
            activeDependencyTargetID = nil
            dependencyStatusBanner = l10n.t("已中止全部更新", "Batch upgrade cancelled")
            return
        }

        let res = await brewRunner.run(
            executable: brew,
            args: ["upgrade"] + targets,
            extraEnv: ["HOMEBREW_NO_AUTO_UPDATE": "1"]
        ) { line in
            Task { @MainActor in self.dependencyInstallLogs.append(line) }
        }

        activeDependencyOpLabel = nil
        activeDependencyTargetID = nil

        if res.cancelled {
            dependencyStatusBanner = l10n.t("已中止全部更新", "Batch upgrade cancelled")
        } else if res.exitCode == 0 {
            dependencyStatusBanner = l10n.t("✓ 全部 \(targets.count) 项 Homebrew 插件均已更新完成", "✓ All \(targets.count) Homebrew plugin(s) upgraded")
        } else {
            dependencyStatusBanner = l10n.t("⚠ 全部更新返回退出码 \(res.exitCode)，请检查日志", "⚠ Batch upgrade exited with \(res.exitCode)")
        }
        await refreshReadiness(checkUpdates: true)
    }

    public func uninstallBrewFormula(_ formula: String) async {
        guard let brew = homebrewPath, !isDependencyBusy else { return }
        let l10n = LocalizationManager.shared
        activeDependencyTargetID = formula
        activeDependencyOpLabel = l10n.t("正在卸载 \(formula)…", "Uninstalling \(formula)…")
        dependencyInstallLogs = ["$ \(brew) uninstall \(formula)"]

        let res = await brewRunner.run(
            executable: brew,
            args: ["uninstall", formula],
            extraEnv: ["HOMEBREW_NO_AUTO_UPDATE": "1"]
        ) { line in
            Task { @MainActor in
                self.dependencyInstallLogs.append(line)
            }
        }

        activeDependencyOpLabel = nil
        activeDependencyTargetID = nil

        if res.cancelled {
            dependencyStatusBanner = l10n.t("已中止卸载 \(formula)", "Uninstall of \(formula) cancelled")
        } else if res.exitCode == 0 {
            dependencyStatusBanner = l10n.t("✓ 已安全卸载 \(formula)（可随时再次一键装回）", "✓ Uninstalled \(formula) — reinstall anytime with 1 click")
        } else {
            dependencyStatusBanner = l10n.t("⚠ 卸载 \(formula) 返回退出码 \(res.exitCode)", "⚠ Uninstalling \(formula) exited with \(res.exitCode)")
        }
        await refreshReadiness(checkUpdates: false)
    }

    public func cancelDependencyOperation() {
        brewRunner.cancel()
    }

    public func selectAIModeAntigravity() async {
        await connectAntigravityNeonPreset()
    }

    public func selectAIModeAPI() {
        let target: LLMProviderType = lastAPIProvider.usesLocalACPHarness ? .gemini : lastAPIProvider
        if llmConfig.provider.usesLocalACPHarness {
            switchLLMProvider(to: target)
        }
    }

    public func applyRecommendedGeminiNeonPreset() {
        if llmConfig.provider == .antigravityACP {
            llmConfig.model = "gemini-4-neon"
            llmConfig.reasoningEffort = .extraHigh
        } else {
            if llmConfig.provider != .gemini && llmConfig.provider != .uTokenMe {
                switchLLMProvider(to: .gemini)
            }
            llmConfig.model = "gemini-4-neon"
            llmConfig.reasoningEffort = .extraHigh
        }
        fetchModelsStatus = LocalizationManager.shared.t(
            "已应用推荐配置：Gemini 4 Neon + Extra High 推理强度",
            "Applied recommended preset: Gemini 4 Neon + Extra High reasoning"
        )
    }

    private func sanitizedBaseURL(_ raw: String, for provider: LLMProviderType) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return provider.defaultBaseURL }
        let normalized = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let otherDefaults = LLMProviderType.allCases
            .filter { $0 != provider }
            .map { $0.defaultBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() }
        if otherDefaults.contains(normalized) {
            return provider.defaultBaseURL
        }
        return trimmed
    }

    public func switchLLMProvider(to provider: LLMProviderType) {
        guard provider.isAvailable else { return }
        let outgoing = llmConfig.provider
        // 1. Persist outgoing provider's settings cleanly BEFORE changing llmConfig.provider
        saveCurrentProviderProfile()

        if outgoing == .antigravityACP && provider != .antigravityACP {
            Task { await AntigravityACPClient.shared.shutdown() }
        }
        if !provider.usesLocalACPHarness {
            lastAPIProvider = provider
        }

        // 2. Atomically switch provider + baseURL + model + fetchedModels with persistence suppressed
        //    so llmConfig.didSet never overwrites the incoming provider with the outgoing provider's Base URL.
        isRestoringPersistedState = true
        var nextConfig = llmConfig
        nextConfig.provider = provider
        if let saved = providerProfiles[provider.rawValue] {
            nextConfig.baseURL = sanitizedBaseURL(saved.baseURL, for: provider)
            nextConfig.model = saved.model.isEmpty ? provider.defaultModel : saved.model
            fetchedModels = saved.fetchedModels
        } else {
            nextConfig.baseURL = provider.defaultBaseURL
            nextConfig.model = provider == .ollama
                ? (detectedOllamaModels.first ?? provider.defaultModel)
                : provider.defaultModel
            fetchedModels = []
        }
        llmConfig = nextConfig
        isRestoringPersistedState = false

        persistLLMConfig()
        saveCurrentProviderProfile()
        fetchModelsStatus = nil
        aiConnectionStatus = nil

        if provider == .antigravityACP && antigravityStatus == .unknown && !isAntigravityMocked {
            Task { await refreshAntigravityStatus() }
        }
    }

    public func clearCurrentAIConfig() {
        let p = llmConfig.provider
        KeychainStore.clearAPIKey(for: p)
        providerProfiles.removeValue(forKey: p.rawValue)
        persistProviderProfiles()
        llmConfig.baseURL = p.defaultBaseURL
        llmConfig.model = p.defaultModel
        fetchedModels = []
        verifiedConnectionSignature = ""
        fetchModelsStatus = nil
        aiConnectionStatus = LocalizationManager.shared.t(
            "已清空「\(p.rawValue)」的本地 API 配置与密钥",
            "Cleared saved API configuration & key for \(p.rawValue)"
        )
    }

    public func connectionSignature(apiKey: String) -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(llmConfig.provider.rawValue)|\(llmConfig.baseURL.trimmingCharacters(in: .whitespacesAndNewlines))|\(llmConfig.model.trimmingCharacters(in: .whitespacesAndNewlines))|\(trimmedKey.count):\(trimmedKey.suffix(6))"
    }

    public func isConnectionVerified(apiKey: String) -> Bool {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if llmConfig.provider.requiresAPIKey && trimmedKey.isEmpty { return false }
        return !verifiedConnectionSignature.isEmpty && verifiedConnectionSignature == connectionSignature(apiKey: trimmedKey)
    }

    public func shouldBreatheConnectivity(apiKey: String) -> Bool {
        guard !isTestingAIConnection else { return false }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasCreds = !llmConfig.provider.requiresAPIKey || !trimmedKey.isEmpty
        return hasCreds && !isConnectionVerified(apiKey: trimmedKey)
    }

    public func fetchAvailableModels(apiKey: String) async {
        guard !isFetchingModels else { return }
        let l10n = LocalizationManager.shared
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        isFetchingModels = true
        fetchModelsStatus = l10n.t("正在拉取可用模型列表...", "Fetching available models...")
        do {
            let list = try await LLMClient.fetchModels(config: llmConfig, apiKey: trimmedKey)
            // Silently persist verified key in local encrypted vault ONLY (never triggers Keychain prompt)
            if !trimmedKey.isEmpty && llmConfig.provider.requiresAPIKey {
                KeychainStore.saveAPIKey(trimmedKey, for: llmConfig.provider, syncToKeychain: false)
            }
            fetchedModels = list
            if !list.isEmpty && !list.contains(llmConfig.model) {
                if let neon = list.first(where: { $0.lowercased().contains("gemini-4-neon") }) {
                    llmConfig.model = neon
                } else {
                    llmConfig.model = list[0]
                }
            }
            fetchModelsStatus = l10n.t("✓ 成功拉取 \(list.count) 个模型，请在下拉列表中选择", "✓ Loaded \(list.count) models — select from the list")
        } catch {
            fetchModelsStatus = "⚠ \(error.localizedDescription)"
        }
        isFetchingModels = false
    }

    public func testAIConnection(apiKey: String) async {
        guard !isTestingAIConnection else { return }
        let l10n = LocalizationManager.shared
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        isTestingAIConnection = true
        aiConnectionStatus = l10n.t("正在验证模型连通性与推理参数...", "Testing model connectivity & reasoning config...")
        do {
            if llmConfig.provider == .antigravityACP && !isAntigravityMocked {
                let probed = await AntigravityACPClient.shared.probeAndAuthenticate(timeout: 20)
                antigravityStatus = probed
            }
            let res = try await LLMClient.analyze(
                config: llmConfig,
                apiKey: trimmedKey,
                systemPrompt: "Reply with exactly: MO_OK",
                userPrompt: "Ping"
            )
            // Silently persist verified key in local encrypted vault ONLY (never triggers Keychain prompt)
            if !trimmedKey.isEmpty && llmConfig.provider.requiresAPIKey {
                KeychainStore.saveAPIKey(trimmedKey, for: llmConfig.provider, syncToKeychain: false)
            }
            let preview = String(res.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            verifiedConnectionSignature = connectionSignature(apiKey: trimmedKey)
            aiConnectionStatus = l10n.t("✓ 连接成功（\(llmConfig.model) · \(llmConfig.reasoningEffort.shortLabel)）：\(preview)", "✓ Connected (\(llmConfig.model) · \(llmConfig.reasoningEffort.shortLabel)): \(preview)")
        } catch {
            verifiedConnectionSignature = ""
            aiConnectionStatus = "⚠ \(error.localizedDescription)"
        }
        isTestingAIConnection = false
    }

    public func replayIntroVideo() {
        hasCompletedIntroVideo = false
        selectedSection = .onboarding
    }

    public func refreshSystemPermissions() {
        hasFullDiskAccess = Self.probeFullDiskAccess()
    }

    /// Non-prompting kernel read probe for Full Disk Access (avoids POSIX-only false positives).
    private static func probeFullDiskAccess() -> Bool {
        let probes = [
            "/Library/Preferences/com.apple.TimeMachine.plist",
            "/Library/Application Support/com.apple.TCC/TCC.db",
            "\(NSHomeDirectory())/Library/Application Support/com.apple.TCC/TCC.db"
        ]
        for path in probes {
            let fd = Darwin.open(path, O_RDONLY)
            if fd >= 0 {
                Darwin.close(fd)
                return true
            }
        }
        return false
    }

    public func openFullDiskAccessSettings() {
        openPrivacyPane("Privacy_AllFiles")
    }

    public func openAppManagementSettings() {
        openPrivacyPane("Privacy_AppBundles")
    }

    public func openFilesAndFoldersSettings() {
        openPrivacyPane("Privacy_FilesAndFolders")
    }

    public func openAutomationSettings() {
        openPrivacyPane("Privacy_Automation")
    }

    private func openPrivacyPane(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        } else if let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") {
            NSWorkspace.shared.open(fallback)
        }
    }

    public func revealMOAppInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    public func copyMOAppBundlePath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Bundle.main.bundlePath, forType: .string)
        appPathCopiedNotice = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            self.appPathCopiedNotice = false
        }
    }

    // MARK: - Safe-Mode Read-Only 5-Phase Audit

    public func startSafeAudit(navigateToOverview: Bool = true) {
        guard !isAuditing else { return }
        if navigateToOverview {
            selectedSection = .overview
        }
        isAuditing = true
        auditProgress = 0.05

        let l10n = LocalizationManager.shared
        auditTask = Task {
            do {
                auditPhaseText = l10n.t("阶段 1/5：采集系统负载、内存压力与崩溃清单...", "Phase 1/5: Sampling CPU, memory pressure & diagnostic reports...")
                let baseline = await SystemBaselineProbe.collect()
                try Task.checkCancellation()
                auditProgress = 0.22

                auditPhaseText = l10n.t("阶段 2/5：检测内置 SSD SMART、APFS 快照与网卡顺序...", "Phase 2/5: Inspecting NVMe SMART, APFS snapshots & network priority...")
                let (smart, storage, secNet) = await HardwareStorageProbe.collect()
                try Task.checkCancellation()
                auditProgress = 0.44

                auditPhaseText = l10n.t("阶段 3/5：解析系统日志统计并 4 秒实时抽样进程创建速率...", "Phase 3/5: Analyzing log statistics & 4s live fork-rate sample...")
                let (logs, overnightHours) = await LogForensicsProbe.collect()
                try Task.checkCancellation()
                auditProgress = 0.68

                auditPhaseText = l10n.t("阶段 4/5：审计 LaunchDaemons/Agents 与凌晨电源活动...", "Phase 4/5: Auditing LaunchAgents/Daemons & overnight power events...")
                let overnight = await OvernightServicesProbe.collect(overnightHours: overnightHours)
                try Task.checkCancellation()
                auditProgress = 0.82

                auditPhaseText = l10n.t("阶段 5/5：限时扫描僵尸系统垃圾并执行五道防误删预检...", "Phase 5/5: Safe-scanning zombie junk with 5-gate pre-flight guardrails...")
                let junk = await ZombieJunkProbe.collect()
                try Task.checkCancellation()
                auditProgress = 0.95

                let rating = CalmRatingEngine.evaluate(
                    baseline: baseline,
                    smart: smart,
                    storage: storage,
                    securityNet: secNet,
                    logs: logs,
                    overnight: overnight,
                    junk: junk,
                    intent: intentProfile
                )

                let snapshot = AuditSnapshot(
                    id: UUID(),
                    timestamp: Date(),
                    baseline: baseline,
                    smart: smart,
                    storage: storage,
                    securityNet: secNet,
                    logs: logs,
                    overnight: overnight,
                    junkCandidates: junk,
                    rating: rating
                )

                currentSnapshot = snapshot
                var built = RemediationEngine.buildInterventions(from: snapshot, whitelistedIDs: whitelistedIDs)
                for idx in built.indices {
                    let cacheKey = feasibilityCacheKey(for: built[idx])
                    if let cached = savedAIFeasibilityNotes[cacheKey] {
                        built[idx].aiFeasibilityNote = cached.note
                    }
                }
                interventions = built
                if selectedWorkbenchItemID == nil {
                    selectedWorkbenchItemID = interventions.first?.id
                }

                // If we already ran cleanup earlier in this session, compute live Before vs After comparison
                if let before = preExecutionSnapshot, !executionLogs.isEmpty {
                    comparison = BeforeAfterComparison(
                        before: before,
                        after: snapshot,
                        executedAt: Date(),
                        executionLogs: executionLogs
                    )
                }

                auditProgress = 1.0
                auditPhaseText = l10n.t("只读安全体检完成", "Read-only safe audit complete")
                isAuditing = false
            } catch {
                auditPhaseText = l10n.t("体检已被用户中止", "Audit stopped by user")
                isAuditing = false
            }
        }
    }

    public func stopAudit() {
        auditTask?.cancel()
        auditTask = nil
        isAuditing = false
    }

    // MARK: - Workbench Controls

    public func toggleSelection(for itemID: String) {
        guard let idx = interventions.firstIndex(where: { $0.id == itemID }),
              !interventions[idx].isLocked else { return }
        interventions[idx].isSelected.toggle()
    }

    public func toggleWhitelist(for itemID: String) {
        if whitelistedIDs.contains(itemID) {
            whitelistedIDs.remove(itemID)
        } else {
            whitelistedIDs.insert(itemID)
        }
        if let idx = interventions.firstIndex(where: { $0.id == itemID }) {
            let wl = whitelistedIDs.contains(itemID)
            interventions[idx].isWhitelisted = wl
            if wl { interventions[idx].isSelected = false }
        }
    }

    public var selectedExecutableItems: [InterventionItem] {
        interventions.filter { $0.isSelected && !$0.isLocked && !$0.isWhitelisted }
    }

    public var totalSelectedBytes: Int64 {
        selectedExecutableItems.reduce(0) { $0 + $1.estimatedReclaimBytes }
    }

    // MARK: - Per-Action Password-Authenticated Live Execution Queue

    public func beginGuidedExecution() {
        let queue = selectedExecutableItems
        guard !queue.isEmpty else { return }
        if preExecutionSnapshot == nil {
            preExecutionSnapshot = currentSnapshot
        }
        pendingQueue = queue
        currentQueueIndex = 0
        prepareCurrentQueueItem()
        showAuthExecSheet = true
    }

    public func beginSingleAdHocAction(_ item: InterventionItem) {
        if preExecutionSnapshot == nil {
            preExecutionSnapshot = currentSnapshot
        }
        pendingQueue = [item]
        currentQueueIndex = 0
        prepareCurrentQueueItem()
        showAuthExecSheet = true
    }

    private func prepareCurrentQueueItem() {
        guard currentQueueIndex < pendingQueue.count else {
            finishQueueAndReverify()
            return
        }
        activeAuthItem = pendingQueue[currentQueueIndex]
        activeStreamLines = []
        activeAuthError = nil
        activeExecOutcome = .pending
        isExecutingAction = false
    }

    public func authenticateAndExecuteCurrent(password: String) async {
        guard let item = activeAuthItem, !isExecutingAction else { return }
        let l10n = LocalizationManager.shared
        activeAuthError = nil
        isExecutingAction = true
        activeExecOutcome = .running
        activeStreamLines = [
            "[MO] \(l10n.t("正在校验本机管理员密码...", "Verifying local Mac password..."))",
            "$ \(item.requiresRoot ? "sudo " : "")\(item.command)"
        ]

        // Automatic pre-flight backup before any destructive action
        let backedUp = RemediationEngine.backupFiles(for: item)
        if !backedUp.isEmpty {
            backupVault.insert(contentsOf: backedUp, at: 0)
            persistBackupVault()
            activeStreamLines.append("[MO] \(l10n.t("已自动备份 \(backedUp.count) 份原配置至回滚保险箱", "Backed up \(backedUp.count) file(s) to Rollback Vault"))")
        }

        var logEntry = ExecutionLogEntry(
            id: UUID(),
            itemId: item.id,
            itemTitle: l10n.isChinese ? item.titleZH : item.titleEN,
            command: item.command,
            requiresRoot: item.requiresRoot,
            startedAt: Date(),
            finishedAt: nil,
            outcome: .running,
            exitCode: nil,
            outputLines: activeStreamLines,
            backupDirectory: backedUp.first.map { URL(fileURLWithPath: $0.backupPath).deletingLastPathComponent().path }
        )

        let status = await ptyExecutor.executeStreaming(
            command: item.command,
            requiresRoot: item.requiresRoot,
            password: password
        ) { [weak self] line in
            Task { @MainActor in
                self?.activeStreamLines.append(line)
            }
        }

        logEntry.finishedAt = Date()
        logEntry.outputLines = activeStreamLines

        switch status {
        case .authFailed:
            activeAuthError = l10n.t("本机登录密码验证未通过，请重试。", "Mac password verification failed. Please try again.")
            activeExecOutcome = .pending
            isExecutingAction = false
            return
        case .succeeded(let code):
            activeExecOutcome = .succeeded
            logEntry.outcome = .succeeded
            logEntry.exitCode = code
            activeStreamLines.append("[MO] ✓ \(l10n.t("执行完成 (exit 0)", "Completed cleanly (exit 0)"))")
        case .interrupted:
            activeExecOutcome = .interrupted
            logEntry.outcome = .interrupted
            logEntry.exitCode = 130
            activeStreamLines.append("[MO] ⚡ \(l10n.t("已按你的指令立即打断执行，后续队列已暂停。", "Interrupted immediately by user. Remaining queue halted."))")
        case .failed(let code):
            activeExecOutcome = .failed
            logEntry.outcome = .failed
            logEntry.exitCode = code
            activeStreamLines.append("[MO] ⚠ \(l10n.t("命令返回非零状态码：\(code)", "Command exited with status \(code)"))")
        case .launchFailed(let err):
            activeExecOutcome = .failed
            logEntry.outcome = .failed
            logEntry.exitCode = -1
            activeStreamLines.append("[MO] ⚠ \(err)")
        }

        executionLogs.insert(logEntry, at: 0)
        isExecutingAction = false
    }

    public func interruptRunningAction() {
        ptyExecutor.interrupt()
    }

    public func proceedToNextOrFinish() {
        if activeExecOutcome == .interrupted {
            showAuthExecSheet = false
            selectedSection = .report
            startSafeAudit(navigateToOverview: false)
            return
        }
        currentQueueIndex += 1
        prepareCurrentQueueItem()
    }

    public func skipCurrentQueueItem() {
        guard !isExecutingAction else { return }
        if let item = activeAuthItem {
            let l10n = LocalizationManager.shared
            executionLogs.insert(ExecutionLogEntry(
                id: UUID(),
                itemId: item.id,
                itemTitle: l10n.isChinese ? item.titleZH : item.titleEN,
                command: item.command,
                requiresRoot: item.requiresRoot,
                startedAt: Date(),
                finishedAt: Date(),
                outcome: .skipped,
                exitCode: nil,
                outputLines: ["[MO] Skipped by user"],
                backupDirectory: nil
            ), at: 0)
        }
        currentQueueIndex += 1
        prepareCurrentQueueItem()
    }

    public func closeAuthSheet() {
        if isExecutingAction {
            interruptRunningAction()
        }
        showAuthExecSheet = false
        if !executionLogs.isEmpty {
            selectedSection = .report
            startSafeAudit(navigateToOverview: false)
        }
    }

    private func finishQueueAndReverify() {
        showAuthExecSheet = false
        selectedSection = .report
        startSafeAudit(navigateToOverview: false)
    }

    public func requestThinSnapshots() {
        let item = InterventionItem(
            id: "apfs.thin.snapshots",
            tier: "P1",
            categoryZH: "APFS 空间回收",
            categoryEN: "APFS Reclamation",
            titleZH: "安全瘦身今日 APFS 本地快照以立刻释放空间",
            titleEN: "Thin Local APFS Snapshots to Reclaim Space Immediately",
            impactZH: "将今天刚清理文件被本地快照暂锁的数据块立即归还给系统盘，绝不影响 NAS 远程备份。",
            impactEN: "Releases disk blocks pinned by today's local snapshots without touching remote backups.",
            estimatedReclaimBytes: Int64((currentSnapshot?.storage.purgeableEstimatedGB ?? 20) * 1e9),
            paths: ["/ (APFS Local Snapshots)"],
            command: "/usr/bin/tmutil thinlocalsnapshots / 35000000000 4",
            requiresRoot: false,
            guardrailStatus: .safeToClean,
            guardrailProofZH: "使用苹果官方 tmutil thinlocalsnapshots 命令，仅瘦身可清除本地快照。",
            guardrailProofEN: "Uses official Apple tmutil thinlocalsnapshots on purgeable snapshots only.",
            rollbackHintZH: "NAS/外置盘上的完整时间机器备份完全保留。",
            rollbackHintEN: "All remote/external Time Machine backups remain untouched.",
            backupSourcePaths: [],
            isSelected: true,
            isWhitelisted: false
        )
        beginSingleAdHocAction(item)
    }

    public func requestRestoreBackup(_ record: BackupVaultRecord) {
        let uid = getuid()
        let loadCmd = record.requiresRoot
            ? "launchctl enable system/\(URL(fileURLWithPath: record.originalPath).deletingPathExtension().lastPathComponent) 2>/dev/null || true; launchctl bootstrap system \"\(record.originalPath)\" 2>/dev/null || true"
            : "launchctl bootstrap gui/\(uid) \"\(record.originalPath)\" 2>/dev/null || true"
        let cmd = "cp -a \"\(record.backupPath)\" \"\(record.originalPath)\" && \(loadCmd)"

        let item = InterventionItem(
            id: "restore.\(record.id.uuidString)",
            tier: "P2",
            categoryZH: "配置还原",
            categoryEN: "Rollback Restore",
            titleZH: "从保险箱还原：\(URL(fileURLWithPath: record.originalPath).lastPathComponent)",
            titleEN: "Restore from Vault: \(URL(fileURLWithPath: record.originalPath).lastPathComponent)",
            impactZH: "将备份配置原样放回 \(record.originalPath) 并重新注册至 launchd。",
            impactEN: "Copies original plist back to \(record.originalPath) and re-registers with launchd.",
            estimatedReclaimBytes: 0,
            paths: [record.backupPath, record.originalPath],
            command: cmd,
            requiresRoot: record.requiresRoot,
            guardrailStatus: .reversibleWithBackup,
            guardrailProofZH: "原文件来源于 MO 自动创建的只读备份副本。",
            guardrailProofEN: "Restores exact preserved copy from MO's Backup Vault.",
            rollbackHintZH: "随时可再次在工作台停用。",
            rollbackHintEN: "Can be disabled again anytime.",
            backupSourcePaths: [],
            isSelected: true,
            isWhitelisted: false
        )
        beginSingleAdHocAction(item)
    }

    // MARK: - AI Deep Analysis & Per-Item Feasibility

    public func runDeepAIAnalysis(apiKeyOverride: String? = nil) async {
        guard let snap = currentSnapshot, !isRunningAI else { return }
        isRunningAI = true
        aiErrorMessage = nil
        let l10n = LocalizationManager.shared
        let payload = PrivacyRedactor.buildRedactedAuditJSON(from: snap, redactEnabled: llmConfig.redactSensitiveFields, extraKeywords: llmConfig.customRedactionKeywords)
        let overrideTrimmed = apiKeyOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let apiKey = overrideTrimmed.isEmpty ? KeychainStore.loadAPIKey(for: llmConfig.provider) : overrideTrimmed

        let systemPrompt = l10n.isChinese
            ? "你是 MO 的资深 macOS 运维取证顾问。你的风格克制、专业、不制造焦虑。请基于脱敏 JSON 遥测数据：1) 找出跨指标的隐藏根因关联；2) 指出哪些问题真正影响体验或 SSD 寿命，哪些完全不必折腾；3) 给出温和、可落地的建议。回答简洁清晰，使用 Markdown。"
            : "You are MO's calm senior macOS forensics specialist. Be clinical, empathetic, and anti-anxiety. Based on the redacted JSON telemetry: 1) uncover cross-signal root causes static rules miss; 2) clarify what genuinely impacts responsiveness or SSD longevity vs what can safely be ignored; 3) give practical, non-destructive guidance in concise Markdown. \(l10n.aiReplyLanguageInstruction)"

        let userPrompt = "Telemetry Snapshot:\n```json\n\(payload)\n```"

        do {
            let reply = try await LLMClient.analyze(config: llmConfig, apiKey: apiKey, systemPrompt: systemPrompt, userPrompt: userPrompt)
            aiDeepReport = reply
        } catch {
            aiErrorMessage = error.localizedDescription
        }
        isRunningAI = false
    }

    public func feasibilityCacheKey(for item: InterventionItem) -> String {
        if item.id.hasPrefix("spinner.") {
            // Stabilize across PID changes by keying on process command title
            return "spinner::\(item.titleEN)"
        }
        return item.id
    }

    public func feasibilityRecord(for item: InterventionItem) -> PersistedAIFeasibilityRecord? {
        savedAIFeasibilityNotes[feasibilityCacheKey(for: item)]
    }

    public func askAIFeasibility(for itemID: String) async {
        guard let snap = currentSnapshot,
              let idx = interventions.firstIndex(where: { $0.id == itemID }) else { return }
        let item = interventions[idx]
        let l10n = LocalizationManager.shared
        let apiKey = KeychainStore.loadAPIKey(for: llmConfig.provider)
        let redactedPaths = item.paths.map { llmConfig.redactSensitiveFields ? PrivacyRedactor.redact($0) : $0 }.joined(separator: ", ")

        let sys = l10n.isChinese
            ? "你是 MO 的防误删安全审核 AI。用 3~4 句通俗、克制的中文回答：1) 这项数据/服务是什么？2) 清理或停用后会不会影响正常使用或丢失数据？3) 建议清理还是保留？"
            : "You are MO's deletion safety co-pilot. Answer concisely in 3-4 sentences: 1) What is this item? 2) Could removing/disabling break anything or lose user data? 3) Clear recommendation: clean or keep? \(l10n.aiReplyLanguageInstruction)"

        let prompt = """
        Item: \(item.titleEN)
        Category: \(item.categoryEN)
        Paths: \(redactedPaths)
        Command: \(item.command)
        Guardrail check: \(item.guardrailProofEN)
        System Free GB: \(String(format: "%.1f", snap.storage.strictFreeGB))
        """

        do {
            let reply = try await LLMClient.analyze(config: llmConfig, apiKey: apiKey, systemPrompt: sys, userPrompt: prompt)
            if let liveIdx = interventions.firstIndex(where: { $0.id == itemID }) {
                interventions[liveIdx].aiFeasibilityNote = reply
            }
            let key = feasibilityCacheKey(for: item)
            savedAIFeasibilityNotes[key] = PersistedAIFeasibilityRecord(
                note: reply,
                model: llmConfig.model,
                askedAt: Date()
            )
        } catch {
            if let liveIdx = interventions.firstIndex(where: { $0.id == itemID }) {
                interventions[liveIdx].aiFeasibilityNote = "⚠ \(error.localizedDescription)"
            }
        }
    }

    public func sendAIChatMessage(_ text: String, apiKeyOverride: String? = nil) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let snap = currentSnapshot, !isRunningAI else { return }
        aiChatMessages.append(AIChatMessage(isUser: true, text: trimmed))
        isRunningAI = true
        aiErrorMessage = nil

        let l10n = LocalizationManager.shared
        let payload = PrivacyRedactor.buildRedactedAuditJSON(from: snap, redactEnabled: llmConfig.redactSensitiveFields, extraKeywords: llmConfig.customRedactionKeywords)
        let overrideTrimmed = apiKeyOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let apiKey = overrideTrimmed.isEmpty ? KeychainStore.loadAPIKey(for: llmConfig.provider) : overrideTrimmed
        let sys = l10n.isChinese
            ? "你是 MO 内置的 macOS 系统健康顾问。请严格基于用户的脱敏体检数据回答追问，尊重用户保留多套软件/远控的习惯，绝不建议盲删未知文件。"
            : "You are MO's built-in macOS health advisor. Answer strictly based on the user's redacted audit telemetry, respect their workflow preferences, and never recommend blind deletion. \(l10n.aiReplyLanguageInstruction)"

        let userPrompt = "Current Telemetry:\n\(payload)\n\nUser Question: \(trimmed)"
        do {
            let reply = try await LLMClient.analyze(config: llmConfig, apiKey: apiKey, systemPrompt: sys, userPrompt: userPrompt)
            aiChatMessages.append(AIChatMessage(isUser: false, text: reply))
        } catch {
            aiErrorMessage = error.localizedDescription
        }
        isRunningAI = false
    }

    // MARK: - File Cleaner & Space Lens Actions

    public var activeScanTargetURL: URL {
        customScanURL ?? diskScanPreset.url
    }

    public var currentDiskNode: DiskNode? {
        guard let root = diskRootNode else { return nil }
        if currentDiskPath.isEmpty { return root }
        return DiskSpaceScanner.findNode(in: root, path: currentDiskPath) ?? root
    }

    public var diskBreadcrumbs: [DiskNode] {
        guard let root = diskRootNode else { return [] }
        let target = currentDiskPath.isEmpty ? root.id : currentDiskPath
        return DiskSpaceScanner.breadcrumbNodes(from: root, to: target)
    }

    public var effectiveSelectedDiskNodes: [DiskNode] {
        guard let root = diskRootNode, !selectedFilePaths.isEmpty else { return [] }
        return DiskSpaceScanner.deduplicateSelectedNodes(paths: selectedFilePaths, in: root)
    }

    public var selectedDiskBytes: Int64 {
        effectiveSelectedDiskNodes.reduce(0) { $0 + $1.sizeBytes }
    }

    public var selectedHasApplicationBundles: Bool {
        effectiveSelectedDiskNodes.contains { $0.isApplicationBundle }
    }

    public var activeTrashedRecords: [TrashedFileRecord] {
        trashedFileRecords.filter { $0.stillInTrash }
    }

    public var activeTrashedRecordsCount: Int {
        activeTrashedRecords.count
    }

    public func startDiskScan(url: URL? = nil) {
        if let url {
            customScanURL = url
        }
        let target = activeScanTargetURL
        // Immediately terminate any previous scan worker before launching a new one
        activeDiskScanControl?.cancel()
        diskScanTask?.cancel()

        diskScanGeneration += 1
        let gen = diskScanGeneration
        let control = DiskScanControlToken()
        activeDiskScanControl = control

        isScanningDisk = true
        isDiskScanPaused = false
        diskStatusMessage = nil
        diskScanProgress = DiskScanProgress(scannedItems: 0, accumulatedBytes: 0, currentPath: target.path)

        diskScanTask = Task {
            let root = await DiskSpaceScanner.scan(rootURL: target, control: control) { progress in
                Task { @MainActor in
                    guard self.diskScanGeneration == gen, !control.isCancelled else { return }
                    self.diskScanProgress = progress
                }
            }
            guard self.diskScanGeneration == gen else { return }
            if Task.isCancelled || control.isCancelled {
                self.isScanningDisk = false
                self.isDiskScanPaused = false
                return
            }
            self.diskRootNode = root
            self.currentDiskPath = root?.id ?? ""
            self.selectedFilePaths = []
            self.isScanningDisk = false
            self.isDiskScanPaused = false
            self.activeDiskScanControl = nil
            if let root {
                let l10n = LocalizationManager.shared
                self.diskStatusMessage = l10n.t(
                    "扫描完成：共索引 \(root.itemCount) 个项目，总占用 \(formatBytes(root.sizeBytes))",
                    "Scan complete: \(root.itemCount) items indexed, \(formatBytes(root.sizeBytes)) total"
                )
            }
        }
    }

    public func togglePauseDiskScan() {
        guard isScanningDisk, let control = activeDiskScanControl else { return }
        let l10n = LocalizationManager.shared
        if isDiskScanPaused {
            isDiskScanPaused = false
            control.resume()
            diskStatusMessage = l10n.t("已恢复扫描", "Scan resumed")
        } else {
            isDiskScanPaused = true
            control.pause()
            diskStatusMessage = l10n.t("扫描已暂停（后台线程已挂起，零 CPU 与磁盘占用）", "Scan paused (background worker suspended — 0% CPU & disk I/O)")
        }
    }

    public func stopDiskScan() {
        diskScanGeneration += 1
        activeDiskScanControl?.cancel()
        activeDiskScanControl = nil
        diskScanTask?.cancel()
        diskScanTask = nil
        isScanningDisk = false
        isDiskScanPaused = false
        diskStatusMessage = LocalizationManager.shared.t("已彻底中止扫描（后台线程已立即释放）", "Scan stopped — background worker terminated immediately")
    }

    public func drillIntoDiskNode(_ node: DiskNode) {
        guard node.isDrillable else { return }
        currentDiskPath = node.id
    }

    public func navigateDiskUp() {
        let crumbs = diskBreadcrumbs
        if crumbs.count >= 2 {
            currentDiskPath = crumbs[crumbs.count - 2].id
        }
    }

    public func toggleFileSelection(_ node: DiskNode) {
        guard !node.isSystemProtected else { return }
        if selectedFilePaths.contains(node.id) {
            selectedFilePaths.remove(node.id)
        } else {
            selectedFilePaths.insert(node.id)
        }
    }

    public func selectAllInCurrentFolder(_ nodes: [DiskNode]) {
        for node in nodes where !node.isSystemProtected {
            selectedFilePaths.insert(node.id)
        }
    }

    public func invertSelectionInCurrentFolder(_ nodes: [DiskNode]) {
        for node in nodes where !node.isSystemProtected {
            if selectedFilePaths.contains(node.id) {
                selectedFilePaths.remove(node.id)
            } else {
                selectedFilePaths.insert(node.id)
            }
        }
    }

    public func clearFileSelection() {
        selectedFilePaths.removeAll()
    }

    private func snapshotRunningAppBundles() -> [String: RunningAppInfo] {
        var map: [String: RunningAppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
            guard let bundlePath = app.bundleURL?.standardizedFileURL.path else { continue }
            let displayName = app.localizedName ?? URL(fileURLWithPath: bundlePath).lastPathComponent
            map[bundlePath] = RunningAppInfo(pid: app.processIdentifier, name: displayName)
        }
        return map
    }

    private func applyTrashResult(_ result: TrashBatchResult) {
        if !result.trashedRecords.isEmpty {
            trashedFileRecords.insert(contentsOf: result.trashedRecords, at: 0)
            let removedSet = Set(result.trashedRecords.map(\.originalPath))
            if let root = diskRootNode {
                diskRootNode = DiskSpaceScanner.pruneRemovedPaths(from: root, removed: removedSet)
                if let newRoot = diskRootNode,
                   DiskSpaceScanner.findNode(in: newRoot, path: currentDiskPath) == nil {
                    currentDiskPath = newRoot.id
                }
            }
            selectedFilePaths.subtract(removedSet)
            // Also strip any descendants of removed folders from selection
            selectedFilePaths = selectedFilePaths.filter { path in
                !removedSet.contains(where: { removed in
                    path == removed || path.hasPrefix((removed == "/" ? "/" : removed + "/"))
                })
            }
        }

        let l10n = LocalizationManager.shared
        let totalMovedBytes = result.trashedRecords.reduce(Int64(0)) { $0 + $1.sizeBytes }
        if result.failures.isEmpty {
            trashFailureBatch = nil
            diskStatusMessage = l10n.t(
                "✓ 已安全移入系统回收站 \(result.trashedRecords.count) 项（\(formatBytes(totalMovedBytes))），随时可还原至原路径",
                "✓ Moved \(result.trashedRecords.count) item(s) (\(formatBytes(totalMovedBytes))) to System Trash — restorable anytime"
            )
        } else {
            let firstErr = result.failures.first?.message ?? ""
            if result.trashedRecords.isEmpty {
                diskStatusMessage = l10n.t(
                    "⚠ 未能移入回收站（\(result.failures.count) 项受限）：\(firstErr)",
                    "⚠ Could not move \(result.failures.count) item(s) to Trash: \(firstErr)"
                )
            } else {
                diskStatusMessage = l10n.t(
                    "⚠ 已移入回收站 \(result.trashedRecords.count) 项，另有 \(result.failures.count) 项未移动：\(firstErr)",
                    "⚠ Moved \(result.trashedRecords.count) item(s); \(result.failures.count) could not be moved: \(firstErr)"
                )
            }
            trashFailureBatch = TrashFailureBatch(
                succeededCount: result.trashedRecords.count,
                succeededBytes: totalMovedBytes,
                failures: result.failures
            )
        }
    }

    public func moveSelectedFilesToTrash() async {
        guard !isMovingToTrash else { return }
        let nodes = effectiveSelectedDiskNodes
        guard !nodes.isEmpty else { return }

        await executeTrashBatch(nodes: nodes)
    }

    /// Scans deterministic associated artifacts (Containers, Group Containers, Caches, Application Support,
    /// Preferences, LaunchAgents, and opt-in User Documents/Media) for selected `.app` bundles.
    public func prepareAppUninstallPlan(for explicitAppNode: DiskNode? = nil) async {
        guard !isPreparingUninstallPlan, !isMovingToTrash else { return }
        let appNodes: [DiskNode]
        let nonAppNodes: [DiskNode]

        if let explicitAppNode {
            guard explicitAppNode.isApplicationBundle else { return }
            appNodes = [explicitAppNode]
            nonAppNodes = []
        } else {
            let selected = effectiveSelectedDiskNodes
            appNodes = selected.filter { $0.isApplicationBundle }
            nonAppNodes = selected.filter { !$0.isApplicationBundle }
            guard !appNodes.isEmpty else { return }
        }

        isPreparingUninstallPlan = true
        let plan = await Task.detached(priority: .userInitiated) {
            AppArtifactScanner.buildUninstallPlan(appNodes: appNodes, nonAppNodes: nonAppNodes)
        }.value
        isPreparingUninstallPlan = false
        activeUninstallPlan = plan
    }

    public func refreshDetectedEcosystems() {
        Task.detached(priority: .utility) {
            let detected = AppEcosystemRegistry.detectInstalledEcosystems()
            await MainActor.run {
                self.detectedEcosystems = detected
            }
        }
    }

    /// Scans a declarative software ecosystem profile (e.g. Claude Desktop + Claude Code CLI),
    /// working seamlessly even when no `.app` bundle is present in `/Applications`.
    public func prepareEcosystemUninstallPlan(for profile: EcosystemProfileID) async {
        guard !isPreparingUninstallPlan, !isMovingToTrash else { return }
        isPreparingUninstallPlan = true
        let plan = await Task.detached(priority: .userInitiated) {
            AppEcosystemRegistry.buildStandalonePlan(for: profile)
        }.value
        isPreparingUninstallPlan = false
        activeUninstallPlan = plan
    }

    /// Executes an approved `AppUninstallPlan` with atomic running-app & CLI/VM process protection:
    /// if a selected `.app`, companion helper, or CLI/VM process is still running, the entire group
    /// is held back together until the user confirms quitting it; user LaunchAgents are gracefully booted out first.
    public func executeUninstallPlan(plan: AppUninstallPlan, selectedPaths: Set<String>) async {
        guard !isMovingToTrash, !selectedPaths.isEmpty else { return }

        let runningApps = snapshotRunningAppBundles()
        var nodesToMove: [DiskNode] = []
        var launchAgentsToBootout: [String] = []
        var blockedItems: [TrashFailureItem] = []

        // Keep any co-selected regular files/folders
        for node in plan.nonAppNodes where selectedPaths.contains(node.id) {
            nodesToMove.append(node)
        }

        // Process each app / ecosystem group atomically
        for group in plan.appGroups {
            let groupSelectedArtifacts = group.allArtifacts.filter { selectedPaths.contains($0.id) }
            guard !groupSelectedArtifacts.isEmpty else { continue }

            // Check running GUI apps (primary + companion helpers) and active CLI/VM processes
            var activeBlocker: RunningAppInfo? = nil
            if let appNode = group.appNode {
                let appStdPath = appNode.url.standardizedFileURL.path
                if let running = runningApps[appStdPath] {
                    activeBlocker = running
                }
            }
            if activeBlocker == nil {
                for comp in group.companionAppArtifacts {
                    if let running = runningApps[comp.id] {
                        activeBlocker = running
                        break
                    }
                }
            }
            if activeBlocker == nil && !group.cliProcessNames.isEmpty {
                let cliNames = group.cliProcessNames
                let runningCLIs = await Task.detached(priority: .userInitiated) {
                    FileTrashManager.findRunningCLIProcesses(matchingNames: cliNames)
                }.value
                if let firstCLI = runningCLIs.first {
                    activeBlocker = firstCLI
                }
            }

            if let running = activeBlocker {
                // Hold back the entire group atomically so we never delete caches/containers of a still-running app/CLI!
                for art in groupSelectedArtifacts {
                    blockedItems.append(TrashFailureItem(
                        node: art.toDiskNode(),
                        category: .appRunning,
                        message: (art.kind == .appBundle || art.kind == .companionApp)
                            ? "「\(running.name)」当前正在运行，退出后将一并移入废纸篓。"
                            : "关联进程「\(running.name)」(PID \(running.pid)) 正在运行，已暂缓移除关联数据，退出后一并处理。",
                        runningAppPID: running.pid
                    ))
                }
            } else {
                for art in groupSelectedArtifacts {
                    if art.kind == .launchItem && art.id.lowercased().hasSuffix(".plist") {
                        launchAgentsToBootout.append(art.id)
                    }
                    nodesToMove.append(art.toDiskNode())
                }
            }
        }

        if nodesToMove.isEmpty {
            if !blockedItems.isEmpty {
                applyTrashResult(TrashBatchResult(trashedRecords: [], failures: blockedItems))
            }
            return
        }

        isMovingToTrash = true
        let selfBundlePath = Bundle.main.bundleURL.standardizedFileURL.path
        let plistsToUnload = launchAgentsToBootout
        let rawResult = await Task.detached(priority: .userInitiated) {
            for plistPath in plistsToUnload {
                FileTrashManager.bootoutUserLaunchAgentIfLoaded(plistPath: plistPath)
            }
            return FileTrashManager.moveToSystemTrash(
                nodes: nodesToMove,
                runningApps: runningApps,
                selfBundlePath: selfBundlePath,
                allowFinderFallback: true
            )
        }.value
        isMovingToTrash = false

        let merged = TrashBatchResult(
            trashedRecords: rawResult.trashedRecords,
            failures: blockedItems + rawResult.failures
        )
        applyTrashResult(merged)
        refreshDetectedEcosystems()
    }

    private func executeTrashBatch(nodes: [DiskNode]) async {
        isMovingToTrash = true
        let runningApps = snapshotRunningAppBundles()
        let selfBundlePath = Bundle.main.bundleURL.standardizedFileURL.path

        let result = await Task.detached(priority: .userInitiated) {
            FileTrashManager.moveToSystemTrash(
                nodes: nodes,
                runningApps: runningApps,
                selfBundlePath: selfBundlePath,
                allowFinderFallback: true
            )
        }.value

        isMovingToTrash = false
        applyTrashResult(result)
    }

    public func retryTrashWithAdminPrivileges(nodes: [DiskNode]) async {
        guard !isMovingToTrash, !nodes.isEmpty else { return }
        isMovingToTrash = true
        let result = await Task.detached(priority: .userInitiated) {
            FileTrashManager.moveToSystemTrashWithAdminPrivileges(nodes: nodes)
        }.value
        isMovingToTrash = false
        applyTrashResult(result)
    }

    public func quitRunningAppsAndRetryTrash(items: [TrashFailureItem]) async {
        guard !isMovingToTrash, !items.isEmpty else { return }
        isMovingToTrash = true

        // Request clean termination of each running app bundle first (including via PID for held-back artifacts)
        let targetPaths = Set(items.map { $0.node.url.standardizedFileURL.path })
        let targetPIDs = Set(items.compactMap(\.runningAppPID))
        let matchedApps = NSWorkspace.shared.runningApplications.filter { app in
            if app.isTerminated { return false }
            if targetPIDs.contains(app.processIdentifier) { return true }
            if let bundlePath = app.bundleURL?.standardizedFileURL.path, targetPaths.contains(bundlePath) {
                return true
            }
            return false
        }
        for app in matchedApps {
            _ = app.terminate()
        }

        // Also gracefully terminate any non-GUI CLI / VM helper PIDs held back in `targetPIDs`
        let guiPIDs = Set(matchedApps.map(\.processIdentifier))
        let cliPIDs = targetPIDs.subtracting(guiPIDs)
        for pid in cliPIDs where pid > 0 {
            _ = Darwin.kill(pid, SIGTERM)
        }

        // Wait up to 2.5 seconds for graceful shutdown of both GUI apps and CLI processes
        for _ in 0..<25 {
            let guiDone = matchedApps.allSatisfy { $0.isTerminated }
            let cliDone = cliPIDs.allSatisfy { Darwin.kill($0, 0) != 0 }
            if guiDone && cliDone { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }

        let nodes = items.map(\.node)
        let runningApps = snapshotRunningAppBundles()
        let selfBundlePath = Bundle.main.bundleURL.standardizedFileURL.path

        let result = await Task.detached(priority: .userInitiated) {
            FileTrashManager.moveToSystemTrash(
                nodes: nodes,
                runningApps: runningApps,
                selfBundlePath: selfBundlePath,
                allowFinderFallback: true
            )
        }.value

        isMovingToTrash = false
        applyTrashResult(result)
    }

    public func revealPathInFinder(_ path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func restoreTrashedFile(_ record: TrashedFileRecord) {
        let l10n = LocalizationManager.shared
        Task {
            let outcome = await Task.detached(priority: .userInitiated) {
                FileTrashManager.restoreToOriginalPath(record)
            }.value
            switch outcome {
            case .success(let restoredPath):
                self.trashedFileRecords.removeAll { $0.id == record.id }
                self.diskStatusMessage = l10n.t(
                    "✓ 已将「\(record.fileName)」还原至：\(restoredPath)",
                    "✓ Restored \"\(record.fileName)\" to: \(restoredPath)"
                )
                if let root = self.diskRootNode, restoredPath.hasPrefix(root.id), !self.isScanningDisk {
                    self.startDiskScan()
                }
            case .failure(let err):
                let ns = err as NSError
                if ns.code == 404 {
                    self.trashedFileRecords.removeAll { $0.id == record.id }
                }
                self.diskStatusMessage = "⚠ \(err.localizedDescription)"
            }
        }
    }

    public func restoreAllTrashedFiles() {
        let restorable = trashedFileRecords.filter { $0.stillInTrash }
        guard !restorable.isEmpty else { return }
        let l10n = LocalizationManager.shared
        Task {
            var restoredIDs: [UUID] = []
            var failedCount = 0
            for rec in restorable {
                let outcome = await Task.detached(priority: .userInitiated) {
                    FileTrashManager.restoreToOriginalPath(rec)
                }.value
                switch outcome {
                case .success:
                    restoredIDs.append(rec.id)
                case .failure:
                    failedCount += 1
                }
            }
            if !restoredIDs.isEmpty {
                let idSet = Set(restoredIDs)
                self.trashedFileRecords.removeAll { idSet.contains($0.id) }
            }
            let restoredCount = restoredIDs.count
            self.diskStatusMessage = failedCount == 0
                ? l10n.t("✓ 已将 \(restoredCount) 个文件全部还原至原路径", "✓ Restored all \(restoredCount) item(s) to original paths")
                : l10n.t("⚠ 已还原 \(restoredCount) 项，\(failedCount) 项未能还原", "⚠ Restored \(restoredCount), \(failedCount) failed")
            if restoredCount > 0 && self.diskRootNode != nil && !self.isScanningDisk {
                self.startDiskScan()
            }
        }
    }

    public func pruneEmptiedTrashRecords() {
        let live = trashedFileRecords.filter { $0.stillInTrash }
        if live.count != trashedFileRecords.count {
            trashedFileRecords = live
        }
    }

    public func openSystemTrashInFinder() {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        NSWorkspace.shared.open(trashURL)
    }

    // MARK: - Persistence

    private func loadPersistedState() {
        isRestoringPersistedState = true
        defer { isRestoringPersistedState = false }

        hasCompletedIntroVideo = UserDefaults.standard.bool(forKey: "mo.intro.video.v1.completed")
        hasAcknowledgedBackupNotice = UserDefaults.standard.bool(forKey: "mo.backup.notice.ack")
        verifiedConnectionSignature = UserDefaults.standard.string(forKey: "mo.llm.verified.sig") ?? ""

        if let data = UserDefaults.standard.data(forKey: "mo.intent"),
           let decoded = try? JSONDecoder().decode(UserIntentProfile.self, from: data) {
            intentProfile = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "mo.llm.profiles.v1"),
           var decoded = try? JSONDecoder().decode([String: PersistedProviderProfile].self, from: data) {
            // Auto-heal any profiles previously poisoned with another provider's defaultBaseURL
            for provider in LLMProviderType.allCases {
                if var prof = decoded[provider.rawValue] {
                    prof.baseURL = sanitizedBaseURL(prof.baseURL, for: provider)
                    decoded[provider.rawValue] = prof
                }
            }
            providerProfiles = decoded
        }
        if let savedLastRaw = UserDefaults.standard.string(forKey: "mo.llm.lastAPIProvider"),
           let savedLast = LLMProviderType(rawValue: savedLastRaw),
           !savedLast.usesLocalACPHarness {
            lastAPIProvider = savedLast
        }
        if let data = UserDefaults.standard.data(forKey: "mo.llmconfig"),
           var decoded = try? JSONDecoder().decode(LLMConfiguration.self, from: data) {
            decoded.baseURL = sanitizedBaseURL(decoded.baseURL, for: decoded.provider)
            llmConfig = decoded
            if !decoded.provider.usesLocalACPHarness {
                lastAPIProvider = decoded.provider
            }
            if let savedProfile = providerProfiles[decoded.provider.rawValue] {
                fetchedModels = savedProfile.fetchedModels
            }
        }
        if let data = UserDefaults.standard.data(forKey: "mo.ai.feasibility.cache.v1"),
           let decoded = try? JSONDecoder().decode([String: PersistedAIFeasibilityRecord].self, from: data) {
            savedAIFeasibilityNotes = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "mo.iphone.ai.notes.v1"),
           let decoded = try? JSONDecoder().decode([String: PersistedAIFeasibilityRecord].self, from: data) {
            iphoneItemAINotes = decoded
        }
        if let arr = UserDefaults.standard.stringArray(forKey: "mo.whitelist") {
            whitelistedIDs = Set(arr)
        }
        if let data = UserDefaults.standard.data(forKey: "mo.backupvault"),
           let decoded = try? JSONDecoder().decode([BackupVaultRecord].self, from: data) {
            backupVault = decoded
        }
        if let data = UserDefaults.standard.data(forKey: "mo.trashedfiles"),
           let decoded = try? JSONDecoder().decode([TrashedFileRecord].self, from: data) {
            let live = decoded.filter { $0.stillInTrash }
            trashedFileRecords = live
            if live.count != decoded.count, let prunedData = try? JSONEncoder().encode(live) {
                UserDefaults.standard.set(prunedData, forKey: "mo.trashedfiles")
            }
        }
    }

    private func persistIntent() {
        guard !isRestoringPersistedState else { return }
        if let data = try? JSONEncoder().encode(intentProfile) {
            UserDefaults.standard.set(data, forKey: "mo.intent")
        }
    }

    private func persistLLMConfig() {
        guard !isRestoringPersistedState else { return }
        if let data = try? JSONEncoder().encode(llmConfig) {
            UserDefaults.standard.set(data, forKey: "mo.llmconfig")
        }
    }

    private func saveCurrentProviderProfile() {
        guard !isRestoringPersistedState else { return }
        providerProfiles[llmConfig.provider.rawValue] = PersistedProviderProfile(
            baseURL: llmConfig.baseURL,
            model: llmConfig.model,
            fetchedModels: fetchedModels
        )
        persistProviderProfiles()
    }

    private func persistProviderProfiles() {
        if let data = try? JSONEncoder().encode(providerProfiles) {
            UserDefaults.standard.set(data, forKey: "mo.llm.profiles.v1")
        }
    }

    private func persistAIFeasibilityNotes() {
        guard !isRestoringPersistedState else { return }
        if let data = try? JSONEncoder().encode(savedAIFeasibilityNotes) {
            UserDefaults.standard.set(data, forKey: "mo.ai.feasibility.cache.v1")
        }
    }

    private func persistWhitelist() {
        UserDefaults.standard.set(Array(whitelistedIDs), forKey: "mo.whitelist")
    }

    private func persistBackupVault() {
        if let data = try? JSONEncoder().encode(backupVault) {
            UserDefaults.standard.set(data, forKey: "mo.backupvault")
        }
    }

    private func persistTrashedFiles() {
        if let data = try? JSONEncoder().encode(trashedFileRecords) {
            UserDefaults.standard.set(data, forKey: "mo.trashedfiles")
        }
    }

    private func persistIPhoneItemAINotes() {
        guard !isRestoringPersistedState else { return }
        if let data = try? JSONEncoder().encode(iphoneItemAINotes) {
            UserDefaults.standard.set(data, forKey: "mo.iphone.ai.notes.v1")
        }
    }

    // MARK: - Standalone iPhone Care Lifecycle, Cleanup & Parallel AI

    public var isIPhoneConnected: Bool {
        if case .disconnected = iphoneConnectionState { return false }
        return true
    }

    public var selectedIPhoneCleanupItems: [IPhoneMacCleanupItem] {
        guard let snap = iphoneSnapshot else { return [] }
        return snap.macCleanupItems.filter { selectedIPhoneCleanupIDs.contains($0.id) }
    }

    public var selectedIPhoneCleanupBytes: Int64 {
        selectedIPhoneCleanupItems.reduce(0) { $0 + $1.sizeBytes }
    }

    public var isAIConfiguredForIPhone: Bool {
        if llmConfig.provider == .antigravityACP {
            return antigravityStatus.isReady
        }
        if !llmConfig.provider.requiresAPIKey { return true }
        return !KeychainStore.loadAPIKey(for: llmConfig.provider).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func syncIPhoneDebugLogs() {
        iphoneDebugLogs = IPhoneCareLogger.shared.recentLines()
    }

    public func openIPhoneLogFile() {
        let url = IPhoneCareLogger.shared.logFileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            IPhoneCareLogger.shared.log("Diagnostic log initialized")
            syncIPhoneDebugLogs()
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func copyIPhoneLogsToClipboard() {
        syncIPhoneDebugLogs()
        let text = iphoneDebugLogs.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    public func startIPhoneMonitoring() {
        iphoneMonitor.start { [weak self] kind, udid in
            Task { @MainActor [weak self] in
                self?.handleIPhoneUSBEvent(kind: kind, udid: udid)
            }
        }
        Task {
            await refreshIPhoneConnection()
        }
    }

    private func handleIPhoneUSBEvent(kind: IPhoneUSBEventKind, udid: String) {
        syncIPhoneDebugLogs()
        switch kind {
        case .added, .paired:
            iphoneDisconnectDebounceTask?.cancel()
            iphoneDisconnectDebounceTask = nil
            if isScanningIPhone {
                IPhoneCareLogger.shared.log("USB event (\(kind)) ignored while active scan is running")
                syncIPhoneDebugLogs()
                return
            }
            Task { await refreshIPhoneConnection() }

        case .removed:
            // Debounce transient USB3 hub resets before concluding the cable was genuinely unplugged.
            // While scanning, allow 9.5s so the probe's 8s auto-reconnect recovery window can finish cleanly.
            let debounceNs: UInt64 = isScanningIPhone ? 9_500_000_000 : 1_500_000_000
            iphoneDisconnectDebounceTask?.cancel()
            iphoneDisconnectDebounceTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: debounceNs)
                guard !Task.isCancelled, let self else { return }
                let liveUDIDs = await Task.detached(priority: .utility) {
                    IPhoneDiagnosticsProbe.listUSBUDIDs()
                }.value
                guard !Task.isCancelled else { return }

                let stillPresent: Bool
                if let activeUDID = self.activeIPhoneScanUDID {
                    stillPresent = liveUDIDs.contains(activeUDID)
                } else {
                    stillPresent = liveUDIDs.contains(udid) || !liveUDIDs.isEmpty
                }
                if stillPresent {
                    IPhoneCareLogger.shared.log("USB removed debounce: device still present, ignoring transient event")
                    self.syncIPhoneDebugLogs()
                    return
                }

                IPhoneCareLogger.shared.log("USB removed confirmed after debounce")
                self.iphoneConnectionState = .disconnected
                if self.isScanningIPhone {
                    self.userCancelledIPhoneScan = false
                    self.iphoneScanTask?.cancel()
                    self.iphoneScanTask = nil
                    self.isScanningIPhone = false
                    self.activeIPhoneScanUDID = nil
                    self.iphoneScanError = LocalizationManager.shared.t(
                        "检测到 iPhone USB 连接已断开且未能在 9 秒内重连，扫描已停止。若使用 USB-C 扩展坞，建议改插 Mac 机身原生接口后重试。",
                        "iPhone USB connection dropped and did not recover within 9s. Try plugging directly into a Mac USB-C port."
                    )
                }
                self.syncIPhoneDebugLogs()
            }

        case .unknown:
            break
        }
    }

    public func refreshIPhoneConnection() async {
        guard !isScanningIPhone else {
            IPhoneCareLogger.shared.log("refreshIPhoneConnection skipped: scan in progress")
            syncIPhoneDebugLogs()
            return
        }
        let (stateResult, backups) = await Task.detached(priority: .utility) {
            (IPhoneDiagnosticsProbe.probeConnectionState(), MacLocalBackupScanner.scanBackups())
        }.value

        // Re-check in case a scan began while probe was in flight
        guard !isScanningIPhone else {
            syncIPhoneDebugLogs()
            return
        }

        macLocalIOSBackups = backups
        let previousState = iphoneConnectionState
        iphoneConnectionState = stateResult
        syncIPhoneDebugLogs()

        if case .ready(let dev) = stateResult {
            if case .disconnected = previousState, iphoneSnapshot == nil {
                iphoneScanError = nil
            } else if let snap = iphoneSnapshot, snap.device.udid != dev.udid {
                iphoneSnapshot = nil
                iphonePreCleanupSnapshot = nil
                iphoneCleanupDelta = nil
                iphoneAIDeepReport = ""
                iphoneAIChatMessages = []
                selectedIPhoneCleanupIDs = []
                completedIPhoneGuidedIDs = []
            }
        }
    }

    public func startIPhoneAudit(markPostCleanup: Bool = false) {
        guard !isScanningIPhone else { return }
        let targetUDID: String?
        switch iphoneConnectionState {
        case .ready(let summary): targetUDID = summary.udid
        case .needsTrustOrUnlock(let udid, _): targetUDID = udid
        case .disconnected: targetUDID = nil
        }

        guard let udid = targetUDID else {
            Task { await refreshIPhoneConnection() }
            return
        }

        iphoneDisconnectDebounceTask?.cancel()
        iphoneDisconnectDebounceTask = nil
        userCancelledIPhoneScan = false
        activeIPhoneScanUDID = udid
        isScanningIPhone = true
        iphoneScanError = nil
        iphoneUSBStabilityNotice = nil
        iphoneScanProgress = 0.04
        iphoneScanPhaseZH = "正在建立 iPhone 安全只读连接…"
        iphoneScanPhaseEN = "Establishing read-only iPhone connection…"
        syncIPhoneDebugLogs()

        let baselineForDelta = markPostCleanup ? (iphonePreCleanupSnapshot ?? iphoneSnapshot) : nil

        iphoneScanTask?.cancel()
        iphoneScanTask = Task { [weak self] in
            guard let self else { return }
            do {
                let snap = try await IPhoneDiagnosticsProbe.runFullAudit(
                    udid: udid,
                    onUSBNotice: { [weak self] notice in
                        Task { @MainActor [weak self] in
                            self?.iphoneUSBStabilityNotice = notice
                            self?.syncIPhoneDebugLogs()
                        }
                    },
                    progress: { [weak self] pct, zh, en in
                        Task { @MainActor [weak self] in
                            self?.iphoneScanProgress = pct
                            self?.iphoneScanPhaseZH = zh
                            self?.iphoneScanPhaseEN = en
                            self?.syncIPhoneDebugLogs()
                        }
                    }
                )
                guard !Task.isCancelled else { return }
                self.iphoneConnectionState = .ready(snap.device)
                self.iphoneSnapshot = snap
                self.macLocalIOSBackups = snap.macLocalBackups
                self.selectedIPhoneCleanupIDs = Set(snap.macCleanupItems.filter(\.isLowRisk).map(\.id))

                if let before = baselineForDelta {
                    self.iphoneCleanupDelta = IPhoneCleanupDelta(
                        beforeStrictFreeBytes: before.storage.strictFreeBytes,
                        afterStrictFreeBytes: snap.storage.strictFreeBytes,
                        beforeRestoreAvailBytes: before.storage.restoreAvailableBytes,
                        afterRestoreAvailBytes: snap.storage.restoreAvailableBytes,
                        beforeOffloadedCount: before.offloadedApps.count,
                        afterOffloadedCount: snap.offloadedApps.count,
                        beforeLogCount: before.crashes.totalLogFiles,
                        afterLogCount: snap.crashes.totalLogFiles
                    )
                }
                self.isScanningIPhone = false
                self.activeIPhoneScanUDID = nil
                self.syncIPhoneDebugLogs()
            } catch is CancellationError {
                self.isScanningIPhone = false
                self.activeIPhoneScanUDID = nil
                if !self.userCancelledIPhoneScan && self.iphoneScanError == nil {
                    self.iphoneScanError = LocalizationManager.shared.t(
                        "扫描任务意外中断，请点击「诊断日志」查看详情并重试。",
                        "Scan was interrupted unexpectedly. Open Diagnostic Logs for details and retry."
                    )
                }
                self.syncIPhoneDebugLogs()
            } catch let err as IPhoneProbeError {
                self.isScanningIPhone = false
                self.activeIPhoneScanUDID = nil
                self.iphoneScanError = err.localizedDescription
                if case .needsTrustOrUnlock(let reason) = err {
                    self.iphoneConnectionState = .needsTrustOrUnlock(udid: udid, reason: reason)
                }
                self.syncIPhoneDebugLogs()
            } catch {
                self.isScanningIPhone = false
                self.activeIPhoneScanUDID = nil
                self.iphoneScanError = error.localizedDescription
                self.syncIPhoneDebugLogs()
            }
        }
    }

    public func stopIPhoneAudit() {
        userCancelledIPhoneScan = true
        IPhoneCareLogger.shared.log("User manually stopped iPhone scan")
        iphoneScanTask?.cancel()
        iphoneScanTask = nil
        isScanningIPhone = false
        activeIPhoneScanUDID = nil
        syncIPhoneDebugLogs()
    }

    public func executeSelectedIPhoneCleanups(backupSharedDocs: Bool) async {
        guard let snap = iphoneSnapshot, !isExecutingIPhoneCleanup else { return }
        let items = selectedIPhoneCleanupItems
        guard !items.isEmpty else { return }

        if iphonePreCleanupSnapshot == nil {
            iphonePreCleanupSnapshot = snap
        }
        isExecutingIPhoneCleanup = true
        iphoneCleanupProgressText = ""

        let logs = await IPhoneCleanupExecutor.execute(
            udid: snap.device.udid,
            items: items,
            backupFileSharingBeforeDelete: backupSharedDocs
        ) { [weak self] idx, total, title in
            Task { @MainActor [weak self] in
                self?.iphoneCleanupProgressText = "(\(idx)/\(total)) \(title)"
            }
        }

        iphoneCleanupLogs.insert(contentsOf: logs, at: 0)
        selectedIPhoneCleanupIDs.removeAll()
        isExecutingIPhoneCleanup = false
        iphoneCleanupProgressText = ""

        startIPhoneAudit(markPostCleanup: true)
    }

    public func exportIPhoneSharedDocument(_ item: IPhoneMacCleanupItem) async {
        guard let snap = iphoneSnapshot,
              let bid = item.bundleID,
              let remotePath = item.relativePath else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = URL(fileURLWithPath: remotePath).lastPathComponent
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        let ok = await IPhoneCleanupExecutor.exportSingleFileSharingDocument(
            udid: snap.device.udid,
            bundleID: bid,
            remotePath: remotePath,
            to: destURL
        )
        iphoneCleanupLogs.insert(IPhoneCleanupLogEntry(
            title: "导出：\(item.title)",
            success: ok,
            detail: ok ? "已保存至 \(destURL.path)" : "导出失败，请检查 USB 连接与解锁状态"
        ), at: 0)
    }

    public func trashMacLocalBackup(_ backup: MacLocalIOSBackup) {
        do {
            var resulting: NSURL?
            try FileManager.default.trashItem(at: URL(fileURLWithPath: backup.path), resultingItemURL: &resulting)
            macLocalIOSBackups.removeAll { $0.id == backup.id }
            iphoneCleanupLogs.insert(IPhoneCleanupLogEntry(
                title: "旧备份：\(backup.deviceName)",
                success: true,
                detail: "已安全移入 macOS 废纸篓"
            ), at: 0)
        } catch {
            iphoneCleanupLogs.insert(IPhoneCleanupLogEntry(
                title: "旧备份：\(backup.deviceName)",
                success: false,
                detail: error.localizedDescription
            ), at: 0)
        }
    }

    public func exportIPhoneMarkdownReport() {
        guard let snap = iphoneSnapshot else { return }
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmm"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(snap.device.marketingName.replacingOccurrences(of: " ", with: "_"))_体检报告_\(df.string(from: Date())).md"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let md = IPhoneMarkdownExporter.renderMarkdown(snapshot: snap, aiDeepReport: iphoneAIDeepReport)
        try? md.write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: - iPhone Parallel AI Deep Diagnosis, Per-Item Safety & Contextual Chat

    public func runIPhoneDeepAIAnalysis() async {
        guard let snap = iphoneSnapshot, !isRunningIPhoneAI else { return }
        isRunningIPhoneAI = true
        iphoneAIError = nil

        let l10n = LocalizationManager.shared
        let payload = PrivacyRedactor.buildRedactedIPhoneAuditJSON(
            from: snap,
            redactEnabled: llmConfig.redactSensitiveFields,
            extraKeywords: llmConfig.customRedactionKeywords
        )
        let apiKey = KeychainStore.loadAPIKey(for: llmConfig.provider)

        let systemPrompt = l10n.isChinese
            ? """
              你是 MO-Clean（摩可灵）的资深 iPhone 硬件与存储优化顾问。你的风格极简、专业、反焦虑、绝不建议盲删重要个人数据。
              请基于这份已脱敏的 iPhone 体检 JSON 数据，输出清晰精炼的 Markdown 深度会诊：
              1. **一句话核心判断**：硬件/电池是否健康，当前最拖累体验的真正瓶颈是什么？
              2. **跨指标隐藏根因**：把真实可用空间、未上报超级容器（如 data_skipped_by_installd 项）、写盘大户与 Jetsam 内存强杀串联起来解释因果。
              3. **最快腾出 20~40 GB 的“性价比最优路线”**：按收益从大到小列出 3~5 步具体动作，明确区分“零数据风险可立即清理”与“需注意保留聊天/原片”。
              4. **不必折腾的正常项**：安抚用户哪些指标其实很优秀、无需焦虑。
              """
            : """
              You are MO-Clean's calm senior iPhone diagnostics & storage advisor. Be concise, practical, and anti-anxiety.
              Based on the redacted iPhone telemetry JSON, write a clear Markdown synthesis covering:
              1) One-sentence health verdict (hardware vs real bottleneck).
              2) Cross-signal root causes (connecting strict free space, skipped huge containers, disk-write spikes, and Jetsam/SpringBoard kills).
              3) Highest-leverage 3-5 step plan to reclaim 20-40 GB safely without losing personal data.
              4) What is already healthy and safe to ignore.
              \(l10n.aiReplyLanguageInstruction)
              """

        let userPrompt = "iPhone Redacted Telemetry Snapshot:\n```json\n\(payload)\n```"
        do {
            let reply = try await LLMClient.analyze(config: llmConfig, apiKey: apiKey, systemPrompt: systemPrompt, userPrompt: userPrompt)
            iphoneAIDeepReport = reply
        } catch {
            iphoneAIError = error.localizedDescription
        }
        isRunningIPhoneAI = false
    }

    public func askAIForIPhoneItem(cacheKey: String, title: String, category: String, sizeBytes: Int64, contextNote: String) async {
        guard let snap = iphoneSnapshot else { return }
        askingIPhoneItemID = cacheKey
        let l10n = LocalizationManager.shared
        let apiKey = KeychainStore.loadAPIKey(for: llmConfig.provider)

        let sys = l10n.isChinese
            ? "你是 MO-Clean 的 iPhone 防误删安全顾问。请用 3 句简洁通俗的中文回答：1) 这项数据/App 大致存了什么？2) 删除或清理后会不会丢失不可恢复的本地数据？3) 明确建议：直接清理 / 先备份再删 / 保留。"
            : "You are MO-Clean's iPhone cleanup safety advisor. Answer in 3 crisp sentences: 1) What is stored here? 2) Any risk of losing unsynced local data? 3) Clear verdict: Safe to remove / Export first / Keep. \(l10n.aiReplyLanguageInstruction)"

        let safeContext = llmConfig.redactSensitiveFields ? PrivacyRedactor.redact(contextNote) : contextNote
        let prompt = """
        Device: \(snap.device.marketingName) (iOS \(snap.device.iosVersion)), Strict Free: \(String(format: "%.1f GB", Double(snap.storage.strictFreeBytes)/1e9))
        Item: \(title)
        Category: \(category)
        Size: \(String(format: "%.1f MB", Double(sizeBytes)/1e6))
        Context: \(safeContext)
        """

        do {
            let reply = try await LLMClient.analyze(config: llmConfig, apiKey: apiKey, systemPrompt: sys, userPrompt: prompt)
            iphoneItemAINotes[cacheKey] = PersistedAIFeasibilityRecord(note: reply, model: llmConfig.model, askedAt: Date())
        } catch {
            iphoneItemAINotes[cacheKey] = PersistedAIFeasibilityRecord(note: "⚠ \(error.localizedDescription)", model: llmConfig.model, askedAt: Date())
        }
        askingIPhoneItemID = nil
    }

    public func sendIPhoneAIChatMessage(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let snap = iphoneSnapshot, !isRunningIPhoneAI else { return }
        iphoneAIChatMessages.append(AIChatMessage(isUser: true, text: trimmed))
        isRunningIPhoneAI = true
        iphoneAIError = nil

        let l10n = LocalizationManager.shared
        let payload = PrivacyRedactor.buildRedactedIPhoneAuditJSON(
            from: snap,
            redactEnabled: llmConfig.redactSensitiveFields,
            extraKeywords: llmConfig.customRedactionKeywords
        )
        let apiKey = KeychainStore.loadAPIKey(for: llmConfig.provider)

        let sys = l10n.isChinese
            ? "你是 MO-Clean 内置的 iPhone 健康与清理顾问。严格依据脱敏体检 JSON 回答追问，给出精准、防误删、操作路径清晰且反焦虑的建议。"
            : "You are MO-Clean's built-in iPhone health & cleanup advisor. Answer strictly from the redacted iPhone telemetry with safe, exact, anti-anxiety steps. \(l10n.aiReplyLanguageInstruction)"

        let userPrompt = "Current iPhone Telemetry:\n\(payload)\n\nUser Question: \(trimmed)"
        do {
            let reply = try await LLMClient.analyze(config: llmConfig, apiKey: apiKey, systemPrompt: sys, userPrompt: userPrompt)
            iphoneAIChatMessages.append(AIChatMessage(isUser: false, text: reply))
        } catch {
            iphoneAIError = error.localizedDescription
        }
        isRunningIPhoneAI = false
    }
}
