import Foundation

public enum RemediationEngine {
    public static var backupRootDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("MO/Backups", isDirectory: true)
    }

    /// Translates an AuditSnapshot into transparent, guardrail-verified InterventionItems.
    public static func buildInterventions(from snapshot: AuditSnapshot, whitelistedIDs: Set<String>) -> [InterventionItem] {
        var items: [InterventionItem] = []

        // 1. Stale APFS local snapshots (> 48h)
        for snap in snapshot.storage.snapshots where snap.isStale {
            let isDataless = snap.isDataless
            let titleZH = isDataless
                ? "清理过期 (dataless) 本地快照：\(snap.dateString)"
                : "清理过期时间机器本地快照：\(snap.dateString)"
            let titleEN = isDataless
                ? "Remove stale (dataless) snapshot: \(snap.dateString)"
                : "Remove stale Time Machine snapshot: \(snap.dateString)"
            let impactZH = isDataless
                ? "该快照已超过 \(Int(snap.ageHours / 24)) 天且为 (dataless) 元数据形态（几乎不占数据块），若对应离线备份盘不再使用可安全移除。"
                : "该本地快照已滞留超过 \(Int(snap.ageHours / 24)) 天，可能锁住历史数据块；删除不影响 NAS/外置盘已完成备份。"
            let impactEN = isDataless
                ? "Older than \(Int(snap.ageHours / 24)) days and marked (dataless). Safe to remove if its offline backup drive is retired."
                : "Pinned for over \(Int(snap.ageHours / 24)) days. Removing it frees APFS blocks without affecting completed remote backups."

            let id = "snap.\(snap.dateString)"
            items.append(InterventionItem(
                id: id,
                tier: isDataless ? "P2" : "P0",
                categoryZH: "APFS 本地快照",
                categoryEN: "APFS Snapshots",
                titleZH: titleZH,
                titleEN: titleEN,
                impactZH: impactZH,
                impactEN: impactEN,
                estimatedReclaimBytes: isDataless ? 1_000_000 : 10_000_000_000,
                paths: [snap.name],
                command: "/usr/bin/tmutil deletelocalsnapshots \(snap.dateString)",
                requiresRoot: false,
                guardrailStatus: .safeToClean,
                guardrailProofZH: "使用苹果官方 tmutil 命令，绝不触碰当前可见文件及 NAS 远程备份。",
                guardrailProofEN: "Uses official Apple tmutil; zero impact on visible files or remote NAS backups.",
                rollbackHintZH: "本地过期快照删除后不可逆，但不影响任何现存文件与外部备份。",
                rollbackHintEN: "Local snapshot removal is irreversible, but keeps all live files and external backups intact.",
                backupSourcePaths: [],
                isSelected: !isDataless && !whitelistedIDs.contains(id),
                isWhitelisted: whitelistedIDs.contains(id)
            ))
        }

        // 2. Suspected deadlocked zombie CPU spinners (>= 88% CPU for > 15m)
        for proc in snapshot.baseline.suspectedSpinners {
            let id = "proc.spinner.\(proc.pid)"
            items.append(InterventionItem(
                id: id,
                tier: "P0",
                categoryZH: "满核僵尸进程",
                categoryEN: "Runaway Spinner",
                titleZH: "终止疑似死循环进程：\(proc.command) (PID \(proc.pid))",
                titleEN: "Terminate runaway process: \(proc.command) (PID \(proc.pid))",
                impactZH: String(format: "当前占 %.1f%% CPU（已运行 %@），精准结束可立刻释放整颗 CPU 核心。", proc.cpuPercent, proc.elapsed),
                impactEN: String(format: "Consuming %.1f%% CPU (elapsed %@). Terminating restores a full CPU core immediately.", proc.cpuPercent, proc.elapsed),
                estimatedReclaimBytes: 0,
                paths: ["PID \(proc.pid) · \(proc.command)"],
                command: "kill -TERM \(proc.pid); sleep 1; kill -0 \(proc.pid) 2>/dev/null && kill -KILL \(proc.pid) || true",
                requiresRoot: false,
                guardrailStatus: .safeToClean,
                guardrailProofZH: "先温和发送 SIGTERM，仅在进程死锁不响应时再发送 SIGKILL；仅作用于指定 PID。",
                guardrailProofEN: "Sends gentle SIGTERM first, falling back to SIGKILL only if deadlocked.",
                rollbackHintZH: "宿主应用会在需要时自动重启健康工作进程。",
                rollbackHintEN: "The parent app automatically spawns a clean helper when needed.",
                backupSourcePaths: [],
                isSelected: false, // Conservative default: let user explicitly verify before killing a PID
                isWhitelisted: whitelistedIDs.contains(id)
            ))
        }

        // 2b. Active Electron / Squirrel ShipIt Auto-Update Write Loops
        let loopBundles = Set(snapshot.logs.shipItLoops.map { $0.bundleID.lowercased() })
        for loop in snapshot.logs.shipItLoops {
            let id = "shipit.loop.\(loop.bundleID.lowercased())"
            let verTransition: String = {
                if let cur = loop.installedVersion, let pend = loop.pendingVersion, cur != pend {
                    return "\(cur) → \(pend)"
                }
                if let pend = loop.pendingVersion { return "→ \(pend)" }
                return ""
            }()
            let safeAppName = loop.appName.replacingOccurrences(of: "\"", with: "")
            let safeAppPath = loop.targetAppPath.replacingOccurrences(of: "\"", with: "")
            let cmd = "osascript -e 'tell application \"\(safeAppName)\" to quit'; sleep 6; open -a \"\(safeAppPath)\""
            let tier = (loop.estimatedDailyWasteGB >= 10.0 || loop.requestsLast24h >= 12) ? "P0" : "P1"

            let titleZH = verTransition.isEmpty
                ? "结束 \(loop.appName) 自动更新写盘死循环（日耗 ~\(String(format: "%.1f", loop.estimatedDailyWasteGB)) GB）"
                : "完成 \(loop.appName) 待装更新 \(verTransition)（止损日耗 ~\(String(format: "%.1f", loop.estimatedDailyWasteGB)) GB）"
            let titleEN = verTransition.isEmpty
                ? "Stop \(loop.appName) updater write loop (~\(String(format: "%.1f", loop.estimatedDailyWasteGB)) GB/day)"
                : "Finish \(loop.appName) pending update \(verTransition) (stops ~\(String(format: "%.1f", loop.estimatedDailyWasteGB)) GB/day)"

            let impactZH = String(
                format: "近 24 小时 ShipIt 已空转 %d 次（历史累计 %d 次 / 仅完成 %d 次，估算累计多写 %.0f GB）。因应用常驻未重启，每小时反复重写安装包并调用 ditto 解压；优雅退出并重启即可完成更新、立即停写。",
                loop.requestsLast24h, loop.totalHistoricalRequests, loop.totalCompletedInstalls, loop.estimatedLifetimeWasteGB
            )
            let impactEN = String(
                format: "ShipIt fired %d install requests in 24h (%d total vs %d completed; ~%.0f GB lifetime SSD waste). Keeping the app open makes Squirrel re-stage & unzip every hour; a graceful quit & relaunch applies the update and stops the loop.",
                loop.requestsLast24h, loop.totalHistoricalRequests, loop.totalCompletedInstalls, loop.estimatedLifetimeWasteGB
            )

            items.append(InterventionItem(
                id: id,
                tier: tier,
                categoryZH: "自动更新死循环",
                categoryEN: "Updater Write Loop",
                titleZH: titleZH,
                titleEN: titleEN,
                impactZH: impactZH,
                impactEN: impactEN,
                estimatedReclaimBytes: Int64(max(0, loop.stagedPayloadMB) * 1_000_000),
                paths: [loop.targetAppPath, loop.shipItLogPath, loop.shipItCacheDir],
                command: cmd,
                requiresRoot: false,
                guardrailStatus: .requiresGracefulRestart,
                guardrailProofZH: "使用 AppleScript 温和请求应用退出（会保留未保存提示，绝不强杀），等待 ShipIt 自动替换新版后重新打开；也可直接手动 Cmd+Q 重启应用。",
                guardrailProofEN: "Uses gentle AppleScript quit (preserves unsaved-document prompts, never kill -9) so ShipIt finishes swapping the bundle, then reopens the app. You can also manually Cmd+Q and relaunch.",
                rollbackHintZH: "纯应用重启与官方安装包切换，不删除任何用户项目或配置数据。",
                rollbackHintEN: "Standard app relaunch and official updater swap; zero user projects or settings are touched.",
                backupSourcePaths: [],
                isSelected: false, // Conservative: never quit a running app unless user explicitly opts in
                isWhitelisted: whitelistedIDs.contains(id)
            ))
        }

        // 2c. Persistent Abnormal Non-System SSD Writers (Multi-Day Forensics)
        for writer in snapshot.logs.persistentDiskWriters {
            guard !writer.isSystemExpected else { continue }
            if let b = writer.bundleID?.lowercased(), loopBundles.contains(b) { continue }
            guard (writer.totalGB >= 30.0 && writer.highWriteDays >= 2) || writer.latestDayGB >= 15.0 else { continue }

            let id = "diskwriter.heavy.\(writer.id)"
            let tier = (writer.totalGB >= 50.0 || writer.latestDayGB >= 18.0) ? "P1" : "P2"
            let causeSuffixZH = writer.rootCauseTagZH.map { " · 根因：\($0)" } ?? ""
            let causeSuffixEN = writer.rootCauseTagEN.map { " · Cause: \($0)" } ?? ""
            let childSuffixZH = writer.childContributionGB >= 1.0
                ? String(format: "（含子进程 %@ %.1f GB）", writer.childProcessNames.joined(separator: "/"), writer.childContributionGB)
                : ""
            let childSuffixEN = writer.childContributionGB >= 1.0
                ? String(format: " (incl. %@ %.1f GB)", writer.childProcessNames.joined(separator: "/"), writer.childContributionGB)
                : ""

            let lowerCauseEN = writer.rootCauseTagEN?.lowercased() ?? ""
            let isLevelDB = lowerCauseEN.contains("leveldb")
            let isUpdaterOrZip = lowerCauseEN.contains("updater") || lowerCauseEN.contains("zip extraction")
            let guideZH: String = {
                if isLevelDB {
                    return "建议在该应用设置中关闭云端词库/大库实时同步，或备份后重建膨胀的本地数据库；同时关注官方客户端更新以修复 LevelDB 写放大。"
                }
                if isUpdaterOrZip {
                    return "检测到自动更新器反复下载或解压安装包（如 Squirrel/ShipIt + ditto），请完全退出并重启该应用以完成待装更新，或在设置中关闭后台自动更新。"
                }
                return "建议在应用内调低缓存上限、关闭自动下载/高频历史采样或检查是否存在异常同步循环，切勿盲目删除运行中数据库。"
            }()
            let guideEN: String = {
                if isLevelDB {
                    return "Disable cloud dictionary/DB live sync in app settings or rebuild the bloated local LevelDB after backup, and check for a client update fixing write amplification."
                }
                if isUpdaterOrZip {
                    return "Detected repeated updater staging/unzip writes (e.g. Squirrel/ShipIt + ditto). Fully quit and relaunch the app to apply any pending update, or disable background auto-updates."
                }
                return "Cap cache size, disable auto-download or high-frequency history sampling inside app preferences; do not force-delete live databases."
            }()

            items.append(InterventionItem(
                id: id,
                tier: tier,
                categoryZH: "持续异常写盘",
                categoryEN: "Heavy SSD Writer",
                titleZH: String(format: "治理持续写盘大户：%@（近 %d 天写 %.1f GB）", writer.displayName, writer.coveredDays, writer.totalGB),
                titleEN: String(format: "Investigate Heavy SSD Writer: %@ (%.1f GB / %dd)", writer.displayName, writer.totalGB, writer.coveredDays),
                impactZH: String(format: "近 %d 天有 %d 天写盘 ≥8 GB（峰值 %.1f GB/天，最近 %.1f GB）%@%@。%@", writer.coveredDays, writer.highWriteDays, writer.peakDayGB, writer.latestDayGB, childSuffixZH, causeSuffixZH, guideZH),
                impactEN: String(format: "%d of %d days exceeded 8 GB/day (peak %.1f GB, latest %.1f GB)%@%@. %@", writer.highWriteDays, writer.coveredDays, writer.peakDayGB, writer.latestDayGB, childSuffixEN, causeSuffixEN, guideEN),
                estimatedReclaimBytes: 0,
                paths: writer.evidencePaths.isEmpty ? ["/Library/Logs/DiagnosticReports"] : writer.evidencePaths,
                command: "# Read-only forensic advisory: inspect & adjust settings inside \(writer.displayName)",
                requiresRoot: false,
                guardrailStatus: .manualAppSetting,
                guardrailProofZH: "涉及运行中应用自身数据库/同步配置，五道预检已自动锁定为「人工设置指引」，避免误删用户个人词库或聊天记录。",
                guardrailProofEN: "Involves a live app's own database or sync settings; locked by guardrails as a manual advisory to protect user data.",
                rollbackHintZH: "纯诊断提醒，MO 不会自动改动该应用数据。",
                rollbackHintEN: "Advisory only — MO will not modify this application's files.",
                backupSourcePaths: [],
                isSelected: false,
                isWhitelisted: whitelistedIDs.contains(id)
            ))
        }

        // 3. Wi-Fi ranked ahead of active Ethernet
        if snapshot.securityNet.wifiAheadOfActiveEthernet {
            let id = "net.ethernet.first"
            var ordered = snapshot.securityNet.networkServiceOrder.filter { $0 != "Ethernet" && $0 != "Wi-Fi" }
            ordered.insert("Wi-Fi", at: 0)
            ordered.insert("Ethernet", at: 0)
            let quotedArgs = ordered.map { "\"\($0)\"" }.joined(separator: " ")
            items.append(InterventionItem(
                id: id,
                tier: "P1",
                categoryZH: "网络优先级",
                categoryEN: "Network Priority",
                titleZH: "将有线网卡 (Ethernet) 调整至 Wi-Fi 之前",
                titleEN: "Prioritize Wired Ethernet Above Wi-Fi",
                impactZH: "避免插着网线却默认走 Wi-Fi 导致备份降速与双网卡同网段刷屏。",
                impactEN: "Ensures wired traffic and NAS backups prefer Ethernet instead of fighting on Wi-Fi.",
                estimatedReclaimBytes: 0,
                paths: ["/Library/Preferences/SystemConfiguration/preferences.plist"],
                command: "/usr/sbin/networksetup -ordernetworkservices \(quotedArgs)",
                requiresRoot: true,
                guardrailStatus: .reversibleWithBackup,
                guardrailProofZH: "仅调整服务顺序，不删除或断开任何网络配置。",
                guardrailProofEN: "Reorders network priority only; keeps all interfaces and Wi-Fi profiles intact.",
                rollbackHintZH: "可在系统设置 → 网络 → 设定服务顺序中随时拖拽还原。",
                rollbackHintEN: "Reversible anytime in System Settings -> Network -> Set Service Order.",
                backupSourcePaths: [],
                isSelected: !whitelistedIDs.contains(id),
                isWhitelisted: whitelistedIDs.contains(id)
            ))
        }

        // 4. Orphaned or empty LaunchDaemons / LaunchAgents (auto-backup + bootout + disable)
        for item in snapshot.overnight.orphanedDaemonsAndAgents {
            let id = "launch.\(item.label)"
            let isRoot = item.scope != "UserAgent"
            let uid = getuid()
            let domain = isRoot ? "system" : "gui/\(uid)"
            let cmd: String
            if isRoot {
                cmd = "launchctl disable system/\(item.label) 2>/dev/null || true; launchctl bootout system \"\(item.plistPath)\" 2>/dev/null || true; rm -f \"\(item.plistPath)\""
            } else {
                cmd = "launchctl bootout \(domain) \"\(item.plistPath)\" 2>/dev/null || true; rm -f \"\(item.plistPath)\""
            }
            let reasonZH = item.isEmptyPlist
                ? "plist 内容为空字典 <dict/>，属历史升级遗留空壳。"
                : "指向的可执行文件已不存在（\(item.programPath)），对应软件已卸载。"
            let reasonEN = item.isEmptyPlist
                ? "Empty <dict/> placeholder left over from an older updater."
                : "Target binary no longer exists (\(item.programPath)); parent app was uninstalled."

            items.append(InterventionItem(
                id: id,
                tier: "P2",
                categoryZH: "僵尸自启项",
                categoryEN: "Orphaned Launch Item",
                titleZH: "备份并移除僵尸自启项：\(item.label)",
                titleEN: "Back up & remove orphaned agent: \(item.label)",
                impactZH: reasonZH,
                impactEN: reasonEN,
                estimatedReclaimBytes: 4096,
                paths: [item.plistPath],
                command: cmd,
                requiresRoot: isRoot,
                guardrailStatus: .reversibleWithBackup,
                guardrailProofZH: "执行前将自动把原 plist 完整备份至 MO 回滚保险箱，并支持一键还原。",
                guardrailProofEN: "Original plist is automatically copied to MO's Backup Vault for 1-click restore.",
                rollbackHintZH: "在「执行报告与回滚」页面点一键还原即可原样放回并重新加载。",
                rollbackHintEN: "Use 1-Click Restore inside the Execution & Rollback Vault anytime.",
                backupSourcePaths: [item.plistPath],
                isSelected: !whitelistedIDs.contains(id),
                isWhitelisted: whitelistedIDs.contains(id)
            ))
        }

        // 5. Zombie Junk & Guardrail-Protected Candidates
        for j in snapshot.junkCandidates {
            let locked = (j.guardrailStatus == .lockedProtected || j.guardrailStatus == .manualAppSetting)
            items.append(InterventionItem(
                id: j.id,
                tier: j.tier,
                categoryZH: j.category,
                categoryEN: j.category,
                titleZH: j.titleZH,
                titleEN: j.titleEN,
                impactZH: j.detailZH,
                impactEN: j.detailEN,
                estimatedReclaimBytes: j.sizeBytes,
                paths: j.paths,
                command: j.commandPreview,
                requiresRoot: j.requiresRoot,
                guardrailStatus: j.guardrailStatus,
                guardrailProofZH: j.guardrailReasonZH,
                guardrailProofEN: j.guardrailReasonEN,
                rollbackHintZH: locked ? "已自动锁定保护，不会执行删除。" : "纯缓存/旧包清理后可在应用下次需要时自动重建。",
                rollbackHintEN: locked ? "Automatically locked by pre-flight guardrails." : "Regenerable cache/installer; apps rebuild automatically if needed.",
                backupSourcePaths: [],
                isSelected: !locked && !whitelistedIDs.contains(j.id),
                isWhitelisted: whitelistedIDs.contains(j.id)
            ))
        }

        return items
    }

    /// Copies backupSourcePaths into MO's Backup Vault before any destructive action runs.
    public static func backupFiles(for item: InterventionItem) -> [BackupVaultRecord] {
        guard !item.backupSourcePaths.isEmpty else { return [] }
        let fm = FileManager.default
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let folder = backupRootDirectory.appendingPathComponent(df.string(from: Date()), isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        var records: [BackupVaultRecord] = []
        for src in item.backupSourcePaths where fm.fileExists(atPath: src) {
            let filename = URL(fileURLWithPath: src).lastPathComponent
            let dest = folder.appendingPathComponent(filename)
            do {
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                try fm.copyItem(atPath: src, toPath: dest.path)
                records.append(BackupVaultRecord(
                    id: UUID(),
                    createdAt: Date(),
                    label: item.titleEN,
                    originalPath: src,
                    backupPath: dest.path,
                    requiresRoot: item.requiresRoot,
                    restored: false
                ))
            } catch {
                // Best effort; record only succeeded backups
            }
        }
        return records
    }
}

public enum ReportExporter {
    public static func generateMarkdown(snapshot: AuditSnapshot, comparison: BeforeAfterComparison?, isChinese: Bool) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var lines: [String] = []

        if isChinese {
            lines.append("# MO · Mac 整机健康审计报告")
            lines.append("")
            lines.append("- **审计时间**：\(df.string(from: snapshot.timestamp))")
            lines.append("- **主机型号**：\(snapshot.baseline.hardwareModel) · \(snapshot.baseline.cpuCores) 核 · \(String(format: "%.0f", snapshot.baseline.totalMemoryGB)) GB RAM · macOS \(snapshot.baseline.osVersion) (\(snapshot.baseline.buildVersion))")
            lines.append("- **五星平静体验指数**：**\(String(format: "%.1f", snapshot.rating.overallStars)) / 5.0 ★**（\(snapshot.rating.band.label(true))）")
            lines.append("- **体验差距解读**：\(snapshot.rating.gapNarrativeZH)")
            lines.append("")
            lines.append("## 五大维度评分")
            lines.append("| 维度 | 星级 | 核心状态 |")
            lines.append("| :--- | :---: | :--- |")
            for d in snapshot.rating.dimensions {
                lines.append("| \(d.nameZH) | \(String(format: "%.1f★", d.stars)) | \(d.summaryZH) |")
            }
            lines.append("")
            lines.append("## 核心遥测摘要")
            lines.append("- **存储空间**：总计 \(String(format: "%.1f", snapshot.storage.totalCapacityGB)) GB · 严格空闲 **\(String(format: "%.2f", snapshot.storage.strictFreeGB)) GB** · 可清除 **\(String(format: "%.2f", snapshot.storage.purgeableEstimatedGB)) GB** · APFS 快照 \(snapshot.storage.snapshots.count) 个")
            if let pct = snapshot.smart.percentageUsed, let tbw = snapshot.smart.dataUnitsWrittenTB {
                lines.append("- **内置 SSD SMART**：\(snapshot.smart.modelName) · 磨损 \(pct)% · 累计写入 \(String(format: "%.1f", tbw)) TB · 温度 \(snapshot.smart.temperatureCelsius ?? 0)°C · 非正常关机 \(snapshot.smart.unsafeShutdowns ?? 0) 次")
            }
            lines.append("- **日志与进程**：日均统一日志 \(String(format: "%.2f", snapshot.logs.dailyAverageGB)) GB · 实时 \(String(format: "%.0f", snapshot.logs.liveLinesPerSecond)) 条/秒 · PID 创建速率 \(String(format: "%.2f", snapshot.logs.pidSpawnRatePerSecond))/秒 · Load Avg \(String(format: "%.2f", snapshot.baseline.loadAvg5))")
            if !snapshot.logs.shipItLoops.isEmpty {
                let loopStr = snapshot.logs.shipItLoops.map {
                    "\($0.appName)（24h 空转 \($0.requestsLast24h) 次 · 日耗 ~\(String(format: "%.1f", $0.estimatedDailyWasteGB)) GB）"
                }.joined(separator: "；")
                lines.append("- **自动更新写盘死循环（高危）**：\(loopStr)")
            }
            let heavyNonSys = snapshot.logs.persistentDiskWriters.filter { !$0.isSystemExpected && ($0.totalGB >= 20.0 || $0.highWriteDays >= 2) }
            if !heavyNonSys.isEmpty {
                let wStr = heavyNonSys.prefix(4).map {
                    "\($0.displayName) \(String(format: "%.1f", $0.totalGB)) GB/\($0.coveredDays)天\($0.rootCauseTagZH.map { " [\($0)]" } ?? "")"
                }.joined(separator: " · ")
                lines.append("- **近 7 天持续写盘大户**：\(wStr)")
            }
        } else {
            lines.append("# MO · Mac Health Audit Report")
            lines.append("")
            lines.append("- **Audited At**: \(df.string(from: snapshot.timestamp))")
            lines.append("- **Hardware**: \(snapshot.baseline.hardwareModel) · \(snapshot.baseline.cpuCores) cores · \(String(format: "%.0f", snapshot.baseline.totalMemoryGB)) GB RAM · macOS \(snapshot.baseline.osVersion) (\(snapshot.baseline.buildVersion))")
            lines.append("- **Calm Health Index**: **\(String(format: "%.1f", snapshot.rating.overallStars)) / 5.0 ★** (\(snapshot.rating.band.label(false)))")
            lines.append("- **Experience Gap**: \(snapshot.rating.gapNarrativeEN)")
            lines.append("")
            lines.append("## Dimension Breakdown")
            lines.append("| Dimension | Rating | Summary |")
            lines.append("| :--- | :---: | :--- |")
            for d in snapshot.rating.dimensions {
                lines.append("| \(d.nameEN) | \(String(format: "%.1f★", d.stars)) | \(d.summaryEN) |")
            }
        }

        if let cmp = comparison {
            lines.append("")
            lines.append(isChinese ? "## 执行前后量化对比验收" : "## Before vs After Verification")
            lines.append("| Metric | Before | After |")
            lines.append("| :--- | :---: | :---: |")
            lines.append(String(format: "| Calm Index | %.1f★ | %.1f★ |", cmp.before.rating.overallStars, cmp.after.rating.overallStars))
            lines.append(String(format: "| Strict Free | %.2f GB | %.2f GB |", cmp.before.storage.strictFreeGB, cmp.after.storage.strictFreeGB))
            lines.append(String(format: "| Important Available | %.2f GB | %.2f GB |", cmp.before.storage.importantAvailableGB, cmp.after.storage.importantAvailableGB))
            lines.append(String(format: "| Load Avg (5m) | %.2f | %.2f |", cmp.before.baseline.loadAvg5, cmp.after.baseline.loadAvg5))
            lines.append(String(format: "| Fork Rate | %.2f/s | %.2f/s |", cmp.before.logs.pidSpawnRatePerSecond, cmp.after.logs.pidSpawnRatePerSecond))
        }

        return lines.joined(separator: "\n")
    }
}
