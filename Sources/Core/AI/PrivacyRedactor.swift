import Foundation

/// Privacy-first redactor that strips personal identifiers before any telemetry is sent to an LLM API.
public enum PrivacyRedactor {
    public static func redact(_ text: String, extraKeywords: String = "") -> String {
        var out = text
        let username = NSUserName()
        let home = NSHomeDirectory()
        if !home.isEmpty {
            out = out.replacingOccurrences(of: home, with: "/Users/<USER>")
        }
        if !username.isEmpty && username.count >= 3 {
            out = out.replacingOccurrences(of: username, with: "<USER>")
        }
        // Redact IPv4 addresses (keep localhost 127.0.0.1)
        out = regexReplace(out, pattern: "\\b(?!127\\.0\\.0\\.1)(?:\\d{1,3}\\.){3}\\d{1,3}\\b", with: "<IPv4>")
        // Redact emails
        out = regexReplace(out, pattern: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", with: "<EMAIL>")
        // Custom user redaction keywords
        let extras = extraKeywords
            .split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 2 }
        for kw in extras {
            out = out.replacingOccurrences(of: kw, with: "<CUSTOM>", options: .caseInsensitive)
        }
        return out
    }

    /// Builds a compact, high-signal, privacy-redacted JSON payload for deep AI reasoning & transparent inspection.
    public static func buildRedactedAuditJSON(from snapshot: AuditSnapshot, redactEnabled: Bool, extraKeywords: String = "") -> String {
        let payload: [String: Any] = [
            "machine": [
                "model": snapshot.baseline.hardwareModel,
                "os": "\(snapshot.baseline.osVersion) (\(snapshot.baseline.buildVersion))",
                "cores": snapshot.baseline.cpuCores,
                "ram_gb": Int(snapshot.baseline.totalMemoryGB.rounded()),
                "load_avg_5m": round2(snapshot.baseline.loadAvg5),
                "free_memory_pct": snapshot.baseline.memoryFreePercent,
                "swap_used_mb": round2(snapshot.baseline.swapUsedMB),
                "jetsam_count": snapshot.baseline.jetsamCount,
                "panic_count": snapshot.baseline.panicCount
            ],
            "ssd_smart": [
                "model": snapshot.smart.modelName,
                "passed": snapshot.smart.smartPassed,
                "wear_pct": snapshot.smart.percentageUsed as Any,
                "temp_c": snapshot.smart.temperatureCelsius as Any,
                "written_tb": snapshot.smart.dataUnitsWrittenTB.map(round2) as Any,
                "unsafe_shutdowns": snapshot.smart.unsafeShutdowns as Any,
                "media_errors": snapshot.smart.mediaErrors as Any
            ],
            "storage_apfs": [
                "total_gb": round2(snapshot.storage.totalCapacityGB),
                "strict_free_gb": round2(snapshot.storage.strictFreeGB),
                "important_avail_gb": round2(snapshot.storage.importantAvailableGB),
                "purgeable_gb": round2(snapshot.storage.purgeableEstimatedGB),
                "snapshot_count": snapshot.storage.snapshots.count,
                "stale_snapshots": snapshot.storage.snapshots.filter { $0.isStale }.map { "\($0.dateString)\($0.isDataless ? " (dataless)" : "")" }
            ],
            "logs_and_processes": [
                "daily_log_gb": round2(snapshot.logs.dailyAverageGB),
                "quarantine_count": snapshot.logs.quarantineCount,
                "live_lines_per_sec": round2(snapshot.logs.liveLinesPerSecond),
                "pid_spawn_rate_per_sec": round2(snapshot.logs.pidSpawnRatePerSecond),
                "shell_fork_spikes": snapshot.logs.shellForkSpikes,
                "top_log_emitters": snapshot.logs.topLogEmitters.prefix(8).map { "\($0.processName): \(Int($0.sizeMB))MB" },
                "disk_write_window": snapshot.logs.dailyDiskWriteReports.first?.dateRangeLabel ?? "N/A",
                "top_daily_disk_writers": snapshot.logs.topDailyDiskWriters.prefix(8).map { w -> String in
                    var parts: [String] = []
                    if w.segmentCount > 1 { parts.append("\(w.segmentCount) segments merged") }
                    if !w.attributedChildren.isEmpty {
                        let cStr = w.attributedChildren.map { "\($0.processName) \(round2($0.writtenGB))GB" }.joined(separator: "+")
                        parts.append("incl. \(cStr)")
                    }
                    let suffix = parts.isEmpty ? "" : " (\(parts.joined(separator: "; ")))"
                    return "\(w.processName): \(round2(w.writtenGB))GB\(suffix)"
                },
                "persistent_disk_writers_7d": snapshot.logs.persistentDiskWriters.prefix(8).map { w in
                    "\(w.displayName): \(round2(w.totalGB))GB/\(w.coveredDays)d (\(w.highWriteDays)d >=8GB, peak \(round2(w.peakDayGB))GB\(w.childContributionGB >= 1 ? ", incl. children \(round2(w.childContributionGB))GB" : "")\(w.rootCauseTagEN.map { ", cause=\($0)" } ?? "")\(w.isSystemExpected ? ", system" : ""))"
                },
                "disk_write_violation_alert_count": snapshot.baseline.diskWriteAlertCount,
                "recent_disk_write_alerts": snapshot.logs.diskWriteAlerts.prefix(6).map { a in
                    "\(a.command)\(a.coalitionLabel.map { " [coalition:\($0)]" } ?? ""): \(Int(a.writesMB.rounded()))MB in \(Int(a.durationSeconds.rounded()))s (\(a.suspectedPattern): \(a.heaviestStackHint))"
                },
                "shipit_updater_loops": snapshot.logs.shipItLoops.map { l in
                    "\(l.appName) (\(l.bundleID), \(l.installedVersion ?? "?")->\(l.pendingVersion ?? "?")): \(l.requestsLast24h) req/24h, \(l.totalHistoricalRequests) historical/\(l.totalCompletedInstalls) completed, est ~\(round2(l.estimatedDailyWasteGB))GB/day (~\(Int(l.estimatedLifetimeWasteGB.rounded()))GB lifetime)"
                },
                "suspected_cpu_spinners": snapshot.baseline.suspectedSpinners.map { "\($0.command) (pid \($0.pid), \(Int($0.cpuPercent))% CPU, \($0.elapsed))" }
            ],
            "overnight_and_services": [
                "sleep_setting": snapshot.overnight.sleepSettingValue as Any,
                "sleep_preventers_count": snapshot.overnight.sleepPreventers.count,
                "wifi_ahead_of_ethernet": snapshot.securityNet.wifiAheadOfActiveEthernet,
                "failing_launch_agents": snapshot.overnight.failingAgents.map { "\($0.label) (exit \($0.lastExitCode ?? 0))" },
                "orphaned_launch_items": snapshot.overnight.orphanedDaemonsAndAgents.map { $0.label },
                "overnight_00_05": snapshot.overnight.overnightHours.map { String(format: "0%d:00 %.0fMB (%@)", $0.hour, $0.logMB, $0.topActivity) }
            ],
            "zombie_junk": snapshot.junkCandidates.map {
                "\($0.titleEN) (\(round2(Double($0.sizeBytes) / 1e9)) GB, \($0.guardrailStatus.rawValue))"
            },
            "calm_rating_stars": snapshot.rating.overallStars
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let raw = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return redactEnabled ? redact(raw, extraKeywords: extraKeywords) : raw
    }

    /// Builds a compact, high-signal, PII-free JSON payload for iPhone deep AI reasoning & preview.
    /// Explicitly omits UDID, ECID, serial numbers, custom device names, and personal filenames.
    public static func buildRedactedIPhoneAuditJSON(from snapshot: IPhoneAuditSnapshot, redactEnabled: Bool, extraKeywords: String = "") -> String {
        let topActiveApps = snapshot.activeApps.prefix(20).map { app -> [String: Any] in
            var entry: [String: Any] = [
                "name": app.displayName,
                "bundle_id": app.bundleID,
                "app_gb": round2(Double(app.staticBytes) / 1e9),
                "data_gb": round2(Double(app.dynamicBytes) / 1e9),
                "total_gb": round2(Double(app.totalBytes) / 1e9)
            ]
            if app.dynamicUsageUnavailable {
                entry["data_skipped_by_installd"] = true
            }
            return entry
        }

        let topOffloaded = snapshot.offloadedApps.prefix(15).filter { $0.totalBytes >= 10_000_000 }.map { app in
            "\(app.displayName) (\(app.bundleID)): \(round2(Double(app.totalBytes) / 1e6)) MB"
        }

        let sharedSummary = snapshot.fileSharingItems.prefix(12).map { item in
            "\(item.appName) [.\(item.fileExtension.isEmpty ? "dir" : item.fileExtension)]: \(round2(Double(item.sizeBytes) / 1e6)) MB"
        }

        let diskWriters = snapshot.crashes.topDiskWriters.prefix(8).map { w in
            "\(w.processName): \(Int(w.writtenMB.rounded())) MB in \(Int(w.durationSeconds.rounded()))s"
        }

        let payload: [String: Any] = [
            "device": [
                "model": snapshot.device.marketingName,
                "product_type": snapshot.device.productType,
                "capacity_label": snapshot.device.capacityLabel,
                "ios_version": "\(snapshot.device.iosVersion) (\(snapshot.device.buildVersion))",
                "passcode_protected": snapshot.device.passcodeProtected,
                "icloud_backup_enabled": snapshot.device.cloudBackupEnabled,
                "encrypted_backup": snapshot.device.encryptedBackupEnabled
            ],
            "battery": [
                "current_pct": snapshot.battery.currentCapacityPercent,
                "is_charging": snapshot.battery.isCharging,
                "cycle_count": snapshot.battery.cycleCount as Any,
                "operating_days": snapshot.battery.operatingDays.map { Int($0.rounded()) } as Any,
                "design_mah": snapshot.battery.designCapacityMAh as Any,
                "raw_max_mah": snapshot.battery.rawMaxCapacityMAh as Any,
                "nominal_mah": snapshot.battery.nominalChargeCapacityMAh as Any,
                "nominal_health_pct": snapshot.battery.nominalHealthPercent.map(round2) as Any,
                "measured_health_pct": snapshot.battery.measuredHealthPercent.map(round2) as Any,
                "live_temp_c": snapshot.battery.temperatureCelsius.map(round2) as Any,
                "avg_temp_c": snapshot.battery.averageTempCelsius.map(round2) as Any,
                "max_temp_c": snapshot.battery.maxHistoricalTempCelsius.map(round2) as Any,
                "weighted_ra": snapshot.battery.weightedRa as Any,
                "unexpected_power_offs": snapshot.battery.lifetimeUPOCount as Any
            ],
            "storage_gb": [
                "physical_gb": round2(Double(snapshot.storage.physicalCapacityBytes) / 1e9),
                "apfs_total_gb": round2(Double(snapshot.storage.apfsTotalBytes) / 1e9),
                "strict_free_gb": round2(Double(snapshot.storage.strictFreeBytes) / 1e9),
                "strict_free_pct": round2(snapshot.storage.strictFreePercent),
                "restore_available_gb": round2(Double(snapshot.storage.restoreAvailableBytes) / 1e9),
                "purgeable_est_gb": round2(Double(snapshot.storage.purgeableEstimatedBytes) / 1e9),
                "active_apps_count": snapshot.activeApps.count,
                "active_apps_static_gb": round2(Double(snapshot.storage.activeAppsStaticBytes) / 1e9),
                "active_apps_dynamic_gb": round2(Double(snapshot.storage.activeAppsDynamicBytes) / 1e9),
                "offloaded_apps_count": snapshot.offloadedApps.count,
                "offloaded_residual_gb": round2(Double(snapshot.storage.offloadedAppsDynamicBytes) / 1e9),
                "media_analysis_gb": round2(Double(snapshot.storage.mediaAnalysisBytes) / 1e9),
                "system_and_unattributed_gb": round2(Double(snapshot.storage.systemAndUnattributedBytes) / 1e9),
                "crash_logs_mb": round2(Double(snapshot.storage.crashLogsBytes) / 1e6)
            ],
            "top_active_apps": topActiveApps,
            "top_offloaded_zombie_apps": topOffloaded,
            "file_sharing_summary": sharedSummary,
            "stability_and_logs": [
                "panic_count": snapshot.crashes.panicCount,
                "jetsam_count": snapshot.crashes.jetsamCount,
                "springboard_killed_count": snapshot.crashes.springBoardKilledCount,
                "top_jetsam_mem_hog": snapshot.crashes.topJetsamMemoryHog as Any,
                "top_jetsam_mem_hog_mb": snapshot.crashes.topJetsamMemoryHogMaxMB.map { Int($0.rounded()) } as Any,
                "disk_write_alert_count": snapshot.crashes.diskWriteAlertCount,
                "top_disk_writers": diskWriters,
                "cpu_resource_alert_count": snapshot.crashes.cpuResourceAlertCount,
                "app_crashes": snapshot.crashes.appCrashNames,
                "apple_intelligence_active": snapshot.crashes.appleIntelligenceActive
            ],
            "profiles_and_backups": [
                "provisioning_profiles_total": snapshot.provisioningProfiles.count,
                "provisioning_profiles_expiring_or_expired": snapshot.provisioningProfiles.filter { $0.isExpired || $0.isExpiringSoon }.count,
                "mac_local_backups_count": snapshot.macLocalBackups.count,
                "mac_local_backups_gb": round2(Double(snapshot.macLocalBackups.reduce(0) { $0 + $1.sizeBytes }) / 1e9)
            ],
            "calm_rating_stars": snapshot.rating.overallStars
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let raw = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return redactEnabled ? redact(raw, extraKeywords: extraKeywords) : raw
    }

    private static func round2(_ v: Double) -> Double {
        (v * 100.0).rounded() / 100.0
    }

    private static func regexReplace(_ text: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}
