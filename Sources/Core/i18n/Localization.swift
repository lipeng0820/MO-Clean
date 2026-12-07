import Foundation
import Observation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case english = "en"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "Auto (System)"
        case .zhHans: return "简体中文"
        case .english: return "English"
        }
    }

    public var shortToolbarLabel: String {
        switch self {
        case .system: return "Auto"
        case .zhHans: return "中文"
        case .english: return "EN"
        }
    }

    public var resolvedCode: String {
        switch self {
        case .zhHans: return "zh-Hans"
        case .english: return "en"
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
        }
    }
}

@MainActor
@Observable
public final class LocalizationManager {
    public static let shared = LocalizationManager()

    public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "mo.app.language")
        }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: "mo.app.language"),
           let saved = AppLanguage(rawValue: raw) {
            self.language = saved
        } else {
            self.language = .system
        }
    }

    public var isChinese: Bool {
        language.resolvedCode == "zh-Hans"
    }

    public func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    public func s(_ key: L10nKey) -> String {
        let pair = L10nCatalog.table[key] ?? (key.rawValue, key.rawValue)
        return isChinese ? pair.0 : pair.1
    }
}

public enum L10nKey: String, Sendable {
    case navOnboarding
    case navDependencies
    case navOverview
    case navAudit
    case navFileCleaner
    case navAIForensics
    case navWorkbench
    case navReport

    case safeModeBadge
    case runSafeAudit
    case stopAudit
    case auditIdle
    case auditRunning
    case auditDone

    case onboardingTitle
    case onboardingSubtitle
    case onboardingStartBtn
    case onboardingInstallSmartctl
    case onboardingOpenFDA

    case calmIndexTitle
    case experienceGapLabel
    case antiAnxietyNote
    case goToWorkbench
    case goToAI

    case workbenchTitle
    case workbenchSubtitle
    case inspectorTitle
    case executeSelected
    case authTitle
    case authSubtitle
    case authPasswordPlaceholder
    case authConfirmRun
    case authCancel
    case interruptNow
    case executionReportTitle
    case backupVaultTitle
    case rollbackAction
    case thinSnapshotsBtn
    case exportMarkdownBtn
}

public enum L10nCatalog {
    public static let table: [L10nKey: (String, String)] = [
        .navOnboarding: ("首次引导与依赖", "Onboarding & Setup"),
        .navDependencies: ("依赖与插件", "Dependencies & Plugins"),
        .navOverview: ("体检总览", "Overview"),
        .navAudit: ("分板块体检清单", "Audit Findings"),
        .navFileCleaner: ("文件清理", "File Cleaner"),
        .navAIForensics: ("AI 辅助诊断设置", "AI Diagnostic Setup"),
        .navWorkbench: ("安全干预工作台", "Intervention Workbench"),
        .navReport: ("执行报告与回滚", "Execution & Rollback"),

        .safeModeBadge: ("Safe-Mode 防卡死只读引擎", "Safe-Mode Freeze-Proof Engine"),
        .runSafeAudit: ("开始安全只读体检", "Run Safe Audit"),
        .stopAudit: ("立即停止体检", "Stop Audit"),
        .auditIdle: ("准备就绪", "Ready"),
        .auditRunning: ("正在安全采样...", "Sampling Safely..."),
        .auditDone: ("体检已完成", "Audit Complete"),

        .onboardingTitle: ("欢迎使用 MO — 让你的 Mac 回归宁静与从容", "Welcome to MO — Calm Care for Your Mac"),
        .onboardingSubtitle: ("所有检测严格只读且防卡死；所有依赖与 AI 模型均透明可选，可随时跳过或在设置中微调。", "Strict read-only, freeze-proof diagnostics. Dependencies and AI settings are transparent, skippable, and editable anytime."),
        .onboardingStartBtn: ("开始使用 MO", "Get Started"),
        .onboardingInstallSmartctl: ("通过 Homebrew 安装 smartmontools", "Install smartmontools via Homebrew"),
        .onboardingOpenFDA: ("打开系统隐私设置", "Open Full Disk Access"),

        .calmIndexTitle: ("五星平静体验指数", "Calm Health Index"),
        .experienceGapLabel: ("体验差距解读", "Experience Gap"),
        .antiAnxietyNote: ("MO 不追求刻意刷满 5.0★ —— 只要你的 Mac 流畅安静，保留你需要的常驻工具完全合理。", "MO never pushes you to chase 5.0★ — if your Mac feels calm and responsive, keeping the tools you rely on is completely fine."),
        .goToWorkbench: ("前往安全干预工作台", "Open Intervention Workbench"),
        .goToAI: ("进入 AI 辅助诊断设置", "Open AI Diagnostic Setup"),

        .workbenchTitle: ("交互式安全干预工作台", "Interactive Intervention Workbench"),
        .workbenchSubtitle: ("由你精确决定清理什么、保留什么；五道本地关联预检已自动锁定受保护资产。", "Full control over what gets cleaned or kept. Five local pre-flight guardrails automatically protect active & user assets."),
        .inspectorTitle: ("执行前透明审查", "Pre-Flight Inspector"),
        .executeSelected: ("逐步验证密码并执行所选项", "Authenticate & Execute Selected"),
        .authTitle: ("执行前本机密码验证", "Local Administrator Verification"),
        .authSubtitle: ("为确保零误操作，MO 在每一项清理动作执行前都会重新校验你的本机登录密码，并实时展示命令输出，全程可一键打断。", "Before each action, MO freshly verifies your Mac login password, streams live terminal output, and allows immediate interruption at any second."),
        .authPasswordPlaceholder: ("输入本机登录密码", "Enter your Mac login password"),
        .authConfirmRun: ("验证密码并执行此项", "Verify & Run Action"),
        .authCancel: ("取消", "Cancel"),
        .interruptNow: ("立即打断执行", "Interrupt Immediately"),
        .executionReportTitle: ("执行复验报告与回滚保险箱", "Post-Execution Report & Rollback Vault"),
        .backupVaultTitle: ("配置回滚保险箱", "Backup & Rollback Vault"),
        .rollbackAction: ("一键还原", "Restore"),
        .thinSnapshotsBtn: ("安全瘦身 APFS 本地快照以立刻兑现空间", "Thin APFS Local Snapshots Now"),
        .exportMarkdownBtn: ("导出 Markdown 报告", "Export Markdown Report")
    ]
}
