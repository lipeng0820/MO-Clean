import Foundation

public enum LogForensicsProbe {
    public static func collect() async -> (LogForensicsInfo, [OvernightHourSummary]) {
        async let statsTask = parseLogStatisticsJSONL()
        async let liveTask = sampleLiveLogStreamAndPIDRate()
        async let diskReportsTask = parseRecentDiskWriteReports(maxDays: 7)
        async let folderSizesTask = checkDiagnosticsFolderSizes()

        let stats = await statsTask
        let live = await liveTask
        let diskReports = await diskReportsTask
        let folderSizes = await folderSizesTask

        let info = LogForensicsInfo(
            statsDaysCovered: stats.daysCovered,
            totalUncompressedGB: stats.totalGB,
            dailyAverageGB: stats.dailyAvgGB,
            quarantineCount: stats.quarantineCount,
            quarantineDetails: stats.quarantineDetails,
            liveLinesPerSecond: live.linesPerSec,
            pidSpawnRatePerSecond: live.pidRatePerSec,
            shellForkSpikes: live.shellSpikes,
            topLogEmitters: stats.topEmitters,
            liveTopProcesses: live.topLive,
            topDailyDiskWriters: diskReports.first?.writers ?? [],
            dailyDiskWriteReports: diskReports,
            persistFolderMB: folderSizes.persistMB,
            specialFolderMB: folderSizes.specialMB
        )
        return (info, stats.overnightHours)
    }

    // MARK: - Parse /var/db/diagnostics/logdata.statistics.{1,0}.jsonl

    private struct StatsAggregate {
        let daysCovered: Double
        let totalGB: Double
        let dailyAvgGB: Double
        let quarantineCount: Int
        let quarantineDetails: [String]
        let topEmitters: [ProcessLogShare]
        let overnightHours: [OvernightHourSummary]
    }

    private static func parseLogStatisticsJSONL() async -> StatsAggregate {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                var byProc: [String: Double] = [:]
                var nightByHour: [Int: [String: Double]] = [:]
                var totalBytes: Double = 0
                var minTS: Double = .greatestFiniteMagnitude
                var maxTS: Double = 0
                var quarantineCount = 0
                var quarantineDetails: [String] = []

                let paths = [
                    "/var/db/diagnostics/logdata.statistics.1.jsonl",
                    "/var/db/diagnostics/logdata.statistics.0.jsonl"
                ]

                let calendar = Calendar.current
                let df = DateFormatter()
                df.dateFormat = "MM-dd HH:mm"

                for path in paths {
                    guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
                    for rawLine in content.split(separator: "\n") {
                        guard let data = rawLine.data(using: .utf8),
                              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                        let ts = (obj["unixTime"] as? NSNumber)?.doubleValue
                        if let ts {
                            if ts < minTS { minTS = ts }
                            if ts > maxTS { maxTS = ts }
                        }

                        if let rec = obj["record"] as? String, rec.lowercased().contains("quarantine") {
                            quarantineCount += 1
                            let client = (obj["client"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? "unknown"
                            let mb = ((obj["sizeBytes"] as? NSNumber)?.doubleValue ?? 0) / (1024 * 1024)
                            let when = ts.map { df.string(from: Date(timeIntervalSince1970: $0)) } ?? ""
                            quarantineDetails.append("\(when) · \(client) (\(String(format: "%.1f", mb)) MB)")
                        }

                        if let plist = obj["processList"] as? [[String: Any]] {
                            let tb = (obj["totalBytes"] as? NSNumber)?.doubleValue ?? 0
                            totalBytes += tb
                            let hour = ts.map { calendar.component(.hour, from: Date(timeIntervalSince1970: $0)) }

                            for item in plist {
                                let procPath = (item["process"] as? String) ?? "unknown"
                                let shortName = URL(fileURLWithPath: procPath).lastPathComponent
                                let sb = (item["sizeBytes"] as? NSNumber)?.doubleValue ?? 0
                                byProc[shortName, default: 0] += sb

                                if let h = hour, h >= 0 && h < 6 {
                                    nightByHour[h, default: [:]][shortName, default: 0] += sb
                                }
                            }
                        }
                    }
                }

                let days = (maxTS > minTS) ? max(0.1, (maxTS - minTS) / 86400.0) : 1.0
                let totalGB = totalBytes / (1024 * 1024 * 1024)
                let dailyAvgGB = totalGB / max(days, 0.25)

                let sorted = byProc.sorted { $0.value > $1.value }.prefix(15).map { (name, bytes) in
                    ProcessLogShare(
                        processName: name,
                        sizeMB: bytes / (1024 * 1024),
                        sharePercent: totalBytes > 0 ? (bytes / totalBytes) * 100.0 : 0
                    )
                }

                var overnight: [OvernightHourSummary] = []
                for h in 0..<6 {
                    let hourMap = nightByHour[h] ?? [:]
                    let sumMB = hourMap.values.reduce(0, +) / (1024 * 1024)
                    let top = hourMap.sorted { $0.value > $1.value }.prefix(3)
                        .map { "\($0.key) (\(String(format: "%.0f", $0.value / (1024 * 1024)))M)" }
                        .joined(separator: ", ")
                    overnight.append(OvernightHourSummary(
                        hour: h,
                        logMB: sumMB,
                        topActivity: top.isEmpty ? "Quiet" : top
                    ))
                }

                continuation.resume(returning: StatsAggregate(
                    daysCovered: days,
                    totalGB: totalGB,
                    dailyAvgGB: dailyAvgGB,
                    quarantineCount: quarantineCount,
                    quarantineDetails: Array(quarantineDetails.suffix(8)),
                    topEmitters: sorted,
                    overnightHours: overnight
                ))
            }
        }
    }

    // MARK: - 4-Second Bounded Live Log Stream & Exact PID Spawn Rate

    private struct LiveSampleResult {
        let linesPerSec: Double
        let pidRatePerSec: Double
        let shellSpikes: Int
        let topLive: [ProcessLogShare]
    }

    private static func spawnMarkerPID() -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        let pid = p.processIdentifier
        p.waitUntilExit()
        return pid
    }

    private final class LockedLiveLogState: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [String: Int] = [:]
        private var totalLines = 0
        private var shellSpikes = 0
        private var buffer = ""
        private let maxLines: Int

        init(maxLines: Int) {
            self.maxLines = maxLines
        }

        func ingest(_ chunk: String) {
            lock.lock()
            buffer.append(chunk)
            let lines = buffer.components(separatedBy: "\n")
            if lines.count > 1 {
                for line in lines.dropLast() {
                    if totalLines >= maxLines { break }
                    totalLines += 1
                    if line.contains("process_is_plugin_host") {
                        shellSpikes += 1
                    }
                    let cols = line.split(maxSplits: 4, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
                    if cols.count >= 4, cols[0].hasPrefix("202") {
                        let procToken = String(cols[3])
                        let name = procToken.components(separatedBy: "[").first ?? procToken
                        counts[name, default: 0] += 1
                        if name == "bash" || name == "sh" {
                            shellSpikes += 1
                        }
                    }
                }
                buffer = lines.last ?? ""
            }
            lock.unlock()
        }

        func finish(elapsed: TimeInterval) -> (total: Int, spikes: Int, top: [ProcessLogShare]) {
            lock.lock()
            let total = totalLines
            let spikes = shellSpikes
            let top = counts.sorted { $0.value > $1.value }.prefix(10).map { (name, cnt) in
                ProcessLogShare(
                    processName: name,
                    sizeMB: Double(cnt) / elapsed,
                    sharePercent: total > 0 ? (Double(cnt) / Double(total)) * 100.0 : 0
                )
            }
            lock.unlock()
            return (total, spikes, top)
        }
    }

    private static func sampleLiveLogStreamAndPIDRate() async -> LiveSampleResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let pid0 = spawnMarkerPID()
                let start = Date()

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/log")
                proc.arguments = ["stream", "--style", "compact", "--info"]
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = FileHandle.nullDevice

                let state = LockedLiveLogState(maxLines: 25_000)
                let duration: TimeInterval = 3.8

                pipe.fileHandleForReading.readabilityHandler = { handle in
                    let data = handle.availableData
                    if data.isEmpty {
                        handle.readabilityHandler = nil
                        return
                    }
                    state.ingest(String(decoding: data, as: UTF8.self))
                }

                do {
                    try proc.run()
                    Thread.sleep(forTimeInterval: duration)
                    proc.terminate()
                    let pid = proc.processIdentifier
                    DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                        if proc.isRunning { kill(pid, SIGKILL) }
                    }
                    proc.waitUntilExit()
                } catch {
                    // Graceful fallback if log stream unavailable
                }
                pipe.fileHandleForReading.readabilityHandler = nil

                let elapsed = max(0.5, Date().timeIntervalSince(start))
                let pid1 = spawnMarkerPID()
                var delta = Int(pid1 - pid0)
                if delta < 0 { delta += 99_999 }
                let netPIDs = max(0, delta - 3)
                let pidRate = Double(netPIDs) / elapsed

                let summary = state.finish(elapsed: elapsed)

                continuation.resume(returning: LiveSampleResult(
                    linesPerSec: Double(summary.total) / elapsed,
                    pidRatePerSec: pidRate,
                    shellSpikes: summary.spikes,
                    topLive: summary.top
                ))
            }
        }
    }

    // MARK: - Daily Disk Writes Parser (Aggregated by Process, Exact Decimal GB, Last 7 Days)

    private static func parseRecentDiskWriteReports(maxDays: Int = 7) async -> [DailyDiskWriteReport] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let dir = "/Library/Logs/DiagnosticReports"
                guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else {
                    continuation.resume(returning: [])
                    return
                }
                let diskFiles = names
                    .filter { $0.hasPrefix("disk writes_") && $0.hasSuffix(".diag") }
                    .sorted(by: >)
                    .prefix(maxDays)

                var reports: [DailyDiskWriteReport] = []
                for fileName in diskFiles {
                    let path = (dir as NSString).appendingPathComponent(fileName)
                    guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
                    if let report = parseSingleDiskWriteDiag(fileName: fileName, content: content) {
                        reports.append(report)
                    }
                }
                continuation.resume(returning: reports)
            }
        }
    }

    private static func parseSingleDiskWriteDiag(fileName: String, content: String) -> DailyDiskWriteReport? {
        var stepMB = 10.49
        var rawStartTime = ""
        var rawEndTime = ""
        var currentProc: String?
        var aggregated: [String: (samples: Int, segments: Int)] = [:]

        for line in content.components(separatedBy: .newlines) {
            if line.hasPrefix("Date/Time:") && rawStartTime.isEmpty {
                rawStartTime = line.replacingOccurrences(of: "Date/Time:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("End time:") && rawEndTime.isEmpty {
                rawEndTime = line.replacingOccurrences(of: "End time:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Steps:") {
                if let range = line.range(of: "MB/step") {
                    let prefix = line[..<range.lowerBound]
                    if let numToken = prefix.split(whereSeparator: { $0 == "(" || $0 == "," || $0.isWhitespace }).last,
                       let parsed = Double(numToken), parsed > 0 {
                        stepMB = parsed
                    }
                }
            } else if line.hasPrefix("Powerstats for:") {
                let name = line.replacingOccurrences(of: "Powerstats for:", with: "").trimmingCharacters(in: .whitespaces)
                currentProc = name.isEmpty ? nil : name
            } else if line.hasPrefix("Num samples:"), let procName = currentProc {
                let raw = line.replacingOccurrences(of: "Num samples:", with: "").trimmingCharacters(in: .whitespaces)
                if let countStr = raw.split(separator: " ").first, let samples = Int(countStr) {
                    var entry = aggregated[procName] ?? (samples: 0, segments: 0)
                    entry.samples += samples
                    entry.segments += 1
                    aggregated[procName] = entry
                }
                currentProc = nil
            }
        }

        // Convert decimal MB/step strictly to decimal GB (/ 1000.0) matching macOS Finder & Apple SI standard
        var totalAllSamples = 0
        var writers: [DailyDiskWriter] = aggregated.map { (procName, stat) in
            totalAllSamples += stat.samples
            let gb = (Double(stat.samples) * stepMB) / 1000.0
            return DailyDiskWriter(
                id: "\(fileName)::\(procName)",
                processName: procName,
                writtenGB: gb,
                samples: stat.samples,
                segmentCount: stat.segments
            )
        }
        writers.sort {
            if $0.samples != $1.samples { return $0.samples > $1.samples }
            return $0.processName.localizedCaseInsensitiveCompare($1.processName) == .orderedAscending
        }

        let startShort = formatDiagTimestamp(rawStartTime)
        let endShort = formatDiagTimestamp(rawEndTime)
        let fallbackDate = extractShortDateFromFilename(fileName)
        let shortDate = endShort.isEmpty ? fallbackDate : String(endShort.prefix(5))
        let rangeLabel: String = {
            if !startShort.isEmpty && !endShort.isEmpty {
                return "\(startShort) ~ \(endShort)"
            }
            return fallbackDate
        }()

        return DailyDiskWriteReport(
            id: fileName,
            startTimeText: startShort,
            endTimeText: endShort,
            dateRangeLabel: rangeLabel,
            shortDateLabel: shortDate,
            stepMB: stepMB,
            totalWrittenGB: (Double(totalAllSamples) * stepMB) / 1000.0,
            writers: Array(writers.prefix(15))
        )
    }

    /// Formats `"2026-12-06 22:02:10.000 +0800"` -> `"12-06 22:02"`.
    private static func formatDiagTimestamp(_ raw: String) -> String {
        let parts = raw.split(separator: " ")
        guard parts.count >= 2 else { return "" }
        let datePart = String(parts[0]) // 2026-12-06
        let timePart = String(parts[1]) // 22:02:10.000
        let mmdd = datePart.count >= 10 ? String(datePart.dropFirst(5).prefix(5)) : datePart
        let hhmm = timePart.count >= 5 ? String(timePart.prefix(5)) : timePart
        return "\(mmdd) \(hhmm)"
    }

    /// Extracts `"12-07"` from `"disk writes_2026-12-07-220220_Mac.diag"`.
    private static func extractShortDateFromFilename(_ fileName: String) -> String {
        let stripped = fileName.replacingOccurrences(of: "disk writes_", with: "")
        if stripped.count >= 10 {
            return String(stripped.dropFirst(5).prefix(5))
        }
        return fileName
    }

    private static func checkDiagnosticsFolderSizes() async -> (persistMB: Double, specialMB: Double) {
        let res = await SafeShellRunner.run("/usr/bin/du", args: ["-sk", "/var/db/diagnostics/Persist", "/var/db/diagnostics/Special"], timeout: 3)
        var persistMB = 0.0
        var specialMB = 0.0
        for line in res.stdout.components(separatedBy: .newlines) {
            let cols = line.split(whereSeparator: { $0.isWhitespace })
            guard cols.count >= 2, let kb = Double(cols[0]) else { continue }
            if cols[1].contains("Persist") { persistMB = kb / 1024.0 }
            else if cols[1].contains("Special") { specialMB = kb / 1024.0 }
        }
        return (persistMB, specialMB)
    }
}
