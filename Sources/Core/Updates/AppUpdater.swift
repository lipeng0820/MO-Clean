import Foundation
import AppKit
import CryptoKit
import Darwin
import Observation

// MARK: - GitHub Release Models

public struct GitHubReleaseInfo: Sendable, Equatable {
    public let tagName: String
    public let version: String
    public let title: String
    public let releaseNotes: String
    public let htmlURL: URL
    public let publishedAt: Date?
    public let dmgAssetName: String
    public let dmgDownloadURL: URL
    public let dmgSizeBytes: Int64
    public let expectedSHA256: String?
}

public enum UpdateReminderTier: String, Equatable, Sendable {
    case none
    case tier1Highlight
    case tier2Bubble
}

public enum AppUpdatePhase: Equatable, Sendable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(GitHubReleaseInfo)
    case downloading(release: GitHubReleaseInfo, progress: Double, receivedBytes: Int64, totalBytes: Int64)
    case verifying(release: GitHubReleaseInfo, detail: String)
    case installing(release: GitHubReleaseInfo)
    case fallbackOpenedDMG(release: GitHubReleaseInfo, dmgPath: String)
    case failed(message: String, releasePageURL: URL)
}

// MARK: - Native Zero-Dependency GitHub Releases Hot-Updater (Option A)

/// Checks `https://api.github.com/repos/lipeng0820/MO-Clean/releases/latest`, downloads the notarized `.dmg`,
/// verifies SHA-256 & Apple `Developer ID Application (PQU5QBQ649)` signature inside the mounted volume,
/// and atomically hot-replaces the running `MO.app` with automatic relaunch (falling back gracefully to
/// opening the styled `.dmg` whenever the running app resides on a read-only or translocated path).
@MainActor
@Observable
public final class AppUpdater {
    public nonisolated static let repoOwner = "lipeng0820"
    public nonisolated static let repoName = "MO-Clean"
    public nonisolated static let expectedTeamID = "PQU5QBQ649"
    public nonisolated static let expectedBundleID = "com.mo.macvitals"

    public nonisolated static let releasesPageURL = URL(string: "https://github.com/lipeng0820/MO-Clean/releases")!
    private nonisolated static let latestAPIURL = URL(string: "https://api.github.com/repos/lipeng0820/MO-Clean/releases/latest")!
    private nonisolated static let releasesListAPIURL = URL(string: "https://api.github.com/repos/lipeng0820/MO-Clean/releases?per_page=15")!
    private nonisolated static let dismissedBubbleKey = "mo.updater.dismissedBubbleVersion"

    public var phase: AppUpdatePhase = .idle
    public var showUpdateSheet: Bool = false
    public var isTerminatingForUpdate: Bool = false
    public var availableRelease: GitHubReleaseInfo? = nil
    public var versionsBehindCount: Int = 0
    public var dismissedBubbleVersion: String = ""
    public var isMockOverrideActive: Bool = false

    public var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.2.1"
    }

    public var hasAvailableUpdate: Bool {
        availableRelease != nil && versionsBehindCount > 0
    }

    /// Two-tier restrained reminder state:
    /// - `.none`: up-to-date
    /// - `.tier1Highlight`: 1 version behind (or user already dismissed Tier 2 bubble for this latest version)
    /// - `.tier2Bubble`: >= 2 published releases behind and not yet dismissed for this latest version
    public var reminderTier: UpdateReminderTier {
        guard let rel = availableRelease, versionsBehindCount > 0 else { return .none }
        if versionsBehindCount >= 2 && dismissedBubbleVersion != rel.version {
            return .tier2Bubble
        }
        return .tier1Highlight
    }

    private var activeTask: Task<Void, Never>?
    private var downloadController: ActiveDownloadController?
    private var lastAutoCheckAt: Date? = nil

    public init() {
        self.dismissedBubbleVersion = UserDefaults.standard.string(forKey: Self.dismissedBubbleKey) ?? ""
    }

    /// Runs on EVERY app launch (short 1.5s delay so cold-start UI renders with 0ms jank).
    public func scheduleSilentStartupCheck() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, !self.isMockOverrideActive else { return }
            if let last = self.lastAutoCheckAt, Date().timeIntervalSince(last) < 60 { return }
            await self.checkForUpdates(userInitiated: false)
        }
    }

    public func dismissTier2Bubble() {
        guard let ver = availableRelease?.version else { return }
        dismissedBubbleVersion = ver
        if !isMockOverrideActive {
            UserDefaults.standard.set(ver, forKey: Self.dismissedBubbleKey)
        }
    }

    public func resetDismissedBubbleMemory() {
        dismissedBubbleVersion = ""
        if !isMockOverrideActive {
            UserDefaults.standard.removeObject(forKey: Self.dismissedBubbleKey)
        }
    }

    public func openUpdateSheetForAvailableOrCheck() {
        if let rel = availableRelease {
            if case .idle = phase {
                phase = .available(rel)
            }
            if reminderTier == .tier2Bubble {
                dismissTier2Bubble()
            }
            showUpdateSheet = true
        } else {
            Task { await checkForUpdates(userInitiated: true) }
        }
    }

    public func checkForUpdates(userInitiated: Bool) async {
        if case .downloading = phase { return }
        if case .verifying = phase { return }
        if case .installing = phase { return }

        if userInitiated {
            isMockOverrideActive = false
            showUpdateSheet = true
        } else if isMockOverrideActive {
            return
        }
        phase = .checking

        let l10n = LocalizationManager.shared
        do {
            let (latest, behind) = try await fetchReleaseStatus()
            lastAutoCheckAt = Date()
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "mo.updater.lastAutoCheck")

            if let release = latest, behind > 0 {
                availableRelease = release
                versionsBehindCount = behind
                phase = .available(release)
            } else {
                availableRelease = nil
                versionsBehindCount = 0
                phase = .upToDate(checkedAt: Date())
            }
        } catch {
            if userInitiated {
                phase = .failed(
                    message: l10n.t(
                        "检查更新失败：\(error.localizedDescription)",
                        "Update check failed: \(error.localizedDescription)"
                    ),
                    releasePageURL: Self.releasesPageURL
                )
            } else {
                phase = .idle
            }
        }
    }

    // MARK: - Local Test Mode Mock Controls

    public func applyMockUpdateState(
        versionsBehind: Int,
        latestVersion: String? = nil,
        phaseKind: String? = nil,
        resetDismissed: Bool = true,
        openSheet: Bool = false
    ) {
        cancelActiveUpdate()
        isMockOverrideActive = true
        if resetDismissed {
            dismissedBubbleVersion = ""
        }
        guard versionsBehind > 0 else {
            availableRelease = nil
            versionsBehindCount = 0
            phase = .upToDate(checkedAt: Date())
            showUpdateSheet = openSheet
            return
        }

        let targetVer = latestVersion ?? (versionsBehind == 1 ? "1.2.2" : (versionsBehind == 2 ? "1.2.3" : "1.3.0"))
        let mockRelease = GitHubReleaseInfo(
            tagName: "v\(targetVer)",
            version: targetVer,
            title: "MO-Clean v\(targetVer)（测试模拟版本）",
            releaseNotes: """
            ### ✨ 测试模式模拟更新日志 (v\(targetVer))
            - 新增：每次启动自动检测更新 + 两级克制提醒（左下角液态微光高亮胶囊 & 落后 ≥2 版本非模态液态玻璃气泡）。
            - 新增：通过 Google 官方 ACP 协议一键合规接入本机 Antigravity（Gemini 4 Neon · Extra High）。
            - 当前模拟落后版本数：\(versionsBehind) 个正式版本（当前本地 v\(currentVersion) → 目标 v\(targetVer)）。
            """,
            htmlURL: Self.releasesPageURL,
            publishedAt: Date(),
            dmgAssetName: "MO-Clean-\(targetVer)-arm64.dmg",
            dmgDownloadURL: Self.releasesPageURL,
            dmgSizeBytes: 21_400_000,
            expectedSHA256: "mock00000000000000000000000000000000000000000000000000000000mock"
        )
        availableRelease = mockRelease
        versionsBehindCount = versionsBehind

        switch phaseKind {
        case "downloading":
            phase = .downloading(release: mockRelease, progress: 0.42, receivedBytes: 8_988_000, totalBytes: 21_400_000)
            showUpdateSheet = true
        case "verifying":
            phase = .verifying(release: mockRelease, detail: "正在校验 Apple Developer ID 签名与 SHA-256 完整性…")
            showUpdateSheet = true
        case "failed":
            phase = .failed(message: "GitHub API 频率受限 (HTTP 403，测试模拟错误态)。", releasePageURL: Self.releasesPageURL)
            showUpdateSheet = true
        default:
            phase = .available(mockRelease)
            showUpdateSheet = openSheet
        }
    }

    public func clearMockUpdateState() {
        isMockOverrideActive = false
        dismissedBubbleVersion = UserDefaults.standard.string(forKey: Self.dismissedBubbleKey) ?? ""
        availableRelease = nil
        versionsBehindCount = 0
        phase = .idle
        showUpdateSheet = false
    }

    public func startHotUpdate(for release: GitHubReleaseInfo) {
        cancelActiveUpdate()
        let l10n = LocalizationManager.shared
        phase = .downloading(release: release, progress: 0, receivedBytes: 0, totalBytes: release.dmgSizeBytes)

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                // 1. Download DMG with live progress
                let tempDir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("MO-Clean-Update-\(release.version)-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                let localDMG = tempDir.appendingPathComponent(release.dmgAssetName)

                let controller = ActiveDownloadController()
                self.downloadController = controller
                try await controller.download(from: release.dmgDownloadURL, to: localDMG) { [weak self] received, expected in
                    Task { @MainActor in
                        guard let self else { return }
                        let total = expected > 0 ? expected : max(release.dmgSizeBytes, received)
                        let pct = total > 0 ? min(1.0, Double(received) / Double(total)) : 0
                        self.phase = .downloading(release: release, progress: pct, receivedBytes: received, totalBytes: total)
                    }
                }
                self.downloadController = nil
                try Task.checkCancellation()

                // 2. Verify SHA-256 digest if GitHub API supplied one
                if let expectedHex = release.expectedSHA256, !expectedHex.isEmpty {
                    self.phase = .verifying(
                        release: release,
                        detail: l10n.t("正在校验安装包 SHA-256 完整性…", "Verifying DMG SHA-256 checksum…")
                    )
                    let actualHex = try await Self.computeSHA256OffMain(fileURL: localDMG)
                    guard actualHex.lowercased() == expectedHex.lowercased() else {
                        try? FileManager.default.removeItem(at: tempDir)
                        throw UpdaterError.checksumMismatch
                    }
                }
                try Task.checkCancellation()

                // 3. Silently mount DMG read-only, verify MO.app Apple Developer ID signature & Team ID
                self.phase = .verifying(
                    release: release,
                    detail: l10n.t("正在校验 Apple Developer ID 签名与公证状态…", "Verifying Apple Developer ID signature…")
                )

                let mountResult = try await Self.mountDMGSilently(dmgURL: localDMG)
                let mountedAppURL = mountResult.mountPoint.appendingPathComponent("MO.app")

                do {
                    try await Self.verifySignedBundle(at: mountedAppURL)
                } catch {
                    Self.detachVolume(device: mountResult.device)
                    try? FileManager.default.removeItem(at: tempDir)
                    throw error
                }
                try Task.checkCancellation()

                // 4. Decide Hot-Replace vs Graceful Styled-DMG Fallback
                let currentAppURL = Bundle.main.bundleURL.standardizedFileURL
                if Self.canHotReplaceInPlace(currentAppURL: currentAppURL) {
                    self.phase = .installing(release: release)
                    let stagedAppURL = tempDir.appendingPathComponent("MO.app")
                    let copied = await Self.copyAppWithDitto(from: mountedAppURL, to: stagedAppURL)
                    Self.detachVolume(device: mountResult.device)
                    guard copied else {
                        throw UpdaterError.stageCopyFailed
                    }

                    // Flush defaults and tear down any managed child runtimes before swapping
                    UserDefaults.standard.synchronize()
                    await AntigravityACPClient.shared.shutdown()

                    // Launch detached atomic swap & relaunch helper
                    try Self.launchSwapAndRelaunchHelper(
                        oldPID: ProcessInfo.processInfo.processIdentifier,
                        stagedApp: stagedAppURL,
                        targetApp: currentAppURL,
                        cleanupDir: tempDir
                    )

                    // CRITICAL (v1.2.1 fix): Unlock & dismiss modal update sheet BEFORE calling NSApp.terminate(nil).
                    // In macOS AppKit/SwiftUI, an attached sheet with `.interactiveDismissDisabled(true)` vetoes
                    // `NSApp.terminate(nil)`, leaving the old MO.app alive alongside the newly launched version.
                    self.isTerminatingForUpdate = true
                    self.showUpdateSheet = false
                    for window in NSApp.windows {
                        for sheet in window.sheets {
                            window.endSheet(sheet)
                            sheet.orderOut(nil)
                        }
                    }

                    try? await Task.sleep(nanoseconds: 180_000_000)

                    // Arm deterministic fail-safes in case AppKit still defers termination
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                        Darwin.exit(0)
                    }
                    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) {
                        Darwin._exit(0)
                    }

                    NSApp.terminate(nil)
                } else {
                    // Running from read-only volume / App Translocation / unwritable folder -> open verified DMG cleanly
                    Self.detachVolume(device: mountResult.device)
                    let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    let destDMG = downloadsDir.appendingPathComponent(release.dmgAssetName)
                    try? FileManager.default.removeItem(at: destDMG)
                    try FileManager.default.moveItem(at: localDMG, to: destDMG)
                    try? FileManager.default.removeItem(at: tempDir)
                    NSWorkspace.shared.open(destDMG)
                    self.phase = .fallbackOpenedDMG(release: release, dmgPath: destDMG.path)
                }
            } catch is CancellationError {
                self.downloadController = nil
                self.phase = .available(release)
            } catch {
                self.downloadController = nil
                self.phase = .failed(
                    message: error.localizedDescription,
                    releasePageURL: release.htmlURL
                )
            }
        }
    }

    public func cancelActiveUpdate() {
        downloadController?.cancel()
        downloadController = nil
        activeTask?.cancel()
        activeTask = nil
        if let rel = availableRelease {
            phase = .available(rel)
        } else {
            phase = .idle
        }
    }

    public func openReleasesInBrowser() {
        let target = availableRelease?.htmlURL ?? Self.releasesPageURL
        NSWorkspace.shared.open(target)
    }

    // MARK: - GitHub Releases API & SemVer Comparison

    private func fetchReleaseStatus() async throws -> (latest: GitHubReleaseInfo?, behindCount: Int) {
        var req = URLRequest(url: Self.releasesListAPIURL)
        req.timeoutInterval = 12
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("MO-Clean/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            if code == 403 {
                throw UpdaterError.rateLimited
            }
            throw UpdaterError.httpError(code)
        }

        if let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            let includePre = currentVersion.contains("-")
            let parsed = arr.compactMap { obj -> GitHubReleaseInfo? in
                if (obj["draft"] as? Bool) == true { return nil }
                if !includePre && (obj["prerelease"] as? Bool) == true { return nil }
                return Self.parseReleaseObject(obj)
            }
            if !parsed.isEmpty {
                return Self.evaluateReleases(parsed, currentVersion: currentVersion)
            }
        }

        // Graceful fallback to /releases/latest
        let single = try await fetchLatestRelease()
        if Self.compareSemVer(single.version, currentVersion) > 0 {
            return (single, 1)
        }
        return (nil, 0)
    }

    /// Pure deterministic evaluator for unit tests & runtime: counts stable published releases strictly newer than `currentVersion`.
    public static func evaluateReleases(
        _ releases: [GitHubReleaseInfo],
        currentVersion: String
    ) -> (latest: GitHubReleaseInfo?, behindCount: Int) {
        let newer = releases
            .filter { compareSemVer($0.version, currentVersion) > 0 }
            .sorted { compareSemVer($0.version, $1.version) > 0 }
        return (newer.first, newer.count)
    }

    private static func parseReleaseObject(_ obj: [String: Any]) -> GitHubReleaseInfo? {
        guard let tag = obj["tag_name"] as? String else { return nil }
        let cleanVersion = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
        let title = (obj["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "MO-Clean \(tag)"
        let body = (obj["body"] as? String) ?? ""
        let htmlURL = (obj["html_url"] as? String).flatMap(URL.init(string:)) ?? Self.releasesPageURL

        var publishedDate: Date? = nil
        if let pubStr = obj["published_at"] as? String {
            let iso = ISO8601DateFormatter()
            publishedDate = iso.date(from: pubStr)
        }

        let assets = (obj["assets"] as? [[String: Any]]) ?? []
        let dmgAssets = assets.filter {
            (($0["name"] as? String) ?? "").lowercased().hasSuffix(".dmg")
        }
        let preferredAsset = dmgAssets.first(where: {
            (($0["name"] as? String) ?? "").lowercased().contains("arm64")
        }) ?? dmgAssets.first

        guard let asset = preferredAsset,
              let assetName = asset["name"] as? String,
              let dlStr = asset["browser_download_url"] as? String,
              let dlURL = URL(string: dlStr) else {
            return nil
        }

        let size = (asset["size"] as? NSNumber)?.int64Value ?? 0
        var sha256: String? = nil
        if let digest = asset["digest"] as? String, digest.lowercased().hasPrefix("sha256:") {
            sha256 = String(digest.dropFirst("sha256:".count))
        }

        return GitHubReleaseInfo(
            tagName: tag,
            version: cleanVersion,
            title: title,
            releaseNotes: body,
            htmlURL: htmlURL,
            publishedAt: publishedDate,
            dmgAssetName: assetName,
            dmgDownloadURL: dlURL,
            dmgSizeBytes: size,
            expectedSHA256: sha256
        )
    }

    private func fetchLatestRelease() async throws -> GitHubReleaseInfo {
        var req = URLRequest(url: Self.latestAPIURL)
        req.timeoutInterval = 12
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("MO-Clean/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            if code == 403 {
                throw UpdaterError.rateLimited
            }
            throw UpdaterError.httpError(code)
        }

        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UpdaterError.malformedResponse
        }
        guard let parsed = Self.parseReleaseObject(obj) else {
            throw UpdaterError.noDMGAssetFound
        }
        return parsed
    }

    /// Strict Semantic Versioning comparison: returns >0 if `lhs > rhs`, <0 if `lhs < rhs`, 0 if equal.
    public static func compareSemVer(_ lhs: String, _ rhs: String) -> Int {
        func parse(_ s: String) -> ([Int], String?) {
            let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
            let parts = clean.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            let nums = parts[0].split(separator: ".").map { Int($0) ?? 0 }
            let pre = parts.count > 1 ? String(parts[1]) : nil
            return (nums, pre)
        }

        let (aNums, aPre) = parse(lhs)
        let (bNums, bPre) = parse(rhs)
        let maxCount = max(aNums.count, bNums.count)
        for i in 0..<maxCount {
            let av = i < aNums.count ? aNums[i] : 0
            let bv = i < bNums.count ? bNums[i] : 0
            if av != bv { return av > bv ? 1 : -1 }
        }
        // Stable release > pre-release (e.g. 1.1.0 > 1.1.0-beta.1)
        switch (aPre, bPre) {
        case (nil, nil): return 0
        case (nil, .some): return 1
        case (.some, nil): return -1
        case let (.some(a), .some(b)):
            if a == b { return 0 }
            return a > b ? 1 : -1
        }
    }

    // MARK: - Verification, Mounting & Atomic Hot-Replace Helpers

    private static func computeSHA256OffMain(fileURL: URL) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let handle = try FileHandle(forReadingFrom: fileURL)
                    defer { try? handle.close() }
                    var hasher = SHA256()
                    while true {
                        let chunk = try handle.read(upToCount: 512 * 1024) ?? Data()
                        if chunk.isEmpty { break }
                        hasher.update(data: chunk)
                    }
                    let digest = hasher.finalize()
                    let hex = digest.map { String(format: "%02x", $0) }.joined()
                    cont.resume(returning: hex)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    private struct MountedVolume: Sendable {
        let device: String
        let mountPoint: URL
    }

    private static func mountDMGSilently(dmgURL: URL) async throws -> MountedVolume {
        try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                proc.arguments = ["attach", "-nobrowse", "-readonly", "-noverify", "-plist", dmgURL.path]
                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe
                do {
                    try proc.run()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    proc.waitUntilExit()
                    guard proc.terminationStatus == 0,
                          let plist = try PropertyListSerialization.propertyList(from: outData, format: nil) as? [String: Any],
                          let entities = plist["system-entities"] as? [[String: Any]] else {
                        cont.resume(throwing: UpdaterError.mountFailed)
                        return
                    }
                    for entity in entities {
                        if let mp = entity["mount-point"] as? String,
                           let dev = entity["dev-entry"] as? String, !mp.isEmpty {
                            cont.resume(returning: MountedVolume(device: dev, mountPoint: URL(fileURLWithPath: mp)))
                            return
                        }
                    }
                    cont.resume(throwing: UpdaterError.mountFailed)
                } catch {
                    cont.resume(throwing: UpdaterError.mountFailed)
                }
            }
        }
    }

    private static func detachVolume(device: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        proc.arguments = ["detach", "-quiet", "-force", device]
        try? proc.run()
        proc.waitUntilExit()
    }

    /// Strict security gate: verifies Bundle ID, deep codesign integrity, and Developer ID Team ID (`PQU5QBQ649`).
    private static func verifySignedBundle(at appURL: URL) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                guard FileManager.default.fileExists(atPath: appURL.path) else {
                    cont.resume(throwing: UpdaterError.appMissingInDMG)
                    return
                }

                // 1. Check Bundle Identifier
                let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
                guard let plistData = try? Data(contentsOf: plistURL),
                      let info = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
                      let bundleID = info["CFBundleIdentifier"] as? String,
                      bundleID == expectedBundleID else {
                    cont.resume(throwing: UpdaterError.signatureRejected)
                    return
                }

                // 2. Verify deep strict codesign
                let verifyProc = Process()
                verifyProc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                verifyProc.arguments = ["--verify", "--deep", "--strict", appURL.path]
                do {
                    try verifyProc.run()
                    verifyProc.waitUntilExit()
                    guard verifyProc.terminationStatus == 0 else {
                        cont.resume(throwing: UpdaterError.signatureRejected)
                        return
                    }
                } catch {
                    cont.resume(throwing: UpdaterError.signatureRejected)
                    return
                }

                // 3. Verify TeamIdentifier matches official Apple Developer ID (PQU5QBQ649)
                let inspectProc = Process()
                inspectProc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                inspectProc.arguments = ["-dvv", appURL.path]
                let errPipe = Pipe()
                inspectProc.standardOutput = Pipe()
                inspectProc.standardError = errPipe
                do {
                    try inspectProc.run()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    inspectProc.waitUntilExit()
                    let text = String(decoding: errData, as: UTF8.self)
                    let hasTeam = text.contains("TeamIdentifier=\(expectedTeamID)")
                    let hasDevID = text.contains("Authority=Developer ID Application:")
                    guard hasTeam && hasDevID else {
                        cont.resume(throwing: UpdaterError.signatureRejected)
                        return
                    }
                    cont.resume(returning: ())
                } catch {
                    cont.resume(throwing: UpdaterError.signatureRejected)
                }
            }
        }
    }

    private static func canHotReplaceInPlace(currentAppURL: URL) -> Bool {
        let path = currentAppURL.path
        if path.hasPrefix("/Volumes/") || path.contains("AppTranslocation") {
            return false
        }
        let parent = currentAppURL.deletingLastPathComponent().path
        let fm = FileManager.default
        return fm.isWritableFile(atPath: parent) && fm.isWritableFile(atPath: path)
    }

    private static func copyAppWithDitto(from src: URL, to dst: URL) async -> Bool {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                proc.arguments = [src.path, dst.path]
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    cont.resume(returning: proc.terminationStatus == 0)
                } catch {
                    cont.resume(returning: false)
                }
            }
        }
    }

    /// Builds the hardened POSIX shell script used by `launchSwapAndRelaunchHelper`.
    /// Exposed `internal` so automated tests can verify old-PID termination guarantees directly.
    internal nonisolated static func makeSwapAndRelaunchScript() -> String {
        """
        trap '' HUP
        OLD_PID="$1"
        STAGED="$2"
        TARGET="$3"
        CLEANUP="$4"
        BACKUP="${TARGET}.mo_prev_backup"

        # 1. Wait up to 4s for graceful AppKit exit after sheet dismissal
        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ $i -lt 20 ]; do
            sleep 0.2
            i=$((i + 1))
        done

        # 2. If old process is somehow still alive, escalate cleanly SIGTERM -> SIGKILL
        if kill -0 "$OLD_PID" 2>/dev/null; then
            kill -TERM "$OLD_PID" 2>/dev/null || true
            i=0
            while kill -0 "$OLD_PID" 2>/dev/null && [ $i -lt 10 ]; do
                sleep 0.2
                i=$((i + 1))
            done
        fi

        if kill -0 "$OLD_PID" 2>/dev/null; then
            kill -KILL "$OLD_PID" 2>/dev/null || true
            i=0
            while kill -0 "$OLD_PID" 2>/dev/null && [ $i -lt 10 ]; do
                sleep 0.2
                i=$((i + 1))
            done
        fi

        # Brief settle so LaunchServices registers the old PID termination before relaunch
        sleep 0.3

        /usr/bin/xattr -dr com.apple.quarantine "$STAGED" 2>/dev/null || true
        rm -rf "$BACKUP" 2>/dev/null || true

        relaunch_app() {
            /usr/bin/open "$TARGET" 2>/dev/null || /usr/bin/open -n "$TARGET" 2>/dev/null || true
        }

        if mv "$TARGET" "$BACKUP"; then
            if mv "$STAGED" "$TARGET"; then
                rm -rf "$BACKUP" 2>/dev/null || true
                relaunch_app
            else
                # Automatic rollback if swap failed
                mv "$BACKUP" "$TARGET" 2>/dev/null || true
                relaunch_app
            fi
        else
            relaunch_app
        fi

        rm -rf "$CLEANUP" 2>/dev/null || true
        """
    }

    /// Launches a detached POSIX shell script that guarantees the old MO PID exits before
    /// atomically swapping the bundle (with rollback protection), cleaning temp files, and relaunching MO.app.
    private static func launchSwapAndRelaunchHelper(
        oldPID: Int32,
        stagedApp: URL,
        targetApp: URL,
        cleanupDir: URL
    ) throws {
        let script = makeSwapAndRelaunchScript()

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", script, "mo-hot-swap", "\(oldPID)", stagedApp.path, targetApp.path, cleanupDir.path]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
    }
}

// MARK: - Streaming Download Controller

private final class ActiveDownloadController: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var destinationURL: URL?
    private var onProgress: (@Sendable (Int64, Int64) -> Void)?
    private var continuation: CheckedContinuation<Void, Error>?
    private let lock = NSLock()
    private var finished = false
    private var lastProgressEmit: CFAbsoluteTime = 0

    func download(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws {
        self.destinationURL = destination
        self.onProgress = onProgress

        try await withCheckedThrowingContinuation { cont in
            lock.lock()
            self.continuation = cont
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 30
            cfg.timeoutIntervalForResource = 600
            let sess = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
            self.session = sess
            var req = URLRequest(url: url)
            req.setValue("MO-Clean-Updater", forHTTPHeaderField: "User-Agent")
            let dlTask = sess.downloadTask(with: req)
            self.task = dlTask
            lock.unlock()
            dlTask.resume()
        }
    }

    func cancel() {
        lock.lock()
        let t = task
        let s = session
        lock.unlock()
        t?.cancel()
        s?.invalidateAndCancel()
        finish(with: .failure(CancellationError()))
    }

    private func finish(with result: Result<Void, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let cont = continuation
        continuation = nil
        let sess = session
        session = nil
        task = nil
        lock.unlock()

        sess?.finishTasksAndInvalidate()
        cont?.resume(with: result)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastProgressEmit >= 0.08 || totalBytesWritten == totalBytesExpectedToWrite {
            lastProgressEmit = now
            onProgress?(totalBytesWritten, totalBytesExpectedToWrite)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            finish(with: .failure(UpdaterError.httpError(http.statusCode)))
            return
        }
        guard let dest = destinationURL else {
            finish(with: .failure(UpdaterError.downloadFailed))
            return
        }
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            finish(with: .success(()))
        } catch {
            finish(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            let nsErr = error as NSError
            if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                finish(with: .failure(CancellationError()))
            } else {
                finish(with: .failure(error))
            }
        }
    }
}

private enum UpdaterError: LocalizedError, Sendable {
    case rateLimited
    case httpError(Int)
    case malformedResponse
    case noDMGAssetFound
    case downloadFailed
    case checksumMismatch
    case mountFailed
    case appMissingInDMG
    case signatureRejected
    case stageCopyFailed

    var errorDescription: String? {
        switch self {
        case .rateLimited:
            return "GitHub API rate limit reached (HTTP 403). Please try again later or open GitHub Releases directly."
        case .httpError(let code):
            return "Server returned HTTP \(code)."
        case .malformedResponse:
            return "Unexpected response format from GitHub Releases API."
        case .noDMGAssetFound:
            return "No macOS .dmg package found in the latest GitHub Release."
        case .downloadFailed:
            return "Failed to save downloaded update package."
        case .checksumMismatch:
            return "Security check failed: downloaded DMG SHA-256 digest does not match GitHub Release."
        case .mountFailed:
            return "Unable to mount the downloaded DMG image."
        case .appMissingInDMG:
            return "MO.app was not found inside the downloaded DMG."
        case .signatureRejected:
            return "Security check failed: update bundle did not pass Apple Developer ID (PQU5QBQ649) verification."
        case .stageCopyFailed:
            return "Failed to stage the verified MO.app update bundle."
        }
    }
}
