import Foundation

public enum HardwareStorageProbe {
    public static func collect() async -> (SmartHealthInfo, StorageAPFSInfo, SecurityAndNetworkInfo) {
        async let smartTask = collectSMART()
        async let storageTask = collectStorageAPFS()
        async let secNetTask = collectSecurityAndNetwork()
        return await (smartTask, storageTask, secNetTask)
    }

    // MARK: - NVMe SSD SMART

    private static func collectSMART() async -> SmartHealthInfo {
        let smartPath = SafeShellRunner.which("smartctl")
        let diskInfo = await SafeShellRunner.run("/usr/sbin/diskutil", args: ["info", "disk0"], timeout: 4).stdout

        var modelName = "Apple Internal NVMe SSD"
        var smartPassed = true
        for line in diskInfo.components(separatedBy: .newlines) {
            if line.contains("Device / Media Name:") {
                modelName = line.components(separatedBy: ":").last?.trimmingCharacters(in: .whitespaces) ?? modelName
            } else if line.contains("SMART Status:") {
                smartPassed = line.localizedCaseInsensitiveContains("Verified")
            }
        }

        guard let tool = smartPath else {
            return SmartHealthInfo(
                available: false,
                toolPath: nil,
                modelName: modelName,
                smartPassed: smartPassed,
                percentageUsed: nil,
                availableSpare: nil,
                temperatureCelsius: nil,
                dataUnitsReadTB: nil,
                dataUnitsWrittenTB: nil,
                powerOnHours: nil,
                powerCycles: nil,
                unsafeShutdowns: nil,
                mediaErrors: nil,
                notes: "smartctl not installed; fallback to diskutil SMART status."
            )
        }

        let res = await SafeShellRunner.run(tool, args: ["-a", "-j", "/dev/disk0"], timeout: 5)
        guard let data = res.stdout.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return SmartHealthInfo(
                available: true,
                toolPath: tool,
                modelName: modelName,
                smartPassed: smartPassed,
                percentageUsed: nil,
                availableSpare: nil,
                temperatureCelsius: nil,
                dataUnitsReadTB: nil,
                dataUnitsWrittenTB: nil,
                powerOnHours: nil,
                powerCycles: nil,
                unsafeShutdowns: nil,
                mediaErrors: nil,
                notes: "smartctl JSON parse fallback"
            )
        }

        let model = (json["model_name"] as? String) ?? modelName
        let statusDict = json["smart_status"] as? [String: Any]
        let passed = (statusDict?["passed"] as? Bool) ?? smartPassed
        let nvme = json["nvme_smart_health_information_log"] as? [String: Any]

        let pctUsed = nvme?["percentage_used"] as? Int
        let spare = nvme?["available_spare"] as? Int
        let temp = nvme?["temperature"] as? Int
        let powerOnHours = nvme?["power_on_hours"] as? Int
        let powerCycles = nvme?["power_cycles"] as? Int
        let unsafeShutdowns = nvme?["unsafe_shutdowns"] as? Int
        let mediaErrors = nvme?["media_errors"] as? Int

        // NVMe data_units_read/written are in 512,000-byte units (1000 * 512 bytes)
        let readUnits = (nvme?["data_units_read"] as? NSNumber)?.doubleValue
        let writeUnits = (nvme?["data_units_written"] as? NSNumber)?.doubleValue
        let readTB = readUnits.map { ($0 * 512_000.0) / 1e12 }
        let writeTB = writeUnits.map { ($0 * 512_000.0) / 1e12 }

        return SmartHealthInfo(
            available: true,
            toolPath: tool,
            modelName: model,
            smartPassed: passed,
            percentageUsed: pctUsed,
            availableSpare: spare,
            temperatureCelsius: temp,
            dataUnitsReadTB: readTB,
            dataUnitsWrittenTB: writeTB,
            powerOnHours: powerOnHours,
            powerCycles: powerCycles,
            unsafeShutdowns: unsafeShutdowns,
            mediaErrors: mediaErrors,
            notes: "Verified via smartctl JSON"
        )
    }

    // MARK: - APFS Storage & Snapshots

    private static func collectStorageAPFS() async -> StorageAPFSInfo {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityForOpportunisticUsageKey
        ]
        let vals = try? rootURL.resourceValues(forKeys: keys)
        let totalGB = Double(vals?.volumeTotalCapacity ?? 0) / 1e9
        let strictFreeGB = Double(vals?.volumeAvailableCapacity ?? 0) / 1e9
        let importantGB = Double(vals?.volumeAvailableCapacityForImportantUsage ?? 0) / 1e9
        let opportunisticGB = Double(vals?.volumeAvailableCapacityForOpportunisticUsage ?? 0) / 1e9
        let purgeableGB = max(0, importantGB - strictFreeGB)
        let realDataGB = max(0, totalGB - importantGB)
        let usedPct = totalGB > 0 ? ((totalGB - strictFreeGB) / totalGB) * 100.0 : 0

        async let dfTask = SafeShellRunner.run("/bin/df", args: ["-h", "/System/Volumes/Data"], timeout: 3)
        async let snapTask = SafeShellRunner.run("/usr/bin/tmutil", args: ["listlocalsnapshots", "/"], timeout: 5)
        async let destTask = SafeShellRunner.run("/usr/bin/tmutil", args: ["destinationinfo"], timeout: 5)
        async let tmStatusTask = SafeShellRunner.run("/usr/bin/tmutil", args: ["status"], timeout: 4)

        let dfOut = await dfTask.stdout
        let snapOut = await snapTask.stdout
        let destOut = await destTask.stdout
        let tmStatusOut = await tmStatusTask.stdout

        var inodeUsed = "—"
        for line in dfOut.components(separatedBy: .newlines).dropFirst() {
            let cols = line.split(whereSeparator: { $0.isWhitespace })
            if cols.count >= 6 {
                inodeUsed = String(cols[5])
                break
            }
        }

        let snapshots = parseSnapshots(snapOut)
        let destinations = parseTMDestinations(destOut)
        let tmRunning = tmStatusOut.contains("Running = 1;")

        return StorageAPFSInfo(
            totalCapacityGB: totalGB,
            strictFreeGB: strictFreeGB,
            importantAvailableGB: importantGB,
            opportunisticAvailableGB: opportunisticGB,
            purgeableEstimatedGB: purgeableGB,
            realDataEstimatedGB: realDataGB,
            usedPercent: usedPct,
            inodeUsedText: inodeUsed,
            snapshots: snapshots,
            tmDestinations: destinations,
            tmRunning: tmRunning
        )
    }

    private static func parseSnapshots(_ text: String) -> [APFSSnapshotInfo] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let now = Date()
        var list: [APFSSnapshotInfo] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("com.apple.TimeMachine.") else { continue }
            let isDataless = line.localizedCaseInsensitiveContains("(dataless)")
            let cleanName = line.components(separatedBy: " ").first ?? line
            let datePart = cleanName
                .replacingOccurrences(of: "com.apple.TimeMachine.", with: "")
                .replacingOccurrences(of: ".local", with: "")
            let ageHours: Double
            if let dt = formatter.date(from: datePart) {
                ageHours = max(0, now.timeIntervalSince(dt) / 3600.0)
            } else {
                ageHours = 0
            }
            list.append(APFSSnapshotInfo(
                name: cleanName,
                dateString: datePart,
                isDataless: isDataless,
                ageHours: ageHours,
                isStale: ageHours > 48.0
            ))
        }
        return list
    }

    private static func parseTMDestinations(_ text: String) -> [TimeMachineDestination] {
        var result: [TimeMachineDestination] = []
        let blocks = text.components(separatedBy: "====================================================")
        for block in blocks {
            var name = ""
            var kind = ""
            var id = ""
            var url: String?
            var quota: String?
            for line in block.components(separatedBy: .newlines) {
                let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2 else { continue }
                switch parts[0] {
                case "Name": name = parts[1]
                case "Kind": kind = parts[1]
                case "ID": id = parts[1]
                case "URL": url = parts[1]
                case "Quota": quota = parts[1]
                default: break
                }
            }
            if !name.isEmpty && !id.isEmpty {
                result.append(TimeMachineDestination(name: name, kind: kind, destinationID: id, url: url, quota: quota))
            }
        }
        return result
    }

    // MARK: - Security, Thermal & Network Order

    private static func collectSecurityAndNetwork() async -> SecurityAndNetworkInfo {
        async let thermTask = SafeShellRunner.run("/usr/bin/pmset", args: ["-g", "therm"], timeout: 3)
        async let sipTask = SafeShellRunner.run("/usr/bin/csrutil", args: ["status"], timeout: 3)
        async let fvTask = SafeShellRunner.run("/usr/bin/fdesetup", args: ["status"], timeout: 3)
        async let spctlTask = SafeShellRunner.run("/usr/sbin/spctl", args: ["--status"], timeout: 3)
        async let sysextTask = SafeShellRunner.run("/usr/bin/systemextensionsctl", args: ["list"], timeout: 4)
        async let kextTask = SafeShellRunner.run("/usr/bin/kmutil", args: ["showloaded", "--list-only"], timeout: 4)
        async let netOrderTask = SafeShellRunner.run("/usr/sbin/networksetup", args: ["-listnetworkserviceorder"], timeout: 4)
        async let ifconfigTask = SafeShellRunner.run("/sbin/ifconfig", args: ["-u"], timeout: 3)

        let thermOut = await thermTask.stdout
        let sipOut = await sipTask.stdout
        let fvOut = await fvTask.stdout
        let spctlOut = await spctlTask.stdout + (await spctlTask.stderr)
        let sysextOut = await sysextTask.stdout
        let kextOut = await kextTask.stdout
        let netOrderOut = await netOrderTask.stdout
        let ifconfigOut = await ifconfigTask.stdout

        let thermalWarn = !thermOut.contains("No thermal warning") && thermOut.localizedCaseInsensitiveContains("warning")
        let sipEnabled = sipOut.localizedCaseInsensitiveContains("enabled")
        let fvOn = fvOut.localizedCaseInsensitiveContains("FileVault is On")
        let gatekeeperOn = spctlOut.localizedCaseInsensitiveContains("enabled")

        var sysExts: [String] = []
        for line in sysextOut.components(separatedBy: .newlines) {
            if line.contains("[activated enabled]") {
                sysExts.append(line.trimmingCharacters(in: .whitespaces))
            }
        }

        var kexts: [String] = []
        for line in kextOut.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.contains(".") && !trimmed.contains("com.apple.") && !trimmed.hasPrefix("Index") {
                kexts.append(trimmed)
            }
        }

        var services: [String] = []
        var wifiIdx: Int?
        var ethIdx: Int?
        for line in netOrderOut.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("("), let closeParen = trimmed.firstIndex(of: ")") {
                let svcName = trimmed[trimmed.index(after: closeParen)...].trimmingCharacters(in: .whitespaces)
                if !svcName.isEmpty && !svcName.hasPrefix("Hardware Port:") {
                    if svcName == "Wi-Fi" { wifiIdx = services.count }
                    if svcName == "Ethernet" { ethIdx = services.count }
                    services.append(svcName)
                }
            }
        }

        // Parse active IPv4 interfaces
        var activeIfs: [String] = []
        var currentIf = ""
        var en0HasIP = false
        var en1HasIP = false
        for line in ifconfigOut.components(separatedBy: .newlines) {
            if !line.hasPrefix("\t") && !line.hasPrefix(" "), let colon = line.firstIndex(of: ":") {
                currentIf = String(line[..<colon])
            } else if line.contains("inet ") && !line.contains("127.0.0.1") {
                let ip = line.trimmingCharacters(in: .whitespaces).split(separator: " ").dropFirst().first.map(String.init) ?? ""
                activeIfs.append("\(currentIf): \(ip)")
                if currentIf == "en0" { en0HasIP = true }
                if currentIf == "en1" { en1HasIP = true }
            }
        }

        let wifiAhead = en0HasIP && en1HasIP && (wifiIdx ?? 99) < (ethIdx ?? 99)

        return SecurityAndNetworkInfo(
            sipEnabled: sipEnabled,
            fileVaultOn: fvOn,
            gatekeeperEnabled: gatekeeperOn,
            thermalWarning: thermalWarn,
            systemExtensions: sysExts,
            thirdPartyKexts: kexts,
            networkServiceOrder: services,
            wifiAheadOfActiveEthernet: wifiAhead,
            activeInterfaces: activeIfs
        )
    }
}
