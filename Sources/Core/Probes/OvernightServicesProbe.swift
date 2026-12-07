import Foundation

public enum OvernightServicesProbe {
    public static func collect(overnightHours: [OvernightHourSummary]) async -> OvernightServicesInfo {
        async let pmCustomTask = SafeShellRunner.run("/usr/bin/pmset", args: ["-g", "custom"], timeout: 3)
        async let pmSchedTask = SafeShellRunner.run("/usr/bin/pmset", args: ["-g", "sched"], timeout: 3)
        async let pmAssertTask = SafeShellRunner.run("/usr/bin/pmset", args: ["-g", "assertions"], timeout: 3)
        async let launchctlTask = SafeShellRunner.run("/bin/launchctl", args: ["list"], timeout: 4)

        let customOut = await pmCustomTask.stdout
        let schedOut = await pmSchedTask.stdout
        let assertOut = await pmAssertTask.stdout
        let launchctlOut = await launchctlTask.stdout

        var sleepVal: Int?
        for line in customOut.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("sleep ") {
                let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
                if parts.count == 2, let v = Int(parts[1]) {
                    sleepVal = v
                }
            }
        }

        var schedEvents: [String] = []
        for line in schedOut.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") {
                schedEvents.append(trimmed)
            }
        }

        var preventers: [String] = []
        for line in assertOut.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("pid ") && (trimmed.contains("PreventUserIdleSystemSleep") || trimmed.contains("NoDisplaySleepAssertion") || trimmed.contains("PreventSystemSleep")) {
                preventers.append(trimmed)
            }
        }

        // Parse launchctl list into map: label -> (pid?, exitCode?)
        var statusMap: [String: (pid: Int?, exitCode: Int?)] = [:]
        for line in launchctlOut.components(separatedBy: .newlines).dropFirst() {
            let cols = line.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard cols.count == 3 else { continue }
            let pid = Int(cols[0])
            let exitCode = Int(cols[1])
            let label = String(cols[2])
            statusMap[label] = (pid, exitCode)
        }

        let launchItems = parseAllLaunchPlists(statusMap: statusMap)
        let failing = launchItems.filter { ($0.lastExitCode ?? 0) != 0 && !$0.isRunning }
        let orphaned = launchItems.filter { $0.isEmptyPlist || $0.isBinaryMissing }

        return OvernightServicesInfo(
            sleepSettingValue: sleepVal,
            sleepPreventers: preventers,
            scheduledPowerEvents: schedEvents,
            launchItems: launchItems,
            failingAgents: failing,
            orphanedDaemonsAndAgents: orphaned,
            overnightHours: overnightHours,
            malwareIndicatorsFound: false
        )
    }

    private static func parseAllLaunchPlists(statusMap: [String: (pid: Int?, exitCode: Int?)]) -> [LaunchItemInfo] {
        let fm = FileManager.default
        let roots: [(String, String)] = [
            ("/Library/LaunchDaemons", "SystemDaemon"),
            ("/Library/LaunchAgents", "SystemAgent"),
            ("\(NSHomeDirectory())/Library/LaunchAgents", "UserAgent")
        ]

        var items: [LaunchItemInfo] = []
        for (dir, scope) in roots {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for name in names.sorted() where name.hasSuffix(".plist") {
                let fullPath = (dir as NSString).appendingPathComponent(name)
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: fullPath)) else { continue }
                let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
                let isEmpty = (plist == nil || plist?.isEmpty == true)

                let label = (plist?["Label"] as? String) ?? name.replacingOccurrences(of: ".plist", with: "")
                let prog = (plist?["Program"] as? String) ?? ((plist?["ProgramArguments"] as? [String])?.first ?? "")
                let keepAlive: Bool = {
                    if let b = plist?["KeepAlive"] as? Bool { return b }
                    if plist?["KeepAlive"] is [String: Any] { return true }
                    return false
                }()
                let runAtLoad = (plist?["RunAtLoad"] as? Bool) ?? false

                var schedParts: [String] = []
                if let interval = plist?["StartInterval"] as? Int {
                    schedParts.append("Every \(interval)s")
                }
                if let cal = plist?["StartCalendarInterval"] {
                    schedParts.append("Calendar: \(cal)")
                }
                let status = statusMap[label]
                let binaryMissing = !prog.isEmpty && !prog.hasPrefix("/usr/bin/") && !fm.fileExists(atPath: prog)

                items.append(LaunchItemInfo(
                    label: label,
                    plistPath: fullPath,
                    scope: scope,
                    programPath: prog,
                    keepAlive: keepAlive,
                    runAtLoad: runAtLoad,
                    scheduleSummary: schedParts.joined(separator: " · "),
                    lastExitCode: status?.exitCode,
                    isRunning: status?.pid != nil,
                    isEmptyPlist: isEmpty,
                    isBinaryMissing: binaryMissing
                ))
            }
        }
        return items
    }
}
