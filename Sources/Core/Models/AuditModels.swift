import Foundation

// MARK: - Navigation & Intent Preferences

public enum MOSection: String, CaseIterable, Identifiable, Sendable {
    case onboarding
    case dependencies
    case overview
    case audit
    case fileCleaner
    case iphoneCare
    case aiForensics
    case workbench
    case report

    public var id: String { rawValue }
}

public enum AuditSubTab: String, CaseIterable, Identifiable, Sendable {
    case hardware
    case storage
    case logsAndProcesses
    case overnightAndServices
    case zombieJunk

    public var id: String { rawValue }
}

public struct UserIntentProfile: Codable, Equatable, Sendable {
    public var keepMultipleRemoteTools: Bool = true
    public var allowAlwaysAwakeServer: Bool = true
    public var ignoreLocalSnapshotAlerts: Bool = false

    public init(keepMultipleRemoteTools: Bool = true, allowAlwaysAwakeServer: Bool = true, ignoreLocalSnapshotAlerts: Bool = false) {
        self.keepMultipleRemoteTools = keepMultipleRemoteTools
        self.allowAlwaysAwakeServer = allowAlwaysAwakeServer
        self.ignoreLocalSnapshotAlerts = ignoreLocalSnapshotAlerts
    }
}

// MARK: - Baseline & Hardware Telemetry

public struct ProcessMetric: Identifiable, Codable, Sendable {
    public var id: Int { pid }
    public let pid: Int
    public let ppid: Int
    public let cpuPercent: Double
    public let memPercent: Double
    public let rssMB: Double
    public let elapsed: String
    public let command: String
    public let isSuspectedZombieSpinner: Bool
}

public struct DiagnosticFileSummary: Identifiable, Codable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let category: String // panic, jetsam, diskWrites, cpuResource, other
    public let sizeBytes: Int64
    public let modifiedAt: Date
}

public struct SystemBaseline: Codable, Sendable {
    public let osVersion: String
    public let buildVersion: String
    public let hardwareModel: String
    public let cpuCores: Int
    public let totalMemoryGB: Double
    public let uptimeText: String
    public let loadAvg1: Double
    public let loadAvg5: Double
    public let loadAvg15: Double
    public let swapTotalMB: Double
    public let swapUsedMB: Double
    public let memoryFreePercent: Int
    public let topCPUProcesses: [ProcessMetric]
    public let topMemProcesses: [ProcessMetric]
    public let suspectedSpinners: [ProcessMetric]
    public let diagnosticReports: [DiagnosticFileSummary]
    public let jetsamCount: Int
    public let panicCount: Int
    public let diskWriteAlertCount: Int
}

public struct SmartHealthInfo: Codable, Sendable {
    public let available: Bool
    public let toolPath: String?
    public let modelName: String
    public let smartPassed: Bool
    public let percentageUsed: Int?
    public let availableSpare: Int?
    public let temperatureCelsius: Int?
    public let dataUnitsReadTB: Double?
    public let dataUnitsWrittenTB: Double?
    public let powerOnHours: Int?
    public let powerCycles: Int?
    public let unsafeShutdowns: Int?
    public let mediaErrors: Int?
    public let notes: String
}

public struct APFSSnapshotInfo: Identifiable, Codable, Sendable {
    public var id: String { name }
    public let name: String
    public let dateString: String
    public let isDataless: Bool
    public let ageHours: Double
    public let isStale: Bool
}

public struct TimeMachineDestination: Identifiable, Codable, Sendable {
    public var id: String { destinationID }
    public let name: String
    public let kind: String
    public let destinationID: String
    public let url: String?
    public let quota: String?
}

public struct StorageAPFSInfo: Codable, Sendable {
    public let totalCapacityGB: Double
    public let strictFreeGB: Double
    public let importantAvailableGB: Double
    public let opportunisticAvailableGB: Double
    public let purgeableEstimatedGB: Double
    public let realDataEstimatedGB: Double
    public let usedPercent: Double
    public let inodeUsedText: String
    public let snapshots: [APFSSnapshotInfo]
    public let tmDestinations: [TimeMachineDestination]
    public let tmRunning: Bool
}

public struct SecurityAndNetworkInfo: Codable, Sendable {
    public let sipEnabled: Bool
    public let fileVaultOn: Bool
    public let gatekeeperEnabled: Bool
    public let thermalWarning: Bool
    public let systemExtensions: [String]
    public let thirdPartyKexts: [String]
    public let networkServiceOrder: [String]
    public let wifiAheadOfActiveEthernet: Bool
    public let activeInterfaces: [String]
}

// MARK: - Log Forensics & Overnight Services

public struct ProcessLogShare: Identifiable, Codable, Sendable {
    public var id: String { processName }
    public let processName: String
    public let sizeMB: Double
    public let sharePercent: Double
}

public struct AttributedChildWrite: Codable, Sendable, Equatable {
    public let processName: String
    public let writtenGB: Double
    public let samples: Int

    public init(processName: String, writtenGB: Double, samples: Int) {
        self.processName = processName
        self.writtenGB = writtenGB
        self.samples = samples
    }
}

public struct DailyDiskWriter: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let processName: String
    public let writtenGB: Double
    public let samples: Int
    public let segmentCount: Int
    public let coalitionBundleID: String?
    public let attributedChildren: [AttributedChildWrite]

    public init(
        id: String? = nil,
        processName: String,
        writtenGB: Double,
        samples: Int,
        segmentCount: Int = 1,
        coalitionBundleID: String? = nil,
        attributedChildren: [AttributedChildWrite] = []
    ) {
        self.id = id ?? "\(processName)#\(samples)#\(segmentCount)"
        self.processName = processName
        self.writtenGB = writtenGB
        self.samples = samples
        self.segmentCount = segmentCount
        self.coalitionBundleID = coalitionBundleID
        self.attributedChildren = attributedChildren
    }
}

public struct DailyDiskWriteReport: Identifiable, Codable, Sendable, Equatable {
    public let id: String // .diag file name
    public let startTimeText: String
    public let endTimeText: String
    public let dateRangeLabel: String
    public let shortDateLabel: String
    public let stepMB: Double
    public let totalWrittenGB: Double
    public let writers: [DailyDiskWriter]
}

public struct PersistentDiskWriter: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let displayName: String
    public let bundleID: String?
    public let totalGB: Double
    public let activeDays: Int
    public let highWriteDays: Int
    public let consecutiveHighDays: Int
    public let peakDayGB: Double
    public let latestDayGB: Double
    public let coveredDays: Int
    public let childContributionGB: Double
    public let childProcessNames: [String]
    public let isSystemExpected: Bool
    public let rootCauseTagZH: String?
    public let rootCauseTagEN: String?
    public let evidencePaths: [String]
}

public struct DiskWriteAlertSummary: Identifiable, Codable, Sendable, Equatable {
    public let id: String // full file path
    public let fileName: String
    public let path: String
    public let command: String
    public let bundleID: String?
    public let coalitionLabel: String?
    public let appVersion: String?
    public let startTimeText: String
    public let endTimeText: String
    public let writesMB: Double
    public let durationSeconds: Double
    public let avgKBPerSec: Double
    public let heaviestStackHint: String
    public let suspectedPattern: String // leveldb_compaction, zip_extract_loop, updater_download, sqlite_write, xlog_logging, mmap_rebuild, unknown
    public let patternLabelZH: String
    public let patternLabelEN: String
    public let modifiedAt: Date
}

public struct ShipItLoopFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let bundleID: String
    public let appName: String
    public let targetAppPath: String
    public let installedVersion: String?
    public let pendingVersion: String?
    public let requestsLast24h: Int
    public let requestsLast7d: Int
    public let totalHistoricalRequests: Int
    public let totalCompletedInstalls: Int
    public let lastRequestTimeText: String
    public let stagedPayloadMB: Double
    public let estimatedDailyWasteGB: Double
    public let estimatedLifetimeWasteGB: Double
    public let shipItLogPath: String
    public let shipItCacheDir: String
    public let isAppCurrentlyRunning: Bool
}

public struct LogForensicsInfo: Codable, Sendable {
    public let statsDaysCovered: Double
    public let totalUncompressedGB: Double
    public let dailyAverageGB: Double
    public let quarantineCount: Int
    public let quarantineDetails: [String]
    public let liveLinesPerSecond: Double
    public let pidSpawnRatePerSecond: Double
    public let shellForkSpikes: Int
    public let topLogEmitters: [ProcessLogShare]
    public let liveTopProcesses: [ProcessLogShare]
    public let topDailyDiskWriters: [DailyDiskWriter]
    public let dailyDiskWriteReports: [DailyDiskWriteReport]
    public let persistentDiskWriters: [PersistentDiskWriter]
    public let diskWriteAlerts: [DiskWriteAlertSummary]
    public let shipItLoops: [ShipItLoopFinding]
    public let persistFolderMB: Double
    public let specialFolderMB: Double
}

public struct LaunchItemInfo: Identifiable, Codable, Sendable {
    public var id: String { plistPath }
    public let label: String
    public let plistPath: String
    public let scope: String // SystemDaemon, SystemAgent, UserAgent
    public let programPath: String
    public let keepAlive: Bool
    public let runAtLoad: Bool
    public let scheduleSummary: String
    public let lastExitCode: Int?
    public let isRunning: Bool
    public let isEmptyPlist: Bool
    public let isBinaryMissing: Bool
}

public struct OvernightHourSummary: Identifiable, Codable, Sendable {
    public var id: Int { hour }
    public let hour: Int
    public let logMB: Double
    public let topActivity: String
}

public struct OvernightServicesInfo: Codable, Sendable {
    public let sleepSettingValue: Int?
    public let sleepPreventers: [String]
    public let scheduledPowerEvents: [String]
    public let launchItems: [LaunchItemInfo]
    public let failingAgents: [LaunchItemInfo]
    public let orphanedDaemonsAndAgents: [LaunchItemInfo]
    public let overnightHours: [OvernightHourSummary]
    public let malwareIndicatorsFound: Bool
}

// MARK: - Zombie Junk & Pre-Flight Guardrail

public enum GuardrailStatus: String, Codable, Sendable {
    case safeToClean
    case reversibleWithBackup
    case requiresGracefulRestart
    case lockedProtected
    case manualAppSetting
}

public struct ZombieJunkCandidate: Identifiable, Codable, Sendable {
    public var id: String
    public let category: String
    public let titleZH: String
    public let titleEN: String
    public let detailZH: String
    public let detailEN: String
    public let sizeBytes: Int64
    public let paths: [String]
    public let guardrailStatus: GuardrailStatus
    public let guardrailReasonZH: String
    public let guardrailReasonEN: String
    public let commandPreview: String
    public let requiresRoot: Bool
    public let tier: String // P0, P1, P2, LOCKED
}

// MARK: - 5-Star Calm Health Rating

public struct DimensionScore: Identifiable, Codable, Sendable {
    public var id: String { key }
    public let key: String
    public let nameZH: String
    public let nameEN: String
    public let weight: Double
    public let stars: Double // 1.0 ... 5.0
    public let summaryZH: String
    public let summaryEN: String
}

public enum HealthBand: String, Codable, Sendable {
    case effortless   // 4.5 - 5.0
    case comfortable  // 3.5 - 4.4
    case strained     // 2.5 - 3.4
    case atRisk       // 1.0 - 2.4

    public func label(_ isChinese: Bool) -> String {
        switch self {
        case .effortless: return isChinese ? "从容无感" : "Effortless"
        case .comfortable: return isChinese ? "舒适良好" : "Comfortable"
        case .strained: return isChinese ? "隐性承压" : "Strained"
        case .atRisk: return isChinese ? "空间/稳定告急" : "At Risk"
        }
    }
}

public struct CalmHealthRating: Codable, Sendable {
    public let overallStars: Double
    public let band: HealthBand
    public let dimensions: [DimensionScore]
    public let gapNarrativeZH: String
    public let gapNarrativeEN: String
}

// MARK: - Complete Audit Snapshot

public struct AuditSnapshot: Identifiable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let baseline: SystemBaseline
    public let smart: SmartHealthInfo
    public let storage: StorageAPFSInfo
    public let securityNet: SecurityAndNetworkInfo
    public let logs: LogForensicsInfo
    public let overnight: OvernightServicesInfo
    public let junkCandidates: [ZombieJunkCandidate]
    public let rating: CalmHealthRating
}

// MARK: - Interactive Intervention & Execution Records

public struct InterventionItem: Identifiable, Codable, Sendable {
    public let id: String
    public let tier: String // P0, P1, P2, LOCKED
    public let categoryZH: String
    public let categoryEN: String
    public let titleZH: String
    public let titleEN: String
    public let impactZH: String
    public let impactEN: String
    public let estimatedReclaimBytes: Int64
    public let paths: [String]
    public let command: String
    public let requiresRoot: Bool
    public let guardrailStatus: GuardrailStatus
    public let guardrailProofZH: String
    public let guardrailProofEN: String
    public let rollbackHintZH: String
    public let rollbackHintEN: String
    public let backupSourcePaths: [String]
    public var isSelected: Bool
    public var isWhitelisted: Bool
    public var aiFeasibilityNote: String?

    public var isLocked: Bool {
        guardrailStatus == .lockedProtected || guardrailStatus == .manualAppSetting
    }
}

public enum ExecutionOutcome: String, Codable, Sendable {
    case pending
    case running
    case succeeded
    case interrupted
    case failed
    case skipped
}

public struct ExecutionLogEntry: Identifiable, Codable, Sendable {
    public let id: UUID
    public let itemId: String
    public let itemTitle: String
    public let command: String
    public let requiresRoot: Bool
    public let startedAt: Date
    public var finishedAt: Date?
    public var outcome: ExecutionOutcome
    public var exitCode: Int32?
    public var outputLines: [String]
    public var backupDirectory: String?
}

public struct BackupVaultRecord: Identifiable, Codable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let label: String
    public let originalPath: String
    public let backupPath: String
    public let requiresRoot: Bool
    public var restored: Bool
}

public struct BeforeAfterComparison: Codable, Sendable {
    public let before: AuditSnapshot
    public let after: AuditSnapshot
    public let executedAt: Date
    public let executionLogs: [ExecutionLogEntry]
}

// MARK: - AI Provider Configuration, Reasoning Effort & Insights

public enum ReasoningEffort: String, CaseIterable, Identifiable, Codable, Sendable {
    case low = "low"
    case medium = "medium"
    case high = "high"
    case extraHigh = "xhigh"

    public var id: String { rawValue }

    public func label(_ isChinese: Bool) -> String {
        switch self {
        case .low: return isChinese ? "低 (Low)" : "Low"
        case .medium: return isChinese ? "中 (Medium)" : "Medium"
        case .high: return isChinese ? "高 (High)" : "High"
        case .extraHigh: return isChinese ? "超强 (Extra High · 推荐)" : "Extra High (Recommended)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .extraHigh: return "Extra High ★"
        }
    }

    public var geminiThinkingBudget: Int {
        switch self {
        case .low: return 2048
        case .medium: return 8192
        case .high: return 16384
        case .extraHigh: return 24576
        }
    }

    public var anthropicThinkingBudget: Int {
        switch self {
        case .low: return 1024
        case .medium: return 4096
        case .high: return 10000
        case .extraHigh: return 16000
        }
    }

    public var isRecommendedForSystemAudit: Bool {
        self == .high || self == .extraHigh
    }
}

public enum LLMAPIProtocol: String, Sendable {
    case openAICompatible
    case geminiNative
    case anthropicNative
    case ollamaNative
    case antigravityACP
}

public enum LLMProviderType: String, CaseIterable, Identifiable, Codable, Sendable {
    case antigravityACP = "Antigravity (ACP)"
    case gemini = "Google Gemini"
    case uTokenMe = "uToken.me"
    case openai = "OpenAI / Compatible"
    case openrouter = "OpenRouter"
    case ollama = "Ollama (Local)"
    case anthropic = "Anthropic Claude"

    public var id: String { rawValue }

    /// Clean protocol dispatch so adding new third-party OpenAI-compatible platforms requires zero client duplication.
    public var apiProtocol: LLMAPIProtocol {
        switch self {
        case .antigravityACP: return .antigravityACP
        case .gemini: return .geminiNative
        case .uTokenMe, .openai, .openrouter: return .openAICompatible
        case .ollama: return .ollamaNative
        case .anthropic: return .anthropicNative
        }
    }

    /// Disabled providers appear grayed out in dropdowns until explicitly enabled.
    public var isAvailable: Bool {
        self != .anthropic
    }

    public func menuTitle(_ isChinese: Bool) -> String {
        switch self {
        case .antigravityACP:
            return isChinese ? "Antigravity（本机官方 ACP · 免填 Key）" : "Antigravity (Local Official ACP)"
        case .uTokenMe:
            return isChinese ? "uToken.me（第三方聚合）" : "uToken.me (3rd-Party Gateway)"
        case .anthropic:
            return isChinese ? "Anthropic Claude（暂未开放）" : "Anthropic Claude (Unavailable)"
        case .openai:
            return isChinese ? "OpenAI / 自定义兼容平台" : "OpenAI / Custom Compatible"
        default:
            return rawValue
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .antigravityACP: return "acp://local/agy"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        case .uTokenMe: return "https://api.utoken.me/v1"
        case .openai: return "https://api.openai.com/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .ollama: return "http://127.0.0.1:11434"
        }
    }

    public var defaultModel: String {
        switch self {
        case .antigravityACP: return "gemini-4-neon"
        case .gemini: return "gemini-4-neon"
        case .uTokenMe: return "gemini-4-neon"
        case .openai: return "gemini-4-neon"
        case .openrouter: return "google/gemini-4-neon"
        case .anthropic: return "claude-sonnet-4-20250514"
        case .ollama: return "qwen2.5:14b"
        }
    }

    public var officialWebsiteURL: URL? {
        switch self {
        case .antigravityACP: return URL(string: "https://antigravity.google")
        case .gemini:         return URL(string: "https://aistudio.google.com/apikey")
        case .uTokenMe:       return URL(string: "https://www.utoken.me/sign-up?aff=j7Rn")
        case .openai:         return URL(string: "https://platform.openai.com/api-keys")
        case .openrouter:     return URL(string: "https://openrouter.ai/keys")
        case .ollama:         return URL(string: "https://ollama.com")
        case .anthropic:      return URL(string: "https://console.anthropic.com")
        }
    }

    public var requiresAPIKey: Bool {
        self != .ollama && self != .antigravityACP
    }

    public var usesLocalACPHarness: Bool {
        self == .antigravityACP
    }

    /// Standard API Key & Local Ollama providers (excludes Antigravity ACP, which has its own dedicated mode card).
    public static var apiAndOllamaProviders: [LLMProviderType] {
        allCases.filter { !$0.usesLocalACPHarness }
    }
}

public struct PersistedProviderProfile: Codable, Equatable, Sendable {
    public var baseURL: String
    public var model: String
    public var fetchedModels: [String]

    public init(baseURL: String, model: String, fetchedModels: [String] = []) {
        self.baseURL = baseURL
        self.model = model
        self.fetchedModels = fetchedModels
    }
}

public struct PersistedAIFeasibilityRecord: Codable, Equatable, Sendable {
    public let note: String
    public let model: String
    public let askedAt: Date

    public init(note: String, model: String, askedAt: Date = Date()) {
        self.note = note
        self.model = model
        self.askedAt = askedAt
    }
}

public struct LLMConfiguration: Codable, Equatable, Sendable {
    public var provider: LLMProviderType = .gemini
    public var baseURL: String = LLMProviderType.gemini.defaultBaseURL
    public var model: String = "gemini-4-neon"
    public var reasoningEffort: ReasoningEffort = .extraHigh
    public var redactSensitiveFields: Bool = true
    public var customRedactionKeywords: String = ""
    public var requestTimeoutSeconds: Int = 90
    public var enabled: Bool = true

    public init() {}
}

public struct AIChatMessage: Identifiable, Codable, Sendable {
    public let id: UUID
    public let isUser: Bool
    public let text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), isUser: Bool, text: String, timestamp: Date = Date()) {
        self.id = id
        self.isUser = isUser
        self.text = text
        self.timestamp = timestamp
    }
}
