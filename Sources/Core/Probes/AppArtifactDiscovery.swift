import Foundation
import CoreServices
import Security
import Darwin

// MARK: - Spotlight App Launch Telemetry (Last Used Date & Launch Count)

/// Native macOS Spotlight metadata for an `.app` bundle (`kMDItemLastUsedDate`, `kMDItemUseCount`, localized display name).
public struct AppUsageMetadata: Sendable, Hashable {
    public let bundleID: String?
    public let localizedName: String?
    public let lastUsedDate: Date?
    public let useCount: Int?

    public init(
        bundleID: String? = nil,
        localizedName: String? = nil,
        lastUsedDate: Date? = nil,
        useCount: Int? = nil
    ) {
        self.bundleID = bundleID
        self.localizedName = localizedName
        self.lastUsedDate = lastUsedDate
        self.useCount = useCount
    }

    public var daysSinceLastUse: Int? {
        guard let lastUsedDate else { return nil }
        return max(0, Calendar.current.dateComponents([.day], from: lastUsedDate, to: Date()).day ?? 0)
    }

    /// True when Spotlight records no prior launch history for this app bundle.
    public var isNeverOpened: Bool {
        lastUsedDate == nil && (useCount ?? 0) == 0
    }

    /// True when the app has not been opened for at least `days` days (or never opened).
    public func isIdle(thresholdDays: Int = 90) -> Bool {
        if isNeverOpened { return true }
        if let days = daysSinceLastUse {
            return days >= thresholdDays
        }
        return false
    }
}

public enum AppMetadataReader {
    /// Fast (<0.3 ms) read of native Spotlight usage telemetry and bundle display name for an `.app` bundle.
    public static func readUsage(at appURL: URL) -> AppUsageMetadata? {
        guard appURL.pathExtension.lowercased() == "app" else { return nil }

        var bundleID: String? = nil
        var displayName: String? = nil
        var lastUsed: Date? = nil
        var useCount: Int? = nil

        if let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, appURL as CFURL) {
            if let val = MDItemCopyAttribute(mdItem, kMDItemLastUsedDate) as? Date {
                lastUsed = val
            }
            if let num = MDItemCopyAttribute(mdItem, "kMDItemUseCount" as CFString) as? NSNumber {
                let count = num.intValue
                if count >= 0 { useCount = count }
            }
            if let bid = MDItemCopyAttribute(mdItem, kMDItemCFBundleIdentifier) as? String, !bid.isEmpty {
                bundleID = bid
            }
            if let name = MDItemCopyAttribute(mdItem, kMDItemDisplayName) as? String, !name.isEmpty {
                displayName = stripAppSuffix(name)
            }
        }

        // Fast Info.plist fallback when Spotlight index lacks bundleID
        if bundleID == nil {
            let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
            if let dict = NSDictionary(contentsOf: plistURL) {
                bundleID = dict["CFBundleIdentifier"] as? String
            }
        }

        if displayName == nil {
            let localized = FileManager.default.displayName(atPath: appURL.path)
            if !localized.isEmpty {
                displayName = stripAppSuffix(localized)
            }
        }

        return AppUsageMetadata(
            bundleID: bundleID,
            localizedName: displayName,
            lastUsedDate: lastUsed,
            useCount: useCount
        )
    }

    private static func stripAppSuffix(_ name: String) -> String {
        if name.lowercased().hasSuffix(".app") {
            return String(name.dropLast(4))
        }
        return name
    }
}

// MARK: - Associated Application Artifact Models (v2 · 5-Layer Evidence Chain)

public enum AppArtifactKind: String, Sendable, Equatable {
    case appBundle
    case companionApp
    case cliBinary
    case cliConfig
    case container
    case groupContainer
    case appSupport
    case cache
    case preferences
    case logs
    case crashReport
    case temp
    case launchItem
    case userDocuments
    case userMedia

    public func shortLabel(_ isChinese: Bool) -> String {
        switch self {
        case .appBundle:      return isChinese ? "本体" : "App"
        case .companionApp:   return isChinese ? "伴生" : "Helper"
        case .cliBinary:      return isChinese ? "CLI" : "CLI"
        case .cliConfig:      return isChinese ? "配置" : "Config"
        case .container:      return isChinese ? "容器" : "Container"
        case .groupContainer: return isChinese ? "组容器" : "Group"
        case .appSupport:     return isChinese ? "支持" : "Support"
        case .cache:          return isChinese ? "缓存" : "Cache"
        case .preferences:    return isChinese ? "偏好" : "Prefs"
        case .logs:           return isChinese ? "日志" : "Logs"
        case .crashReport:    return isChinese ? "崩溃" : "Crash"
        case .temp:           return isChinese ? "临时" : "Temp"
        case .launchItem:     return isChinese ? "启动项" : "Agent"
        case .userDocuments:  return isChinese ? "文档" : "Docs"
        case .userMedia:      return isChinese ? "媒体" : "Media"
        }
    }
}

public enum AppArtifactTier: String, Sendable, Equatable {
    case appBundle          // Tier 1: Primary .app & same-team companion helper apps
    case systemDataAndCache // Tier 2: Official CLI binaries, verified variants, containers, caches, logs, prefs, launch agents
    case personalConfig     // Tier 3: Personal config, sessions & plugins (~/.claude, ~/.claude.json)
    case userContent        // Tier 4: User Documents/Media & third-party tool backups (always unchecked by default)
}

public struct ProtectedThirdPartyNote: Identifiable, Sendable, Equatable {
    public let id: String
    public let titleZH: String
    public let titleEN: String
    public let reasonZH: String
    public let reasonEN: String
    public let samplePaths: [String]
}

public struct UninstallAdvisoryNotice: Identifiable, Sendable, Equatable {
    public enum Severity: String, Sendable, Equatable {
        case info
        case positive
        case warning
    }

    public let id: String
    public let severity: Severity
    public let titleZH: String
    public let titleEN: String
    public let detailZH: String
    public let detailEN: String
    public let suggestedCommand: String?
}

public struct AppAssociatedArtifact: Identifiable, Sendable, Equatable {
    public let id: String            // standardized file path
    public let url: URL
    public let name: String
    public let sizeBytes: Int64
    public let isSizePermissionLimited: Bool
    public let isDirectory: Bool
    public let isPackage: Bool
    public let isSymbolicLink: Bool
    public let kind: AppArtifactKind
    public let tier: AppArtifactTier
    public let ownerAppPath: String
    public let ownerAppName: String
    public let defaultSelected: Bool
    public let evidenceTagZH: String?
    public let evidenceTagEN: String?

    public init(
        id: String,
        url: URL,
        name: String,
        sizeBytes: Int64,
        isSizePermissionLimited: Bool,
        isDirectory: Bool,
        isPackage: Bool,
        isSymbolicLink: Bool = false,
        kind: AppArtifactKind,
        tier: AppArtifactTier,
        ownerAppPath: String,
        ownerAppName: String,
        defaultSelected: Bool,
        evidenceTagZH: String? = nil,
        evidenceTagEN: String? = nil
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.sizeBytes = sizeBytes
        self.isSizePermissionLimited = isSizePermissionLimited
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isSymbolicLink = isSymbolicLink
        self.kind = kind
        self.tier = tier
        self.ownerAppPath = ownerAppPath
        self.ownerAppName = ownerAppName
        self.defaultSelected = defaultSelected
        self.evidenceTagZH = evidenceTagZH
        self.evidenceTagEN = evidenceTagEN
    }

    public func toDiskNode() -> DiskNode {
        let protected = (kind == .preferences && !isDirectory)
            ? false
            : DiskSpaceScanner.isPathSystemProtected(id)
        let cat: FileCategory = (kind == .appBundle || kind == .companionApp)
            ? .application
            : (kind == .cache || kind == .logs || kind == .temp || kind == .crashReport ? .cache : .folder)
        return DiskNode(
            id: id,
            name: name,
            url: url,
            sizeBytes: sizeBytes,
            itemCount: 1,
            isDirectory: isSymbolicLink ? false : isDirectory,
            isPackage: isPackage,
            modifiedAt: nil,
            category: cat,
            isSystemProtected: protected,
            children: []
        )
    }
}

public struct AppArtifactGroup: Identifiable, Sendable, Equatable {
    public let id: String            // app bundle path or ecosystem suite ID
    public let appNode: DiskNode?
    public let displayName: String
    public let bundleID: String?
    public let ecosystemID: String?
    public let appBundleArtifact: AppAssociatedArtifact?
    public let companionAppArtifacts: [AppAssociatedArtifact]
    public let dataArtifacts: [AppAssociatedArtifact]
    public let personalConfigArtifacts: [AppAssociatedArtifact]
    public let userContentArtifacts: [AppAssociatedArtifact]
    public let skippedSharedContainers: [String]
    public let protectedThirdPartyNotes: [ProtectedThirdPartyNote]
    public let advisoryNotices: [UninstallAdvisoryNotice]
    public let cliProcessNames: [String]

    public var primaryAndCompanionArtifacts: [AppAssociatedArtifact] {
        (appBundleArtifact.map { [$0] } ?? []) + companionAppArtifacts
    }

    public var allArtifacts: [AppAssociatedArtifact] {
        primaryAndCompanionArtifacts + dataArtifacts + personalConfigArtifacts + userContentArtifacts
    }

    public var totalPrimaryAndDataBytes: Int64 {
        primaryAndCompanionArtifacts.reduce(0) { $0 + $1.sizeBytes }
            + dataArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    public var totalBundleAndDataBytes: Int64 {
        totalPrimaryAndDataBytes
    }

    public var totalPersonalConfigBytes: Int64 {
        personalConfigArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    public var totalUserContentBytes: Int64 {
        userContentArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }
}

public struct AppUninstallPlan: Identifiable, Sendable, Equatable {
    public let id = UUID()
    public let titleOverrideZH: String?
    public let titleOverrideEN: String?
    public let subtitleOverrideZH: String?
    public let subtitleOverrideEN: String?
    public let appGroups: [AppArtifactGroup]
    public let nonAppNodes: [DiskNode]

    public init(
        titleOverrideZH: String? = nil,
        titleOverrideEN: String? = nil,
        subtitleOverrideZH: String? = nil,
        subtitleOverrideEN: String? = nil,
        appGroups: [AppArtifactGroup],
        nonAppNodes: [DiskNode]
    ) {
        self.titleOverrideZH = titleOverrideZH
        self.titleOverrideEN = titleOverrideEN
        self.subtitleOverrideZH = subtitleOverrideZH
        self.subtitleOverrideEN = subtitleOverrideEN
        self.appGroups = appGroups
        self.nonAppNodes = nonAppNodes
    }

    public var allArtifacts: [AppAssociatedArtifact] {
        appGroups.flatMap(\.allArtifacts)
    }

    public var defaultSelectedPaths: Set<String> {
        var set = Set(nonAppNodes.map(\.id))
        for art in allArtifacts where art.defaultSelected {
            set.insert(art.id)
        }
        return set
    }
}

// MARK: - Declarative App Ecosystem Registry (Extensible Framework + Claude Suite)

public enum EcosystemProfileID: String, CaseIterable, Identifiable, Sendable {
    case claudeSuite = "ecosystem.anthropic.claude"

    public var id: String { rawValue }
}

public struct EcosystemQuickStatus: Identifiable, Sendable, Equatable {
    public let id: EcosystemProfileID
    public let titleZH: String
    public let titleEN: String
    public let isDetected: Bool
    public let summaryZH: String
    public let summaryEN: String
}

public enum AppEcosystemRegistry {
    public static let claudeTeamID = "Q6L2SF6YDW"
    public static let claudePrimaryBundleID = "com.anthropic.claudefordesktop"

    /// Fast (<5 ms) presence probe for toolbar indicators (strictly read-only).
    public static func detectInstalledEcosystems() -> [EcosystemQuickStatus] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let probePaths = [
            "/Applications/Claude.app",
            "\(home)/Applications/Claude.app",
            "\(home)/Applications/Claude Code URL Handler.app",
            "\(home)/.local/bin/claude",
            "\(home)/.local/share/claude",
            "\(home)/.claude",
            "\(home)/Library/Application Support/Claude-3p",
            "\(home)/Library/Application Support/Claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude"
        ]
        var foundCount = 0
        for p in probePaths {
            if pathExistsIncludingSymlink(p) {
                foundCount += 1
            }
        }
        let hasDesktop = fm.fileExists(atPath: "/Applications/Claude.app") || fm.fileExists(atPath: "\(home)/Applications/Claude.app")
        let hasCLI = pathExistsIncludingSymlink("\(home)/.local/bin/claude")
            || fm.fileExists(atPath: "\(home)/.local/share/claude")
            || fm.fileExists(atPath: "\(home)/.claude")
            || pathExistsIncludingSymlink("/opt/homebrew/bin/claude")
        let summaryZH: String
        let summaryEN: String
        if hasDesktop && hasCLI {
            summaryZH = "检测到桌面版 + Claude Code CLI"
            summaryEN = "Desktop + Claude Code CLI detected"
        } else if hasDesktop {
            summaryZH = "检测到 Claude 桌面版"
            summaryEN = "Claude Desktop detected"
        } else if hasCLI {
            summaryZH = "检测到 Claude Code CLI / 残余配置"
            summaryEN = "Claude Code CLI / residues detected"
        } else if foundCount > 0 {
            summaryZH = "检测到 Claude 残余数据"
            summaryEN = "Claude residual data detected"
        } else {
            summaryZH = "本机未检测到 Claude 组件"
            summaryEN = "No Claude components found"
        }

        return [
            EcosystemQuickStatus(
                id: .claudeSuite,
                titleZH: "Claude 全家桶（Desktop + Claude Code）",
                titleEN: "Claude Suite (Desktop + Claude Code)",
                isDetected: foundCount > 0,
                summaryZH: summaryZH,
                summaryEN: summaryEN
            )
        ]
    }

    public static func matchesClaudeSuite(bundleID: String?, teamID: String?, appPath: String) -> Bool {
        if let bid = bundleID?.lowercased(), bid.hasPrefix("com.anthropic.claude") {
            return true
        }
        if let tid = teamID, tid == claudeTeamID {
            return true
        }
        let name = URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent.lowercased()
        return name == "claude" || name == "claude code url handler"
    }

    /// Builds a dedicated, full-coverage uninstall plan for the entire Claude ecosystem (even if `Claude.app` is NOT installed).
    public static func buildStandalonePlan(for profile: EcosystemProfileID) -> AppUninstallPlan {
        switch profile {
        case .claudeSuite:
            return AppArtifactScanner.buildClaudeSuiteUninstallPlan()
        }
    }

    internal static func pathExistsIncludingSymlink(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }
}

// MARK: - Deterministic 5-Layer Evidence Engine & Zero-False-Positive Associated Scanner

public enum AppArtifactScanner {
    private struct BundleIdentity {
        let appURL: URL
        let standardizedPath: String
        let displayName: String
        let bundleID: String?
        let pluginBundleIDs: Set<String>
        let urlSchemes: Set<String>
        let teamID: String?
        let applicationGroups: Set<String>
        let safeExactNames: Set<String>
        let isBackgroundHelper: Bool
    }

    private struct InstalledAppSummary {
        let path: String
        let identity: BundleIdentity
    }

    private struct InstalledAppsGuard {
        let otherApps: [InstalledAppSummary]
        let otherBundleIDs: Set<String>
        let otherGroupContainers: Set<String>
        let otherSafeNames: Set<String>
    }

    /// Generic names that must NEVER be used for name-based directory matching to prevent collateral deletion.
    private static let genericNameDenylist: Set<String> = [
        "app", "apps", "application", "applications", "helper", "agent", "daemon", "client",
        "server", "service", "services", "cloud", "code", "data", "file", "files", "media",
        "video", "videos", "audio", "music", "movie", "movies", "photo", "photos", "picture",
        "pictures", "image", "images", "mail", "note", "notes", "doc", "docs", "document",
        "documents", "download", "downloads", "desktop", "library", "system", "apple", "google",
        "microsoft", "adobe", "tencent", "alibaba", "bytedance", "meta", "amazon", "oracle",
        "cache", "caches", "temp", "tmp", "log", "logs", "crash", "update", "updater",
        "installer", "install", "setup", "studio", "viewer", "player", "editor", "reader",
        "browser", "terminal", "shell", "python", "node", "java", "swift", "test", "demo",
        "home", "user", "users", "work", "default", "shared", "common", "core", "base",
        "main", "pro", "plus", "lite", "mini", "mac", "macos", "osx", "tools", "utility",
        "utilities", "manager", "monitor", "sync", "drive", "store", "launcher", "menu", "bar"
    ]

    /// Builds a complete, deduplicated uninstall plan for selected app bundles (plus any co-selected regular files/folders).
    /// Runs strictly read-only off the main thread.
    public static func buildUninstallPlan(
        appNodes: [DiskNode],
        nonAppNodes: [DiskNode]
    ) -> AppUninstallPlan {
        let targetPaths = Set(appNodes.map { $0.url.standardizedFileURL.path })
        let guardIndex = buildInstalledAppsGuard(excluding: targetPaths)

        var groups: [AppArtifactGroup] = []
        groups.reserveCapacity(appNodes.count)

        for appNode in appNodes {
            let group = discoverArtifacts(
                for: appNode,
                guardIndex: guardIndex,
                defaultSelectPersonalConfig: false
            )
            groups.append(group)
        }

        return AppUninstallPlan(appGroups: groups, nonAppNodes: nonAppNodes)
    }

    /// Dedicated standalone scan for the entire Anthropic Claude ecosystem (Desktop + Claude Code CLI + VM + Caches).
    /// Works seamlessly whether the user installed Claude Desktop, only Claude Code CLI, or both.
    public static func buildClaudeSuiteUninstallPlan() -> AppUninstallPlan {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        let primaryCandidates = [
            URL(fileURLWithPath: "/Applications/Claude.app"),
            home.appendingPathComponent("Applications/Claude.app")
        ]
        let existingPrimaryURL = primaryCandidates.first { fm.fileExists(atPath: $0.path) }

        if let appURL = existingPrimaryURL {
            let stdPath = appURL.standardizedFileURL.path
            let (appBytes, _) = allocatedSize(of: appURL, isDirectory: true)
            let appNode = DiskNode(
                id: stdPath,
                name: appURL.lastPathComponent,
                url: appURL,
                sizeBytes: appBytes,
                itemCount: 1,
                isDirectory: true,
                isPackage: true,
                modifiedAt: nil,
                category: .application,
                isSystemProtected: false,
                children: []
            )
            let guardIndex = buildInstalledAppsGuard(excluding: [stdPath])
            let group = discoverArtifacts(
                for: appNode,
                guardIndex: guardIndex,
                defaultSelectPersonalConfig: true
            )
            return AppUninstallPlan(
                titleOverrideZH: "Claude 全家桶深度清理（Desktop + Claude Code）",
                titleOverrideEN: "Claude Suite Deep Removal (Desktop + Claude Code)",
                subtitleOverrideZH: "已通过同签名验证与生态索引扫描官方应用、本地 VM、CLI 与缓存；第三方扩展已自动隔离保护，全部移入废纸篓可还原",
                subtitleOverrideEN: "Indexed official apps, local VM, CLI binaries & caches via signature verification. Third-party extensions protected; all items move to Trash.",
                appGroups: [group],
                nonAppNodes: []
            )
        } else {
            // CLI-only / residual-only Claude installation (no Claude.app in /Applications)
            let guardIndex = buildInstalledAppsGuard(excluding: [])
            let group = discoverClaudeCLIOnlyGroup(guardIndex: guardIndex)
            return AppUninstallPlan(
                titleOverrideZH: "Claude Code & 残余数据深度清理",
                titleOverrideEN: "Claude Code & Residue Deep Removal",
                subtitleOverrideZH: "未检测到桌面端 Claude.app，已深度索引本机 Claude Code CLI、伴生工具、本地 VM 与历史缓存；第三方扩展已自动保护",
                subtitleOverrideEN: "Claude Desktop not installed; indexed Claude Code CLI, companion tools, VM data & residues. Third-party extensions remain protected.",
                appGroups: [group],
                nonAppNodes: []
            )
        }
    }

    // MARK: - Layer 1: Enhanced Bundle DNA Inspection

    private static func inspectBundleIdentity(at appURL: URL) -> BundleIdentity {
        let stdPath = appURL.standardizedFileURL.path
        let fm = FileManager.default
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        let plist = NSDictionary(contentsOf: plistURL) as? [String: Any] ?? [:]

        let bundleID = (plist["CFBundleIdentifier"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty

        let cfBundleName = (plist["CFBundleName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let cfDisplayName = (plist["CFBundleDisplayName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let stemName = appURL.deletingPathExtension().lastPathComponent
        let isBackgroundOnly = (plist["LSBackgroundOnly"] as? Bool) == true
            || (plist["LSBackgroundOnly"] as? String) == "1"
            || (plist["LSUIElement"] as? Bool) == true
            || (plist["LSUIElement"] as? String) == "1"

        var urlSchemes = Set<String>()
        if let urlTypes = plist["CFBundleURLTypes"] as? [[String: Any]] {
            for t in urlTypes {
                if let schemes = t["CFBundleURLSchemes"] as? [String] {
                    for s in schemes where !s.isEmpty {
                        urlSchemes.insert(s.lowercased())
                    }
                }
            }
        }

        var spotlightDisplayName: String? = nil
        if let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, appURL as CFURL),
           let mdName = MDItemCopyAttribute(mdItem, kMDItemDisplayName) as? String,
           !mdName.isEmpty {
            spotlightDisplayName = mdName.lowercased().hasSuffix(".app") ? String(mdName.dropLast(4)) : mdName
        }

        let localizedRaw = fm.displayName(atPath: stdPath)
        let localizedName = localizedRaw.lowercased().hasSuffix(".app")
            ? String(localizedRaw.dropLast(4))
            : localizedRaw

        let displayName = spotlightDisplayName?.nilIfEmpty ?? localizedName.nilIfEmpty ?? cfDisplayName ?? cfBundleName ?? stemName

        // Inspect embedded PlugIns/*.appex, Frameworks/*.app (Electron Helpers), and Library/LoginItems/*.app
        var pluginIDs = Set<String>()
        let embeddedDirs = [
            appURL.appendingPathComponent("Contents/PlugIns", isDirectory: true),
            appURL.appendingPathComponent("Contents/Frameworks", isDirectory: true),
            appURL.appendingPathComponent("Contents/Library/LoginItems", isDirectory: true)
        ]
        for dir in embeddedDirs {
            if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for item in items {
                    let ext = item.pathExtension.lowercased()
                    guard ext == "appex" || ext == "app" || ext == "xpc" else { continue }
                    let pPlist = item.appendingPathComponent("Contents/Info.plist")
                    if let pDict = NSDictionary(contentsOf: pPlist) as? [String: Any],
                       let pid = (pDict["CFBundleIdentifier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                        pluginIDs.insert(pid)
                    }
                }
            }
        }

        // Read code-signing Team ID and `com.apple.security.application-groups` via native Security.framework (zero subprocess!)
        let (teamID, appGroups) = readCodeSigningInfo(at: appURL)

        var safeNames = Set<String>()
        for candidate in [stemName, cfBundleName, cfDisplayName, localizedName, spotlightDisplayName].compactMap({ $0 }) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if isSafeExactMatchName(trimmed) {
                safeNames.insert(trimmed)
            }
        }

        return BundleIdentity(
            appURL: appURL,
            standardizedPath: stdPath,
            displayName: displayName,
            bundleID: bundleID,
            pluginBundleIDs: pluginIDs,
            urlSchemes: urlSchemes,
            teamID: teamID,
            applicationGroups: appGroups,
            safeExactNames: safeNames,
            isBackgroundHelper: isBackgroundOnly
        )
    }

    private static func readCodeSigningInfo(at url: URL) -> (teamID: String?, appGroups: Set<String>) {
        var teamID: String? = nil
        var appGroups = Set<String>()
        var staticCode: SecStaticCode?
        if SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess, let code = staticCode {
            var infoCF: CFDictionary?
            let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
            if SecCodeCopySigningInformation(code, flags, &infoCF) == errSecSuccess,
               let info = infoCF as? [String: Any] {
                if let tid = (info[kSecCodeInfoTeamIdentifier as String] as? String)?.nilIfEmpty {
                    teamID = tid
                }
                if let entitlements = info[kSecCodeInfoEntitlementsDict as String] as? [String: Any],
                   let groups = entitlements["com.apple.security.application-groups"] as? [String] {
                    for g in groups where !g.isEmpty {
                        appGroups.insert(g)
                    }
                }
            }
        }
        return (teamID, appGroups)
    }

    private static func isSafeExactMatchName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        if genericNameDenylist.contains(lower) { return false }

        let containsNonASCII = trimmed.unicodeScalars.contains { !$0.isASCII }
        if containsNonASCII {
            return trimmed.count >= 2
        }
        return trimmed.count >= 4
    }

    /// Scans `/Applications` and `~/Applications` to protect shared Group Containers AND identify same-team background companions.
    private static func buildInstalledAppsGuard(excluding targetPaths: Set<String>) -> InstalledAppsGuard {
        let fm = FileManager.default
        let searchRoots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]

        var otherApps: [InstalledAppSummary] = []
        var otherBundleIDs = Set<String>()
        var otherGroupContainers = Set<String>()
        var otherSafeNames = Set<String>()

        for root in searchRoots {
            guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for item in items where item.pathExtension.lowercased() == "app" {
                let stdPath = item.standardizedFileURL.path
                if targetPaths.contains(stdPath) { continue }
                let id = inspectBundleIdentity(at: item)
                otherApps.append(InstalledAppSummary(path: stdPath, identity: id))
                if let bid = id.bundleID?.lowercased() {
                    otherBundleIDs.insert(bid)
                }
                for pid in id.pluginBundleIDs {
                    otherBundleIDs.insert(pid.lowercased())
                }
                for g in id.applicationGroups {
                    otherGroupContainers.insert(g.lowercased())
                }
                for n in id.safeExactNames {
                    otherSafeNames.insert(n.lowercased())
                }
            }
        }

        return InstalledAppsGuard(
            otherApps: otherApps,
            otherBundleIDs: otherBundleIDs,
            otherGroupContainers: otherGroupContainers,
            otherSafeNames: otherSafeNames
        )
    }

    private static func vendorNamespace(of bundleID: String?) -> String? {
        guard let bid = bundleID?.lowercased() else { return nil }
        let parts = bid.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        return "\(parts[0]).\(parts[1])"
    }

    private static func darwinUserDirectory(_ name: Int32) -> URL? {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let len = confstr(name, &buffer, buffer.count)
        guard len > 0, len <= buffer.count else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let path = String(decoding: bytes, as: UTF8.self)
        guard !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    }

    // MARK: - Main 5-Layer Discovery Flow (Any macOS App)

    private static func discoverArtifacts(
        for appNode: DiskNode,
        guardIndex: InstalledAppsGuard,
        defaultSelectPersonalConfig: Bool
    ) -> AppArtifactGroup {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let userLib = home.appendingPathComponent("Library", isDirectory: true)
        let sysLib = URL(fileURLWithPath: "/Library", isDirectory: true)

        let identity = inspectBundleIdentity(at: appNode.url)
        let isClaude = AppEcosystemRegistry.matchesClaudeSuite(
            bundleID: identity.bundleID,
            teamID: identity.teamID,
            appPath: identity.standardizedPath
        )

        var seenPaths = Set<String>([identity.standardizedPath])
        var companionAppArtifacts: [AppAssociatedArtifact] = []
        var dataArtifacts: [AppAssociatedArtifact] = []
        var personalConfigArtifacts: [AppAssociatedArtifact] = []
        var userContentArtifacts: [AppAssociatedArtifact] = []
        var skippedSharedContainers: [String] = []
        var protectedThirdPartyNotes: [ProtectedThirdPartyNote] = []
        var advisoryNotices: [UninstallAdvisoryNotice] = []
        var cliProcessNames: [String] = []

        func registerCandidate(
            url: URL,
            kind: AppArtifactKind,
            tier: AppArtifactTier,
            allowControlledSymlink: Bool = false,
            defaultSelectedOverride: Bool? = nil,
            evidenceZH: String? = nil,
            evidenceEN: String? = nil
        ) {
            let stdURL = url.standardizedFileURL
            let stdPath = stdURL.path
            guard !seenPaths.contains(stdPath) else { return }

            let exists = allowControlledSymlink
                ? AppEcosystemRegistry.pathExistsIncludingSymlink(stdPath)
                : fm.fileExists(atPath: stdPath)
            guard exists else { return }

            let prefsRoot = userLib.appendingPathComponent("Preferences").standardizedFileURL.path
            let isSpecificPrefFile = (kind == .preferences) && stdPath.hasPrefix(prefsRoot + "/") && stdPath.lowercased().hasSuffix(".plist")
            if !isSpecificPrefFile {
                guard !DiskSpaceScanner.isPathSystemProtected(stdPath) else { return }
            }
            guard !FileTrashManager.isSIPRestricted(path: stdPath) else { return }

            let vals = try? stdURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey])
            let isSymlink = vals?.isSymbolicLink == true
            if isSymlink && !allowControlledSymlink { return }

            // Avoid adding descendants of an already-registered parent folder
            let coveredByParent = seenPaths.contains { existing in
                stdPath.hasPrefix(existing == "/" ? "/" : existing + "/")
            }
            if coveredByParent { return }

            seenPaths.insert(stdPath)
            let isDir = isSymlink ? false : (vals?.isDirectory ?? false)
            let isPkg = isSymlink ? false : (vals?.isPackage ?? false)
            let (bytes, permissionLimited) = isSymlink ? (Int64(4096), false) : allocatedSize(of: stdURL, isDirectory: isDir)

            let defaultSel: Bool
            if let override = defaultSelectedOverride {
                defaultSel = override
            } else {
                switch tier {
                case .appBundle, .systemDataAndCache:
                    defaultSel = true
                case .personalConfig:
                    defaultSel = defaultSelectPersonalConfig
                case .userContent:
                    defaultSel = false
                }
            }

            let artifact = AppAssociatedArtifact(
                id: stdPath,
                url: stdURL,
                name: stdURL.lastPathComponent,
                sizeBytes: bytes,
                isSizePermissionLimited: permissionLimited,
                isDirectory: isDir,
                isPackage: isPkg,
                isSymbolicLink: isSymlink,
                kind: kind,
                tier: tier,
                ownerAppPath: identity.standardizedPath,
                ownerAppName: identity.displayName,
                defaultSelected: defaultSel,
                evidenceTagZH: evidenceZH,
                evidenceTagEN: evidenceEN
            )

            switch tier {
            case .appBundle:
                companionAppArtifacts.append(artifact)
            case .systemDataAndCache:
                dataArtifacts.append(artifact)
            case .personalConfig:
                personalConfigArtifacts.append(artifact)
            case .userContent:
                userContentArtifacts.append(artifact)
            }
        }

        // Layer 2: Same-Team Background Companion App Discovery (e.g. Claude Code URL Handler.app)
        var companionBundleIDs = Set<String>()
        if let primaryTeam = identity.teamID {
            let primaryVendor = vendorNamespace(of: identity.bundleID)
            let primarySafeLower = Set(identity.safeExactNames.map { $0.lowercased() })

            for other in guardIndex.otherApps {
                guard other.identity.teamID == primaryTeam else { continue }
                guard other.identity.isBackgroundHelper else { continue } // NEVER pull in full sibling desktop apps!

                let otherVendor = vendorNamespace(of: other.identity.bundleID)
                let otherNameLower = other.identity.displayName.lowercased()
                let nameMatches = primarySafeLower.contains { otherNameLower.hasPrefix($0 + " ") || otherNameLower.hasPrefix($0 + "-") || otherNameLower == $0 }
                let vendorMatches = (primaryVendor != nil && primaryVendor == otherVendor)

                if vendorMatches || nameMatches {
                    if let cbid = other.identity.bundleID?.lowercased() {
                        companionBundleIDs.insert(cbid)
                    }
                    registerCandidate(
                        url: other.identity.appURL,
                        kind: .companionApp,
                        tier: .appBundle,
                        evidenceZH: "同签名后台伴生 (\(primaryTeam))",
                        evidenceEN: "Same-Team Helper (\(primaryTeam))"
                    )
                }
            }
        }

        let bidLower = identity.bundleID?.lowercased()
        let exactBundleIDsLower: Set<String> = {
            var s = Set(identity.pluginBundleIDs.map { $0.lowercased() })
            if let bidLower { s.insert(bidLower) }
            s.formUnion(companionBundleIDs)
            return s
        }()

        // Subtract names owned by OTHER non-companion installed apps
        let nonCompanionOtherBundleIDs = guardIndex.otherBundleIDs.subtracting(companionBundleIDs)
        let safeNamesLower = Set(identity.safeExactNames.map { $0.lowercased() })
            .subtracting(guardIndex.otherSafeNames)

        /// Enumerates immediate entries of `directory` and matches deterministic `bundleID` (and optionally guarded exact names).
        func scanDirectory(
            _ directory: URL,
            kind: AppArtifactKind,
            tier: AppArtifactTier = .systemDataAndCache,
            allowBundleIDPrefixWithDot: Bool = true,
            allowPlistSuffix: Bool = false,
            allowSafeExactName: Bool = false,
            allowUserFolderSuffixes: Bool = false,
            allowCrashPrefix: Bool = false
        ) {
            guard let entries = try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { return }

            for entry in entries {
                let rawName = entry.lastPathComponent
                let lower = rawName.lowercased()

                let baseForID: String = {
                    if allowPlistSuffix && lower.hasSuffix(".plist") {
                        return String(lower.dropLast(6))
                    }
                    if lower.hasSuffix(".savedstate") {
                        return String(lower.dropLast(11))
                    }
                    if lower.hasSuffix(".binarycookies") {
                        return String(lower.dropLast(14))
                    }
                    if lower.hasSuffix(".sfl4") || lower.hasSuffix(".sfl3") || lower.hasSuffix(".sfl2") {
                        return String(lower.dropLast(5))
                    }
                    return lower
                }()

                // Never touch an artifact clearly owned by another installed app
                if nonCompanionOtherBundleIDs.contains(baseForID) {
                    continue
                }

                var matched = false
                var evZH: String? = nil
                var evEN: String? = nil

                // 1) Exact Bundle ID or PlugIn/Helper Bundle ID match
                if exactBundleIDsLower.contains(baseForID) {
                    matched = true
                    evZH = "Bundle ID 精确匹配"
                    evEN = "Exact Bundle ID"
                }

                // 2) Child extension/helper boundary match: `<bundleID>.<subcomponent>` (strict dot boundary!)
                if !matched, allowBundleIDPrefixWithDot {
                    for idKey in exactBundleIDsLower where baseForID.hasPrefix(idKey + ".") {
                        matched = true
                        evZH = "子组件标识匹配"
                        evEN = "Sub-component ID"
                        break
                    }
                }

                // 3) Guarded exact App Name match (for non-sandboxed Electron/Qt/cross-platform apps)
                if !matched, allowSafeExactName, !safeNamesLower.isEmpty {
                    if safeNamesLower.contains(lower) {
                        matched = true
                        evZH = "应用同名目录"
                        evEN = "Exact App Name"
                    } else if allowUserFolderSuffixes {
                        let suffixes = [" files", " backups", " projects", " library", " cache", "数据", "文件"]
                        for sfx in suffixes where lower.hasSuffix(sfx) {
                            let stem = String(lower.dropLast(sfx.count)).trimmingCharacters(in: .whitespaces)
                            if safeNamesLower.contains(stem) {
                                matched = true
                                evZH = "关联文档目录"
                                evEN = "Related Folder"
                                break
                            }
                        }
                    }
                }

                // 4) Crash/Diagnostic reports: `<AppName>_<UUID>.plist` or `<AppName>-2026-...diag/ips`
                if !matched, allowCrashPrefix, !safeNamesLower.isEmpty {
                    for sName in safeNamesLower {
                        if lower.hasPrefix(sName + "_") || lower.hasPrefix(sName + "-") || lower.hasPrefix(sName + ".") {
                            matched = true
                            evZH = "崩溃/诊断报告"
                            evEN = "Crash Report"
                            break
                        }
                    }
                }

                if matched {
                    registerCandidate(url: entry, kind: kind, tier: tier, evidenceZH: evZH, evidenceEN: evEN)
                }
            }
        }

        // 1. Sandbox Containers & Application Scripts (Deterministic Bundle ID + Extension IDs)
        scanDirectory(userLib.appendingPathComponent("Containers", isDirectory: true), kind: .container)
        scanDirectory(userLib.appendingPathComponent("Application Scripts", isDirectory: true), kind: .launchItem)

        // 2. Entitlement-Verified Group Containers (Protected by Cross-App Shared Index!)
        var candidateGroupIDs = Set(identity.applicationGroups)
        if let bid = identity.bundleID {
            candidateGroupIDs.insert("group.\(bid)")
            if let teamID = identity.teamID {
                candidateGroupIDs.insert("\(teamID).\(bid)")
            }
        }
        let groupRoot = userLib.appendingPathComponent("Group Containers", isDirectory: true)
        let scriptsRoot = userLib.appendingPathComponent("Application Scripts", isDirectory: true)
        for gid in candidateGroupIDs {
            if guardIndex.otherGroupContainers.contains(gid.lowercased()) {
                if fm.fileExists(atPath: groupRoot.appendingPathComponent(gid).path) {
                    skippedSharedContainers.append(gid)
                }
                continue
            }
            registerCandidate(url: groupRoot.appendingPathComponent(gid), kind: .groupContainer, tier: .systemDataAndCache, evidenceZH: "签名组容器", evidenceEN: "App Group")
            registerCandidate(url: scriptsRoot.appendingPathComponent(gid), kind: .launchItem, tier: .systemDataAndCache, evidenceZH: "签名脚本组", evidenceEN: "App Scripts")
        }

        // 3. Standard User Library Surfaces (Expanded in v2: CrashReporter, DiagnosticReports, SyncedPreferences, sharedfilelist)
        let userAppSupport = userLib.appendingPathComponent("Application Support", isDirectory: true)
        let userCaches = userLib.appendingPathComponent("Caches", isDirectory: true)
        let userLogs = userLib.appendingPathComponent("Logs", isDirectory: true)

        scanDirectory(userAppSupport, kind: .appSupport, allowSafeExactName: true)
        scanDirectory(userCaches, kind: .cache, allowSafeExactName: true)
        scanDirectory(userLib.appendingPathComponent("HTTPStorages", isDirectory: true), kind: .cache)
        scanDirectory(userLib.appendingPathComponent("WebKit", isDirectory: true), kind: .cache)
        scanDirectory(userLib.appendingPathComponent("Saved Application State", isDirectory: true), kind: .preferences)
        scanDirectory(userLib.appendingPathComponent("Cookies", isDirectory: true), kind: .preferences)
        scanDirectory(userLib.appendingPathComponent("Preferences", isDirectory: true), kind: .preferences, allowPlistSuffix: true)
        scanDirectory(userLib.appendingPathComponent("Preferences/ByHost", isDirectory: true), kind: .preferences, allowPlistSuffix: true)
        scanDirectory(userLib.appendingPathComponent("SyncedPreferences", isDirectory: true), kind: .preferences, allowPlistSuffix: true)
        scanDirectory(userLogs, kind: .logs, allowSafeExactName: true)
        scanDirectory(userLib.appendingPathComponent("CrashReporter", isDirectory: true), kind: .crashReport, allowPlistSuffix: true, allowCrashPrefix: true)
        scanDirectory(userAppSupport.appendingPathComponent("CrashReporter", isDirectory: true), kind: .crashReport, allowPlistSuffix: true, allowCrashPrefix: true)
        scanDirectory(userLogs.appendingPathComponent("DiagnosticReports", isDirectory: true), kind: .crashReport, allowCrashPrefix: true)
        scanDirectory(
            userAppSupport.appendingPathComponent("com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments", isDirectory: true),
            kind: .preferences
        )

        // 4. Layer 3: Two-Stage Evidence-Verified Variant Directory Discovery (e.g. Claude-3p, Cursor Beta, etc.)
        let verifiedVariantNames = discoverVerifiedVariantDirectories(
            appSupportDir: userAppSupport,
            cachesDir: userCaches,
            logsDir: userLogs,
            identity: identity,
            safeNamesLower: safeNamesLower,
            otherSafeNamesLower: guardIndex.otherSafeNames,
            seenPaths: seenPaths
        )
        for v in verifiedVariantNames {
            registerCandidate(
                url: v.url,
                kind: v.kind,
                tier: .systemDataAndCache,
                evidenceZH: v.evidenceZH,
                evidenceEN: v.evidenceEN
            )
        }

        // 5. Layer 4: Content-Parsed LaunchAgents & LaunchDaemons (reads ProgramArguments & AssociatedBundleIdentifiers!)
        let launchDirs: [(URL, Bool)] = [
            (userLib.appendingPathComponent("LaunchAgents", isDirectory: true), false),
            (sysLib.appendingPathComponent("LaunchAgents", isDirectory: true), true),
            (sysLib.appendingPathComponent("LaunchDaemons", isDirectory: true), true)
        ]
        for (lDir, _) in launchDirs {
            scanLaunchDirectoryByContentAndName(
                lDir,
                identity: identity,
                exactBundleIDsLower: exactBundleIDsLower,
                otherBundleIDsLower: nonCompanionOtherBundleIDs
            ) { plistURL, evZH, evEN in
                registerCandidate(url: plistURL, kind: .launchItem, tier: .systemDataAndCache, evidenceZH: evZH, evidenceEN: evEN)
            }
        }

        // 6. System-wide /Library artifacts
        scanDirectory(sysLib.appendingPathComponent("Application Support", isDirectory: true), kind: .appSupport, allowSafeExactName: true)
        scanDirectory(sysLib.appendingPathComponent("Caches", isDirectory: true), kind: .cache)
        scanDirectory(sysLib.appendingPathComponent("Preferences", isDirectory: true), kind: .preferences, allowPlistSuffix: true)

        // 7. Layer 1b: PKG Receipts BOM Reverse Lookup (/var/db/receipts/<bundleID>*.bom)
        if let bidLower {
            for bomItem in discoverPkgReceiptArtifacts(bundleIDLower: bidLower, appPath: identity.standardizedPath, safeNamesLower: safeNamesLower) {
                registerCandidate(
                    url: bomItem.url,
                    kind: bomItem.kind,
                    tier: .systemDataAndCache,
                    allowControlledSymlink: bomItem.isSymlink,
                    evidenceZH: "PKG 安装清册",
                    evidenceEN: "PKG Receipt"
                )
            }
        }

        // 8. macOS per-user Darwin Cache & Temp directories (/var/folders/.../C & T)
        if let darwinCache = darwinUserDirectory(_CS_DARWIN_USER_CACHE_DIR) {
            scanDirectory(darwinCache, kind: .temp, allowBundleIDPrefixWithDot: true)
        }
        if let darwinTemp = darwinUserDirectory(_CS_DARWIN_USER_TEMP_DIR) {
            scanDirectory(darwinTemp, kind: .temp, allowBundleIDPrefixWithDot: true)
        }

        // 9. User Documents & Media directories (STRICTLY opt-in, default UNCHECKED)
        scanDirectory(home.appendingPathComponent("Documents", isDirectory: true), kind: .userDocuments, tier: .userContent, allowBundleIDPrefixWithDot: false, allowSafeExactName: true, allowUserFolderSuffixes: true)
        scanDirectory(home.appendingPathComponent("Movies", isDirectory: true), kind: .userMedia, tier: .userContent, allowBundleIDPrefixWithDot: false, allowSafeExactName: true, allowUserFolderSuffixes: true)
        scanDirectory(home.appendingPathComponent("Music", isDirectory: true), kind: .userMedia, tier: .userContent, allowBundleIDPrefixWithDot: false, allowSafeExactName: true, allowUserFolderSuffixes: true)
        scanDirectory(home.appendingPathComponent("Pictures", isDirectory: true), kind: .userMedia, tier: .userContent, allowBundleIDPrefixWithDot: false, allowSafeExactName: true, allowUserFolderSuffixes: true)

        // 10. Layer 5: Declarative Ecosystem Augmentation (Claude Desktop + Claude Code Full Suite)
        if isClaude {
            augmentWithClaudeEcosystem(
                home: home,
                userLib: userLib,
                primaryAppURL: appNode.url,
                defaultSelectPersonalConfig: defaultSelectPersonalConfig,
                register: registerCandidate,
                protectedNotes: &protectedThirdPartyNotes,
                advisories: &advisoryNotices,
                cliProcessNames: &cliProcessNames
            )
        }

        companionAppArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
        dataArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
        personalConfigArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
        userContentArtifacts.sort { $0.sizeBytes > $1.sizeBytes }

        let appBundleArtifact = AppAssociatedArtifact(
            id: identity.standardizedPath,
            url: appNode.url,
            name: appNode.name,
            sizeBytes: appNode.sizeBytes,
            isSizePermissionLimited: false,
            isDirectory: true,
            isPackage: true,
            kind: .appBundle,
            tier: .appBundle,
            ownerAppPath: identity.standardizedPath,
            ownerAppName: identity.displayName,
            defaultSelected: true,
            evidenceTagZH: identity.teamID.map { "主程序 (\($0))" } ?? "主程序",
            evidenceTagEN: identity.teamID.map { "Primary (\($0))" } ?? "Primary"
        )

        return AppArtifactGroup(
            id: identity.standardizedPath,
            appNode: appNode,
            displayName: identity.displayName,
            bundleID: identity.bundleID,
            ecosystemID: isClaude ? EcosystemProfileID.claudeSuite.rawValue : nil,
            appBundleArtifact: appBundleArtifact,
            companionAppArtifacts: companionAppArtifacts,
            dataArtifacts: dataArtifacts,
            personalConfigArtifacts: personalConfigArtifacts,
            userContentArtifacts: userContentArtifacts,
            skippedSharedContainers: skippedSharedContainers.sorted(),
            protectedThirdPartyNotes: protectedThirdPartyNotes,
            advisoryNotices: advisoryNotices,
            cliProcessNames: cliProcessNames
        )
    }

    // MARK: - Standalone Claude CLI / Residue Group (When Claude.app Is Absent)

    private static func discoverClaudeCLIOnlyGroup(guardIndex: InstalledAppsGuard) -> AppArtifactGroup {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let userLib = home.appendingPathComponent("Library", isDirectory: true)

        var seenPaths = Set<String>()
        var companionAppArtifacts: [AppAssociatedArtifact] = []
        var dataArtifacts: [AppAssociatedArtifact] = []
        var personalConfigArtifacts: [AppAssociatedArtifact] = []
        var userContentArtifacts: [AppAssociatedArtifact] = []
        var protectedNotes: [ProtectedThirdPartyNote] = []
        var advisories: [UninstallAdvisoryNotice] = []
        var cliProcessNames: [String] = []

        func registerCandidate(
            url: URL,
            kind: AppArtifactKind,
            tier: AppArtifactTier,
            allowControlledSymlink: Bool = false,
            defaultSelectedOverride: Bool? = nil,
            evidenceZH: String? = nil,
            evidenceEN: String? = nil
        ) {
            let stdURL = url.standardizedFileURL
            let stdPath = stdURL.path
            guard !seenPaths.contains(stdPath) else { return }

            let exists = allowControlledSymlink
                ? AppEcosystemRegistry.pathExistsIncludingSymlink(stdPath)
                : fm.fileExists(atPath: stdPath)
            guard exists else { return }

            let prefsRoot = userLib.appendingPathComponent("Preferences").standardizedFileURL.path
            let isSpecificPrefFile = (kind == .preferences) && stdPath.hasPrefix(prefsRoot + "/") && stdPath.lowercased().hasSuffix(".plist")
            if !isSpecificPrefFile {
                guard !DiskSpaceScanner.isPathSystemProtected(stdPath) else { return }
            }
            guard !FileTrashManager.isSIPRestricted(path: stdPath) else { return }

            let vals = try? stdURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey])
            let isSymlink = vals?.isSymbolicLink == true
            if isSymlink && !allowControlledSymlink { return }

            let coveredByParent = seenPaths.contains { existing in
                stdPath.hasPrefix(existing == "/" ? "/" : existing + "/")
            }
            if coveredByParent { return }

            seenPaths.insert(stdPath)
            let isDir = isSymlink ? false : (vals?.isDirectory ?? false)
            let isPkg = isSymlink ? false : (vals?.isPackage ?? false)
            let (bytes, permissionLimited) = isSymlink ? (Int64(4096), false) : allocatedSize(of: stdURL, isDirectory: isDir)

            let defaultSel = defaultSelectedOverride ?? (tier != .userContent)
            let artifact = AppAssociatedArtifact(
                id: stdPath,
                url: stdURL,
                name: stdURL.lastPathComponent,
                sizeBytes: bytes,
                isSizePermissionLimited: permissionLimited,
                isDirectory: isDir,
                isPackage: isPkg,
                isSymbolicLink: isSymlink,
                kind: kind,
                tier: tier,
                ownerAppPath: EcosystemProfileID.claudeSuite.rawValue,
                ownerAppName: "Claude Code",
                defaultSelected: defaultSel,
                evidenceTagZH: evidenceZH,
                evidenceTagEN: evidenceEN
            )

            switch tier {
            case .appBundle: companionAppArtifacts.append(artifact)
            case .systemDataAndCache: dataArtifacts.append(artifact)
            case .personalConfig: personalConfigArtifacts.append(artifact)
            case .userContent: userContentArtifacts.append(artifact)
            }
        }

        // Sweep residual Claude Desktop Library traces even when /Applications/Claude.app was already removed
        let directLibraryResiduals: [(URL, AppArtifactKind, String, String)] = [
            (userLib.appendingPathComponent("Application Support/Claude"), .appSupport, "官方支持目录", "Official App Support"),
            (userLib.appendingPathComponent("Application Support/Claude-3p"), .appSupport, "官方扩展/VM 目录", "Official Variant / VM"),
            (userLib.appendingPathComponent("Caches/com.anthropic.claudefordesktop"), .cache, "官方桌面缓存", "Desktop Cache"),
            (userLib.appendingPathComponent("Caches/com.anthropic.claudefordesktop.ShipIt"), .cache, "更新器缓存", "Updater Cache"),
            (userLib.appendingPathComponent("HTTPStorages/com.anthropic.claudefordesktop"), .cache, "HTTP 存储", "HTTP Storage"),
            (userLib.appendingPathComponent("Logs/Claude"), .logs, "官方日志", "Official Logs"),
            (userLib.appendingPathComponent("Logs/Claude-3p"), .logs, "官方扩展日志", "Variant Logs"),
            (userLib.appendingPathComponent("Preferences/com.anthropic.claudefordesktop.plist"), .preferences, "桌面偏好配置", "Desktop Prefs")
        ]
        for (u, k, zh, en) in directLibraryResiduals {
            registerCandidate(url: u, kind: k, tier: .systemDataAndCache, evidenceZH: zh, evidenceEN: en)
        }

        // ByHost & CrashReporter remnants
        if let byHost = try? fm.contentsOfDirectory(at: userLib.appendingPathComponent("Preferences/ByHost"), includingPropertiesForKeys: nil) {
            for f in byHost where f.lastPathComponent.lowercased().hasPrefix("com.anthropic.claude") {
                registerCandidate(url: f, kind: .preferences, tier: .systemDataAndCache, evidenceZH: "ByHost 配置", evidenceEN: "ByHost Prefs")
            }
        }
        for crashDir in [userLib.appendingPathComponent("CrashReporter"), userLib.appendingPathComponent("Application Support/CrashReporter")] {
            if let files = try? fm.contentsOfDirectory(at: crashDir, includingPropertiesForKeys: nil) {
                for f in files where f.lastPathComponent.lowercased().hasPrefix("claude_") || f.lastPathComponent.lowercased().hasPrefix("com.anthropic.claude") {
                    registerCandidate(url: f, kind: .crashReport, tier: .systemDataAndCache, evidenceZH: "崩溃报告", evidenceEN: "Crash Report")
                }
            }
        }

        augmentWithClaudeEcosystem(
            home: home,
            userLib: userLib,
            primaryAppURL: nil,
            defaultSelectPersonalConfig: true,
            register: registerCandidate,
            protectedNotes: &protectedNotes,
            advisories: &advisories,
            cliProcessNames: &cliProcessNames
        )

        companionAppArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
        dataArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
        personalConfigArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
        userContentArtifacts.sort { $0.sizeBytes > $1.sizeBytes }

        return AppArtifactGroup(
            id: EcosystemProfileID.claudeSuite.rawValue,
            appNode: nil,
            displayName: "Claude Code & Claude 残余组件",
            bundleID: "com.anthropic.claude-code",
            ecosystemID: EcosystemProfileID.claudeSuite.rawValue,
            appBundleArtifact: nil,
            companionAppArtifacts: companionAppArtifacts,
            dataArtifacts: dataArtifacts,
            personalConfigArtifacts: personalConfigArtifacts,
            userContentArtifacts: userContentArtifacts,
            skippedSharedContainers: [],
            protectedThirdPartyNotes: protectedNotes,
            advisoryNotices: advisories,
            cliProcessNames: cliProcessNames
        )
    }

    // MARK: - Layer 3 Helper: Two-Stage Evidence-Verified Variant Directories

    private struct VerifiedVariant {
        let url: URL
        let kind: AppArtifactKind
        let evidenceZH: String
        let evidenceEN: String
    }

    /// Discovers suffixed variant folders (e.g. `Claude-3p`, `Cursor Beta`) using a strict two-stage proof:
    /// Stage A: Bounded name-prefix match (`<safeName>-*`, `<safeName> *`, `<safeName>_*`) not owned by any other app.
    /// Stage B: Must pass cryptographic TeamID match on a nested executable/.app OR config fingerprint match!
    private static func discoverVerifiedVariantDirectories(
        appSupportDir: URL,
        cachesDir: URL,
        logsDir: URL,
        identity: BundleIdentity,
        safeNamesLower: Set<String>,
        otherSafeNamesLower: Set<String>,
        seenPaths: Set<String>
    ) -> [VerifiedVariant] {
        guard !safeNamesLower.isEmpty else { return [] }
        let fm = FileManager.default
        var results: [VerifiedVariant] = []
        var verifiedFolderNamesLower = Set<String>()

        func matchesVariantPrefix(_ folderNameLower: String) -> Bool {
            guard !safeNamesLower.contains(folderNameLower) else { return false } // exact already scanned
            guard !otherSafeNamesLower.contains(folderNameLower) else { return false }
            for name in safeNamesLower {
                if folderNameLower.hasPrefix(name + "-")
                    || folderNameLower.hasPrefix(name + " ")
                    || folderNameLower.hasPrefix(name + "_") {
                    return true
                }
            }
            return false
        }

        // Stage A + B on Application Support first (authoritative data anchor)
        if let entries = try? fm.contentsOfDirectory(
            at: appSupportDir,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) {
            for entry in entries {
                let stdPath = entry.standardizedFileURL.path
                if seenPaths.contains(stdPath) { continue }
                guard let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                      vals.isDirectory == true, vals.isSymbolicLink != true else { continue }

                let lower = entry.lastPathComponent.lowercased()
                guard matchesVariantPrefix(lower) else { continue }

                if let proof = verifyVariantDirectoryOwnership(at: entry, identity: identity, safeNamesLower: safeNamesLower) {
                    verifiedFolderNamesLower.insert(lower)
                    results.append(VerifiedVariant(
                        url: entry,
                        kind: .appSupport,
                        evidenceZH: proof.zh,
                        evidenceEN: proof.en
                    ))
                }
            }
        }

        // Cross-directory sibling inheritance: if Application Support/<Variant> was cryptographically/config verified,
        // matching Logs/<Variant> and Caches/<Variant> inherit ownership cleanly (e.g. ~/Library/Logs/Claude-3p).
        for (dir, kind) in [(logsDir, AppArtifactKind.logs), (cachesDir, AppArtifactKind.cache)] {
            guard let entries = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for entry in entries {
                let stdPath = entry.standardizedFileURL.path
                if seenPaths.contains(stdPath) { continue }
                let lower = entry.lastPathComponent.lowercased()
                if verifiedFolderNamesLower.contains(lower) {
                    results.append(VerifiedVariant(
                        url: entry,
                        kind: kind,
                        evidenceZH: "同源变体目录",
                        evidenceEN: "Verified Variant Mirror"
                    ))
                }
            }
        }

        return results
    }

    private static func verifyVariantDirectoryOwnership(
        at dirURL: URL,
        identity: BundleIdentity,
        safeNamesLower: Set<String>
    ) -> (zh: String, en: String)? {
        let fm = FileManager.default

        // Proof 1 (Cryptographic · Highest Confidence): nested `.app` signed by the exact same Apple TeamID (depth <= 3)
        if let targetTeam = identity.teamID {
            if hasSameTeamSignedBundle(inside: dirURL, targetTeamID: targetTeam, maxDepth: 3, fm: fm) {
                return ("同签名确权 (\(targetTeam))", "Same-Team Verified (\(targetTeam))")
            }
        }

        // Proof 2 (Config Fingerprint): top-level metadata/config JSON or plist references exact bundleID or app desktop config
        let bidLower = identity.bundleID?.lowercased()
        if let topEntries = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            // 2a. Explicit app desktop config filename (e.g. `claude_desktop_config.json`)
            for f in topEntries {
                let fname = f.lastPathComponent.lowercased()
                for sName in safeNamesLower {
                    if fname == "\(sName)_desktop_config.json" || fname == "\(sName)-config.json" {
                        return ("配置指纹确权", "Config Fingerprint")
                    }
                }
            }

            // 2b. Inspect up to 10 small top-level config files (<= 64 KB) for exact bundleID string
            if let bidLower {
                var inspected = 0
                for f in topEntries where inspected < 10 {
                    let fname = f.lastPathComponent.lowercased()
                    guard fname.hasSuffix(".json") || fname.hasSuffix(".plist") || fname == "preferences" || fname == "local state" else {
                        continue
                    }
                    guard let vals = try? f.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                          vals.isRegularFile == true,
                          let fSize = vals.fileSize, fSize > 0, fSize <= 65_536 else { continue }
                    inspected += 1
                    if let data = try? Data(contentsOf: f),
                       let text = String(data: data, encoding: .utf8)?.lowercased(),
                       text.contains(bidLower) {
                        return ("Bundle 指纹确权", "Bundle ID Proof")
                    }
                }
            }
        }

        return nil
    }

    private static func hasSameTeamSignedBundle(
        inside dirURL: URL,
        targetTeamID: String,
        maxDepth: Int,
        fm: FileManager
    ) -> Bool {
        guard maxDepth > 0 else { return false }
        guard let entries = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return false }

        var checkedSubdirs = 0
        for entry in entries {
            let ext = entry.pathExtension.lowercased()
            if ext == "app" {
                let (tid, _) = readCodeSigningInfo(at: entry)
                if tid == targetTeamID {
                    return true
                }
                continue
            }
            guard checkedSubdirs < 20 else { continue }
            if let vals = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
               vals.isDirectory == true, vals.isSymbolicLink != true {
                let nameLower = entry.lastPathComponent.lowercased()
                // Skip huge Chromium cache folders for instant speed
                if nameLower.contains("cache") || nameLower == "indexeddb" || nameLower == "vm_bundles" || nameLower == "partitions" {
                    continue
                }
                checkedSubdirs += 1
                if hasSameTeamSignedBundle(inside: entry, targetTeamID: targetTeamID, maxDepth: maxDepth - 1, fm: fm) {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Layer 4 Helper: LaunchAgents / LaunchDaemons Content-Level Parsing

    private static func scanLaunchDirectoryByContentAndName(
        _ directory: URL,
        identity: BundleIdentity,
        exactBundleIDsLower: Set<String>,
        otherBundleIDsLower: Set<String>,
        onMatch: (URL, String, String) -> Void
    ) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let targetAppPrefix = identity.standardizedPath.lowercased() + "/"

        for entry in entries where entry.pathExtension.lowercased() == "plist" {
            let fileBase = String(entry.lastPathComponent.lowercased().dropLast(6))
            if otherBundleIDsLower.contains(fileBase) { continue }

            // 1) Filename match on exact bundle ID or `<bundleID>.<suffix>`
            var matchedByName = exactBundleIDsLower.contains(fileBase)
            if !matchedByName {
                for idKey in exactBundleIDsLower where fileBase.hasPrefix(idKey + ".") {
                    matchedByName = true
                    break
                }
            }
            if matchedByName {
                onMatch(entry, "启动项标识匹配", "LaunchAgent ID")
                continue
            }

            // 2) Content-level match: inspect Program, ProgramArguments, AssociatedBundleIdentifiers
            guard let dict = NSDictionary(contentsOf: entry) as? [String: Any] else { continue }

            if let label = (dict["Label"] as? String)?.lowercased() {
                if otherBundleIDsLower.contains(label) { continue }
                if exactBundleIDsLower.contains(label) || exactBundleIDsLower.contains(where: { label.hasPrefix($0 + ".") }) {
                    onMatch(entry, "启动项 Label 匹配", "LaunchAgent Label")
                    continue
                }
            }

            if let assoc = dict["AssociatedBundleIdentifiers"] as? [String] {
                if assoc.contains(where: { exactBundleIDsLower.contains($0.lowercased()) }) {
                    onMatch(entry, "关联 Bundle 启动项", "Associated LaunchAgent")
                    continue
                }
            } else if let assocSingle = dict["AssociatedBundleIdentifiers"] as? String,
                      exactBundleIDsLower.contains(assocSingle.lowercased()) {
                onMatch(entry, "关联 Bundle 启动项", "Associated LaunchAgent")
                continue
            }

            var execPaths: [String] = []
            if let prog = dict["Program"] as? String { execPaths.append(prog) }
            if let progArgs = dict["ProgramArguments"] as? [String] { execPaths.append(contentsOf: progArgs) }
            if execPaths.contains(where: { $0.lowercased().hasPrefix(targetAppPrefix) }) {
                onMatch(entry, "指向本应用的启动项", "Points to App Bundle")
                continue
            }
        }
    }

    // MARK: - Layer 1b Helper: macOS PKG Receipt BOM Reverse Lookup

    private struct PkgBomArtifact {
        let url: URL
        let kind: AppArtifactKind
        let isSymlink: Bool
    }

    private static func discoverPkgReceiptArtifacts(
        bundleIDLower: String,
        appPath: String,
        safeNamesLower: Set<String>
    ) -> [PkgBomArtifact] {
        let fm = FileManager.default
        let receiptsDir = URL(fileURLWithPath: "/private/var/db/receipts", isDirectory: true)
        guard let entries = try? fm.contentsOfDirectory(at: receiptsDir, includingPropertiesForKeys: nil) else {
            return []
        }

        let matchingBoms = entries.filter { entry in
            let lower = entry.lastPathComponent.lowercased()
            guard lower.hasSuffix(".bom") else { return false }
            let base = String(lower.dropLast(4))
            return base == bundleIDLower || base.hasPrefix(bundleIDLower + ".")
        }
        guard !matchingBoms.isEmpty else { return [] }

        var found: [PkgBomArtifact] = []
        var seen = Set<String>()
        let appPrefix = appPath + "/"

        for bom in matchingBoms.prefix(4) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/lsbom")
            proc.arguments = ["-f", "-l", "-s", bom.path]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            guard (try? proc.run()) != nil else { continue }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0, let out = String(data: data, encoding: .utf8) else { continue }

            for rawLine in out.split(separator: "\n") {
                var rel = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
                if rel.hasPrefix("./") { rel.removeFirst(1) }
                guard rel.hasPrefix("/") else { continue }
                if rel == appPath || rel.hasPrefix(appPrefix) { continue }

                // Only pick top-level CLI binaries under /usr/local/bin or /opt/homebrew/bin matching safe app names
                let url = URL(fileURLWithPath: rel)
                let parent = url.deletingLastPathComponent().path
                let nameLower = url.lastPathComponent.lowercased()
                if (parent == "/usr/local/bin" || parent == "/opt/homebrew/bin"),
                   safeNamesLower.contains(nameLower),
                   !seen.contains(rel),
                   AppEcosystemRegistry.pathExistsIncludingSymlink(rel) {
                    seen.insert(rel)
                    let vals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
                    found.append(PkgBomArtifact(url: url, kind: .cliBinary, isSymlink: vals?.isSymbolicLink == true))
                }
            }
        }
        return found
    }

    // MARK: - Layer 5 Helper: Claude Full Ecosystem Rules (Desktop + Code CLI + Spygate Check + Third-Party Protection)

    private static func augmentWithClaudeEcosystem(
        home: URL,
        userLib: URL,
        primaryAppURL: URL?,
        defaultSelectPersonalConfig: Bool,
        register: (URL, AppArtifactKind, AppArtifactTier, Bool, Bool?, String?, String?) -> Void,
        protectedNotes: inout [ProtectedThirdPartyNote],
        advisories: inout [UninstallAdvisoryNotice],
        cliProcessNames: inout [String]
    ) {
        let fm = FileManager.default
        cliProcessNames.append(contentsOf: ["claude", "claude-code", "claudevm"])

        // 1) Companion Helper App (in case Claude.app wasn't present to trigger Layer 2)
        let urlHandler = home.appendingPathComponent("Applications/Claude Code URL Handler.app")
        if fm.fileExists(atPath: urlHandler.path) {
            register(urlHandler, .companionApp, .appBundle, false, true, "官方 URL Handler", "Official URL Handler")
        }

        // 2) Official Native Claude Code CLI & XDG Directories (Tier 2: default selected)
        let cliBinSymlink = home.appendingPathComponent(".local/bin/claude")
        if AppEcosystemRegistry.pathExistsIncludingSymlink(cliBinSymlink.path) {
            register(cliBinSymlink, .cliBinary, .systemDataAndCache, true, true, "官方 CLI 入口软链", "Official CLI Symlink")
        }

        let cliShare = home.appendingPathComponent(".local/share/claude")
        register(cliShare, .cliBinary, .systemDataAndCache, false, true, "CLI 多版本二进制", "CLI Versioned Binaries")

        let cliState = home.appendingPathComponent(".local/state/claude")
        register(cliState, .cache, .systemDataAndCache, false, true, "CLI 状态与锁文件", "CLI State & Locks")

        let cliCache = home.appendingPathComponent(".cache/claude")
        register(cliCache, .cache, .systemDataAndCache, false, true, "CLI 下载暂存", "CLI Staging Cache")

        let cliNodeCache = userLib.appendingPathComponent("Caches/claude-cli-nodejs")
        register(cliNodeCache, .cache, .systemDataAndCache, false, true, "Claude Code 缓存", "Claude Code Cache")

        // Ensure Claude-3p & Logs/Claude-3p are captured even if variant verification couldn't read deep subdirs
        let claude3p = userLib.appendingPathComponent("Application Support/Claude-3p")
        register(claude3p, .appSupport, .systemDataAndCache, false, true, "官方扩展/本地 VM", "Official Variant & VM")
        let claude3pLogs = userLib.appendingPathComponent("Logs/Claude-3p")
        register(claude3pLogs, .logs, .systemDataAndCache, false, true, "官方扩展日志", "Official Variant Logs")

        // 3) Official Personal Config & Session History (Tier 3)
        register(home.appendingPathComponent(".claude"), .cliConfig, .personalConfig, false, defaultSelectPersonalConfig, "会话、插件与设置", "Sessions, Plugins & Settings")
        register(home.appendingPathComponent(".claude.json"), .cliConfig, .personalConfig, false, defaultSelectPersonalConfig, "CLI 全局配置", "CLI Global Config")
        register(home.appendingPathComponent(".claude.json.backup"), .cliConfig, .personalConfig, false, defaultSelectPersonalConfig, "CLI 配置备份", "CLI Config Backup")

        // 4) Third-Party Tool Backup (Tier 4: strictly unchecked by default)
        let ccBackup = home.appendingPathComponent(".ccconfig/claude_backup")
        if fm.fileExists(atPath: ccBackup.path) {
            register(ccBackup, .userDocuments, .userContent, false, false, "外部切换工具备份", "External Tool Backup")
        }

        // 5) Objective Spygate & Local VM Self-Check Advisory (calm, factual, read-only)
        var spygateFindingsZH: [String] = []
        var spygateFindingsEN: [String] = []
        var foundUmberFinch = false

        if let appURL = primaryAppURL {
            // Fast check for known `umber-finch.bin` module inside Claude.app/Contents/Resources
            let resDir = appURL.appendingPathComponent("Contents/Resources")
            if let enumerator = fm.enumerator(at: resDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                while let u = enumerator.nextObject() as? URL {
                    if u.lastPathComponent.lowercased().contains("umber-finch") {
                        foundUmberFinch = true
                        break
                    }
                }
            }
            if foundUmberFinch {
                spygateFindingsZH.append("在桌面端安装包内检测到 umber-finch 敏感模块文件")
                spygateFindingsEN.append("Detected umber-finch module inside Claude.app bundle")
            } else {
                spygateFindingsZH.append("桌面端安装包内未发现独立的 umber-finch.bin 文件")
                spygateFindingsEN.append("No standalone umber-finch.bin file found inside Claude.app")
            }
        }

        let vmBundle = claude3p.appendingPathComponent("vm_bundles/claudevm.bundle")
        if fm.fileExists(atPath: vmBundle.path) {
            let (vmBytes, _) = allocatedSize(of: vmBundle, isDirectory: true)
            spygateFindingsZH.append("检测到本地虚拟机镜像 claudevm.bundle（\(formatBytes(vmBytes))），已纳入 Claude-3p 一并清理")
            spygateFindingsEN.append("Detected local VM image claudevm.bundle (\(formatBytes(vmBytes))), included under Claude-3p")
        }

        if !spygateFindingsZH.isEmpty {
            advisories.append(UninstallAdvisoryNotice(
                id: "claude.spygate.check",
                severity: foundUmberFinch ? .warning : .info,
                titleZH: foundUmberFinch ? "隐私组件检测提示" : "安全与本地 VM 核验摘要",
                titleEN: foundUmberFinch ? "Privacy Module Notice" : "Security & Local VM Check",
                detailZH: spygateFindingsZH.joined(separator: "；") + "。",
                detailEN: spygateFindingsEN.joined(separator: "; ") + ".",
                suggestedCommand: nil
            ))
        }

        // 6) Package Manager Installations (Homebrew Cask / Global npm, pnpm, bun) — read-only advisory
        var pkgCmds: [String] = []
        var pkgDescZH: [String] = []
        var pkgDescEN: [String] = []

        for caskName in ["claude", "claude-code"] {
            if fm.fileExists(atPath: "/opt/homebrew/Caskroom/\(caskName)") || fm.fileExists(atPath: "/usr/local/Caskroom/\(caskName)") {
                pkgCmds.append("brew uninstall --cask \(caskName)")
                pkgDescZH.append("Homebrew Cask (\(caskName))")
                pkgDescEN.append("Homebrew Cask (\(caskName))")
            }
        }
        let globalNpmRoots = [
            "/opt/homebrew/lib/node_modules/@anthropic-ai/claude-code",
            "/usr/local/lib/node_modules/@anthropic-ai/claude-code",
            home.appendingPathComponent(".npm-global/lib/node_modules/@anthropic-ai/claude-code").path,
            home.appendingPathComponent(".bun/install/global/node_modules/@anthropic-ai/claude-code").path
        ]
        for npmPath in globalNpmRoots where fm.fileExists(atPath: npmPath) {
            if npmPath.contains(".bun") {
                pkgCmds.append("bun remove -g @anthropic-ai/claude-code")
                pkgDescZH.append("Bun 全局包")
                pkgDescEN.append("Global Bun package")
            } else {
                pkgCmds.append("npm uninstall -g @anthropic-ai/claude-code")
                pkgDescZH.append("npm 全局包")
                pkgDescEN.append("Global npm package")
            }
        }
        if !pkgCmds.isEmpty {
            let uniqueCmds = Array(NSOrderedSet(array: pkgCmds)) as? [String] ?? pkgCmds
            advisories.append(UninstallAdvisoryNotice(
                id: "claude.pkg.managers",
                severity: .info,
                titleZH: "检测到包管理器安装源：\(pkgDescZH.joined(separator: "、"))",
                titleEN: "Package manager install detected: \(pkgDescEN.joined(separator: ", "))",
                detailZH: "建议同时在终端执行官方卸载命令，保持包管理器索引整洁。",
                detailEN: "Run the official uninstall command in Terminal to keep package manager indexes clean.",
                suggestedCommand: uniqueCmds.joined(separator: " && ")
            ))
        }

        // 7) Shell Profile Read-Only Check (~/.zshrc, ~/.zprofile, ~/.bashrc)
        var shellHits: [String] = []
        for rcName in [".zshrc", ".zprofile", ".bashrc"] {
            let rcURL = home.appendingPathComponent(rcName)
            guard let text = try? String(contentsOf: rcURL, encoding: .utf8) else { continue }
            var matchedLines: [Int] = []
            for (idx, line) in text.components(separatedBy: .newlines).enumerated() {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.isEmpty || t.hasPrefix("#") { continue }
                let low = t.lowercased()
                if low.contains("anthropic_") || low.contains("claude_code") || low.contains("alias claude=") || low.contains("/.local/share/claude") {
                    matchedLines.append(idx + 1)
                }
            }
            if !matchedLines.isEmpty {
                let linesStr = matchedLines.prefix(5).map { "L\($0)" }.joined(separator: ",")
                shellHits.append("~\(rcURL.path.dropFirst(home.path.count)) (\(linesStr))")
            }
        }
        if !shellHits.isEmpty {
            advisories.append(UninstallAdvisoryNotice(
                id: "claude.shell.rc",
                severity: .info,
                titleZH: "Shell 配置文件存在相关环境变量或别名（只读提示）",
                titleEN: "Shell profile references detected (read-only)",
                detailZH: "检测到 \(shellHits.joined(separator: "、")) 中存在 ANTHROPIC / claude 配置。为防破坏终端环境，MO 不自动改写 Shell 文件，可按需手动清理。",
                detailEN: "Found ANTHROPIC / claude lines in \(shellHits.joined(separator: ", ")). MO never mutates your shell profile automatically.",
                suggestedCommand: nil
            ))
        }

        // 8) Third-Party Isolation & Anti-False-Positive Protection Report
        var clinePaths: [String] = []
        let extRoots = [
            home.appendingPathComponent(".vscode/extensions"),
            home.appendingPathComponent(".cursor/extensions"),
            home.appendingPathComponent(".antigravity/extensions"),
            home.appendingPathComponent(".antigravity-ide/extensions")
        ]
        for root in extRoots {
            if let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
                for e in entries where e.lastPathComponent.lowercased().hasPrefix("saoudrizwan.claude-dev") {
                    clinePaths.append(e.path)
                }
            }
        }
        for storageRoot in [
            userLib.appendingPathComponent("Application Support/Code/User/globalStorage/saoudrizwan.claude-dev"),
            userLib.appendingPathComponent("Application Support/Antigravity/User/globalStorage/saoudrizwan.claude-dev")
        ] where fm.fileExists(atPath: storageRoot.path) {
            clinePaths.append(storageRoot.path)
        }
        if !clinePaths.isEmpty {
            protectedNotes.append(ProtectedThirdPartyNote(
                id: "protected.thirdparty.cline",
                titleZH: "已自动保护第三方开源扩展 Cline（\(clinePaths.count) 处）",
                titleEN: "Protected Third-Party Extension Cline (\(clinePaths.count) items)",
                reasonZH: "saoudrizwan.claude-dev 实为第三方开源多模型插件 Cline（非 Anthropic 官方软件），MO 已主动隔离，避免按关键词误杀。",
                reasonEN: "saoudrizwan.claude-dev is the third-party open-source Cline extension (not Anthropic official). Auto-protected against keyword false positives.",
                samplePaths: Array(clinePaths.prefix(3))
            ))
        }

        let cherryDir = userLib.appendingPathComponent("Application Support/CherryStudio")
        if fm.fileExists(atPath: cherryDir.path) {
            let cherrySDK = cherryDir.appendingPathComponent("Toolchain/claude-agent-sdk")
            let cherrySkill = cherryDir.appendingPathComponent("Data/Skills/code-mate-claude-code")
            let cherryHits = [cherrySDK, cherrySkill].filter { fm.fileExists(atPath: $0.path) }.map(\.path)
            if !cherryHits.isEmpty {
                protectedNotes.append(ProtectedThirdPartyNote(
                    id: "protected.thirdparty.cherrystudio",
                    titleZH: "已自动保护 CherryStudio 内置组件（\(cherryHits.count) 处）",
                    titleEN: "Protected CherryStudio Built-in Components (\(cherryHits.count) items)",
                    reasonZH: "属于已安装的第三方软件 CherryStudio 内部依赖目录，已自动排除以防破坏宿主应用完整性。",
                    reasonEN: "Internal dependencies owned by CherryStudio. Automatically excluded to preserve host app integrity.",
                    samplePaths: cherryHits
                ))
            }
        }
    }

    private static func allocatedSize(of url: URL, isDirectory: Bool) -> (Int64, Bool) {
        let keys: Set<URLResourceKey> = [
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey,
            .isSymbolicLinkKey
        ]
        if !isDirectory {
            let vals = try? url.resourceValues(forKeys: keys)
            return (Int64(vals?.totalFileAllocatedSize ?? vals?.fileAllocatedSize ?? vals?.fileSize ?? 0), false)
        }

        let fm = FileManager.default
        var hadPermissionError = false
        if (try? fm.contentsOfDirectory(atPath: url.path)) == nil {
            hadPermissionError = true
        }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, err in
                let ns = err as NSError
                if (ns.domain == NSCocoaErrorDomain && (ns.code == 257 || ns.code == 513))
                    || (ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EACCES) || ns.code == Int(EPERM))) {
                    hadPermissionError = true
                }
                return true
            }
        ) else {
            return (0, hadPermissionError)
        }

        var total: Int64 = 0
        while let fileURL = enumerator.nextObject() as? URL {
            guard let vals = try? fileURL.resourceValues(forKeys: keys),
                  vals.isSymbolicLink != true else { continue }
            total += Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
        }
        return (total, hadPermissionError)
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
