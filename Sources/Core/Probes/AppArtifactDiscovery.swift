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

// MARK: - Associated Application Artifact Models

public enum AppArtifactKind: String, Sendable, Equatable {
    case appBundle
    case container
    case groupContainer
    case appSupport
    case cache
    case preferences
    case logs
    case temp
    case launchItem
    case userDocuments
    case userMedia

    public func shortLabel(_ isChinese: Bool) -> String {
        switch self {
        case .appBundle:      return isChinese ? "本体" : "App"
        case .container:      return isChinese ? "容器" : "Container"
        case .groupContainer: return isChinese ? "组容器" : "Group"
        case .appSupport:     return isChinese ? "支持" : "Support"
        case .cache:          return isChinese ? "缓存" : "Cache"
        case .preferences:    return isChinese ? "配置" : "Prefs"
        case .logs:           return isChinese ? "日志" : "Logs"
        case .temp:           return isChinese ? "临时" : "Temp"
        case .launchItem:     return isChinese ? "启动项" : "Agent"
        case .userDocuments:  return isChinese ? "文档" : "Docs"
        case .userMedia:      return isChinese ? "媒体" : "Media"
        }
    }
}

public enum AppArtifactTier: String, Sendable, Equatable {
    case appBundle
    case systemDataAndCache
    case userContent
}

public struct AppAssociatedArtifact: Identifiable, Sendable, Equatable {
    public let id: String            // standardized file path
    public let url: URL
    public let name: String
    public let sizeBytes: Int64
    public let isSizePermissionLimited: Bool
    public let isDirectory: Bool
    public let isPackage: Bool
    public let kind: AppArtifactKind
    public let tier: AppArtifactTier
    public let ownerAppPath: String
    public let ownerAppName: String
    public let defaultSelected: Bool

    public func toDiskNode() -> DiskNode {
        let protected = (kind == .preferences && !isDirectory)
            ? false
            : DiskSpaceScanner.isPathSystemProtected(id)
        return DiskNode(
            id: id,
            name: name,
            url: url,
            sizeBytes: sizeBytes,
            itemCount: 1,
            isDirectory: isDirectory,
            isPackage: isPackage,
            modifiedAt: nil,
            category: kind == .appBundle ? .application : (kind == .cache || kind == .logs || kind == .temp ? .cache : .folder),
            isSystemProtected: protected,
            children: []
        )
    }
}

public struct AppArtifactGroup: Identifiable, Sendable, Equatable {
    public let id: String            // app bundle path
    public let appNode: DiskNode
    public let displayName: String
    public let bundleID: String?
    public let appBundleArtifact: AppAssociatedArtifact
    public let dataArtifacts: [AppAssociatedArtifact]
    public let userContentArtifacts: [AppAssociatedArtifact]
    public let skippedSharedContainers: [String]

    public var allArtifacts: [AppAssociatedArtifact] {
        [appBundleArtifact] + dataArtifacts + userContentArtifacts
    }

    public var totalBundleAndDataBytes: Int64 {
        appBundleArtifact.sizeBytes + dataArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }

    public var totalUserContentBytes: Int64 {
        userContentArtifacts.reduce(0) { $0 + $1.sizeBytes }
    }
}

public struct AppUninstallPlan: Identifiable, Sendable, Equatable {
    public let id = UUID()
    public let appGroups: [AppArtifactGroup]
    public let nonAppNodes: [DiskNode]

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

// MARK: - Deterministic Bundle Fingerprint & Zero-False-Positive Associated Scanner

public enum AppArtifactScanner {
    private struct BundleIdentity {
        let appURL: URL
        let standardizedPath: String
        let displayName: String
        let bundleID: String?
        let pluginBundleIDs: Set<String>
        let teamID: String?
        let applicationGroups: Set<String>
        let safeExactNames: Set<String>
    }

    private struct InstalledAppsGuard {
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
            let group = discoverArtifacts(for: appNode, guardIndex: guardIndex)
            groups.append(group)
        }

        return AppUninstallPlan(appGroups: groups, nonAppNodes: nonAppNodes)
    }

    /// Reads deterministic bundle metadata (Info.plist, embedded PlugIns, Security.framework code-signing entitlements & Team ID).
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

        // Inspect embedded PlugIns/*.appex identifiers (Share / Widget / QuickLook extensions)
        var pluginIDs = Set<String>()
        let pluginsDir = appURL.appendingPathComponent("Contents/PlugIns", isDirectory: true)
        if let pluginItems = try? fm.contentsOfDirectory(at: pluginsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for plugin in pluginItems {
                let pPlist = plugin.appendingPathComponent("Contents/Info.plist")
                if let pDict = NSDictionary(contentsOf: pPlist) as? [String: Any],
                   let pid = (pDict["CFBundleIdentifier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                    pluginIDs.insert(pid)
                }
            }
        }

        // Read code-signing Team ID and `com.apple.security.application-groups` via native Security.framework (no subprocess!)
        var teamID: String? = nil
        var appGroups = Set<String>()
        var staticCode: SecStaticCode?
        if SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode) == errSecSuccess, let code = staticCode {
            var infoCF: CFDictionary?
            let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
            if SecCodeCopySigningInformation(code, flags, &infoCF) == errSecSuccess,
               let info = infoCF as? [String: Any] {
                if let tid = (info[kSecCodeInfoTeamIdentifier as String] as? String)?.nilIfEmpty {
                    teamID = tid
                }
                if let entitlements = info[kSecCodeInfoEntitlementsDict as String] as? [String: Any] {
                    if let groups = entitlements["com.apple.security.application-groups"] as? [String] {
                        for g in groups where !g.isEmpty {
                            appGroups.insert(g)
                        }
                    }
                }
            }
        }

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
            teamID: teamID,
            applicationGroups: appGroups,
            safeExactNames: safeNames
        )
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

    /// Scans `/Applications` and `~/Applications` to protect any Group Containers or folders shared with other still-installed apps.
    private static func buildInstalledAppsGuard(excluding targetPaths: Set<String>) -> InstalledAppsGuard {
        let fm = FileManager.default
        let searchRoots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]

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
            otherBundleIDs: otherBundleIDs,
            otherGroupContainers: otherGroupContainers,
            otherSafeNames: otherSafeNames
        )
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

    private static func discoverArtifacts(for appNode: DiskNode, guardIndex: InstalledAppsGuard) -> AppArtifactGroup {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let userLib = home.appendingPathComponent("Library", isDirectory: true)
        let sysLib = URL(fileURLWithPath: "/Library", isDirectory: true)

        let identity = inspectBundleIdentity(at: appNode.url)
        let bidLower = identity.bundleID?.lowercased()
        let exactBundleIDsLower: Set<String> = {
            var s = Set(identity.pluginBundleIDs.map { $0.lowercased() })
            if let bidLower { s.insert(bidLower) }
            return s
        }()
        let safeNamesLower = Set(identity.safeExactNames.map { $0.lowercased() })
            .subtracting(guardIndex.otherSafeNames)

        var seenPaths = Set<String>([identity.standardizedPath])
        var dataArtifacts: [AppAssociatedArtifact] = []
        var userContentArtifacts: [AppAssociatedArtifact] = []
        var skippedSharedContainers: [String] = []

        func registerCandidate(
            url: URL,
            kind: AppArtifactKind,
            tier: AppArtifactTier
        ) {
            let stdURL = url.standardizedFileURL
            let stdPath = stdURL.path
            guard !seenPaths.contains(stdPath) else { return }
            guard fm.fileExists(atPath: stdPath) else { return }
            let prefsRoot = userLib.appendingPathComponent("Preferences").standardizedFileURL.path
            let isSpecificPrefFile = (kind == .preferences) && stdPath.hasPrefix(prefsRoot + "/") && stdPath.lowercased().hasSuffix(".plist")
            if !isSpecificPrefFile {
                guard !DiskSpaceScanner.isPathSystemProtected(stdPath) else { return }
            }
            guard !FileTrashManager.isSIPRestricted(path: stdPath) else { return }

            // Never include symlinks or descendants of already-selected folders
            if let vals = try? stdURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey]) {
                if vals.isSymbolicLink == true { return }
                let coveredByParent = seenPaths.contains { existing in
                    stdPath.hasPrefix(existing == "/" ? "/" : existing + "/")
                }
                if coveredByParent { return }

                seenPaths.insert(stdPath)
                let isDir = vals.isDirectory ?? false
                let isPkg = vals.isPackage ?? false
                let (bytes, permissionLimited) = allocatedSize(of: stdURL, isDirectory: isDir)
                let artifact = AppAssociatedArtifact(
                    id: stdPath,
                    url: stdURL,
                    name: stdURL.lastPathComponent,
                    sizeBytes: bytes,
                    isSizePermissionLimited: permissionLimited,
                    isDirectory: isDir,
                    isPackage: isPkg,
                    kind: kind,
                    tier: tier,
                    ownerAppPath: identity.standardizedPath,
                    ownerAppName: identity.displayName,
                    defaultSelected: tier != .userContent
                )
                if tier == .userContent {
                    userContentArtifacts.append(artifact)
                } else {
                    dataArtifacts.append(artifact)
                }
            }
        }

        /// Enumerates immediate entries of `directory` and matches deterministic `bundleID` (and optionally guarded exact names).
        func scanDirectory(
            _ directory: URL,
            kind: AppArtifactKind,
            tier: AppArtifactTier = .systemDataAndCache,
            allowBundleIDPrefixWithDot: Bool = true,
            allowPlistSuffix: Bool = false,
            allowSafeExactName: Bool = false,
            allowUserFolderSuffixes: Bool = false
        ) {
            guard let entries = try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { return }

            for entry in entries {
                let rawName = entry.lastPathComponent
                let lower = rawName.lowercased()

                // Strip known Apple file suffixes for clean ID comparison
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
                    return lower
                }()

                // Never touch an artifact clearly owned by another installed app
                if guardIndex.otherBundleIDs.contains(baseForID) {
                    continue
                }

                var matched = false

                // 1) Exact Bundle ID or PlugIn Bundle ID match
                if exactBundleIDsLower.contains(baseForID) {
                    matched = true
                }

                // 2) Child extension/helper boundary match: `<bundleID>.<subcomponent>` (strict dot boundary!)
                if !matched, allowBundleIDPrefixWithDot, let bidLower {
                    if baseForID.hasPrefix(bidLower + ".") {
                        matched = true
                    }
                }

                // 3) Guarded exact App Name match (for non-sandboxed Electron/Qt/cross-platform apps)
                if !matched, allowSafeExactName, !safeNamesLower.isEmpty {
                    if safeNamesLower.contains(lower) {
                        matched = true
                    } else if allowUserFolderSuffixes {
                        let suffixes = [" files", " backups", " projects", " library", " cache", "数据", "文件"]
                        for sfx in suffixes where lower.hasSuffix(sfx) {
                            let stem = String(lower.dropLast(sfx.count)).trimmingCharacters(in: .whitespaces)
                            if safeNamesLower.contains(stem) {
                                matched = true
                                break
                            }
                        }
                    }
                }

                if matched {
                    registerCandidate(url: entry, kind: kind, tier: tier)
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
            registerCandidate(url: groupRoot.appendingPathComponent(gid), kind: .groupContainer, tier: .systemDataAndCache)
            registerCandidate(url: scriptsRoot.appendingPathComponent(gid), kind: .launchItem, tier: .systemDataAndCache)
        }

        // 3. Application Support, Caches, HTTPStorages, WebKit, Preferences, SavedState, Logs, LaunchAgents
        scanDirectory(userLib.appendingPathComponent("Application Support", isDirectory: true), kind: .appSupport, allowSafeExactName: true)
        scanDirectory(userLib.appendingPathComponent("Caches", isDirectory: true), kind: .cache, allowSafeExactName: true)
        scanDirectory(userLib.appendingPathComponent("HTTPStorages", isDirectory: true), kind: .cache)
        scanDirectory(userLib.appendingPathComponent("WebKit", isDirectory: true), kind: .cache)
        scanDirectory(userLib.appendingPathComponent("Saved Application State", isDirectory: true), kind: .preferences)
        scanDirectory(userLib.appendingPathComponent("Cookies", isDirectory: true), kind: .preferences)
        scanDirectory(userLib.appendingPathComponent("Preferences", isDirectory: true), kind: .preferences, allowPlistSuffix: true)
        scanDirectory(userLib.appendingPathComponent("Preferences/ByHost", isDirectory: true), kind: .preferences, allowPlistSuffix: true)
        scanDirectory(userLib.appendingPathComponent("Logs", isDirectory: true), kind: .logs, allowSafeExactName: true)
        scanDirectory(userLib.appendingPathComponent("LaunchAgents", isDirectory: true), kind: .launchItem, allowPlistSuffix: true)

        // 4. System-wide /Library artifacts (strictly exact bundleID or guarded exact name)
        scanDirectory(sysLib.appendingPathComponent("Application Support", isDirectory: true), kind: .appSupport, allowSafeExactName: true)
        scanDirectory(sysLib.appendingPathComponent("Caches", isDirectory: true), kind: .cache)
        scanDirectory(sysLib.appendingPathComponent("Preferences", isDirectory: true), kind: .preferences, allowPlistSuffix: true)
        scanDirectory(sysLib.appendingPathComponent("LaunchAgents", isDirectory: true), kind: .launchItem, allowPlistSuffix: true)
        scanDirectory(sysLib.appendingPathComponent("LaunchDaemons", isDirectory: true), kind: .launchItem, allowPlistSuffix: true)

        // 5. macOS per-user Darwin Cache & Temp directories (/var/folders/.../C & T)
        if let darwinCache = darwinUserDirectory(_CS_DARWIN_USER_CACHE_DIR) {
            scanDirectory(darwinCache, kind: .temp, allowBundleIDPrefixWithDot: true)
        }
        if let darwinTemp = darwinUserDirectory(_CS_DARWIN_USER_TEMP_DIR) {
            scanDirectory(darwinTemp, kind: .temp, allowBundleIDPrefixWithDot: true)
        }

        // 6. User Documents & Media directories (STRICTLY opt-in, default UNCHECKED to prevent losing personal projects!)
        scanDirectory(
            home.appendingPathComponent("Documents", isDirectory: true),
            kind: .userDocuments,
            tier: .userContent,
            allowBundleIDPrefixWithDot: false,
            allowSafeExactName: true,
            allowUserFolderSuffixes: true
        )
        scanDirectory(
            home.appendingPathComponent("Movies", isDirectory: true),
            kind: .userMedia,
            tier: .userContent,
            allowBundleIDPrefixWithDot: false,
            allowSafeExactName: true,
            allowUserFolderSuffixes: true
        )
        scanDirectory(
            home.appendingPathComponent("Music", isDirectory: true),
            kind: .userMedia,
            tier: .userContent,
            allowBundleIDPrefixWithDot: false,
            allowSafeExactName: true,
            allowUserFolderSuffixes: true
        )
        scanDirectory(
            home.appendingPathComponent("Pictures", isDirectory: true),
            kind: .userMedia,
            tier: .userContent,
            allowBundleIDPrefixWithDot: false,
            allowSafeExactName: true,
            allowUserFolderSuffixes: true
        )

        dataArtifacts.sort { $0.sizeBytes > $1.sizeBytes }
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
            defaultSelected: true
        )

        return AppArtifactGroup(
            id: identity.standardizedPath,
            appNode: appNode,
            displayName: identity.displayName,
            bundleID: identity.bundleID,
            appBundleArtifact: appBundleArtifact,
            dataArtifacts: dataArtifacts,
            userContentArtifacts: userContentArtifacts,
            skippedSharedContainers: skippedSharedContainers.sorted()
        )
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
