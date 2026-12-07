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
                "top_daily_disk_writers": snapshot.logs.topDailyDiskWriters.prefix(8).map { "\($0.processName): \(round2($0.writtenGB))GB\($0.segmentCount > 1 ? " (\($0.segmentCount) segments merged)" : "")" },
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

    private static func round2(_ v: Double) -> Double {
        (v * 100.0).rounded() / 100.0
    }

    private static func regexReplace(_ text: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}
