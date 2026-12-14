import Foundation
import AppKit

public enum LogForensicsProbe {
    public static func collect() async -> (LogForensicsInfo, [OvernightHourSummary]) {
        async let statsTask = parseLogStatisticsJSONL()
        async let liveTask = sampleLiveLogStreamAndPIDRate()
        async let diskReportsTask = parseRecentDiskWriteReports(maxDays: 7)
        async let diskAlertsTask = parseDiskWriteViolationAlerts(maxFiles: 30)
        async let folderSizesTask = checkDiagnosticsFolderSizes()

        let stats = await statsTask
        let live = await liveTask
        let diskReports = await diskReportsTask
        let diskAlerts = await diskAlertsTask
        let folderSizes = await folderSizesTask

        let shipItLoops = await detectShipItUpdaterLoops(recentReports: diskReports, alerts: diskAlerts)
        let persistentWriters = aggregatePersistentWriters(
            reports: diskReports,
            alerts: diskAlerts,
            shipItLoops: shipItLoops
        )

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
            persistentDiskWriters: persistentWriters,
            diskWriteAlerts: diskAlerts,
            shipItLoops: shipItLoops,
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

    // MARK: - Daily Disk Writes Parser (Coalition-Aware, Aggregated by Process, Exact Decimal GB, Last 7 Days)

    private struct CoalitionSlice {
        let samples: Int
        let bundleID: String?
        let numericID: String?
    }

    private struct RawPowerstatSection {
        let processName: String
        let identifier: String?
        let totalSamples: Int
        let coalitions: [CoalitionSlice]
    }

    /// Archive / installer / updater utilities whose disk writes belong to the spawning app's Resource Coalition.
    private static let attributableChildUtilities: Set<String> = [
        "ditto", "shipit", "copy-helper", "unzip", "bsdtar",
        "wetypeinstaller", "wetypeupdater", "autoupdate"
    ]

    /// System daemons where large writes (e.g. Time Machine backup, iCloud Photos sync, Spotlight) are expected OS work.
    private static let expectedSystemWriters: Set<String> = [
        "backupd", "diskimagesiod", "cloudphotod", "cloudd", "photolibraryd",
        "mds_stores", "mds", "corespotlightd", "mediaanalysisd", "photoanalysisd",
        "anecompilerservice", "lsd", "softwareupdated", "mobileassetd",
        "installer", "installd", "kernel_task", "logd", "biomeagent",
        "spotlightknowledged", "knowledgeconstructiond", "time machine"
    ]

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

        var rawSections: [RawPowerstatSection] = []
        var curName: String?
        var curIdent: String?
        var curCoalitions: [CoalitionSlice] = []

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
                curName = name.isEmpty ? nil : name
                curIdent = nil
                curCoalitions = []
            } else if curName != nil && line.hasPrefix("Identifier:") {
                let id = line.replacingOccurrences(of: "Identifier:", with: "").trimmingCharacters(in: .whitespaces)
                if !id.isEmpty { curIdent = id }
            } else if curName != nil && line.hasPrefix("Resource Coalition:") {
                let rawCoal = line.replacingOccurrences(of: "Resource Coalition:", with: "").trimmingCharacters(in: .whitespaces)
                curCoalitions = parseCoalitionSlices(rawCoal)
            } else if line.hasPrefix("Num samples:"), let procName = curName {
                let raw = line.replacingOccurrences(of: "Num samples:", with: "").trimmingCharacters(in: .whitespaces)
                if let countStr = raw.split(separator: " ").first, let samples = Int(countStr), samples > 0 {
                    rawSections.append(RawPowerstatSection(
                        processName: procName,
                        identifier: curIdent,
                        totalSamples: samples,
                        coalitions: curCoalitions
                    ))
                }
                curName = nil
                curIdent = nil
                curCoalitions = []
            }
        }

        let totalAllSamples = rawSections.reduce(0) { $0 + $1.totalSamples }

        // Pass 1: Build Resource Coalition -> Primary Owner App map (handles both named bundles and numeric-only coalition IDs)
        struct OwnerCandidate {
            let processName: String
            let bundleID: String
            let priorityScore: Int // non-helper primary apps outrank helpers
        }
        var ownerByBundle: [String: OwnerCandidate] = [:]
        var ownerByNumericID: [String: OwnerCandidate] = [:]

        for sec in rawSections {
            let lowerName = sec.processName.lowercased()
            if attributableChildUtilities.contains(lowerName) { continue }
            guard let resolvedBundle = sec.identifier ?? sec.coalitions.compactMap({ $0.bundleID }).first else { continue }
            let lowerBundle = resolvedBundle.lowercased()
            let isHelper = lowerName.contains("helper") || lowerBundle.contains(".helper") || lowerName.contains("plugin") || lowerName.contains("renderer")
            let score = (isHelper ? 0 : 1_000_000) + sec.totalSamples
            let candidate = OwnerCandidate(processName: sec.processName, bundleID: resolvedBundle, priorityScore: score)

            if let existing = ownerByBundle[lowerBundle] {
                if candidate.priorityScore > existing.priorityScore {
                    ownerByBundle[lowerBundle] = candidate
                }
            } else {
                ownerByBundle[lowerBundle] = candidate
            }

            for slice in sec.coalitions {
                if let qBundle = slice.bundleID?.lowercased() {
                    if let existing = ownerByBundle[qBundle] {
                        if candidate.priorityScore > existing.priorityScore {
                            ownerByBundle[qBundle] = OwnerCandidate(processName: sec.processName, bundleID: slice.bundleID ?? resolvedBundle, priorityScore: score)
                        }
                    } else {
                        ownerByBundle[qBundle] = OwnerCandidate(processName: sec.processName, bundleID: slice.bundleID ?? resolvedBundle, priorityScore: score)
                    }
                }
                if let numID = slice.numericID {
                    if let existing = ownerByNumericID[numID] {
                        if candidate.priorityScore > existing.priorityScore {
                            ownerByNumericID[numID] = candidate
                        }
                    } else {
                        ownerByNumericID[numID] = candidate
                    }
                }
            }
        }

        // Pass 2: Aggregate process samples & attribute utility child writes (e.g. ditto/ShipIt) to their spawning app
        struct AggBucket {
            var samples: Int = 0
            var segments: Int = 0
            var bundleID: String?
            var childSamples: [String: Int] = [:]
        }
        var aggregated: [String: AggBucket] = [:]

        for sec in rawSections {
            let lowerName = sec.processName.lowercased()
            if attributableChildUtilities.contains(lowerName) && !sec.coalitions.isEmpty {
                var remaining = sec.totalSamples
                for slice in sec.coalitions {
                    var matchedOwner: OwnerCandidate?
                    if let qBundle = slice.bundleID?.lowercased() {
                        matchedOwner = ownerByBundle[qBundle]
                        if matchedOwner == nil && !qBundle.hasPrefix("com.apple.") {
                            let friendly = friendlyNameFromBundleID(slice.bundleID ?? qBundle)
                            matchedOwner = OwnerCandidate(processName: friendly, bundleID: slice.bundleID ?? qBundle, priorityScore: slice.samples)
                        }
                    }
                    if matchedOwner == nil, let numID = slice.numericID {
                        matchedOwner = ownerByNumericID[numID]
                    }

                    if let owner = matchedOwner,
                       owner.processName.lowercased() != lowerName,
                       !owner.bundleID.lowercased().hasPrefix("com.apple.package-script") {
                        let attr = min(slice.samples, remaining)
                        if attr > 0 {
                            var bucket = aggregated[owner.processName] ?? AggBucket()
                            bucket.samples += attr
                            if bucket.bundleID == nil { bucket.bundleID = owner.bundleID }
                            bucket.childSamples[sec.processName, default: 0] += attr
                            aggregated[owner.processName] = bucket
                            remaining -= attr
                        }
                    }
                }
                if remaining > 0 {
                    var bucket = aggregated[sec.processName] ?? AggBucket()
                    bucket.samples += remaining
                    bucket.segments += 1
                    if bucket.bundleID == nil { bucket.bundleID = sec.identifier }
                    aggregated[sec.processName] = bucket
                }
            } else {
                var bucket = aggregated[sec.processName] ?? AggBucket()
                bucket.samples += sec.totalSamples
                bucket.segments += 1
                if bucket.bundleID == nil {
                    bucket.bundleID = sec.identifier ?? sec.coalitions.compactMap({ $0.bundleID }).first
                }
                aggregated[sec.processName] = bucket
            }
        }

        // Convert decimal MB/step strictly to decimal GB (/ 1000.0) matching macOS Finder & Apple SI standard
        var writers: [DailyDiskWriter] = aggregated.map { (procName, stat) in
            let gb = (Double(stat.samples) * stepMB) / 1000.0
            let children: [AttributedChildWrite] = stat.childSamples
                .map { (childName, cSamples) in
                    AttributedChildWrite(
                        processName: childName,
                        writtenGB: (Double(cSamples) * stepMB) / 1000.0,
                        samples: cSamples
                    )
                }
                .sorted { $0.samples > $1.samples }

            return DailyDiskWriter(
                id: "\(fileName)::\(procName)",
                processName: procName,
                writtenGB: gb,
                samples: stat.samples,
                segmentCount: max(1, stat.segments),
                coalitionBundleID: stat.bundleID,
                attributedChildren: children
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

    /// Parses `"1296 samples \"com.google.antigravity\"(836), 83 samples 20421"` into structured slices.
    private static func parseCoalitionSlices(_ raw: String) -> [CoalitionSlice] {
        var result: [CoalitionSlice] = []
        for part in raw.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let tokens = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard tokens.count >= 3, let samples = Int(tokens[0]) else { continue }
            let rest = String(tokens[2]).trimmingCharacters(in: .whitespaces)

            var bundleID: String?
            var numericID: String?

            if let firstQuote = rest.firstIndex(of: "\""),
               let secondQuote = rest[rest.index(after: firstQuote)...].firstIndex(of: "\"") {
                let b = String(rest[rest.index(after: firstQuote)..<secondQuote])
                if !b.isEmpty { bundleID = b }
                let afterQuote = String(rest[rest.index(after: secondQuote)...])
                if let openP = afterQuote.firstIndex(of: "("),
                   let closeP = afterQuote[afterQuote.index(after: openP)...].firstIndex(of: ")") {
                    let digits = String(afterQuote[afterQuote.index(after: openP)..<closeP]).trimmingCharacters(in: .whitespaces)
                    if !digits.isEmpty && digits.allSatisfy(\.isNumber) {
                        numericID = digits
                    }
                }
            } else if rest.allSatisfy(\.isNumber) {
                numericID = rest
            }

            result.append(CoalitionSlice(samples: samples, bundleID: bundleID, numericID: numericID))
        }
        return result
    }

    private static func friendlyNameFromBundleID(_ bundleID: String) -> String {
        let last = bundleID.split(separator: ".").last.map(String.init) ?? bundleID
        guard let first = last.first else { return bundleID }
        return first.uppercased() + last.dropFirst()
    }

    // MARK: - Single-Process Disk Write Violation Alerts (Event: disk writes)

    private static func parseDiskWriteViolationAlerts(maxFiles: Int = 30) async -> [DiskWriteAlertSummary] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let fm = FileManager.default
                let dirs = [
                    "/Library/Logs/DiagnosticReports",
                    "\(NSHomeDirectory())/Library/Logs/DiagnosticReports"
                ]

                var candidates: [(name: String, path: String, modDate: Date)] = []
                for dir in dirs {
                    guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
                    for name in names {
                        let lower = name.lowercased()
                        guard lower.hasSuffix(".diag"),
                              !lower.hasPrefix("disk writes_"),
                              !lower.contains("cpu_resource") else { continue }
                        let path = (dir as NSString).appendingPathComponent(name)
                        guard let attrs = try? fm.attributesOfItem(atPath: path),
                              let mod = attrs[.modificationDate] as? Date else { continue }
                        candidates.append((name, path, mod))
                    }
                }
                candidates.sort { $0.modDate > $1.modDate }

                var alerts: [DiskWriteAlertSummary] = []
                for cand in candidates.prefix(80) {
                    if alerts.count >= maxFiles { break }
                    if let parsed = parseSingleViolationDiag(fileName: cand.name, path: cand.path, modifiedAt: cand.modDate) {
                        alerts.append(parsed)
                    }
                }
                continuation.resume(returning: alerts)
            }
        }
    }

    private static func parseSingleViolationDiag(fileName: String, path: String, modifiedAt: Date) -> DiskWriteAlertSummary? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        // Read first 24 KB: covers full header, Heaviest stack, and top Powerstats branch
        guard let data = try? fh.read(upToCount: 24_576),
              let snippet = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            return nil
        }

        let lines = snippet.components(separatedBy: .newlines)
        var isDiskWriteEvent = false
        var command = ""
        var bundleID: String?
        var coalitionLabel: String?
        var appVersion: String?
        var rawStart = ""
        var rawEnd = ""
        var writesMB: Double = 0
        var durationSeconds: Double = 0
        var avgKBPerSec: Double = 0

        var inHeaviest = false
        var heaviestLines: [String] = []

        for line in lines {
            if line.hasPrefix("Event:") {
                if line.lowercased().contains("disk writes") {
                    isDiskWriteEvent = true
                } else {
                    return nil
                }
            } else if line.hasPrefix("Command:") && command.isEmpty {
                command = line.replacingOccurrences(of: "Command:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Identifier:") && bundleID == nil {
                let v = line.replacingOccurrences(of: "Identifier:", with: "").trimmingCharacters(in: .whitespaces)
                if !v.isEmpty { bundleID = v }
            } else if line.hasPrefix("Version:") && appVersion == nil {
                let v = line.replacingOccurrences(of: "Version:", with: "").trimmingCharacters(in: .whitespaces)
                if !v.isEmpty { appVersion = v }
            } else if line.hasPrefix("Resource Coalition:") && coalitionLabel == nil {
                let v = line.replacingOccurrences(of: "Resource Coalition:", with: "").trimmingCharacters(in: .whitespaces)
                if let q1 = v.firstIndex(of: "\""),
                   let q2 = v[v.index(after: q1)...].firstIndex(of: "\"") {
                    coalitionLabel = String(v[v.index(after: q1)..<q2])
                } else if !v.isEmpty {
                    coalitionLabel = v
                }
            } else if line.hasPrefix("Date/Time:") && rawStart.isEmpty {
                rawStart = line.replacingOccurrences(of: "Date/Time:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("End time:") && rawEnd.isEmpty {
                rawEnd = line.replacingOccurrences(of: "End time:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Writes:") {
                let body = line.replacingOccurrences(of: "Writes:", with: "").trimmingCharacters(in: .whitespaces)
                if let mb = extractLeadingDouble(body) { writesMB = mb }
                if let overRange = body.range(of: "over ") {
                    if let sec = extractLeadingDouble(String(body[overRange.upperBound...])) {
                        durationSeconds = sec
                    }
                }
                if let paren = body.firstIndex(of: "(") {
                    if let kbps = extractLeadingDouble(String(body[body.index(after: paren)...])) {
                        avgKBPerSec = kbps
                    }
                }
            } else if line.hasPrefix("Writes caused:") && writesMB == 0 {
                let body = line.replacingOccurrences(of: "Writes caused:", with: "").trimmingCharacters(in: .whitespaces)
                if let mb = extractLeadingDouble(body) { writesMB = mb }
            } else if line.hasPrefix("Duration:") && durationSeconds == 0 {
                let body = line.replacingOccurrences(of: "Duration:", with: "").trimmingCharacters(in: .whitespaces)
                if let sec = extractLeadingDouble(body) { durationSeconds = sec }
            } else if line.hasPrefix("Heaviest stack") {
                inHeaviest = true
            } else if inHeaviest {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.isEmpty || line.hasPrefix("Powerstats for:") {
                    inHeaviest = false
                } else if heaviestLines.count < 25 {
                    heaviestLines.append(t)
                }
            }
        }

        guard isDiskWriteEvent else { return nil }
        if command.isEmpty {
            command = fileName.components(separatedBy: "_").first ?? fileName
        }
        if avgKBPerSec == 0 && durationSeconds > 0 && writesMB > 0 {
            avgKBPerSec = (writesMB * 1000.0) / durationSeconds
        }

        let (pattern, labelZH, labelEN, stackHint) = classifyDiskWriteStack(
            heaviestLines: heaviestLines,
            fullSnippet: snippet,
            command: command
        )

        return DiskWriteAlertSummary(
            id: path,
            fileName: fileName,
            path: path,
            command: command,
            bundleID: bundleID,
            coalitionLabel: coalitionLabel,
            appVersion: appVersion,
            startTimeText: formatDiagTimestamp(rawStart),
            endTimeText: formatDiagTimestamp(rawEnd),
            writesMB: writesMB,
            durationSeconds: durationSeconds,
            avgKBPerSec: avgKBPerSec,
            heaviestStackHint: stackHint,
            suspectedPattern: pattern,
            patternLabelZH: labelZH,
            patternLabelEN: labelEN,
            modifiedAt: modifiedAt
        )
    }

    private static func extractLeadingDouble(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        var buf = ""
        for ch in trimmed {
            if ch.isNumber || ch == "." { buf.append(ch) }
            else { break }
        }
        return Double(buf)
    }

    private static func classifyDiskWriteStack(
        heaviestLines: [String],
        fullSnippet: String,
        command: String
    ) -> (pattern: String, labelZH: String, labelEN: String, hint: String) {
        let joinedHeaviest = heaviestLines.joined(separator: "\n")
        let lowerHeaviest = joinedHeaviest.lowercased()
        let lowerSnippet = fullSnippet.lowercased()

        // Extract meaningful symbolic frames (skip generic pthread / dyld / kernel syscall wrappers)
        let ignoredPrefixes = ["thread_start", "_pthread_", "start ", "start_wqthread", "_dispatch_worker", "_dispatch_root", "_dispatch_lane", "_dispatch_client", "_dispatch_call_block", "???", "write", "__write", "pwrite", "__fcntl", "__open", "__unlink"]
        var meaningfulFrames: [String] = []
        for raw in heaviestLines {
            // Line format: "154  leveldb::TableBuilder::Flush() + 256 (WeType + ...)"
            let parts = raw.split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard parts.count == 2 else { continue }
            var sym = String(parts[1]).trimmingCharacters(in: .whitespaces)
            if let plusRange = sym.range(of: " + ") {
                sym = String(sym[..<plusRange.lowerBound])
            }
            sym = sym.replacingOccurrences(of: "(anonymous namespace)::", with: "")
            if let paren = sym.firstIndex(of: "("), !sym.hasPrefix("void*") {
                sym = String(sym[..<paren])
            }
            sym = sym.trimmingCharacters(in: .whitespaces)
            let lowerSym = sym.lowercased()
            if sym.isEmpty || ignoredPrefixes.contains(where: { lowerSym == $0 || lowerSym.hasPrefix($0 + " ") || lowerSym.hasPrefix($0) }) || lowerSym.contains("thread_proxy") {
                continue
            }
            if sym.count > 56 { sym = String(sym.prefix(53)) + "..." }
            if !meaningfulFrames.contains(sym) {
                meaningfulFrames.append(sym)
            }
        }
        let defaultHint: String = {
            guard let first = meaningfulFrames.first else { return "\(command) → write()" }
            if let last = meaningfulFrames.last, last != first {
                return "\(first) → \(last)"
            }
            return first
        }()

        if lowerHeaviest.contains("leveldb::") || lowerHeaviest.contains("backgroundcompaction") || lowerHeaviest.contains("rocksdb::") {
            return ("leveldb_compaction", "LevelDB/LSM 后台压缩写放大", "LevelDB/LSM Compaction Amplification", defaultHint)
        }
        if lowerHeaviest.contains("bomcopiercopyfrompkzip") || lowerHeaviest.contains("_copyfrompkzip") || lowerHeaviest.contains("ssziparchive") || lowerHeaviest.contains("mz_zip") || lowerHeaviest.contains("archive_write") {
            return ("zip_extract_loop", "压缩包反复解压/打包写入", "Repeated Zip Extraction / Archiving", defaultHint)
        }
        if (lowerHeaviest.contains("electron framework") && (lowerSnippet.contains("squirrel") || lowerSnippet.contains("shipit") || lowerSnippet.contains("_dispatch_disk_perform")))
            || lowerHeaviest.contains("squirrel") || lowerHeaviest.contains("shipit") {
            return ("updater_download", "自动更新器后台反复写入缓存", "Auto-Updater Staging Loop", defaultHint)
        }
        if lowerHeaviest.contains("sqlite3") || lowerHeaviest.contains("pager_write") || lowerHeaviest.contains("wcdb") {
            return ("sqlite_write", "SQLite 数据库高频落盘", "High-Frequency SQLite Commits", defaultHint)
        }
        if lowerHeaviest.contains("mars::xlog") || lowerHeaviest.contains("xloggerappender") {
            return ("xlog_logging", "客户端运行日志高频刷盘", "High-Volume Client Logging", defaultHint)
        }
        if lowerHeaviest.contains("serializetommap") || lowerHeaviest.contains("usersyllableidxdict") {
            return ("mmap_rebuild", "词库内存映射索引重建", "Mmap Index Rebuild", defaultHint)
        }
        return ("unknown", "高频文件写入超限", "Excessive File Writes", defaultHint)
    }

    // MARK: - Universal Electron / Squirrel ShipIt Auto-Update Loop Detector

    public struct ShipItLogStats: Sendable {
        public let totalRequests: Int
        public let requestsLast24h: Int
        public let requestsLast7d: Int
        public let totalCompleted: Int
        public let latestRequestDate: Date?
        public let latestRequestText: String
        public let latestCompletedDate: Date?

        public var isActiveLoop: Bool {
            guard requestsLast24h >= 4, let lastReq = latestRequestDate else { return false }
            if let lastDone = latestCompletedDate, lastDone >= lastReq { return false }
            return true
        }
    }

    public static func analyzeShipItLogContent(_ logContent: String, now: Date = Date()) -> ShipItLogStats {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"

        let cutoff24h = now.addingTimeInterval(-86_400)
        let cutoff7d = now.addingTimeInterval(-7 * 86_400)

        var totalReqs = 0
        var reqs24h = 0
        var reqs7d = 0
        var totalCompleted = 0
        var latestReqDate: Date?
        var latestReqText = ""
        var latestCompletedDate: Date?

        for line in logContent.components(separatedBy: .newlines) {
            let isInstallReq = line.contains("Detected this as an install request")
            let isCompleted = line.contains("Installation completed successfully")
            guard isInstallReq || isCompleted, line.count >= 19 else { continue }
            let tsPrefix = String(line.prefix(19))
            let parsedDate = df.date(from: tsPrefix)

            if isInstallReq {
                totalReqs += 1
                if let d = parsedDate {
                    if d >= cutoff24h { reqs24h += 1 }
                    if d >= cutoff7d { reqs7d += 1 }
                    if latestReqDate == nil || d > latestReqDate! {
                        latestReqDate = d
                        latestReqText = tsPrefix
                    }
                }
            } else if isCompleted {
                totalCompleted += 1
                if let d = parsedDate {
                    if latestCompletedDate == nil || d > latestCompletedDate! {
                        latestCompletedDate = d
                    }
                }
            }
        }

        return ShipItLogStats(
            totalRequests: totalReqs,
            requestsLast24h: reqs24h,
            requestsLast7d: reqs7d,
            totalCompleted: totalCompleted,
            latestRequestDate: latestReqDate,
            latestRequestText: latestReqText,
            latestCompletedDate: latestCompletedDate
        )
    }

    private static func detectShipItUpdaterLoops(
        recentReports: [DailyDiskWriteReport],
        alerts: [DiskWriteAlertSummary]
    ) async -> [ShipItLoopFinding] {
        let runningBundles: Set<String> = await MainActor.run {
            Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let fm = FileManager.default
                let cachesDir = "\(NSHomeDirectory())/Library/Caches"
                guard let entries = try? fm.contentsOfDirectory(atPath: cachesDir) else {
                    continuation.resume(returning: [])
                    return
                }

                let now = Date()
                var findings: [ShipItLoopFinding] = []

                for entry in entries where entry.hasSuffix(".ShipIt") {
                    let bundleID = String(entry.dropLast(".ShipIt".count))
                    guard !bundleID.isEmpty else { continue }
                    let shipItDir = "\(cachesDir)/\(entry)"
                    let logPath = "\(shipItDir)/ShipIt_stderr.log"
                    guard fm.fileExists(atPath: logPath),
                          let logContent = readTailOrFullUTF8(atPath: logPath, maxBytes: 4_194_304) else { continue }

                    let stats = analyzeShipItLogContent(logContent, now: now)
                    guard stats.isActiveLoop else { continue }

                    let totalReqs = stats.totalRequests
                    let reqs24h = stats.requestsLast24h
                    let reqs7d = stats.requestsLast7d
                    let totalCompleted = stats.totalCompleted
                    let latestReqText = stats.latestRequestText

                    // Inspect ShipItState.plist for target & pending app versions
                    var targetAppPath = "/Applications/\(friendlyNameFromBundleID(bundleID)).app"
                    var updateBundlePath: String?
                    let statePlistPath = "\(shipItDir)/ShipItState.plist"
                    if let plistData = fm.contents(atPath: statePlistPath),
                       let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] {
                        if let tStr = plist["targetBundleURL"] as? String, let u = URL(string: tStr) {
                            targetAppPath = u.path
                        }
                        if let uStr = plist["updateBundleURL"] as? String, let u = URL(string: uStr) {
                            updateBundlePath = u.path
                        }
                    }

                    let appName = URL(fileURLWithPath: targetAppPath).deletingPathExtension().lastPathComponent
                    let installedVer = readAppShortVersion(appBundlePath: targetAppPath)
                    let pendingVer = updateBundlePath.flatMap { readAppShortVersion(appBundlePath: $0) }

                    // Measure staged payload (update.zip + extracted update app)
                    let zipPath = "\(cachesDir)/\(bundleID)/update.zip"
                    let zipBytes = ((try? fm.attributesOfItem(atPath: zipPath)[.size]) as? NSNumber)?.doubleValue ?? 0
                    let appDirMB = updateBundlePath.map { fastDirSizeMB($0) } ?? 0
                    let stagedMB = (zipBytes / 1_000_000.0) + appDirMB

                    // Prefer real measured coalition daily write from recentReports when available
                    let lowerBundle = bundleID.lowercased()
                    var measuredDayGBs: [Double] = []
                    for rep in recentReports {
                        if let matched = rep.writers.first(where: { $0.coalitionBundleID?.lowercased() == lowerBundle || $0.processName.lowercased() == appName.lowercased() }),
                           matched.writtenGB >= 4.0 {
                            measuredDayGBs.append(matched.writtenGB)
                        }
                    }

                    let estimatedCycleGB: Double = {
                        if !measuredDayGBs.isEmpty {
                            let avgDay = measuredDayGBs.reduce(0, +) / Double(measuredDayGBs.count)
                            return max(0.35, avgDay / Double(max(1, min(24, reqs24h))))
                        }
                        // Fallback: zip download/copy (~2x zip) + ditto unzip (appDirMB)
                        let fallback = ((zipBytes * 2.0) / 1_000_000_000.0) + (appDirMB / 1000.0)
                        return max(0.5, fallback)
                    }()

                    let estDailyGB = !measuredDayGBs.isEmpty
                        ? (measuredDayGBs.reduce(0, +) / Double(measuredDayGBs.count))
                        : (estimatedCycleGB * Double(reqs24h))
                    let estLifetimeGB = estimatedCycleGB * Double(totalReqs)

                    findings.append(ShipItLoopFinding(
                        id: "shipit.\(lowerBundle)",
                        bundleID: bundleID,
                        appName: appName,
                        targetAppPath: targetAppPath,
                        installedVersion: installedVer,
                        pendingVersion: pendingVer,
                        requestsLast24h: reqs24h,
                        requestsLast7d: reqs7d,
                        totalHistoricalRequests: totalReqs,
                        totalCompletedInstalls: totalCompleted,
                        lastRequestTimeText: latestReqText,
                        stagedPayloadMB: stagedMB,
                        estimatedDailyWasteGB: estDailyGB,
                        estimatedLifetimeWasteGB: estLifetimeGB,
                        shipItLogPath: logPath,
                        shipItCacheDir: shipItDir,
                        isAppCurrentlyRunning: runningBundles.contains(lowerBundle)
                    ))
                }

                findings.sort { $0.estimatedDailyWasteGB > $1.estimatedDailyWasteGB }
                continuation.resume(returning: findings)
            }
        }
    }

    private static func readTailOrFullUTF8(atPath path: String, maxBytes: Int) -> String? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        if fileSize > maxBytes {
            try? fh.seek(toOffset: UInt64(fileSize - maxBytes))
        }
        guard let data = try? fh.readToEnd() else { return nil }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii)
    }

    private static func readAppShortVersion(appBundlePath: String) -> String? {
        let infoPlist = "\(appBundlePath)/Contents/Info.plist"
        guard let data = FileManager.default.contents(atPath: infoPlist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return dict["CFBundleShortVersionString"] as? String
    }

    private static func fastDirSizeMB(_ path: String) -> Double {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/du")
        proc.arguments = ["-sk", path]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let deadline = Date().addingTimeInterval(1.5)
            while proc.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.03)
            }
            if proc.isRunning { proc.terminate() }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            if let first = text.split(whereSeparator: { $0.isWhitespace }).first, let kb = Double(first) {
                return (kb * 1024.0) / 1_000_000.0
            }
        } catch {}
        return 0
    }

    // MARK: - 7-Day Persistent Disk Writer Aggregator

    private static func aggregatePersistentWriters(
        reports: [DailyDiskWriteReport],
        alerts: [DiskWriteAlertSummary],
        shipItLoops: [ShipItLoopFinding]
    ) -> [PersistentDiskWriter] {
        guard !reports.isEmpty else { return [] }

        struct Track {
            var displayName: String
            var bundleID: String?
            var dailyGBByReportIndex: [Int: Double] = [:]
            var totalGB: Double = 0
            var childContributionGB: Double = 0
            var childNames: Set<String> = []
        }

        var map: [String: Track] = [:]
        for (idx, rep) in reports.enumerated() {
            for w in rep.writers {
                let key = (w.coalitionBundleID?.lowercased()).flatMap { $0.isEmpty ? nil : $0 } ?? w.processName.lowercased()
                var t = map[key] ?? Track(displayName: w.processName, bundleID: w.coalitionBundleID)
                // Prefer friendly display name containing localized label or shorter non-empty name
                if w.processName.count > t.displayName.count && w.processName.contains("(") {
                    t.displayName = w.processName
                }
                if t.bundleID == nil { t.bundleID = w.coalitionBundleID }
                t.dailyGBByReportIndex[idx, default: 0] += w.writtenGB
                t.totalGB += w.writtenGB
                for c in w.attributedChildren {
                    t.childContributionGB += c.writtenGB
                    t.childNames.insert(c.processName)
                }
                map[key] = t
            }
        }

        let coveredDays = reports.count
        var list: [PersistentDiskWriter] = []

        for (key, t) in map {
            guard t.totalGB >= 4.0 else { continue }
            let dayVals = (0..<coveredDays).map { t.dailyGBByReportIndex[$0] ?? 0.0 }
            let activeDays = dayVals.filter { $0 >= 1.0 }.count
            let highDays = dayVals.filter { $0 >= 8.0 }.count
            let peakDay = dayVals.max() ?? 0.0
            let latestDay = dayVals.first ?? 0.0

            var consecutiveHigh = 0
            for v in dayVals {
                if v >= 8.0 { consecutiveHigh += 1 }
                else { break }
            }

            let lowerDisp = t.displayName.lowercased()
            let isSystem = expectedSystemWriters.contains(where: { lowerDisp == $0 || lowerDisp.hasPrefix($0 + " ") })
                || (t.bundleID?.lowercased().hasPrefix("com.apple.") ?? false)

            // Enrich root cause from ShipIt loops first, then single-process violation alerts
            var causeZH: String?
            var causeEN: String?
            var evidence: [String] = []

            if let bundle = t.bundleID?.lowercased(),
               let loop = shipItLoops.first(where: { $0.bundleID.lowercased() == bundle }) {
                causeZH = "自动更新每小时循环解压 (\(loop.requestsLast24h) 次/24h)"
                causeEN = "Hourly updater loop (\(loop.requestsLast24h)x/24h)"
                evidence.append(loop.shipItLogPath)
            }

            let matchingAlerts = alerts.filter { a in
                if let b = t.bundleID?.lowercased() {
                    if a.bundleID?.lowercased() == b || a.coalitionLabel?.lowercased() == b { return true }
                }
                let cmdL = a.command.lowercased()
                return lowerDisp == cmdL || lowerDisp.hasPrefix(cmdL + " ")
            }
            if causeZH == nil, let topAlert = matchingAlerts.first(where: { $0.suspectedPattern != "unknown" }) ?? matchingAlerts.first {
                causeZH = topAlert.patternLabelZH
                causeEN = topAlert.patternLabelEN
            }
            for a in matchingAlerts.prefix(3) {
                if !evidence.contains(a.path) { evidence.append(a.path) }
            }

            list.append(PersistentDiskWriter(
                id: key,
                displayName: t.displayName,
                bundleID: t.bundleID,
                totalGB: t.totalGB,
                activeDays: activeDays,
                highWriteDays: highDays,
                consecutiveHighDays: consecutiveHigh,
                peakDayGB: peakDay,
                latestDayGB: latestDay,
                coveredDays: coveredDays,
                childContributionGB: t.childContributionGB,
                childProcessNames: Array(t.childNames).sorted(),
                isSystemExpected: isSystem,
                rootCauseTagZH: causeZH,
                rootCauseTagEN: causeEN,
                evidencePaths: evidence
            ))
        }

        list.sort {
            if $0.totalGB != $1.totalGB { return $0.totalGB > $1.totalGB }
            return $0.displayName < $1.displayName
        }
        return Array(list.prefix(12))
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
