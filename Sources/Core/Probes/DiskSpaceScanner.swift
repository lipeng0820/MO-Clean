import Foundation
import SwiftUI
import AppKit
import Darwin

// MARK: - File Space Visualization Models

public enum FileCategory: String, CaseIterable, Codable, Sendable {
    case folder
    case video
    case archive
    case application
    case image
    case audio
    case developer
    case document
    case cache
    case other

    public func label(_ isChinese: Bool) -> String {
        switch self {
        case .folder:      return isChinese ? "文件夹" : "Folder"
        case .video:       return isChinese ? "视频媒体" : "Video"
        case .archive:     return isChinese ? "压缩包 / 镜像" : "Archives / DMG"
        case .application: return isChinese ? "应用程序" : "Apps"
        case .image:       return isChinese ? "图像设计" : "Images"
        case .audio:       return isChinese ? "音频" : "Audio"
        case .developer:   return isChinese ? "开发构建" : "Developer"
        case .document:    return isChinese ? "文档数据" : "Documents"
        case .cache:       return isChinese ? "缓存 / 日志" : "Caches / Logs"
        case .other:       return isChinese ? "其他文件" : "Other"
        }
    }

    public var color: Color {
        switch self {
        case .folder:      return Color(red: 0.22, green: 0.62, blue: 0.96)
        case .video:       return Color(red: 0.58, green: 0.42, blue: 0.96)
        case .archive:     return Color(red: 0.95, green: 0.62, blue: 0.16)
        case .application: return Color(red: 0.14, green: 0.74, blue: 0.56)
        case .image:       return Color(red: 0.94, green: 0.40, blue: 0.58)
        case .audio:       return Color(red: 0.20, green: 0.76, blue: 0.86)
        case .developer:   return Color(red: 0.36, green: 0.52, blue: 0.96)
        case .document:    return Color(red: 0.30, green: 0.72, blue: 0.44)
        case .cache:       return Color(red: 0.92, green: 0.42, blue: 0.36)
        case .other:       return Color(red: 0.56, green: 0.62, blue: 0.70)
        }
    }

    public static func classify(url: URL, isDirectory: Bool, isPackage: Bool) -> FileCategory {
        let ext = url.pathExtension.lowercased()
        let name = url.lastPathComponent.lowercased()
        let pathLower = url.path.lowercased()

        if isPackage {
            if ext == "app" || ext == "prefpane" || ext == "qlgenerator" { return .application }
            if ext == "photoslibrary" || ext == "fcpbundle" { return .video }
            if ext == "xcodeproj" || ext == "xcworkspace" || ext == "playground" { return .developer }
            return .application
        }
        if isDirectory {
            if name.contains("cache") || name == "logs" || name == "deriveddata" || name == "node_modules" {
                return .cache
            }
            return .folder
        }

        switch ext {
        case "mp4", "mov", "mkv", "avi", "m4v", "webm", "flv", "wmv", "prores", "mts", "m2ts":
            return .video
        case "zip", "tar", "gz", "tgz", "rar", "7z", "bz2", "xz", "dmg", "iso", "pkg", "ipsw", "xip":
            return .archive
        case "app":
            return .application
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "psd", "ai", "svg", "raw", "dng", "cr3", "fig", "sketch":
            return .image
        case "mp3", "wav", "flac", "aac", "m4a", "ogg", "aiff":
            return .audio
        case "swift", "py", "js", "ts", "tsx", "go", "rs", "cpp", "c", "h", "java", "kt", "json", "yaml", "yml", "o", "a", "dylib", "pcm", "dSYM", "wasm", "gguf", "safetensors", "bin":
            return .developer
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "md", "txt", "csv", "epub", "sqlite", "db":
            return .document
        case "log", "tmp", "cache", "bak":
            return .cache
        default:
            if pathLower.contains("/caches/") || pathLower.contains("/logs/") {
                return .cache
            }
            return .other
        }
    }
}

public struct DiskNode: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let url: URL
    public let sizeBytes: Int64
    public let itemCount: Int
    public let isDirectory: Bool
    public let isPackage: Bool
    public let modifiedAt: Date?
    public let category: FileCategory
    public let isSystemProtected: Bool
    public let children: [DiskNode]
    public let appUsage: AppUsageMetadata?

    public init(
        id: String,
        name: String,
        url: URL,
        sizeBytes: Int64,
        itemCount: Int,
        isDirectory: Bool,
        isPackage: Bool,
        modifiedAt: Date?,
        category: FileCategory,
        isSystemProtected: Bool,
        children: [DiskNode],
        appUsage: AppUsageMetadata? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.itemCount = itemCount
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.modifiedAt = modifiedAt
        self.category = category
        self.isSystemProtected = isSystemProtected
        self.children = children
        self.appUsage = appUsage
    }

    public var isDrillable: Bool {
        isDirectory && !isPackage && !children.isEmpty
    }

    public var isApplicationBundle: Bool {
        isPackage && url.pathExtension.lowercased() == "app"
    }

    public var displayTitle: String {
        if isApplicationBundle, let localized = appUsage?.localizedName, !localized.isEmpty {
            return localized
        }
        return name
    }

    public static func == (lhs: DiskNode, rhs: DiskNode) -> Bool {
        lhs.id == rhs.id && lhs.sizeBytes == rhs.sizeBytes && lhs.itemCount == rhs.itemCount
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

public enum DiskScanPreset: String, CaseIterable, Identifiable, Sendable {
    case home
    case downloads
    case documents
    case userLibrary
    case applications
    case wholeDisk

    public var id: String { rawValue }

    public func title(_ isChinese: Bool) -> String {
        switch self {
        case .home:         return isChinese ? "用户主目录 (~)" : "Home (~)"
        case .downloads:    return isChinese ? "下载" : "Downloads"
        case .documents:    return isChinese ? "文稿" : "Documents"
        case .userLibrary:  return isChinese ? "资源库 (~/Library)" : "Library"
        case .applications: return isChinese ? "应用程序" : "Applications"
        case .wholeDisk:    return isChinese ? "整盘 (/)" : "Macintosh HD (/)"
        }
    }

    public var icon: String {
        switch self {
        case .home:         return "house.fill"
        case .downloads:    return "arrow.down.circle.fill"
        case .documents:    return "doc.text.fill"
        case .userLibrary:  return "books.vertical.fill"
        case .applications: return "square.grid.2x2.fill"
        case .wholeDisk:    return "internaldrive.fill"
        }
    }

    public var url: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .home:         return home
        case .downloads:    return home.appendingPathComponent("Downloads")
        case .documents:    return home.appendingPathComponent("Documents")
        case .userLibrary:  return home.appendingPathComponent("Library")
        case .applications: return URL(fileURLWithPath: "/Applications")
        case .wholeDisk:    return URL(fileURLWithPath: "/")
        }
    }
}

public struct DiskScanProgress: Sendable {
    public let scannedItems: Int
    public let accumulatedBytes: Int64
    public let currentPath: String
}

public struct TrashedFileRecord: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let originalPath: String
    public let trashedPath: String
    public let fileName: String
    public let sizeBytes: Int64
    public let isDirectory: Bool
    public let trashedAt: Date

    public init(
        id: UUID = UUID(),
        originalPath: String,
        trashedPath: String,
        fileName: String,
        sizeBytes: Int64,
        isDirectory: Bool,
        trashedAt: Date = Date()
    ) {
        self.id = id
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.fileName = fileName
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.trashedAt = trashedAt
    }

    public var stillInTrash: Bool {
        FileTrashManager.pathExistsIncludingSymlink(trashedPath)
    }

    public var originalParentPath: String {
        URL(fileURLWithPath: originalPath).deletingLastPathComponent().path
    }
}

// MARK: - Thread-Safe Pause / Resume / Instant Cancel Controller

/// Thread-safe scan lifecycle token backed by `NSCondition`.
/// - `pause()` suspends the background worker thread via `NSCondition.wait()` (0% CPU, 0 disk I/O).
/// - `resume()` wakes the suspended worker right where it left off.
/// - `cancel()` sets cancellation and broadcasts immediately so both running and paused scans exit within <1ms.
public final class DiskScanControlToken: @unchecked Sendable {
    private let condition = NSCondition()
    private var paused: Bool = false
    private var cancelled: Bool = false

    public init() {}

    public var isCancelled: Bool {
        condition.lock()
        defer { condition.unlock() }
        return cancelled
    }

    public var isPaused: Bool {
        condition.lock()
        defer { condition.unlock() }
        return paused
    }

    public func pause() {
        condition.lock()
        if !cancelled {
            paused = true
        }
        condition.unlock()
    }

    public func resume() {
        condition.lock()
        paused = false
        condition.broadcast()
        condition.unlock()
    }

    public func cancel() {
        condition.lock()
        cancelled = true
        paused = false
        condition.broadcast()
        condition.unlock()
    }

    /// Blocks the background worker thread cleanly while paused; returns `true` if cancelled.
    public func waitIfPausedOrCancelled() -> Bool {
        condition.lock()
        while paused && !cancelled {
            condition.wait()
        }
        let isNowCancelled = cancelled
        condition.unlock()
        return isNowCancelled
    }
}

// MARK: - Freeze-Proof Async Hierarchical Disk Scanner

public enum DiskSpaceScanner {
    private static let resourceKeys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isPackageKey,
        .isSymbolicLinkKey,
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .volumeIdentifierKey
    ]

    /// Virtual/synthetic macOS paths skipped when scanning `/` to prevent APFS double counting or kernel hangs.
    private static let excludedRootPrefixes: Set<String> = [
        "/dev",
        "/Volumes",
        "/System/Volumes",
        "/private/var/vm",
        "/cores",
        "/.Spotlight-V100",
        "/.fseventsd",
        "/.Trashes"
    ]

    private static let protectedPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/Library/Apple",
        "/private/etc",
        "/private/var/db"
    ]

    public static func isPathSystemProtected(_ path: String) -> Bool {
        for prefix in protectedPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") { return true }
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let sensitiveHome = [
            "\(home)/Library/Keychains",
            "\(home)/Library/Accounts",
            "\(home)/Library/Mail",
            "\(home)/Library/Messages",
            "\(home)/Library/Preferences"
        ]
        for s in sensitiveHome {
            if path == s || path.hasPrefix(s + "/") { return true }
        }
        return false
    }

    /// Scans `rootURL` asynchronously off the main thread with real-time Pause/Resume (`NSCondition`)
    /// and instant Cancellation propagated via `withTaskCancellationHandler` (never leaks detached tasks).
    public static func scan(
        rootURL: URL,
        control: DiskScanControlToken = DiskScanControlToken(),
        onProgress: @escaping @Sendable (DiskScanProgress) -> Void
    ) async -> DiskNode? {
        let standardized = rootURL.standardizedFileURL
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    if control.waitIfPausedOrCancelled() {
                        continuation.resume(returning: nil)
                        return
                    }

                    let fm = FileManager.default
                    guard fm.fileExists(atPath: standardized.path) else {
                        continuation.resume(returning: nil)
                        return
                    }

                    let rootValues = try? standardized.resourceValues(forKeys: [.volumeIdentifierKey])
                    let rootVolumeID = rootValues?.volumeIdentifier as? NSObject
                    let isWholeDisk = standardized.path == "/"

                    var scannedCount = 0
                    var totalBytes: Int64 = 0
                    var lastEmit = CFAbsoluteTimeGetCurrent()

                    func emitProgressIfNeeded(path: String) {
                        if control.isCancelled { return }
                        let now = CFAbsoluteTimeGetCurrent()
                        if now - lastEmit >= 0.12 {
                            lastEmit = now
                            onProgress(DiskScanProgress(
                                scannedItems: scannedCount,
                                accumulatedBytes: totalBytes,
                                currentPath: path
                            ))
                        }
                    }

                    func packageSizeAndCount(at pkgURL: URL) -> (Int64, Int)? {
                        var pkgBytes: Int64 = 0
                        var pkgItems = 1
                        guard let en = fm.enumerator(
                            at: pkgURL,
                            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey, .isSymbolicLinkKey],
                            options: [],
                            errorHandler: { _, _ in true }
                        ) else {
                            return (0, 1)
                        }
                        while let fileURL = en.nextObject() as? URL {
                            if control.waitIfPausedOrCancelled() { return nil }
                            guard let vals = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey, .isSymbolicLinkKey]),
                                  vals.isSymbolicLink != true else { continue }
                            let sz = Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
                            pkgBytes += sz
                            pkgItems += 1
                            emitProgressIfNeeded(path: fileURL.path)
                        }
                        return control.isCancelled ? nil : (pkgBytes, pkgItems)
                    }

                    func buildNode(at url: URL, depth: Int) -> DiskNode? {
                        if control.waitIfPausedOrCancelled() { return nil }

                        let path = url.path
                        if isWholeDisk && excludedRootPrefixes.contains(path) {
                            return nil
                        }
                        if url.lastPathComponent == ".Trash" || url.lastPathComponent == ".Trashes" {
                            return nil
                        }

                        guard let values = try? url.resourceValues(forKeys: resourceKeys) else {
                            return nil
                        }

                        // Never recurse through symlinks (prevents APFS loops & double-counting)
                        if values.isSymbolicLink == true {
                            return nil
                        }

                        // When scanning root `/`, keep strictly on the root APFS volume to avoid double-counting external mounts
                        if isWholeDisk, let rootVol = rootVolumeID,
                           let vol = values.volumeIdentifier as? NSObject,
                           !vol.isEqual(rootVol) {
                            return nil
                        }

                        let isDir = values.isDirectory ?? false
                        let isPkg = values.isPackage ?? false
                        let name = path == "/" ? "Macintosh HD" : url.lastPathComponent

                        if !isDir {
                            let sz = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
                            scannedCount += 1
                            totalBytes += sz
                            emitProgressIfNeeded(path: path)
                            return DiskNode(
                                id: path,
                                name: name,
                                url: url,
                                sizeBytes: sz,
                                itemCount: 1,
                                isDirectory: false,
                                isPackage: false,
                                modifiedAt: values.contentModificationDate,
                                category: FileCategory.classify(url: url, isDirectory: false, isPackage: false),
                                isSystemProtected: isPathSystemProtected(path),
                                children: []
                            )
                        }

                        // Treat macOS app / bundle packages as atomic selectable units
                        if isPkg && depth > 0 {
                            guard let (pkgBytes, pkgItems) = packageSizeAndCount(at: url) else {
                                return nil
                            }
                            scannedCount += pkgItems
                            totalBytes += pkgBytes
                            emitProgressIfNeeded(path: path)
                            let usage = (url.pathExtension.lowercased() == "app") ? AppMetadataReader.readUsage(at: url) : nil
                            return DiskNode(
                                id: path,
                                name: name,
                                url: url,
                                sizeBytes: pkgBytes,
                                itemCount: pkgItems,
                                isDirectory: true,
                                isPackage: true,
                                modifiedAt: values.contentModificationDate,
                                category: FileCategory.classify(url: url, isDirectory: true, isPackage: true),
                                isSystemProtected: isPathSystemProtected(path),
                                children: [],
                                appUsage: usage
                            )
                        }

                        // Regular directory: enumerate immediate children
                        guard let childURLs = try? fm.contentsOfDirectory(
                            at: url,
                            includingPropertiesForKeys: Array(resourceKeys),
                            options: []
                        ) else {
                            return DiskNode(
                                id: path,
                                name: name,
                                url: url,
                                sizeBytes: 0,
                                itemCount: 0,
                                isDirectory: true,
                                isPackage: false,
                                modifiedAt: values.contentModificationDate,
                                category: .folder,
                                isSystemProtected: isPathSystemProtected(path),
                                children: []
                            )
                        }

                        var children: [DiskNode] = []
                        children.reserveCapacity(childURLs.count)
                        var dirBytes: Int64 = 0
                        var dirItems = 0

                        for childURL in childURLs {
                            if control.waitIfPausedOrCancelled() { return nil }
                            if let childNode = buildNode(at: childURL, depth: depth + 1) {
                                dirBytes += childNode.sizeBytes
                                dirItems += max(1, childNode.itemCount)
                                children.append(childNode)
                            }
                        }

                        if control.isCancelled { return nil }

                        children.sort {
                            if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes > $1.sizeBytes }
                            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                        }

                        return DiskNode(
                            id: path,
                            name: name,
                            url: url,
                            sizeBytes: dirBytes,
                            itemCount: dirItems,
                            isDirectory: true,
                            isPackage: false,
                            modifiedAt: values.contentModificationDate,
                            category: FileCategory.classify(url: url, isDirectory: true, isPackage: false),
                            isSystemProtected: isPathSystemProtected(path),
                            children: children
                        )
                    }

                    let root = buildNode(at: standardized, depth: 0)
                    if !control.isCancelled {
                        onProgress(DiskScanProgress(
                            scannedItems: scannedCount,
                            accumulatedBytes: totalBytes,
                            currentPath: standardized.path
                        ))
                    }
                    continuation.resume(returning: control.isCancelled ? nil : root)
                }
            }
        } onCancel: {
            control.cancel()
        }
    }

    // MARK: - Tree Navigation & Instant Prune Helpers

    public static func findNode(in root: DiskNode, path: String) -> DiskNode? {
        if root.id == path { return root }
        guard path.hasPrefix(root.id == "/" ? "/" : root.id + "/") else { return nil }
        for child in root.children {
            if child.id == path { return child }
            if child.isDirectory, let found = findNode(in: child, path: path) {
                return found
            }
        }
        return nil
    }

    public static func breadcrumbNodes(from root: DiskNode, to targetPath: String) -> [DiskNode] {
        var trail: [DiskNode] = [root]
        var current = root
        while current.id != targetPath {
            guard let next = current.children.first(where: {
                $0.id == targetPath || targetPath.hasPrefix($0.id == "/" ? "/" : $0.id + "/")
            }) else {
                break
            }
            trail.append(next)
            current = next
        }
        return trail
    }

    /// Deduplicates nested selections: if both `/a/folder` and `/a/folder/file.mov` are selected,
    /// keeps only `/a/folder` so byte stats and Trash moves are exact and never double-counted.
    public static func deduplicateSelectedNodes(paths: Set<String>, in root: DiskNode) -> [DiskNode] {
        let sorted = paths.sorted { $0.count < $1.count }
        var effective: [String] = []
        for path in sorted {
            let coveredByAncestor = effective.contains { anc in
                let prefix = anc == "/" ? "/" : anc + "/"
                return path.hasPrefix(prefix)
            }
            if !coveredByAncestor {
                effective.append(path)
            }
        }
        return effective.compactMap { findNode(in: root, path: $0) }
    }

    /// Rebuilds the in-memory tree after removing trashed paths, recalculating all ancestor byte totals instantly.
    public static func pruneRemovedPaths(from node: DiskNode, removed: Set<String>) -> DiskNode? {
        if removed.contains(node.id) { return nil }
        if !node.isDirectory || node.isPackage { return node }

        var newChildren: [DiskNode] = []
        newChildren.reserveCapacity(node.children.count)
        var newBytes: Int64 = 0
        var newItems = 0

        for child in node.children {
            if let kept = pruneRemovedPaths(from: child, removed: removed) {
                newChildren.append(kept)
                newBytes += kept.sizeBytes
                newItems += max(1, kept.itemCount)
            }
        }

        newChildren.sort {
            if $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes > $1.sizeBytes }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }

        return DiskNode(
            id: node.id,
            name: node.name,
            url: node.url,
            sizeBytes: newBytes,
            itemCount: newItems,
            isDirectory: node.isDirectory,
            isPackage: node.isPackage,
            modifiedAt: node.modifiedAt,
            category: node.category,
            isSystemProtected: node.isSystemProtected,
            children: newChildren,
            appUsage: node.appUsage
        )
    }
}

// MARK: - Safe macOS System Trash & Restore-to-Original-Path Manager

public enum TrashFailureCategory: String, Sendable, Equatable {
    case systemProtected
    case appRunning
    case needsAppManagement
    case needsAdminPrivileges
    case userCancelled
    case other
}

public struct TrashFailureItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let node: DiskNode
    public let category: TrashFailureCategory
    public let message: String
    public let underlyingError: String
    public let runningAppPID: pid_t?
    public let finderAutomationDenied: Bool

    public init(
        node: DiskNode,
        category: TrashFailureCategory,
        message: String,
        underlyingError: String = "",
        runningAppPID: pid_t? = nil,
        finderAutomationDenied: Bool = false
    ) {
        self.id = node.id
        self.node = node
        self.category = category
        self.message = message
        self.underlyingError = underlyingError
        self.runningAppPID = runningAppPID
        self.finderAutomationDenied = finderAutomationDenied
    }
}

public struct TrashFailureBatch: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let succeededCount: Int
    public let succeededBytes: Int64
    public let failures: [TrashFailureItem]
}

public struct TrashBatchResult: Sendable {
    public let trashedRecords: [TrashedFileRecord]
    public let failures: [TrashFailureItem]
}

public struct RunningAppInfo: Sendable {
    public let pid: pid_t
    public let name: String
}

public enum FileTrashManager {
    private static let sfRestrictedFlag: UInt32 = 0x00080000 // SF_RESTRICTED (SIP)

    public static func pathExistsIncludingSymlink(_ path: String) -> Bool {
        var st = stat()
        return Darwin.lstat(path, &st) == 0
    }

    /// Gracefully unloads a user LaunchAgent plist via `launchctl bootout` before moving it to Trash.
    public static func bootoutUserLaunchAgentIfLoaded(plistPath: String) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let userAgentsPrefix = "\(home)/Library/LaunchAgents/"
        guard plistPath.hasPrefix(userAgentsPrefix), plistPath.lowercased().hasSuffix(".plist") else { return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = ["bootout", "gui/\(getuid())", plistPath]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
    }

    /// Detects active non-GUI CLI / VM helper processes by exact executable basename (strict match, zero false positives).
    public static func findRunningCLIProcesses(matchingNames: [String]) -> [RunningAppInfo] {
        let wanted = Set(matchingNames.map { $0.lowercased() }.filter { !$0.isEmpty })
        guard !wanted.isEmpty else { return [] }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/ps")
        proc.arguments = ["-axwwxo", "pid=,comm="]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard let out = String(data: data, encoding: .utf8) else { return [] }

        let selfPID = getpid()
        var matches: [RunningAppInfo] = []
        for rawLine in out.split(separator: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard let spaceIdx = trimmed.firstIndex(where: { $0.isWhitespace }) else { continue }
            guard let pid = pid_t(trimmed[..<spaceIdx]), pid != selfPID else { continue }
            let comm = String(trimmed[spaceIdx...]).trimmingCharacters(in: .whitespaces)
            let base = URL(fileURLWithPath: comm).lastPathComponent.lowercased()
            if wanted.contains(base) {
                matches.append(RunningAppInfo(pid: pid, name: URL(fileURLWithPath: comm).lastPathComponent))
            }
        }
        return matches
    }

    public static func isSIPRestricted(path: String) -> Bool {
        if path == "/System" || path.hasPrefix("/System/") { return true }
        var st = stat()
        if Darwin.lstat(path, &st) == 0 {
            if (st.st_flags & sfRestrictedFlag) != 0 {
                return true
            }
        }
        return false
    }

    private static func isRootOwned(path: String) -> Bool {
        var st = stat()
        guard Darwin.lstat(path, &st) == 0 else { return false }
        return st.st_uid == 0
    }

    private static func isAppBundle(_ node: DiskNode) -> Bool {
        node.url.pathExtension.lowercased() == "app"
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && (ns.code == NSFileWriteNoPermissionError || ns.code == NSFileReadNoPermissionError || ns.code == 513 || ns.code == 257) {
            return true
        }
        if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EACCES) || ns.code == Int(EPERM)) {
            return true
        }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isPermissionError(underlying)
        }
        let desc = ns.localizedDescription.lowercased()
        return desc.contains("permission") || desc.contains("not permitted") || desc.contains("权限") || desc.contains("不允许")
    }

    private static func shellSingleQuoted(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func appleScriptQuoted(_ s: String) -> String {
        let escaped = s
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func runOSAScript(script: String, args: [String] = []) -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        var fullArgs = ["-e", script]
        if !args.isEmpty {
            fullArgs.append("--")
            fullArgs.append(contentsOf: args)
        }
        proc.arguments = fullArgs

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            let outStr = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (proc.terminationStatus, outStr, errStr)
        } catch {
            return (-1, "", error.localizedDescription)
        }
    }

    private static func uniqueTrashDestination(for node: DiskNode, trashDir: URL, fm: FileManager) -> URL {
        let baseURL = trashDir.appendingPathComponent(node.name)
        if !pathExistsIncludingSymlink(baseURL.path) {
            return baseURL
        }
        let stem = baseURL.deletingPathExtension().lastPathComponent
        let ext = baseURL.pathExtension
        let formatter = DateFormatter()
        formatter.dateFormat = "HH.mm.ss"
        let stamp = formatter.string(from: Date())
        var candidate = trashDir.appendingPathComponent(ext.isEmpty ? "\(stem) \(stamp)" : "\(stem) \(stamp).\(ext)")
        var idx = 2
        while pathExistsIncludingSymlink(candidate.path) {
            let name = ext.isEmpty ? "\(stem) \(stamp) \(idx)" : "\(stem) \(stamp) \(idx).\(ext)"
            candidate = trashDir.appendingPathComponent(name)
            idx += 1
        }
        return candidate
    }

    private static func resolveTrashedPath(
        for node: DiskNode,
        trashDir: URL,
        newlyAddedNames: inout Set<String>,
        fm: FileManager
    ) -> String {
        // Exact filename appeared in ~/.Trash
        if newlyAddedNames.contains(node.name) {
            newlyAddedNames.remove(node.name)
            return trashDir.appendingPathComponent(node.name).path
        }
        // Finder collision-renamed entry (e.g. "App 23.45.12.app")
        let stem = node.url.deletingPathExtension().lastPathComponent
        let ext = node.url.pathExtension
        if let matched = newlyAddedNames.first(where: { candidate in
            let candURL = URL(fileURLWithPath: candidate)
            return candURL.pathExtension.caseInsensitiveCompare(ext) == .orderedSame
                && candURL.deletingPathExtension().lastPathComponent.hasPrefix(stem)
        }) {
            newlyAddedNames.remove(matched)
            return trashDir.appendingPathComponent(matched).path
        }
        let fallback = trashDir.appendingPathComponent(node.name).path
        if fm.fileExists(atPath: fallback) {
            return fallback
        }
        return fallback
    }

    /// Moves selected items genuinely into macOS System Trash (`~/.Trash`).
    /// 1) Pre-checks self-protection, macOS SIP, and currently running `.app` bundles.
    /// 2) Attempts fast zero-prompt `FileManager.trashItem`.
    /// 3) Automatically delegates permission-blocked items (e.g. `root`-owned App Store / `.pkg` apps or TCC-protected bundles)
    ///    to Finder in a single batched AppleEvent so macOS natively prompts Touch ID / Administrator password when needed.
    public static func moveToSystemTrash(
        nodes: [DiskNode],
        runningApps: [String: RunningAppInfo] = [:],
        selfBundlePath: String = "",
        allowFinderFallback: Bool = true
    ) -> TrashBatchResult {
        let fm = FileManager.default
        let trashDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        var records: [TrashedFileRecord] = []
        var failures: [TrashFailureItem] = []
        var permissionBlocked: [(node: DiskNode, error: Error)] = []

        for node in nodes {
            let stdPath = node.url.standardizedFileURL.path

            if !selfBundlePath.isEmpty && stdPath == selfBundlePath {
                failures.append(TrashFailureItem(
                    node: node,
                    category: .systemProtected,
                    message: "这是当前正在运行的 MO-Clean 应用本体，已阻止删除自身。"
                ))
                continue
            }

            if node.isSystemProtected || isSIPRestricted(path: stdPath) {
                failures.append(TrashFailureItem(
                    node: node,
                    category: .systemProtected,
                    message: "受 macOS 系统完整性保护（SIP / 系统关键路径）锁定，不允许移入回收站。"
                ))
                continue
            }

            if isAppBundle(node), let running = runningApps[stdPath] {
                failures.append(TrashFailureItem(
                    node: node,
                    category: .appRunning,
                    message: "「\(running.name)」当前正在运行，请先退出应用后再移入回收站。",
                    runningAppPID: running.pid
                ))
                continue
            }

            var resultingURL: NSURL?
            do {
                try fm.trashItem(at: node.url, resultingItemURL: &resultingURL)
                let finalTrashPath = (resultingURL as URL?)?.path
                    ?? trashDir.appendingPathComponent(node.name).path
                records.append(TrashedFileRecord(
                    originalPath: node.id,
                    trashedPath: finalTrashPath,
                    fileName: node.name,
                    sizeBytes: node.sizeBytes,
                    isDirectory: node.isDirectory
                ))
            } catch {
                if isPermissionError(error) {
                    permissionBlocked.append((node, error))
                } else {
                    failures.append(TrashFailureItem(
                        node: node,
                        category: .other,
                        message: "未能移入回收站：\(error.localizedDescription)",
                        underlyingError: error.localizedDescription
                    ))
                }
            }
        }

        // Batched Finder fallback: handles root-owned App Store / .pkg apps (pops native Touch ID / password)
        // and bypasses missing TCC App Management blocks cleanly via Apple's Finder.
        if !permissionBlocked.isEmpty && allowFinderFallback {
            let beforeNames = Set((try? fm.contentsOfDirectory(atPath: trashDir.path)) ?? [])
            let finderScript = """
            on run argv
                set aliasList to {}
                repeat with p in argv
                    set end of aliasList to (POSIX file (contents of p) as alias)
                end repeat
                tell application "Finder"
                    delete aliasList
                end tell
            end run
            """
            let paths = permissionBlocked.map { $0.node.url.standardizedFileURL.path }
            let res = runOSAScript(script: finderScript, args: paths)

            let afterNames = Set((try? fm.contentsOfDirectory(atPath: trashDir.path)) ?? [])
            var newlyAdded = afterNames.subtracting(beforeNames)

            let stderrLower = res.stderr.lowercased()
            let wasCancelled = res.stderr.contains("-128") || stderrLower.contains("user canceled") || stderrLower.contains("用户已取消")
            let automationDenied = res.stderr.contains("-1743") || stderrLower.contains("not authorized to send apple events") || stderrLower.contains("无权发送")

            for (node, originalErr) in permissionBlocked {
                if !pathExistsIncludingSymlink(node.url.path) {
                    let trashedPath = resolveTrashedPath(for: node, trashDir: trashDir, newlyAddedNames: &newlyAdded, fm: fm)
                    records.append(TrashedFileRecord(
                        originalPath: node.id,
                        trashedPath: trashedPath,
                        fileName: node.name,
                        sizeBytes: node.sizeBytes,
                        isDirectory: node.isDirectory
                    ))
                } else if wasCancelled {
                    failures.append(TrashFailureItem(
                        node: node,
                        category: .userCancelled,
                        message: "你已取消 macOS 系统授权弹窗，未移动此项目。",
                        underlyingError: res.stderr
                    ))
                } else if automationDenied {
                    let isApp = isAppBundle(node)
                    failures.append(TrashFailureItem(
                        node: node,
                        category: isApp ? .needsAppManagement : .needsAdminPrivileges,
                        message: isApp
                            ? "macOS 拦截了对该应用的移除：请在「系统设置 → 隐私与安全性」授予 MO「App 管理」或「自动化 → 访达」权限，或直接点击下方按钮使用管理员密码移入废纸篓。"
                            : "macOS 拦截了该项目的移除：未授予「自动化 → 访达」权限，可直接点击下方按钮使用管理员密码移入废纸篓。",
                        underlyingError: res.stderr.isEmpty ? originalErr.localizedDescription : res.stderr,
                        finderAutomationDenied: true
                    ))
                } else {
                    let rootOwned = isRootOwned(path: node.url.path)
                    let isApp = isAppBundle(node)
                    let cat: TrashFailureCategory = (isApp && !rootOwned) ? .needsAppManagement : .needsAdminPrivileges
                    let detail = res.stderr.isEmpty ? originalErr.localizedDescription : res.stderr
                    let msg: String
                    if rootOwned {
                        msg = "该应用由系统管理员（root）安装（常见于 App Store / .pkg 安装包），需要通过管理员权限移入废纸篓。"
                    } else if isApp {
                        msg = "需要 macOS「App 管理」权限或管理员授权才能移除此应用程序。"
                    } else {
                        msg = "当前账户权限不足，需要管理员授权才能移入废纸篓。"
                    }
                    failures.append(TrashFailureItem(
                        node: node,
                        category: cat,
                        message: msg,
                        underlyingError: detail
                    ))
                }
            }
        } else if !permissionBlocked.isEmpty {
            for (node, err) in permissionBlocked {
                let rootOwned = isRootOwned(path: node.url.path)
                let isApp = isAppBundle(node)
                failures.append(TrashFailureItem(
                    node: node,
                    category: (isApp && !rootOwned) ? .needsAppManagement : .needsAdminPrivileges,
                    message: rootOwned
                        ? "该应用属于 root 属主，需要管理员权限才能移入回收站。"
                        : "权限不足，请在系统设置开启「App 管理」或使用管理员权限移入回收站。",
                    underlyingError: err.localizedDescription
                ))
            }
        }

        return TrashBatchResult(trashedRecords: records, failures: failures)
    }

    /// Explicitly moves permission-blocked items into `~/.Trash` via macOS native Administrator Privileges
    /// dialog (`osascript` SecurityAgent Touch ID / password), preserving full restore capability.
    public static func moveToSystemTrashWithAdminPrivileges(nodes: [DiskNode]) -> TrashBatchResult {
        let fm = FileManager.default
        let trashDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        var records: [TrashedFileRecord] = []
        var failures: [TrashFailureItem] = []

        var movePlan: [(node: DiskNode, destination: URL)] = []
        for node in nodes {
            let stdPath = node.url.standardizedFileURL.path
            if node.isSystemProtected || isSIPRestricted(path: stdPath) {
                failures.append(TrashFailureItem(
                    node: node,
                    category: .systemProtected,
                    message: "受 macOS SIP 系统保护，管理员权限亦无法删除。"
                ))
                continue
            }
            guard pathExistsIncludingSymlink(stdPath) else { continue }
            let dst = uniqueTrashDestination(for: node, trashDir: trashDir, fm: fm)
            movePlan.append((node, dst))
        }

        guard !movePlan.isEmpty else {
            return TrashBatchResult(trashedRecords: records, failures: failures)
        }

        let shellCmds = movePlan.map { pair in
            "/bin/mv -n -- \(shellSingleQuoted(pair.node.url.standardizedFileURL.path)) \(shellSingleQuoted(pair.destination.path))"
        }.joined(separator: " && ")

        let adminScript = "do shell script \(appleScriptQuoted(shellCmds)) with administrator privileges"
        let res = runOSAScript(script: adminScript)
        let stderrLower = res.stderr.lowercased()
        let wasCancelled = res.stderr.contains("-128") || stderrLower.contains("user canceled") || stderrLower.contains("用户已取消")

        for pair in movePlan {
            if !pathExistsIncludingSymlink(pair.node.url.path) && pathExistsIncludingSymlink(pair.destination.path) {
                records.append(TrashedFileRecord(
                    originalPath: pair.node.id,
                    trashedPath: pair.destination.path,
                    fileName: pair.node.name,
                    sizeBytes: pair.node.sizeBytes,
                    isDirectory: pair.node.isDirectory
                ))
            } else if wasCancelled {
                failures.append(TrashFailureItem(
                    node: pair.node,
                    category: .userCancelled,
                    message: "你已取消管理员密码授权，未移动此项目。",
                    underlyingError: res.stderr
                ))
            } else {
                let isApp = isAppBundle(pair.node)
                let msg = (isApp && (stderrLower.contains("operation not permitted") || stderrLower.contains("不允许")))
                    ? "macOS「App 管理」安全策略拦截了该操作：请在「系统设置 → 隐私与安全性 → App 管理」中开启 MO 开关后重试，或点右侧按钮在访达中删除。"
                    : "管理员权限移入失败：\(res.stderr.isEmpty ? "操作未完成" : res.stderr)"
                failures.append(TrashFailureItem(
                    node: pair.node,
                    category: isApp ? .needsAppManagement : .needsAdminPrivileges,
                    message: msg,
                    underlyingError: res.stderr
                ))
            }
        }

        return TrashBatchResult(trashedRecords: records, failures: failures)
    }

    /// Restores a previously trashed item from macOS System Trash directly back to its original path.
    /// Automatically falls back to macOS Administrator Privileges when restoring `root`-owned apps into `/Applications`.
    public static func restoreToOriginalPath(_ record: TrashedFileRecord) -> Result<String, Error> {
        let fm = FileManager.default
        let sourceURL = URL(fileURLWithPath: record.trashedPath)
        guard pathExistsIncludingSymlink(sourceURL.path) else {
            return .failure(NSError(
                domain: "MO.FileTrashManager",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "文件已不在系统回收站中（可能已被手动清空）"]
            ))
        }

        var destinationURL = URL(fileURLWithPath: record.originalPath)
        let parentURL = destinationURL.deletingLastPathComponent()

        do {
            if !fm.fileExists(atPath: parentURL.path) {
                try fm.createDirectory(at: parentURL, withIntermediateDirectories: true)
            }

            if pathExistsIncludingSymlink(destinationURL.path) {
                let stem = destinationURL.deletingPathExtension().lastPathComponent
                let ext = destinationURL.pathExtension
                var idx = 1
                while pathExistsIncludingSymlink(destinationURL.path) {
                    let candidate = ext.isEmpty
                        ? "\(stem) (Restored \(idx))"
                        : "\(stem) (Restored \(idx)).\(ext)"
                    destinationURL = parentURL.appendingPathComponent(candidate)
                    idx += 1
                }
            }

            try fm.moveItem(at: sourceURL, to: destinationURL)
            return .success(destinationURL.path)
        } catch {
            if isPermissionError(error) {
                let cmd = "/bin/mkdir -p -- \(shellSingleQuoted(parentURL.path)) && /bin/mv -n -- \(shellSingleQuoted(sourceURL.path)) \(shellSingleQuoted(destinationURL.path))"
                let script = "do shell script \(appleScriptQuoted(cmd)) with administrator privileges"
                let res = runOSAScript(script: script)
                if res.exitCode == 0 && pathExistsIncludingSymlink(destinationURL.path) {
                    return .success(destinationURL.path)
                }
            }
            return .failure(error)
        }
    }
}
