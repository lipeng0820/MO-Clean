import Foundation

/// Anti-anxiety 5-Star Calm Health Index engine.
/// Evaluates real experience gaps without gamification or scare tactics.
public enum CalmRatingEngine {
    public static func evaluate(
        baseline: SystemBaseline,
        smart: SmartHealthInfo,
        storage: StorageAPFSInfo,
        securityNet: SecurityAndNetworkInfo,
        logs: LogForensicsInfo,
        overnight: OvernightServicesInfo,
        junk: [ZombieJunkCandidate],
        intent: UserIntentProfile
    ) -> CalmHealthRating {

        // 1. Hardware & Silicon Vitality (20%)
        var hwStars = 5.0
        var hwNotesZH: [String] = []
        var hwNotesEN: [String] = []

        if !smart.smartPassed {
            hwStars -= 2.5
            hwNotesZH.append("SMART 检测未通过")
            hwNotesEN.append("SMART failed")
        }
        if let mediaErr = smart.mediaErrors, mediaErr > 0 {
            hwStars -= 2.0
            hwNotesZH.append("存在 \(mediaErr) 处介质错误")
            hwNotesEN.append("\(mediaErr) media errors")
        }
        if let used = smart.percentageUsed {
            if used > 50 { hwStars -= 1.0 }
            else if used > 20 { hwStars -= 0.4 }
            hwNotesZH.append("磨损 \(used)%")
            hwNotesEN.append("\(used)% wear")
        }
        if let temp = smart.temperatureCelsius {
            if temp >= 65 { hwStars -= 0.8 }
            else if temp >= 55 { hwStars -= 0.3 }
            hwNotesZH.append("温度 \(temp)°C")
            hwNotesEN.append("\(temp)°C")
        }
        if let unsafe = smart.unsafeShutdowns, let cycles = smart.powerCycles, cycles > 10 {
            let ratio = Double(unsafe) / Double(cycles)
            if ratio > 0.15 {
                hwStars -= 0.5
                hwNotesZH.append("异常关机 \(unsafe) 次")
                hwNotesEN.append("\(unsafe) unsafe shutdowns")
            }
        }
        if securityNet.thermalWarning {
            hwStars -= 0.7
            hwNotesZH.append("检测到热节流")
            hwNotesEN.append("Thermal throttling detected")
        }
        let heavyPersistentNonSystem = logs.persistentDiskWriters.filter {
            !$0.isSystemExpected && ($0.highWriteDays >= 3 || $0.totalGB >= 35.0)
        }
        if !logs.shipItLoops.isEmpty || !heavyPersistentNonSystem.isEmpty {
            let penalty = (!logs.shipItLoops.isEmpty && !heavyPersistentNonSystem.isEmpty) ? 0.6 : 0.4
            hwStars -= penalty
            hwNotesZH.append("持续异常写盘加速 SSD 磨损")
            hwNotesEN.append("Sustained write loop accelerating SSD wear")
        }
        hwStars = clamp(hwStars)
        let hwDim = DimensionScore(
            key: "hardware",
            nameZH: "硬件与 SSD 寿命",
            nameEN: "Silicon & SSD Vitality",
            weight: 0.20,
            stars: hwStars,
            summaryZH: hwNotesZH.isEmpty ? "硬件状态良好，无坏块与热节流" : hwNotesZH.joined(separator: " · "),
            summaryEN: hwNotesEN.isEmpty ? "Healthy silicon, zero media errors" : hwNotesEN.joined(separator: " · ")
        )

        // 2. Storage Headroom & APFS Fluidity (25%)
        var stStars = 5.0
        let freePct = storage.totalCapacityGB > 0 ? (storage.strictFreeGB / storage.totalCapacityGB) * 100.0 : 25.0
        if freePct < 7.0 || storage.strictFreeGB < 25.0 {
            stStars = 1.8
        } else if freePct < 12.0 || storage.strictFreeGB < 45.0 {
            stStars = 3.0
        } else if freePct < 18.0 {
            stStars = 4.0
        } else {
            stStars = 4.9
        }
        let staleDataSnaps = storage.snapshots.filter { $0.isStale && !$0.isDataless }
        if !staleDataSnaps.isEmpty && !intent.ignoreLocalSnapshotAlerts {
            stStars -= 0.6
        }
        stStars = clamp(stStars)
        let stSummaryZH = String(format: "严格空闲 %.1f GB · 可清除 %.1f GB · 快照 %d 个", storage.strictFreeGB, storage.purgeableEstimatedGB, storage.snapshots.count)
        let stSummaryEN = String(format: "%.1f GB strict free · %.1f GB purgeable · %d snapshots", storage.strictFreeGB, storage.purgeableEstimatedGB, storage.snapshots.count)
        let stDim = DimensionScore(
            key: "storage",
            nameZH: "空间余量与 APFS 流畅度",
            nameEN: "Storage & APFS Fluidity",
            weight: 0.25,
            stars: stStars,
            summaryZH: stSummaryZH,
            summaryEN: stSummaryEN
        )

        // 3. Runtime Calm & Process Hygiene (25%)
        var rtStars = 5.0
        var rtZH: [String] = []
        var rtEN: [String] = []
        if !baseline.suspectedSpinners.isEmpty {
            rtStars -= min(1.8, Double(baseline.suspectedSpinners.count) * 0.9)
            rtZH.append("\(baseline.suspectedSpinners.count) 个疑似满核空转进程")
            rtEN.append("\(baseline.suspectedSpinners.count) runaway CPU spinner(s)")
        }
        if logs.pidSpawnRatePerSecond >= 3.0 {
            rtStars -= 1.3
            rtZH.append(String(format: "高频 fork %.1f/秒", logs.pidSpawnRatePerSecond))
            rtEN.append(String(format: "Fork storm %.1f/s", logs.pidSpawnRatePerSecond))
        } else if logs.pidSpawnRatePerSecond >= 1.8 {
            rtStars -= 0.5
        }
        if baseline.jetsamCount >= 4 {
            rtStars -= 0.5
            rtZH.append("近期 \(baseline.jetsamCount) 次 Jetsam 内存回收")
            rtEN.append("\(baseline.jetsamCount) recent Jetsam events")
        }
        let loadRatio = baseline.cpuCores > 0 ? baseline.loadAvg5 / Double(baseline.cpuCores) : 0
        if loadRatio > 0.65 {
            rtStars -= 0.5
        }
        if !overnight.failingAgents.isEmpty {
            rtStars -= min(0.5, Double(overnight.failingAgents.count) * 0.2)
            rtZH.append("\(overnight.failingAgents.count) 个异常退出自启项")
            rtEN.append("\(overnight.failingAgents.count) failing launch agent(s)")
        }
        rtStars = clamp(rtStars)
        let rtDim = DimensionScore(
            key: "runtime",
            nameZH: "运行宁静度与进程卫生",
            nameEN: "Runtime Calm & Processes",
            weight: 0.25,
            stars: rtStars,
            summaryZH: rtZH.isEmpty ? String(format: "负载 %.2f · 进程创建 %.2f/秒 · 运行宁静", baseline.loadAvg5, logs.pidSpawnRatePerSecond) : rtZH.joined(separator: " · "),
            summaryEN: rtEN.isEmpty ? String(format: "Load %.2f · %.2f proc/s · Calm runtime", baseline.loadAvg5, logs.pidSpawnRatePerSecond) : rtEN.joined(separator: " · ")
        )

        // 4. Logging & Overnight Restfulness (15%)
        var lgStars = 5.0
        var lgZH: [String] = []
        var lgEN: [String] = []
        if logs.dailyAverageGB >= 3.0 {
            lgStars -= 1.2
            lgZH.append(String(format: "日均日志 %.2f GB", logs.dailyAverageGB))
            lgEN.append(String(format: "%.2f GB/day logs", logs.dailyAverageGB))
        } else if logs.dailyAverageGB >= 1.5 {
            lgStars -= 0.5
            lgZH.append(String(format: "日均日志 %.2f GB", logs.dailyAverageGB))
            lgEN.append(String(format: "%.2f GB/day logs", logs.dailyAverageGB))
        }
        if logs.quarantineCount > 0 {
            lgStars -= 0.6
            lgZH.append("\(logs.quarantineCount) 次 logd 限流隔离")
            lgEN.append("\(logs.quarantineCount) logd quarantine(s)")
        }
        // Active Electron/Squirrel auto-update write loops (hourly silent SSD thrashing)
        let loopBundles = Set(logs.shipItLoops.map { $0.bundleID.lowercased() })
        if let worstLoop = logs.shipItLoops.first {
            lgStars -= 1.0
            lgZH.append(String(format: "%@ 自动更新死循环 (~%.1f GB/天)", worstLoop.appName, worstLoop.estimatedDailyWasteGB))
            lgEN.append(String(format: "%@ updater loop (~%.1f GB/day)", worstLoop.appName, worstLoop.estimatedDailyWasteGB))
        }

        // Persistent multi-day non-system heavy writers (do not only look at .first!)
        let offendingWriters = logs.persistentDiskWriters.filter { w in
            guard !w.isSystemExpected else { return false }
            if let b = w.bundleID?.lowercased(), loopBundles.contains(b) { return false }
            return w.latestDayGB >= 10.0 || w.highWriteDays >= 2 || w.totalGB >= 30.0
        }
        if !offendingWriters.isEmpty {
            let severe = offendingWriters.contains { $0.latestDayGB >= 15.0 || $0.highWriteDays >= 3 || $0.totalGB >= 50.0 }
            lgStars -= severe ? 0.8 : 0.5
            for w in offendingWriters.prefix(2) {
                lgZH.append(String(format: "%@ %d天写 %.1f GB", w.displayName, w.coveredDays, w.totalGB))
                lgEN.append(String(format: "%@ %.1f GB/%dd", w.displayName, w.totalGB, w.coveredDays))
            }
        } else if logs.shipItLoops.isEmpty,
                  let topWriter = logs.topDailyDiskWriters.first,
                  topWriter.writtenGB >= 10.0 {
            lgStars -= 0.5
            lgZH.append(String(format: "%@ 日写 %.1f GB", topWriter.processName, topWriter.writtenGB))
            lgEN.append(String(format: "%@ %.1f GB/day writes", topWriter.processName, topWriter.writtenGB))
        }
        lgStars = clamp(lgStars)
        let lgDim = DimensionScore(
            key: "logging",
            nameZH: "日志克制与夜间静谧",
            nameEN: "Logging & Overnight Rest",
            weight: 0.15,
            stars: lgStars,
            summaryZH: lgZH.isEmpty ? String(format: "实时 %.0f 条/秒 · 日志平稳", logs.liveLinesPerSecond) : lgZH.joined(separator: " · "),
            summaryEN: lgEN.isEmpty ? String(format: "%.0f lines/s · Restful logging", logs.liveLinesPerSecond) : lgEN.joined(separator: " · ")
        )

        // 5. System Integrity & Hygiene (15%)
        var syStars = 5.0
        var syZH: [String] = []
        var syEN: [String] = []
        if !securityNet.sipEnabled {
            syStars -= 0.8
            syZH.append("SIP 未开启")
            syEN.append("SIP disabled")
        }
        if !securityNet.fileVaultOn {
            syStars -= 0.3
        }
        if securityNet.wifiAheadOfActiveEthernet {
            syStars -= 0.6
            syZH.append("Wi-Fi 优先级压过有线网")
            syEN.append("Wi-Fi ranked ahead of Ethernet")
        }
        let cleanableBytes = junk.filter { $0.tier != "LOCKED" }.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let cleanableGB = Double(cleanableBytes) / 1e9
        if cleanableGB >= 12.0 {
            syStars -= 1.0
            syZH.append(String(format: "可清僵尸垃圾 %.1f GB", cleanableGB))
            syEN.append(String(format: "%.1f GB verified junk", cleanableGB))
        } else if cleanableGB >= 4.0 {
            syStars -= 0.4
            syZH.append(String(format: "可清缓存 %.1f GB", cleanableGB))
            syEN.append(String(format: "%.1f GB cleanable cache", cleanableGB))
        }
        syStars = clamp(syStars)
        let syDim = DimensionScore(
            key: "integrity",
            nameZH: "系统安全与环境整洁",
            nameEN: "Integrity & Hygiene",
            weight: 0.15,
            stars: syStars,
            summaryZH: syZH.isEmpty ? "SIP / FileVault 完好 · 网卡顺序正常" : syZH.joined(separator: " · "),
            summaryEN: syEN.isEmpty ? "SIP & FileVault active · Clean network order" : syEN.joined(separator: " · ")
        )

        let dims = [hwDim, stDim, rtDim, lgDim, syDim]
        let weighted = dims.reduce(0.0) { $0 + $1.stars * $1.weight }
        let overall = (weighted * 10.0).rounded() / 10.0

        let band: HealthBand
        if overall >= 4.5 { band = .effortless }
        else if overall >= 3.5 { band = .comfortable }
        else if overall >= 2.5 { band = .strained }
        else { band = .atRisk }

        let weakest = dims.min(by: { $0.stars < $1.stars }) ?? dims[0]
        let gapZH: String
        let gapEN: String
        switch band {
        case .effortless:
            gapZH = "你的 Mac 整体呼吸感充裕（硬件 \(String(format: "%.1f★", hwDim.stars))），当前已接近最佳日常体验，无需刻意折腾。"
            gapEN = "Your Mac has generous breathing room (hardware \(String(format: "%.1f★", hwDim.stars))). No action is required — enjoy the quiet."
        case .comfortable:
            gapZH = "整机体验顺畅。主要可提升空间集中在「\(weakest.nameZH)」（\(String(format: "%.1f★", weakest.stars))）；有空时处理几项标注项即可，不必为了满星强行改动常用工具。"
            gapEN = "Overall smooth experience. The main gentle opportunity is \(weakest.nameEN) (\(String(format: "%.1f★", weakest.stars))); tidy when convenient without chasing 5.0★."
        case .strained:
            gapZH = "你的物理硬件基础依然健康（\(String(format: "%.1f★", hwDim.stars))），但「\(weakest.nameZH)」（\(String(format: "%.1f★", weakest.stars))）正在悄然拉低响应流畅度或加剧写入磨损。建议前往工作台有选择地处理 P0/P1 项。"
            gapEN = "Your hardware remains healthy (\(String(format: "%.1f★", hwDim.stars))), but \(weakest.nameEN) (\(String(format: "%.1f★", weakest.stars))) is adding quiet friction. Targeted P0/P1 cleanup is recommended."
        case .atRisk:
            gapZH = "「\(weakest.nameZH)」（\(String(format: "%.1f★", weakest.stars))）已接近引发卡顿或 Swap 耗尽的红线。建议优先处理工作台中的 P0 止血项，让系统迅速恢复安全余量。"
            gapEN = "\(weakest.nameEN) (\(String(format: "%.1f★", weakest.stars))) is close to triggering hangs or swap pressure. Addressing P0 items first will quickly restore headroom."
        }

        return CalmHealthRating(
            overallStars: overall,
            band: band,
            dimensions: dims,
            gapNarrativeZH: gapZH,
            gapNarrativeEN: gapEN
        )
    }

    private static func clamp(_ v: Double) -> Double {
        let clamped = max(1.0, min(5.0, v))
        return (clamped * 10.0).rounded() / 10.0
    }
}
