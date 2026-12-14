import Foundation

public enum SystemBaselineProbe {
    public static func collect() async -> SystemBaseline {
        async let swTask = SafeShellRunner.run("/usr/bin/sw_vers", timeout: 3)
        async let sysctlTask = SafeShellRunner.run("/usr/sbin/sysctl", args: ["hw.model", "hw.memsize", "hw.ncpu", "vm.swapusage"], timeout: 3)
        async let uptimeTask = SafeShellRunner.run("/usr/bin/uptime", timeout: 3)
        async let memTask = SafeShellRunner.run("/usr/bin/memory_pressure", args: ["-Q"], timeout: 3)
        async let psCPUTask = SafeShellRunner.run("/bin/ps", args: ["-arcwwwxo", "pid,ppid,%cpu,%mem,rss,etime,comm"], timeout: 4)
        async let psMemTask = SafeShellRunner.run("/bin/ps", args: ["-amcwwwxo", "pid,ppid,%cpu,%mem,rss,etime,comm"], timeout: 4)

        let swOut = await swTask.stdout
        let sysctlOut = await sysctlTask.stdout
        let uptimeOut = await uptimeTask.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let memOut = await memTask.stdout
        let psCPUOut = await psCPUTask.stdout
        let psMemOut = await psMemTask.stdout

        var osVer = "macOS"
        var buildVer = ""
        for line in swOut.components(separatedBy: .newlines) {
            if line.hasPrefix("ProductVersion:") {
                osVer = line.replacingOccurrences(of: "ProductVersion:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("BuildVersion:") {
                buildVer = line.replacingOccurrences(of: "BuildVersion:", with: "").trimmingCharacters(in: .whitespaces)
            }
        }

        var model = "Mac"
        var memGB = 0.0
        var cores = ProcessInfo.processInfo.processorCount
        var swapTotalMB = 0.0
        var swapUsedMB = 0.0

        for line in sysctlOut.components(separatedBy: .newlines) {
            if line.hasPrefix("hw.model:") {
                model = line.replacingOccurrences(of: "hw.model:", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("hw.memsize:") {
                let raw = line.replacingOccurrences(of: "hw.memsize:", with: "").trimmingCharacters(in: .whitespaces)
                if let bytes = Double(raw) { memGB = bytes / (1024 * 1024 * 1024) }
            } else if line.hasPrefix("hw.ncpu:") {
                let raw = line.replacingOccurrences(of: "hw.ncpu:", with: "").trimmingCharacters(in: .whitespaces)
                if let c = Int(raw) { cores = c }
            } else if line.hasPrefix("vm.swapusage:") {
                swapTotalMB = extractNumber(after: "total =", in: line) ?? 0
                swapUsedMB = extractNumber(after: "used =", in: line) ?? 0
            }
        }

        let loads = parseLoadAverages(uptimeOut)
        let freeMemPct = parseFreeMemoryPercent(memOut)

        let topCPU = parsePS(psCPUOut, limit: 20)
        let topMem = parsePS(psMemOut, limit: 15)
        let spinners = topCPU.filter { $0.isSuspectedZombieSpinner }

        let diagReports = scanDiagnosticReports()
        let jetsamCount = diagReports.filter { $0.category == "jetsam" }.count
        let panicCount = diagReports.filter { $0.category == "panic" }.count
        let diskWriteAlerts = diagReports.filter { $0.category == "diskWrites" }.count

        return SystemBaseline(
            osVersion: osVer,
            buildVersion: buildVer,
            hardwareModel: model,
            cpuCores: cores,
            totalMemoryGB: memGB,
            uptimeText: uptimeOut,
            loadAvg1: loads.0,
            loadAvg5: loads.1,
            loadAvg15: loads.2,
            swapTotalMB: swapTotalMB,
            swapUsedMB: swapUsedMB,
            memoryFreePercent: freeMemPct,
            topCPUProcesses: topCPU,
            topMemProcesses: topMem,
            suspectedSpinners: spinners,
            diagnosticReports: Array(diagReports.prefix(40)),
            jetsamCount: jetsamCount,
            panicCount: panicCount,
            diskWriteAlertCount: diskWriteAlerts
        )
    }

    private static func extractNumber(after marker: String, in text: String) -> Double? {
        guard let range = text.range(of: marker) else { return nil }
        let suffix = text[range.upperBound...].trimmingCharacters(in: .whitespaces)
        var numStr = ""
        for ch in suffix {
            if ch.isNumber || ch == "." { numStr.append(ch) }
            else { break }
        }
        return Double(numStr)
    }

    private static func parseLoadAverages(_ text: String) -> (Double, Double, Double) {
        guard let range = text.range(of: "load averages:") ?? text.range(of: "load average:") else {
            return (0, 0, 0)
        }
        let nums = text[range.upperBound...]
            .replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .compactMap { Double($0) }
        if nums.count >= 3 {
            return (nums[0], nums[1], nums[2])
        }
        return (0, 0, 0)
    }

    private static func parseFreeMemoryPercent(_ text: String) -> Int {
        for line in text.components(separatedBy: .newlines) {
            if line.contains("free percentage:") {
                let digits = line.components(separatedBy: "free percentage:").last?
                    .trimmingCharacters(in: CharacterSet.decimalDigits.inverted) ?? ""
                if let val = Int(digits) { return val }
            }
        }
        return 50
    }

    private static func parsePS(_ output: String, limit: Int) -> [ProcessMetric] {
        var result: [ProcessMetric] = []
        let lines = output.components(separatedBy: .newlines).dropFirst()
        for line in lines {
            if result.count >= limit { break }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let parts = trimmed.split(maxSplits: 6, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard parts.count >= 7,
                  let pid = Int(parts[0]),
                  let ppid = Int(parts[1]),
                  let cpu = Double(parts[2]),
                  let mem = Double(parts[3]),
                  let rssKB = Double(parts[4]) else { continue }
            let elapsed = String(parts[5])
            let fullCmd = String(parts[6])
            let shortName = URL(fileURLWithPath: fullCmd).lastPathComponent
            // Flag sustained >= 88% CPU helpers/plugins running > 15 minutes
            let isLongRunning = elapsed.contains("-") || elapsed.components(separatedBy: ":").count >= 3 || (elapsed.components(separatedBy: ":").first.flatMap(Int.init) ?? 0) >= 15
            let isSpinner = cpu >= 88.0 && isLongRunning && (fullCmd.localizedCaseInsensitiveContains("Helper") || fullCmd.localizedCaseInsensitiveContains("Plugin") || fullCmd.localizedCaseInsensitiveContains("Renderer"))
            result.append(ProcessMetric(
                pid: pid,
                ppid: ppid,
                cpuPercent: cpu,
                memPercent: mem,
                rssMB: rssKB / 1024.0,
                elapsed: elapsed,
                command: shortName.isEmpty ? fullCmd : shortName,
                isSuspectedZombieSpinner: isSpinner
            ))
        }
        return result
    }

    private static func scanDiagnosticReports() -> [DiagnosticFileSummary] {
        let fm = FileManager.default
        let dirs = [
            "/Library/Logs/DiagnosticReports",
            "/Library/Logs/DiagnosticReports/Retired",
            "\(NSHomeDirectory())/Library/Logs/DiagnosticReports"
        ]
        var list: [DiagnosticFileSummary] = []
        for dir in dirs {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for name in names {
                let path = (dir as NSString).appendingPathComponent(name)
                guard let attrs = try? fm.attributesOfItem(atPath: path),
                      let ftype = attrs[.type] as? FileAttributeType,
                      ftype == .typeRegular else { continue }
                let size = (attrs[.size] as? Int64) ?? 0
                let mod = (attrs[.modificationDate] as? Date) ?? Date.distantPast
                let lower = name.lowercased()
                let cat: String
                if lower.contains("panic") || lower.contains("watchdog") { cat = "panic" }
                else if lower.contains("jetsam") { cat = "jetsam" }
                else if lower.hasPrefix("disk writes_") { cat = "diskWriteRollup" }
                else if lower.contains("cpu_resource") { cat = "cpuResource" }
                else if lower.hasSuffix(".diag") && !dir.hasSuffix("/Retired") && diagHeaderIndicatesDiskWrites(atPath: path) {
                    cat = "diskWrites"
                }
                else { cat = "other" }

                if cat != "other" || lower.hasSuffix(".diag") || lower.hasSuffix(".ips") {
                    list.append(DiagnosticFileSummary(name: name, path: path, category: cat, sizeBytes: size, modifiedAt: mod))
                }
            }
        }
        list.sort { $0.modifiedAt > $1.modifiedAt }
        return list
    }

    /// Peeks the first 1.5 KB of a `.diag` report to accurately classify single-process
    /// macOS disk-write violation alerts (e.g. `Antigravity_*.diag`, `ditto_*.diag`, `WeType_*.diag`)
    /// whose filenames do not contain `"disk writes"`.
    private static func diagHeaderIndicatesDiskWrites(atPath path: String) -> Bool {
        guard let fh = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? fh.close() }
        guard let data = try? fh.read(upToCount: 1536),
              let snippet = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            return false
        }
        for line in snippet.components(separatedBy: .newlines) {
            if line.hasPrefix("Event:") {
                return line.lowercased().contains("disk writes")
            }
        }
        return false
    }
}
