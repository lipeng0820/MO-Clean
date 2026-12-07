import Foundation
import SwiftUI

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

    public var isDrillable: Bool {
        isDirectory && !isPackage && !children.isEmpty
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
        FileManager.default.fileExists(atPath: trashedPath)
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
                                children: []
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
            children: newChildren
        )
    }
}

// MARK: - Safe macOS System Trash & Restore-to-Original-Path Manager

public struct TrashBatchResult: Sendable {
    public let trashedRecords: [TrashedFileRecord]
    public let failures: [(path: String, reason: String)]
}

public enum FileTrashManager {
    /// Moves selected items genuinely into macOS System Trash (`~/.Trash`) via `FileManager.trashItem`,
    /// recording exact `resultingItemURL` so MO can restore each item back to its original path anytime.
    public static func moveToSystemTrash(nodes: [DiskNode]) -> TrashBatchResult {
        let fm = FileManager.default
        var records: [TrashedFileRecord] = []
        var failures: [(String, String)] = []

        for node in nodes {
            if node.isSystemProtected {
                failures.append((node.id, "受 macOS 系统安全保护，已阻止直接移入回收站"))
                continue
            }
            var resultingURL: NSURL?
            do {
                try fm.trashItem(at: node.url, resultingItemURL: &resultingURL)
                let finalTrashPath = (resultingURL as URL?)?.path
                    ?? fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash/\(node.name)").path
                records.append(TrashedFileRecord(
                    originalPath: node.id,
                    trashedPath: finalTrashPath,
                    fileName: node.name,
                    sizeBytes: node.sizeBytes,
                    isDirectory: node.isDirectory
                ))
            } catch {
                failures.append((node.id, error.localizedDescription))
            }
        }

        return TrashBatchResult(trashedRecords: records, failures: failures)
    }

    /// Restores a previously trashed item from macOS System Trash directly back to its original path.
    /// If a newer file now occupies the original path, restores cleanly alongside with a ` (Restored)` suffix.
    public static func restoreToOriginalPath(_ record: TrashedFileRecord) -> Result<String, Error> {
        let fm = FileManager.default
        let sourceURL = URL(fileURLWithPath: record.trashedPath)
        guard fm.fileExists(atPath: sourceURL.path) else {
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

            if fm.fileExists(atPath: destinationURL.path) {
                let stem = destinationURL.deletingPathExtension().lastPathComponent
                let ext = destinationURL.pathExtension
                var idx = 1
                while fm.fileExists(atPath: destinationURL.path) {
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
            return .failure(error)
        }
    }
}
