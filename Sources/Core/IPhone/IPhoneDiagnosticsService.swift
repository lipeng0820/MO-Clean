import Foundation

// MARK: - Persistent Diagnostic Logger (~/Library/Logs/MO/iphone-care.log)

public final class IPhoneCareLogger: @unchecked Sendable {
    public static let shared = IPhoneCareLogger()

    private let lock = NSLock()
    private var ring: [String] = []
    private let maxRingLines = 160
    private let df: DateFormatter

    public let logFileURL: URL

    private init() {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/MO", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.logFileURL = dir.appendingPathComponent("iphone-care.log")

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        self.df = formatter

        // Trim log file if > 2 MB
        if let attrs = try? FileManager.default.attributesOfItem(atPath: logFileURL.path),
           let sz = attrs[.size] as? NSNumber,
           sz.int64Value > 2 * 1024 * 1024 {
            try? FileManager.default.removeItem(at: logFileURL)
        }
    }

    public func log(_ message: String) {
        lock.lock()
        let line = "[\(df.string(from: Date()))] \(message)"
        ring.append(line)
        if ring.count > maxRingLines {
            ring.removeFirst(ring.count - maxRingLines)
        }
        let data = (line + "\n").data(using: .utf8)
        let url = logFileURL
        lock.unlock()

        if let data {
            if FileManager.default.fileExists(atPath: url.path) {
                if let fh = try? FileHandle(forWritingTo: url) {
                    defer { try? fh.close() }
                    _ = try? fh.seekToEnd()
                    try? fh.write(contentsOf: data)
                }
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    public func recentLines() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return ring
    }

    public static func maskUDID(_ udid: String) -> String {
        guard udid.count > 6 else { return "***" }
        return "***\(udid.suffix(6))"
    }
}

// MARK: - USB Hot-Plug Device Monitor

public enum IPhoneUSBEventKind: Int32, Sendable {
    case added = 1
    case removed = 2
    case paired = 3
    case unknown = 0
}

public final class IPhoneDeviceMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var isStarted = false
    private var onEventHandler: (@Sendable (IPhoneUSBEventKind, String) -> Void)?

    public init() {}

    public func start(onEvent: @escaping @Sendable (IPhoneUSBEventKind, String) -> Void) {
        lock.lock()
        guard !isStarted else {
            onEventHandler = onEvent
            lock.unlock()
            return
        }
        isStarted = true
        onEventHandler = onEvent
        lock.unlock()

        let unmanaged = Unmanaged.passUnretained(self).toOpaque()
        let rc = mo_ios_subscribe_events({ eventType, udidPtr, ctx in
            guard let ctx, let udidPtr else { return }
            let monitor = Unmanaged<IPhoneDeviceMonitor>.fromOpaque(ctx).takeUnretainedValue()
            let kind = IPhoneUSBEventKind(rawValue: eventType) ?? .unknown
            let udid = String(cString: udidPtr)
            monitor.fire(kind: kind, udid: udid)
        }, unmanaged)
        IPhoneCareLogger.shared.log("USB monitor subscribed (rc=\(rc))")
    }

    public func stop() {
        lock.lock()
        guard isStarted else {
            lock.unlock()
            return
        }
        isStarted = false
        onEventHandler = nil
        lock.unlock()
        mo_ios_unsubscribe_events()
    }

    private func fire(kind: IPhoneUSBEventKind, udid: String) {
        IPhoneCareLogger.shared.log("USB event kind=\(kind) udid=\(IPhoneCareLogger.maskUDID(udid))")
        lock.lock()
        let handler = onEventHandler
        lock.unlock()
        handler?(kind, udid)
    }

    deinit {
        stop()
    }
}

// MARK: - Marketing Name Lookup

public enum IPhoneModelCatalog {
    public static func marketingName(for productType: String) -> String {
        let map: [String: String] = [
            "iPhone18,1": "iPhone 17 Pro",
            "iPhone18,2": "iPhone 17 Pro Max",
            "iPhone18,3": "iPhone 17",
            "iPhone18,4": "iPhone 17 Air",
            "iPhone17,1": "iPhone 16 Pro",
            "iPhone17,2": "iPhone 16 Pro Max",
            "iPhone17,3": "iPhone 16",
            "iPhone17,4": "iPhone 16 Plus",
            "iPhone17,5": "iPhone 16e",
            "iPhone16,1": "iPhone 15 Pro",
            "iPhone16,2": "iPhone 15 Pro Max",
            "iPhone15,4": "iPhone 15",
            "iPhone15,5": "iPhone 15 Plus",
            "iPhone15,2": "iPhone 14 Pro",
            "iPhone15,3": "iPhone 14 Pro Max",
            "iPhone14,7": "iPhone 14",
            "iPhone14,8": "iPhone 14 Plus",
            "iPhone14,2": "iPhone 13 Pro",
            "iPhone14,3": "iPhone 13 Pro Max",
            "iPhone14,4": "iPhone 13 mini",
            "iPhone14,5": "iPhone 13",
            "iPhone14,6": "iPhone SE (3rd gen)",
            "iPhone13,1": "iPhone 12 mini",
            "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro",
            "iPhone13,4": "iPhone 12 Pro Max",
            "iPhone12,1": "iPhone 11",
            "iPhone12,3": "iPhone 11 Pro",
            "iPhone12,5": "iPhone 11 Pro Max",
            "iPhone12,8": "iPhone SE (2nd gen)",
        ]
        if let exact = map[productType] { return exact }
        if productType.hasPrefix("iPad") { return "iPad (\(productType))" }
        return productType.isEmpty ? "iPhone" : productType
    }
}

// MARK: - Native Read-Only iPhone Diagnostics Probe

public enum IPhoneProbeError: LocalizedError, Sendable {
    case noDeviceConnected
    case needsTrustOrUnlock(String)
    case handshakeFailed(Int32)
    case connectionLostDuringScan(String)

    public var errorDescription: String? {
        switch self {
        case .noDeviceConnected:
            return "未检测到通过 USB 连接的 iPhone。"
        case .needsTrustOrUnlock(let reason):
            return reason
        case .handshakeFailed(let code):
            return "设备握手失败（错误码 \(code)），请解锁 iPhone 并确认已点击「信任此电脑」。"
        case .connectionLostDuringScan(let detail):
            return "扫描中途与 iPhone 连接中断（\(detail)），请确认数据线稳固并保持屏幕解锁后重试。"
        }
    }
}

public enum IPhoneDiagnosticsProbe {

    /// Known super-containers whose installd DynamicDiskUsage scan frequently exceeds iOS's 15s RPC cap.
    /// Querying them separately prevents poisoning the 14 other apps in the same lookup batch.
    private static let isolatedSuperContainerBundleIDs: Set<String> = [
        "com.tencent.xin"
    ]

    // MARK: - Fast Lightweight Detection & Pairing Check (~0.08s)

    public static func listUSBUDIDs() -> [String] {
        guard let raw = mo_ios_list_usb_udids() else { return [] }
        defer { mo_ios_free_string(raw) }
        let text = String(cString: raw)
        return text
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public static func probeConnectionState() -> IPhoneConnectionState {
        let udids = listUSBUDIDs()
        guard let udid = udids.first else { return .disconnected }

        var errCode: Int32 = 0
        guard let bundle = lockdownSummaryBundle(udid: udid, errCode: &errCode) else {
            IPhoneCareLogger.shared.log("probeConnectionState: handshake/summary err=\(errCode) for \(IPhoneCareLogger.maskUDID(udid))")
            return .needsTrustOrUnlock(udid: udid, reason: pairingMessage(for: errCode))
        }

        let summary = buildSummary(
            udid: udid,
            global: bundle.global,
            disk: bundle.disk,
            batt: bundle.battery,
            backup: bundle.backup
        )
        IPhoneCareLogger.shared.log("probeConnectionState: ready \(summary.marketingName) iOS \(summary.iosVersion) cap=\(summary.capacityLabel) batt=\(summary.batteryPercent)%")
        return .ready(summary)
    }

    // MARK: - Mid-Scan USB Auto-Reconnect Resilience (Survives 1-5s USB3 Hub Link Resets)

    private final class ReconnectTracker: @unchecked Sendable {
        var count: Int = 0
        let maxRecoveries: Int = 5
    }

    /// Waits up to `maxWaitSeconds` for the USB device to re-enumerate and respond to a quick lockdown ping.
    private static func waitForUSBReconnect(
        udid: String,
        maxWaitSeconds: Double,
        logger: IPhoneCareLogger
    ) throws -> Bool {
        let deadline = Date().addingTimeInterval(maxWaitSeconds)
        let started = Date()
        while Date() < deadline {
            try Task.checkCancellation()
            if listUSBUDIDs().contains(udid) {
                var err: Int32 = 0
                if let raw = mo_ios_lockdown_get_xml(udid, nil, "DeviceName", &err) {
                    mo_ios_free_string(raw)
                    let waited = String(format: "%.2fs", Date().timeIntervalSince(started))
                    logger.log("USB auto-reconnect succeeded after \(waited) (\(IPhoneCareLogger.maskUDID(udid)))")
                    return true
                }
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        logger.log("USB auto-reconnect timed out after \(String(format: "%.1fs", maxWaitSeconds))")
        return false
    }

    private static func recoverUSBConnection(
        udid: String,
        phase: String,
        progressPct: Double,
        tracker: ReconnectTracker,
        logger: IPhoneCareLogger,
        progress: (Double, String, String) -> Void,
        onUSBNotice: ((String) -> Void)?
    ) throws {
        tracker.count += 1
        if tracker.count > tracker.maxRecoveries {
            logger.log("USB exceeded max reconnect recoveries (\(tracker.maxRecoveries)) during \(phase)")
            throw IPhoneProbeError.connectionLostDuringScan(
                "在「\(phase)」阶段 USB 链路连续闪断超过 \(tracker.maxRecoveries) 次。若使用 USB-C 扩展坞，请改插 Mac 机身原生接口或更换数据线后重试"
            )
        }
        logger.log("USB link blip during \(phase) (recovery #\(tracker.count)) — waiting up to 8s for re-enumeration...")
        progress(
            progressPct,
            "检测到 USB 链路闪断，正在等待自动重连恢复（第 \(tracker.count) 次）…",
            "USB link blip detected — waiting for auto-reconnect (#\(tracker.count))…"
        )
        let ok = try waitForUSBReconnect(udid: udid, maxWaitSeconds: 8.0, logger: logger)
        if !ok {
            throw IPhoneProbeError.connectionLostDuringScan(
                "在「\(phase)」阶段 USB 连接中断超过 8 秒未恢复。若通过 USB 扩展坞连接，建议改插 Mac 机身原生 USB-C 口或更换数据线后重试"
            )
        }
        onUSBNotice?(
            "本次体检中途检测到 \(tracker.count) 次 USB 链路闪断并已自动重连恢复；如当前通过扩展坞/显示器转接，建议直连 Mac 机身 USB-C 口以获得更稳定体验。"
        )
    }

    // MARK: - Full Multi-Stage Read-Only Deep Scan

    public static func runFullAudit(
        udid: String,
        onUSBNotice: (@Sendable (String) -> Void)? = nil,
        progress: @escaping @Sendable (Double, String, String) -> Void
    ) async throws -> IPhoneAuditSnapshot {
        try await Task.detached(priority: .userInitiated) {
            let logger = IPhoneCareLogger.shared
            let tracker = ReconnectTracker()
            let t0 = Date()
            func elapsed() -> String { String(format: "%.2fs", Date().timeIntervalSince(t0)) }

            logger.log("=== START iPhone Full Audit (\(IPhoneCareLogger.maskUDID(udid))) ===")
            progress(0.06, "正在握手并读取设备基础信息…", "Connecting & reading device metadata…")

            var errCode: Int32 = 0
            var bundleOpt = lockdownSummaryBundle(udid: udid, errCode: &errCode)
            if bundleOpt == nil && !isTrustOrLockError(errCode) {
                try recoverUSBConnection(udid: udid, phase: "设备握手", progressPct: 0.06, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
                errCode = 0
                bundleOpt = lockdownSummaryBundle(udid: udid, errCode: &errCode)
            }
            guard let bundle = bundleOpt else {
                logger.log("[\(elapsed())] FAIL lockdown summary err=\(errCode)")
                if isTrustOrLockError(errCode) {
                    throw IPhoneProbeError.needsTrustOrUnlock(pairingMessage(for: errCode))
                }
                throw IPhoneProbeError.handshakeFailed(errCode)
            }
            logger.log("[\(elapsed())] Lockdown summary OK (global=\(bundle.global.count), disk=\(bundle.disk.count), batt=\(bundle.battery.count))")

            let summary = buildSummary(
                udid: udid,
                global: bundle.global,
                disk: bundle.disk,
                batt: bundle.battery,
                backup: bundle.backup
            )

            // Phase 2: Hardware IORegistry (Battery + NVMe) & AFC
            try Task.checkCancellation()
            progress(0.18, "正在读取电池底层电芯与 NVMe 闪存状态…", "Reading battery GasGauge & NVMe flash controller…")

            var battIOReg = ioregDict(udid: udid, name: nil, ioclass: "AppleSmartBattery")
            var nvmeIOReg = ioregDict(udid: udid, name: nil, ioclass: "AppleEmbeddedNVMeController")
            var afcInfo = afcDeviceInfoDict(udid: udid)
            if battIOReg == nil && afcInfo.isEmpty {
                try recoverUSBConnection(udid: udid, phase: "底层硬件遥测", progressPct: 0.18, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
                battIOReg = ioregDict(udid: udid, name: nil, ioclass: "AppleSmartBattery")
                nvmeIOReg = ioregDict(udid: udid, name: nil, ioclass: "AppleEmbeddedNVMeController")
                afcInfo = afcDeviceInfoDict(udid: udid)
            }
            logger.log("[\(elapsed())] IOReg Battery=\(battIOReg != nil), NVMe=\(nvmeIOReg != nil), AFC keys=\(afcInfo.count)")

            var tmpFileCount: Int32 = 0
            let mediaAnalysisBytes = max(Int64(0), mo_ios_afc_dir_size(udid, "/MediaAnalysis", 3, &tmpFileCount))
            let booksBytes = max(Int64(0), mo_ios_afc_dir_size(udid, "/Books", 3, &tmpFileCount))
            let downloadsBytes = max(Int64(0), mo_ios_afc_dir_size(udid, "/Downloads", 3, &tmpFileCount))
            logger.log("[\(elapsed())] AFC dirs OK (MediaAnalysis=\(mediaAnalysisBytes/1_000_000)MB, Books=\(booksBytes/1_000_000)MB)")

            // Phase 3: Apps (Active + Offloaded Placeholders) over a single reusable instproxy session
            try Task.checkCancellation()
            progress(0.32, "正在分批测算活跃 App 与已卸载占位 App 体积…", "Calculating active & offloaded app storage…")

            let (activeApps, offloadedApps) = try collectUserApps(
                udid: udid,
                tracker: tracker,
                logger: logger,
                startTime: t0,
                progress: progress,
                onUSBNotice: onUSBNotice
            ) { fraction, doneCount, totalCount in
                let p = 0.32 + fraction * 0.36
                progress(
                    p,
                    "正在测算 App 磁盘占用（\(doneCount)/\(totalCount)）…",
                    "Measuring app disk usage (\(doneCount)/\(totalCount))…"
                )
            }
            logger.log("[\(elapsed())] Apps OK: active=\(activeApps.count), offloaded=\(offloadedApps.count), skippedDyn=\(activeApps.filter(\.dynamicUsageUnavailable).count)")

            // Sanity check: if USB dropped mid-scan, fail explicitly rather than rendering empty zeros
            if activeApps.isEmpty && afcInfo.isEmpty && battIOReg == nil {
                logger.log("[\(elapsed())] ERROR: all core probes returned empty — device disconnected mid-scan")
                throw IPhoneProbeError.connectionLostDuringScan("核心硬件与 App 探测均无响应")
            }

            try Task.checkCancellation()
            progress(0.72, "正在检查共享文件目录与开发描述文件…", "Inspecting File Sharing documents & profiles…")

            if !listUSBUDIDs().contains(udid) {
                try recoverUSBConnection(udid: udid, phase: "共享文件与描述文件", progressPct: 0.72, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            }
            let fileSharingItems = try collectFileSharingItems(udid: udid, activeApps: activeApps, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            let profiles = collectProvisioningProfiles(udid: udid)
            logger.log("[\(elapsed())] FileSharing=\(fileSharingItems.count), Profiles=\(profiles.count)")

            // Phase 4: Crash logs, Jetsam, DiskWrites & Analytics battery telemetry
            try Task.checkCancellation()
            progress(0.82, "正在抓取并解析系统崩溃、内存与写盘日志…", "Collecting crash, Jetsam, disk-write & Analytics logs…")

            let (crashAnalysis, analyticsBatt) = try collectAndParseCrashLogs(
                udid: udid,
                tracker: tracker,
                logger: logger,
                progress: progress,
                onUSBNotice: onUSBNotice
            )
            logger.log("[\(elapsed())] CrashLogs OK: files=\(crashAnalysis.totalLogFiles), panics=\(crashAnalysis.panicCount), jetsam=\(crashAnalysis.jetsamCount), diskWrites=\(crashAnalysis.diskWriteAlertCount)")

            // Phase 5: Local Mac backups & final synthesis
            try Task.checkCancellation()
            progress(0.94, "正在核查本机旧备份并生成可视化体检方案…", "Checking Mac backups & synthesizing cleanup plan…")

            let macBackups = MacLocalBackupScanner.scanBackups()
            let battery = buildBatteryHealth(lockdownBatt: bundle.battery, ioreg: battIOReg, analytics: analyticsBatt)
            let nvme = buildNVMeHealth(nvmeIOReg: nvmeIOReg, battIOReg: battIOReg)
            let storage = buildStorageBreakdown(
                diskDict: bundle.disk,
                afcInfo: afcInfo,
                activeApps: activeApps,
                offloadedApps: offloadedApps,
                mediaAnalysisBytes: mediaAnalysisBytes,
                booksBytes: booksBytes,
                downloadsBytes: downloadsBytes,
                crashLogsBytes: crashAnalysis.totalLogBytes
            )

            let snapshot = IPhoneScoringEngine.synthesize(
                device: summary,
                battery: battery,
                nvme: nvme,
                storage: storage,
                activeApps: activeApps,
                offloadedApps: offloadedApps,
                fileSharingItems: fileSharingItems,
                crashes: crashAnalysis,
                provisioningProfiles: profiles,
                macLocalBackups: macBackups
            )

            logger.log("[\(elapsed())] === COMPLETE iPhone Audit: stars=\(snapshot.rating.overallStars), strictFree=\(storage.strictFreeBytes/1_000_000)MB, usbRecoveries=\(tracker.count) ===")
            progress(1.0, "iPhone 深度体检完成", "iPhone health checkup complete")
            return snapshot
        }.value
    }

    // MARK: - XML Plist Parsing Helpers

    private static func parseXMLPlist(_ raw: UnsafeMutablePointer<CChar>?) -> Any? {
        guard let raw else { return nil }
        defer { mo_ios_free_string(raw) }
        let str = String(cString: raw)
        guard let data = str.data(using: .utf8) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    }

    private struct LockdownSummaryBundle {
        let global: [String: Any]
        let disk: [String: Any]
        let battery: [String: Any]
        let backup: [String: Any]
    }

    private static func lockdownSummaryBundle(udid: String, errCode: inout Int32) -> LockdownSummaryBundle? {
        let raw = mo_ios_lockdown_get_summary_xml(udid, &errCode)
        guard let root = parseXMLPlist(raw) as? [String: Any] else { return nil }
        let g = (root["global"] as? [String: Any]) ?? [:]
        guard !g.isEmpty else { return nil }
        return LockdownSummaryBundle(
            global: g,
            disk: (root["disk"] as? [String: Any]) ?? [:],
            battery: (root["battery"] as? [String: Any]) ?? [:],
            backup: (root["backup"] as? [String: Any]) ?? [:]
        )
    }

    private static func ioregDict(udid: String, name: String?, ioclass: String?) -> [String: Any]? {
        var errCode: Int32 = 0
        let raw = mo_ios_diagnostics_ioreg_xml(udid, name, ioclass, &errCode)
        guard let top = parseXMLPlist(raw) as? [String: Any] else { return nil }
        if let inner = top["IORegistry"] as? [String: Any] {
            return inner
        }
        return top
    }

    private static func afcDeviceInfoDict(udid: String) -> [String: Any] {
        var errCode: Int32 = 0
        let raw = mo_ios_afc_device_info_xml(udid, &errCode)
        return (parseXMLPlist(raw) as? [String: Any]) ?? [:]
    }

    private static func isTrustOrLockError(_ code: Int32) -> Bool {
        return code == -17 || code == -18 || code == -19 || code == -21 || code == -4
    }

    private static func pairingMessage(for code: Int32) -> String {
        switch code {
        case -17:
            return "请在 iPhone 上解锁屏幕并重新连接"
        case -19:
            return "请在 iPhone 弹窗上轻点「信任此电脑」并输入锁屏密码"
        case -18:
            return "设备拒绝了信任请求，请重新插拔并在 iPhone 上轻点「信任」"
        default:
            return "请先解锁 iPhone 屏幕并在提示框中轻点「信任此电脑」（状态码 \(code)）"
        }
    }

    // MARK: - Device Summary Builder

    private static func buildSummary(
        udid: String,
        global: [String: Any],
        disk: [String: Any],
        batt: [String: Any],
        backup: [String: Any]
    ) -> ConnectedIPhoneSummary {
        let productType = (global["ProductType"] as? String) ?? "iPhone"
        let deviceName = (global["DeviceName"] as? String) ?? "iPhone"
        let iosVersion = (global["ProductVersion"] as? String) ?? "Unknown"
        let buildVersion = (global["BuildVersion"] as? String) ?? ""
        let passcode = boolValue(global["PasswordProtected"]) ?? true
        let totalCap = int64Value(disk["TotalDiskCapacity"]) ?? 0
        let battPct = intValue(batt["BatteryCurrentCapacity"]) ?? 0
        let charging = boolValue(batt["BatteryIsCharging"]) ?? false
        let cloudBk = boolValue(backup["CloudBackupEnabled"]) ?? false
        let encBk = boolValue(backup["WillEncrypt"]) ?? false

        let lastCloud = appleCFAbsoluteDate(backup["LastCloudBackupDate"])
        let lastLocal = appleCFAbsoluteDate(backup["LastiTunesBackupDate"])

        return ConnectedIPhoneSummary(
            udid: udid,
            deviceName: deviceName,
            productType: productType,
            marketingName: IPhoneModelCatalog.marketingName(for: productType),
            iosVersion: iosVersion,
            buildVersion: buildVersion,
            totalDiskCapacityBytes: totalCap,
            batteryPercent: battPct,
            isCharging: charging,
            passcodeProtected: passcode,
            cloudBackupEnabled: cloudBk,
            encryptedBackupEnabled: encBk,
            lastCloudBackupDate: lastCloud,
            lastLocalBackupDate: lastLocal
        )
    }

    // MARK: - Single-Session Chunked App Discovery with Smart Bisection

    private static func collectUserApps(
        udid: String,
        tracker: ReconnectTracker,
        logger: IPhoneCareLogger,
        startTime: Date,
        progress: (Double, String, String) -> Void,
        onUSBNotice: ((String) -> Void)?,
        onProgress: (Double, Int, Int) -> Void
    ) throws -> (active: [IPhoneAppStorageItem], offloaded: [IPhoneAppStorageItem]) {
        var err1: Int32 = 0
        var activeMeta = (parseXMLPlist(mo_ios_instproxy_list_apps_xml(udid, "User", 0, &err1)) as? [String: [String: Any]]) ?? [:]
        if activeMeta.isEmpty && err1 != 0 {
            try recoverUSBConnection(udid: udid, phase: "读取 App 列表", progressPct: 0.32, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            err1 = 0
            activeMeta = (parseXMLPlist(mo_ios_instproxy_list_apps_xml(udid, "User", 0, &err1)) as? [String: [String: Any]]) ?? [:]
        }
        if activeMeta.isEmpty && err1 != 0 {
            logger.log("instproxy_list(User) failed err=\(err1)")
            throw IPhoneProbeError.connectionLostDuringScan("读取 App 列表失败 (err=\(err1))")
        }

        var err2: Int32 = 0
        var allWithPH = (parseXMLPlist(mo_ios_instproxy_list_apps_xml(udid, "User", 1, &err2)) as? [String: [String: Any]]) ?? [:]
        if allWithPH.isEmpty && err2 != 0 {
            try recoverUSBConnection(udid: udid, phase: "读取已卸载 App 列表", progressPct: 0.33, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            err2 = 0
            allWithPH = (parseXMLPlist(mo_ios_instproxy_list_apps_xml(udid, "User", 1, &err2)) as? [String: [String: Any]]) ?? activeMeta
        }
        if allWithPH.isEmpty { allWithPH = activeMeta }

        let allActiveIDs = activeMeta.keys.sorted()
        let normalActiveIDs = allActiveIDs.filter { !isolatedSuperContainerBundleIDs.contains($0) }
        let isolatedActiveIDs = allActiveIDs.filter { isolatedSuperContainerBundleIDs.contains($0) }
        let offloadedIDs = allWithPH.keys.filter { activeMeta[$0] == nil }.sorted()

        let totalWork = max(1, allActiveIDs.count + offloadedIDs.count)
        var doneWork = 0

        var sessErr: Int32 = 0
        var session = mo_ios_instproxy_open(udid, &sessErr)
        defer {
            if let s = session { mo_ios_instproxy_close(s) }
        }

        func resetSession() {
            if let s = session {
                mo_ios_instproxy_close(s)
                session = nil
            }
        }

        func ensureSession(currentPct: Double) throws -> OpaquePointer {
            if let s = session { return s }
            var e: Int32 = 0
            if let s = mo_ios_instproxy_open(udid, &e) {
                session = s
                return s
            }
            logger.log("instproxy_open failed err=\(e) — attempting USB auto-reconnect...")
            try recoverUSBConnection(udid: udid, phase: "App 体积测算", progressPct: currentPct, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            e = 0
            guard let reopened = mo_ios_instproxy_open(udid, &e) else {
                throw IPhoneProbeError.connectionLostDuringScan("重连后无法打开 App 统计服务 (err=\(e))")
            }
            session = reopened
            return reopened
        }

        func queryBatch(_ ids: [String], showPlaceholders: Bool, currentPct: Double) throws -> [String: [String: Any]]? {
            guard !ids.isEmpty else { return [:] }
            let cStrings = ids.map { strdup($0) }
            defer { cStrings.forEach { free($0) } }
            let constPtrs: [UnsafePointer<CChar>?] = cStrings.map { $0.map { UnsafePointer($0) } }

            for attempt in 0..<2 {
                try Task.checkCancellation()
                let sess = try ensureSession(currentPct: currentPct)
                var err: Int32 = 0
                let raw = constPtrs.withUnsafeBufferPointer { buf in
                    mo_ios_instproxy_session_lookup_sizes_xml(sess, buf.baseAddress, Int32(ids.count), showPlaceholders ? 1 : 0, &err)
                }
                if err == 0, let parsed = parseXMLPlist(raw) as? [String: [String: Any]] {
                    return parsed
                }
                resetSession()
                logger.log("instproxy_lookup err=\(err) on batch of \(ids.count) (attempt \(attempt + 1))")
                // If USB link dropped or session broke, wait for reconnect and retry once
                if attempt == 0 {
                    if !listUSBUDIDs().contains(udid) {
                        try recoverUSBConnection(udid: udid, phase: "App 体积测算", progressPct: currentPct, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
                    } else {
                        // Brief pause before reopening instproxy session on transient socket break
                        Thread.sleep(forTimeInterval: 0.35)
                    }
                }
            }
            // If device is genuinely gone after retry, fail explicitly instead of silently returning zeros
            if !listUSBUDIDs().contains(udid) {
                try recoverUSBConnection(udid: udid, phase: "App 体积测算", progressPct: currentPct, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            }
            return nil
        }

        func fetchWithBisection(_ ids: [String], showPlaceholders: Bool, currentPct: Double, depth: Int = 0) throws -> [String: [String: Any]] {
            try Task.checkCancellation()
            if ids.isEmpty { return [:] }
            let tStart = Date()
            if let map = try queryBatch(ids, showPlaceholders: showPlaceholders, currentPct: currentPct) {
                // If an active multi-app batch took >= 5s AND omitted DynamicDiskUsage for >= 2 apps,
                // one giant container in this chunk hit installd's 15s cap — bisect to recover sibling data!
                if !showPlaceholders && ids.count > 1 && depth < 3 {
                    let missingDyn = ids.filter { map[$0]?["DynamicDiskUsage"] == nil }
                    if missingDyn.count >= 2 && Date().timeIntervalSince(tStart) >= 5.0 {
                        logger.log("Chunk (\(ids.count) apps) hit installd timeout (missing \(missingDyn.count) dyn) — bisecting to preserve sibling sizes")
                        let mid = ids.count / 2
                        var merged = try fetchWithBisection(Array(ids[..<mid]), showPlaceholders: false, currentPct: currentPct, depth: depth + 1)
                        let right = try fetchWithBisection(Array(ids[mid...]), showPlaceholders: false, currentPct: currentPct, depth: depth + 1)
                        for (k, v) in right { merged[k] = v }
                        return merged
                    }
                }
                return map
            } else if ids.count > 1 && depth < 4 {
                let mid = ids.count / 2
                var merged = try fetchWithBisection(Array(ids[..<mid]), showPlaceholders: showPlaceholders, currentPct: currentPct, depth: depth + 1)
                let right = try fetchWithBisection(Array(ids[mid...]), showPlaceholders: showPlaceholders, currentPct: currentPct, depth: depth + 1)
                for (k, v) in right { merged[k] = v }
                return merged
            }
            return [:]
        }

        var activeSized: [String: [String: Any]] = [:]
        var idx = 0
        while idx < normalActiveIDs.count {
            try Task.checkCancellation()
            let end = min(idx + 15, normalActiveIDs.count)
            let chunk = Array(normalActiveIDs[idx..<end])
            let curPct = 0.32 + min(1.0, Double(doneWork) / Double(totalWork)) * 0.36
            let res = try fetchWithBisection(chunk, showPlaceholders: false, currentPct: curPct)
            for (k, v) in res { activeSized[k] = v }
            doneWork += chunk.count
            onProgress(min(1.0, Double(doneWork) / Double(totalWork)), doneWork, totalWork)
            idx = end
        }

        // Query offloaded placeholder apps (fast ~0.1s per chunk of 30)
        var offloadedSized: [String: [String: Any]] = [:]
        idx = 0
        while idx < offloadedIDs.count {
            try Task.checkCancellation()
            let end = min(idx + 30, offloadedIDs.count)
            let chunk = Array(offloadedIDs[idx..<end])
            let curPct = 0.32 + min(1.0, Double(doneWork) / Double(totalWork)) * 0.36
            let res = try fetchWithBisection(chunk, showPlaceholders: true, currentPct: curPct)
            for (k, v) in res { offloadedSized[k] = v }
            doneWork += chunk.count
            onProgress(min(1.0, Double(doneWork) / Double(totalWork)), doneWork, totalWork)
            idx = end
        }

        // Query isolated super-containers (e.g. WeChat) individually at the end so they never poison other apps
        for bid in isolatedActiveIDs {
            try Task.checkCancellation()
            logger.log("Querying isolated super-container \(bid) individually...")
            let curPct = 0.32 + min(1.0, Double(doneWork) / Double(totalWork)) * 0.36
            let res = try fetchWithBisection([bid], showPlaceholders: false, currentPct: curPct, depth: 4)
            for (k, v) in res { activeSized[k] = v }
            doneWork += 1
            onProgress(min(1.0, Double(doneWork) / Double(totalWork)), doneWork, totalWork)
        }

        let activeItems: [IPhoneAppStorageItem] = allActiveIDs.map { bid in
            let meta = activeMeta[bid] ?? [:]
            let sz = activeSized[bid] ?? [:]
            let name = (meta["CFBundleDisplayName"] as? String) ?? (meta["CFBundleName"] as? String) ?? bid
            let ver = (meta["CFBundleShortVersionString"] as? String) ?? ""
            let st = int64Value(sz["StaticDiskUsage"]) ?? 0
            let dynRaw = int64Value(sz["DynamicDiskUsage"])
            let fs = boolValue(meta["UIFileSharingEnabled"]) ?? false
            return IPhoneAppStorageItem(
                bundleID: bid,
                displayName: name,
                version: ver,
                staticBytes: st,
                dynamicBytes: dynRaw ?? 0,
                isOffloaded: false,
                fileSharingEnabled: fs,
                dynamicUsageUnavailable: (dynRaw == nil && st > 0)
            )
        }.sorted { $0.totalBytes > $1.totalBytes }

        let offloadedItems: [IPhoneAppStorageItem] = offloadedIDs.map { bid in
            let meta = allWithPH[bid] ?? [:]
            let sz = offloadedSized[bid] ?? [:]
            let name = (meta["CFBundleDisplayName"] as? String) ?? (meta["CFBundleName"] as? String) ?? bid
            let ver = (meta["CFBundleShortVersionString"] as? String) ?? ""
            let st = int64Value(sz["StaticDiskUsage"]) ?? 0
            let dy = int64Value(sz["DynamicDiskUsage"]) ?? 0
            return IPhoneAppStorageItem(
                bundleID: bid,
                displayName: name,
                version: ver,
                staticBytes: st,
                dynamicBytes: dy,
                isOffloaded: true,
                fileSharingEnabled: false,
                dynamicUsageUnavailable: false
            )
        }.sorted { $0.totalBytes > $1.totalBytes }

        _ = startTime
        return (activeItems, offloadedItems)
    }

    // MARK: - File Sharing Documents Inspection

    private static func collectFileSharingItems(
        udid: String,
        activeApps: [IPhoneAppStorageItem],
        tracker: ReconnectTracker,
        logger: IPhoneCareLogger,
        progress: (Double, String, String) -> Void,
        onUSBNotice: ((String) -> Void)?
    ) throws -> [IPhoneFileSharingItem] {
        let candidates = activeApps
            .filter { $0.fileSharingEnabled && ($0.dynamicBytes >= 2_000_000 || $0.totalBytes >= 200_000_000) }
            .prefix(10)

        var items: [IPhoneFileSharingItem] = []
        for app in candidates {
            try Task.checkCancellation()
            var err: Int32 = 0
            var raw = mo_ios_house_arrest_list_docs_xml(udid, app.bundleID, &err)
            if raw == nil && !listUSBUDIDs().contains(udid) {
                try recoverUSBConnection(udid: udid, phase: "共享文件检查", progressPct: 0.74, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
                err = 0
                raw = mo_ios_house_arrest_list_docs_xml(udid, app.bundleID, &err)
            }
            guard let list = parseXMLPlist(raw) as? [[String: Any]] else { continue }
            for entry in list {
                let sz = int64Value(entry["size"]) ?? 0
                guard sz >= 2_000_000 else { continue }
                let name = (entry["name"] as? String) ?? ""
                let path = (entry["path"] as? String) ?? ""
                let isDir = boolValue(entry["is_dir"]) ?? false
                if isDir && ["mmkv", "Logs", "kmp", "RNHome", "NIMSDK", "LocalizedString", "lang"].contains(name) {
                    continue
                }
                let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
                items.append(IPhoneFileSharingItem(
                    bundleID: app.bundleID,
                    appName: app.displayName,
                    relativePath: path,
                    fileName: name,
                    fileExtension: ext,
                    isDirectory: isDir,
                    sizeBytes: sz
                ))
            }
        }
        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    // MARK: - Provisioning Profiles

    private static func collectProvisioningProfiles(udid: String) -> [IPhoneProvisioningProfile] {
        var err: Int32 = 0
        let raw = mo_ios_misagent_list_profiles_xml(udid, &err)
        guard let list = parseXMLPlist(raw) as? [[String: Any]] else { return [] }
        return list.compactMap { dict in
            guard let uuid = dict["UUID"] as? String, !uuid.isEmpty else { return nil }
            return IPhoneProvisioningProfile(
                uuid: uuid,
                name: (dict["Name"] as? String) ?? uuid,
                teamName: (dict["TeamName"] as? String) ?? "",
                expirationDate: dict["ExpirationDate"] as? Date
            )
        }
    }

    // MARK: - Crash, Jetsam, DiskWrites & Analytics Parser

    private struct AnalyticsBatteryTelemetry {
        var cycleCount: Int?
        var maxCapacityPercent: Int?
        var nominalChargeCapacity: Int?
        var appleRawMaxCapacity: Int?
        var maximumFCC: Int?
        var avgTempC: Double?
        var maxTempC: Double?
        var minTempC: Double?
        var weightedRa: Int?
        var totalOperatingHours: Int?
        var lifetimeUPOCount: Int?
        var batterySerialChanged: Bool?
        var appleIntelligenceActive: Bool = false
    }

    private static func collectAndParseCrashLogs(
        udid: String,
        tracker: ReconnectTracker,
        logger: IPhoneCareLogger,
        progress: (Double, String, String) -> Void,
        onUSBNotice: ((String) -> Void)?
    ) throws -> (IPhoneCrashAnalysis, AnalyticsBatteryTelemetry) {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("mo_ios_logs_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        var totalBytes: Int64 = 0
        var totalCount: Int32 = 0
        var errCode: Int32 = 0
        var rawList = mo_ios_crashlogs_collect(udid, tmpDir.path, &totalBytes, &totalCount, &errCode)
        if rawList == nil && errCode != 0 {
            logger.log("crashlogs_collect failed err=\(errCode) — attempting USB auto-reconnect & retry...")
            try recoverUSBConnection(udid: udid, phase: "崩溃与写盘日志采集", progressPct: 0.84, tracker: tracker, logger: logger, progress: progress, onUSBNotice: onUSBNotice)
            totalBytes = 0
            totalCount = 0
            errCode = 0
            rawList = mo_ios_crashlogs_collect(udid, tmpDir.path, &totalBytes, &totalCount, &errCode)
            if rawList == nil && errCode != 0 && !listUSBUDIDs().contains(udid) {
                throw IPhoneProbeError.connectionLostDuringScan("崩溃日志抓取中途连接中断 (err=\(errCode))")
            }
        }
        var remoteFiles: [String] = []
        if let rawList {
            defer { mo_ios_free_string(rawList) }
            remoteFiles = String(cString: rawList)
                .split(separator: "\n")
                .map(String.init)
                .filter { !$0.isEmpty }
        }

        var panicCount = 0
        var jetsamCount = 0
        var diskWriteCount = 0
        var cpuAlertCount = 0
        var appCrashNames: [String] = []

        for rf in remoteFiles {
            let base = URL(fileURLWithPath: rf).lastPathComponent
            let low = base.lowercased()
            if low.contains("panic") || base.hasPrefix("ResetCounter") {
                panicCount += 1
            } else if base.hasPrefix("JetsamEvent") {
                jetsamCount += 1
            } else if low.contains("diskwrites_resource") {
                diskWriteCount += 1
            } else if low.contains("cpu_resource") {
                cpuAlertCount += 1
            } else if base.hasSuffix(".ips") &&
                        !base.hasPrefix("SFA-") &&
                        !base.hasPrefix("SiriSearch") &&
                        !base.hasPrefix("xp_amp_") &&
                        !base.hasPrefix("proactive_event") &&
                        !base.hasPrefix("WiFiConnection") &&
                        !base.hasPrefix("Analytics-") &&
                        !base.hasPrefix("stacks") {
                let app = base.components(separatedBy: "-202").first ?? base
                if !appCrashNames.contains(app) {
                    appCrashNames.append(app)
                }
            }
        }

        var diskAlerts: [IPhoneDiskWriteAlert] = []
        var jetsams: [IPhoneJetsamSummary] = []
        var analytics = AnalyticsBatteryTelemetry()

        if let enumerator = FileManager.default.enumerator(at: tmpDir, includingPropertiesForKeys: nil) {
            for case let fileURL as URL in enumerator {
                let name = fileURL.lastPathComponent
                let low = name.lowercased()
                if low.contains("diskwrites_resource") {
                    if let alert = parseDiskWriteAlert(url: fileURL) {
                        diskAlerts.append(alert)
                    }
                } else if name.hasPrefix("JetsamEvent") {
                    if let j = parseJetsamEvent(url: fileURL) {
                        jetsams.append(j)
                    }
                } else if name.hasPrefix("Analytics-") && low.contains(".ips") && !low.contains("session") {
                    parseAnalyticsFile(url: fileURL, into: &analytics)
                }
            }
        }

        diskAlerts.sort { $0.writtenMB > $1.writtenMB }
        jetsams.sort { $0.timestampText > $1.timestampText }

        var hogCounts: [String: Double] = [:]
        for j in jetsams {
            hogCounts[j.largestProcess] = max(hogCounts[j.largestProcess] ?? 0, j.largestProcessMB)
        }
        let topHog = hogCounts.max(by: { $0.value < $1.value })
        let sbKilled = jetsams.filter(\.killedSpringBoard).count

        let analysis = IPhoneCrashAnalysis(
            totalLogFiles: Int(totalCount),
            totalLogBytes: totalBytes,
            panicCount: panicCount,
            jetsamCount: jetsamCount,
            springBoardKilledCount: sbKilled,
            diskWriteAlertCount: diskWriteCount,
            cpuResourceAlertCount: cpuAlertCount,
            appCrashNames: appCrashNames,
            topDiskWriters: Array(diskAlerts.prefix(12)),
            recentJetsams: Array(jetsams.prefix(10)),
            topJetsamMemoryHog: topHog?.key,
            topJetsamMemoryHogMaxMB: topHog?.value,
            appleIntelligenceActive: analytics.appleIntelligenceActive
        )
        return (analysis, analytics)
    }

    private static func parseDiskWriteAlert(url: URL) -> IPhoneDiskWriteAlert? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let lines = text.components(separatedBy: .newlines).prefix(40)
        var proc = ""
        var ts = ""
        var writesMB: Double = 0
        var dur: Double = 0
        for line in lines {
            if line.hasPrefix("Command:") {
                proc = line.replacingOccurrences(of: "Command:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Date/Time:") {
                ts = line.replacingOccurrences(of: "Date/Time:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Writes caused:") {
                let raw = line.replacingOccurrences(of: "Writes caused:", with: "").trimmingCharacters(in: .whitespaces)
                if let num = Double(raw.components(separatedBy: .whitespaces).first ?? "") {
                    writesMB = raw.contains("GB") ? num * 1000.0 : num
                }
            } else if line.hasPrefix("Duration:") {
                let raw = line.replacingOccurrences(of: "Duration:", with: "").replacingOccurrences(of: "s", with: "").trimmingCharacters(in: .whitespaces)
                dur = Double(raw) ?? 0
            }
        }
        guard !proc.isEmpty, writesMB > 0 else { return nil }
        return IPhoneDiskWriteAlert(processName: proc, timestampText: ts, writtenMB: writesMB, durationSeconds: dur)
    }

    private static func parseJetsamEvent(url: URL) -> IPhoneJetsamSummary? {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let nl = text.firstIndex(of: "\n") else { return nil }
        let bodyStr = String(text[text.index(after: nl)...])
        guard let data = bodyStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let largest = (obj["largestProcess"] as? String) ?? "Unknown"
        let procs = (obj["processes"] as? [[String: Any]]) ?? []
        var largestMB: Double = 0
        var killed: [String] = []
        var sbKilled = false
        var thrashing = false

        for p in procs {
            let pname = (p["name"] as? String) ?? ""
            let rpages = Double(int64Value(p["rpages"]) ?? 0)
            let mb = rpages * 16.0 / 1024.0
            if pname == largest { largestMB = max(largestMB, mb) }
            if let reason = p["reason"] as? String, !reason.isEmpty {
                killed.append(pname)
                if pname == "SpringBoard" { sbKilled = true }
                if reason.contains("thrashing") { thrashing = true }
            }
        }

        let base = url.lastPathComponent
        let ts = base.replacingOccurrences(of: "JetsamEvent-", with: "").replacingOccurrences(of: ".ips", with: "")

        return IPhoneJetsamSummary(
            fileName: base,
            timestampText: ts,
            largestProcess: largest,
            largestProcessMB: largestMB,
            killedProcesses: killed,
            killedSpringBoard: sbKilled,
            hasThrashing: thrashing
        )
    }

    private static func parseAnalyticsFile(url: URL, into out: inout AnalyticsBatteryTelemetry) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        for line in text.split(separator: "\n").dropFirst() {
            if !line.contains("BatteryConfigValueHistogramFinal_V2") && !line.contains("GenerativeModelsAvailability") {
                continue
            }
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let name = obj["name"] as? String,
                  let msg = obj["message"] as? [String: Any] else { continue }

            if name.contains("GenerativeModelsAvailability") {
                out.appleIntelligenceActive = true
            } else if name == "BatteryConfigValueHistogramFinal_V2" {
                if let c = intValue(msg["last_value_CycleCount"]) {
                    out.cycleCount = max(out.cycleCount ?? 0, c)
                }
                if let m = intValue(msg["last_value_MaximumCapacityPercent"]) {
                    out.maxCapacityPercent = m
                }
                if let ncc = intValue(msg["last_value_NominalChargeCapacity"]) {
                    out.nominalChargeCapacity = ncc
                }
                if let rawMax = intValue(msg["last_value_AppleRawMaxCapacity"]) {
                    out.appleRawMaxCapacity = rawMax
                }
                if let fcc = intValue(msg["last_value_MaximumFCC"]) {
                    out.maximumFCC = fcc
                }
                if let t = intValue(msg["last_value_AverageTemperature"]) {
                    out.avgTempC = Double(t)
                }
                if let tMax = intValue(msg["last_value_MaximumTemperature"]) {
                    out.maxTempC = Double(tMax) / 10.0
                }
                if let tMin = intValue(msg["last_value_MinimumTemperature"]) {
                    out.minTempC = Double(tMin) / 10.0
                }
                if let ra = intValue(msg["last_value_WeightedRa"]) {
                    out.weightedRa = ra
                }
                if let hrs = intValue(msg["last_value_TotalOperatingTime"]) {
                    out.totalOperatingHours = hrs
                }
                if let upo = intValue(msg["last_value_LifetimeUPOCount"]) {
                    out.lifetimeUPOCount = upo
                }
                if let changed = boolValue(msg["last_value_BatterySerialChanged"]) {
                    out.batterySerialChanged = changed
                }
            }
        }
    }

    // MARK: - Domain Builders

    private static func buildBatteryHealth(
        lockdownBatt: [String: Any],
        ioreg: [String: Any]?,
        analytics: AnalyticsBatteryTelemetry
    ) -> IPhoneBatteryHealth {
        let bdata = (ioreg?["BatteryData"] as? [String: Any]) ?? [:]
        let adapter = (ioreg?["AdapterDetails"] as? [String: Any]) ?? [:]
        let pwr = (ioreg?["PowerTelemetryData"] as? [String: Any]) ?? [:]
        let sd = (ioreg?["BatteryShutdownReason"] as? [String: Any]) ?? [:]

        let pct = intValue(ioreg?["CurrentCapacity"]) ?? intValue(lockdownBatt["BatteryCurrentCapacity"]) ?? 0
        let charging = boolValue(lockdownBatt["BatteryIsCharging"]) ?? (intValue((ioreg?["ChargerData"] as? [String: Any])?["IsCharging"]) == 1)
        let cycles = intValue(ioreg?["CycleCount"]) ?? analytics.cycleCount
        let design = intValue(bdata["DesignCapacity"]) ?? intValue(ioreg?["DesignCapacity"])
        let rawMax = intValue(bdata["AppleRawMaxCapacity"]) ?? intValue(bdata["FullChargeCapacity"]) ?? analytics.appleRawMaxCapacity
        let ncc = intValue(bdata["NominalChargeCapacity"]) ?? analytics.nominalChargeCapacity
        let tempRaw = intValue(ioreg?["Temperature"])
        let liveTempC = tempRaw.map { Double($0) / 100.0 }
        let voltage = intValue(ioreg?["Voltage"]) ?? intValue(ioreg?["AppleRawBatteryVoltage"])
        let amps = intValue(ioreg?["Amperage"])
        let watts = intValue(adapter["Watts"])
        let sysPwr = intValue(pwr["SystemPowerIn"]).map { Double($0) / 1000.0 }
        let battPwr = intValue(pwr["BatteryPower"]).map { Double($0) / 1000.0 }
        let sdTs = int64Value(sd["ShutDownTimestamp"]).map { Date(timeIntervalSince1970: TimeInterval($0)) }

        return IPhoneBatteryHealth(
            currentCapacityPercent: pct,
            isCharging: charging,
            cycleCount: cycles,
            designCapacityMAh: design,
            rawMaxCapacityMAh: rawMax,
            nominalChargeCapacityMAh: ncc,
            maximumFCCMAh: analytics.maximumFCC,
            iosReportedHealthPercent: analytics.maxCapacityPercent,
            temperatureCelsius: liveTempC,
            averageTempCelsius: analytics.avgTempC,
            maxHistoricalTempCelsius: analytics.maxTempC,
            minHistoricalTempCelsius: analytics.minTempC,
            voltageMV: voltage,
            amperageMA: amps,
            adapterWatts: watts,
            systemPowerInWatts: sysPwr,
            batteryPowerWatts: battPwr,
            weightedRa: analytics.weightedRa,
            totalOperatingHours: analytics.totalOperatingHours,
            lifetimeUPOCount: analytics.lifetimeUPOCount ?? intValue(sd["ShutDownUpoReboot"]),
            batterySerialChanged: analytics.batterySerialChanged,
            lastCleanShutdownDate: sdTs
        )
    }

    private static func buildNVMeHealth(nvmeIOReg: [String: Any]?, battIOReg: [String: Any]?) -> IPhoneNVMeHealth? {
        guard let nvmeIOReg else { return nil }
        let cc = (nvmeIOReg["Controller Characteristics"] as? [String: Any]) ?? [:]
        let ports = (battIOReg?["PortControllerInfo"] as? [[String: Any]]) ?? []
        let firstPort = ports.first ?? [:]

        return IPhoneNVMeHealth(
            modelNumber: ((nvmeIOReg["Model Number"] as? String) ?? "Apple NVMe SSD").trimmingCharacters(in: .whitespaces),
            vendorName: ((cc["vendor-name"] as? String) ?? (nvmeIOReg["Vendor Name"] as? String) ?? "Apple").trimmingCharacters(in: .whitespaces),
            nandMarketingName: ((cc["nand-marketing-name"] as? String) ?? "").trimmingCharacters(in: .whitespaces),
            firmwareRevision: ((nvmeIOReg["Firmware Revision"] as? String) ?? (cc["firmware-version"] as? String) ?? "").trimmingCharacters(in: .whitespaces),
            encryptionType: (cc["Encryption Type"] as? String) ?? "AES-XTS",
            nandStatus: (nvmeIOReg["AppleNANDStatus"] as? String) ?? "Ready",
            fragmentation: intValue(nvmeIOReg["nand-fragmentation"]) ?? 0,
            sanitizeFailed: intValue(nvmeIOReg["SanitizeFailed"]) ?? 0,
            usbCShortDetectCount: intValue(firstPort["PortControllerShortDetectCount"]) ?? 0,
            usbCI2cErrCount: intValue(firstPort["PortControllerI2cErrCount"]) ?? 0
        )
    }

    private static func buildStorageBreakdown(
        diskDict: [String: Any],
        afcInfo: [String: Any],
        activeApps: [IPhoneAppStorageItem],
        offloadedApps: [IPhoneAppStorageItem],
        mediaAnalysisBytes: Int64,
        booksBytes: Int64,
        downloadsBytes: Int64,
        crashLogsBytes: Int64
    ) -> IPhoneStorageBreakdown {
        let physical = int64Value(diskDict["TotalDiskCapacity"]) ?? 0
        let sysCap = int64Value(diskDict["TotalSystemCapacity"]) ?? 0
        let dataCap = int64Value(diskDict["TotalDataCapacity"]) ?? max(0, physical - sysCap)
        let apfsTotal = int64Value(afcInfo["FSTotalBytes"]) ?? (sysCap + dataCap)
        let afcFree = int64Value(afcInfo["FSFreeBytes"]) ?? int64Value(diskDict["AmountDataAvailable"]) ?? 0
        let strictFree = int64Value(diskDict["AmountDataAvailable"]) ?? afcFree
        let restoreAvail = int64Value(diskDict["AmountRestoreAvailable"]) ?? strictFree
        let reserved = int64Value(diskDict["AmountDataReserved"]) ?? 0

        let activeStatic = activeApps.reduce(Int64(0)) { $0 + $1.staticBytes }
        let activeDynamic = activeApps.reduce(Int64(0)) { $0 + $1.dynamicBytes }
        let offStatic = offloadedApps.reduce(Int64(0)) { $0 + $1.staticBytes }
        let offDynamic = offloadedApps.reduce(Int64(0)) { $0 + $1.dynamicBytes }

        return IPhoneStorageBreakdown(
            physicalCapacityBytes: physical,
            apfsTotalBytes: apfsTotal,
            systemPartitionBytes: sysCap,
            dataPartitionBytes: dataCap,
            strictFreeBytes: strictFree,
            afcFreeBytes: afcFree,
            restoreAvailableBytes: restoreAvail,
            reservedBytes: reserved,
            activeAppsStaticBytes: activeStatic,
            activeAppsDynamicBytes: activeDynamic,
            offloadedAppsStaticBytes: offStatic,
            offloadedAppsDynamicBytes: offDynamic,
            systemAppsTotalBytes: 0,
            mediaAnalysisBytes: mediaAnalysisBytes,
            booksBytes: booksBytes,
            downloadsBytes: downloadsBytes,
            crashLogsBytes: crashLogsBytes
        )
    }

    // MARK: - Primitive Type Extractors

    private static func int64Value(_ raw: Any?) -> Int64? {
        if let n = raw as? NSNumber { return n.int64Value }
        if let s = raw as? String { return Int64(s) }
        return nil
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let n = raw as? NSNumber { return n.intValue }
        if let s = raw as? String { return Int(s) }
        return nil
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        return nil
    }

    private static func appleCFAbsoluteDate(_ raw: Any?) -> Date? {
        if let d = raw as? Date { return d }
        if let n = raw as? NSNumber {
            let secs = n.doubleValue
            if secs > 100_000_000 {
                return Date(timeIntervalSinceReferenceDate: secs)
            }
        }
        return nil
    }
}
