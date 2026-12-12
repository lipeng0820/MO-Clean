import Foundation

// MARK: - Connection & Device Identity

public enum IPhoneConnectionState: Equatable, Sendable {
    case disconnected
    case needsTrustOrUnlock(udid: String, reason: String)
    case ready(ConnectedIPhoneSummary)
}

public struct ConnectedIPhoneSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: String { udid }
    public let udid: String
    public let deviceName: String
    public let productType: String          // e.g. "iPhone16,1"
    public let marketingName: String        // e.g. "iPhone 15 Pro"
    public let iosVersion: String           // e.g. "27.2.1"
    public let buildVersion: String         // e.g. "24B156"
    public let totalDiskCapacityBytes: Int64
    public let batteryPercent: Int
    public let isCharging: Bool
    public let passcodeProtected: Bool
    public let cloudBackupEnabled: Bool
    public let encryptedBackupEnabled: Bool
    public let lastCloudBackupDate: Date?
    public let lastLocalBackupDate: Date?

    public var capacityLabel: String {
        let gb = Int((Double(totalDiskCapacityBytes) / 1e9).rounded())
        if gb >= 900 { return "1 TB" }
        if gb >= 480 { return "512 GB" }
        if gb >= 240 { return "256 GB" }
        if gb >= 115 { return "128 GB" }
        if gb >= 55 { return "64 GB" }
        return "\(gb) GB"
    }
}

// MARK: - Battery & Hardware Telemetry

public struct IPhoneBatteryHealth: Codable, Equatable, Sendable {
    public let currentCapacityPercent: Int
    public let isCharging: Bool
    public let cycleCount: Int?
    public let designCapacityMAh: Int?
    public let rawMaxCapacityMAh: Int?          // AppleRawMaxCapacity / FullChargeCapacity
    public let nominalChargeCapacityMAh: Int?   // NominalChargeCapacity
    public let maximumFCCMAh: Int?              // Factory peak FCC from Analytics
    public let iosReportedHealthPercent: Int?   // MaximumCapacityPercent from Analytics or NCC/Design
    public let temperatureCelsius: Double?      // Live battery temp
    public let averageTempCelsius: Double?      // Lifetime average temp from Analytics
    public let maxHistoricalTempCelsius: Double? // Lifetime peak temp
    public let minHistoricalTempCelsius: Double?
    public let voltageMV: Int?
    public let amperageMA: Int?
    public let adapterWatts: Int?
    public let systemPowerInWatts: Double?
    public let batteryPowerWatts: Double?
    public let weightedRa: Int?
    public let totalOperatingHours: Int?
    public let lifetimeUPOCount: Int?           // Unexpected power-offs
    public let batterySerialChanged: Bool?
    public let lastCleanShutdownDate: Date?

    public var measuredHealthPercent: Double? {
        guard let raw = rawMaxCapacityMAh, let design = designCapacityMAh, design > 0 else { return nil }
        return min(115.0, (Double(raw) / Double(design)) * 100.0)
    }

    public var nominalHealthPercent: Double? {
        if let reported = iosReportedHealthPercent { return Double(reported) }
        guard let ncc = nominalChargeCapacityMAh, let design = designCapacityMAh, design > 0 else { return nil }
        return min(100.0, (Double(ncc) / Double(design)) * 100.0)
    }

    public var operatingDays: Double? {
        guard let h = totalOperatingHours, h > 0 else { return nil }
        return Double(h) / 24.0
    }
}

public struct IPhoneNVMeHealth: Codable, Equatable, Sendable {
    public let modelNumber: String          // e.g. "APPLE SSD AP0256Z"
    public let vendorName: String           // e.g. "Toshiba"
    public let nandMarketingName: String    // e.g. "tlc_3d_g5_2p_512"
    public let firmwareRevision: String     // e.g. "591.40.3"
    public let encryptionType: String       // e.g. "AES-XTS"
    public let nandStatus: String           // e.g. "Ready"
    public let fragmentation: Int
    public let sanitizeFailed: Int
    public let usbCShortDetectCount: Int
    public let usbCI2cErrCount: Int
}

// MARK: - Storage & App Breakdown

public struct IPhoneStorageBreakdown: Codable, Equatable, Sendable {
    public let physicalCapacityBytes: Int64         // 256 GB
    public let apfsTotalBytes: Int64                // System + Data container (~244.5 GB)
    public let systemPartitionBytes: Int64          // ~9.24 GB
    public let dataPartitionBytes: Int64            // ~235.26 GB
    public let strictFreeBytes: Int64               // AmountDataAvailable (~5.41 GB)
    public let afcFreeBytes: Int64                  // FSFreeBytes (~5.61 GB)
    public let restoreAvailableBytes: Int64         // AmountRestoreAvailable (~14.86 GB, includes purgeable)
    public let reservedBytes: Int64                 // AmountDataReserved (~210 MB)

    // Aggregated from apps & AFC
    public let activeAppsStaticBytes: Int64
    public let activeAppsDynamicBytes: Int64
    public let offloadedAppsStaticBytes: Int64
    public let offloadedAppsDynamicBytes: Int64
    public let systemAppsTotalBytes: Int64
    public let mediaAnalysisBytes: Int64
    public let booksBytes: Int64
    public let downloadsBytes: Int64
    public let crashLogsBytes: Int64

    public var purgeableEstimatedBytes: Int64 {
        max(0, restoreAvailableBytes - strictFreeBytes)
    }

    public var strictFreePercent: Double {
        guard apfsTotalBytes > 0 else { return 0 }
        return (Double(strictFreeBytes) / Double(apfsTotalBytes)) * 100.0
    }

    public var restoreAvailablePercent: Double {
        guard apfsTotalBytes > 0 else { return 0 }
        return (Double(restoreAvailableBytes) / Double(apfsTotalBytes)) * 100.0
    }

    /// Remaining data volume space not accounted for by individual Dynamic/Static/AFC buckets
    /// (Photos library, Apple Intelligence models, APFS snapshots, App Groups, and any skipped huge containers like WeChat).
    public var systemAndUnattributedBytes: Int64 {
        let accounted = activeAppsStaticBytes
            + activeAppsDynamicBytes
            + offloadedAppsStaticBytes
            + offloadedAppsDynamicBytes
            + systemAppsTotalBytes
            + mediaAnalysisBytes
            + booksBytes
            + downloadsBytes
            + crashLogsBytes
            + afcFreeBytes
        return max(0, dataPartitionBytes - accounted)
    }
}

public struct IPhoneAppStorageItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String { bundleID }
    public let bundleID: String
    public let displayName: String
    public let version: String
    public let staticBytes: Int64
    public let dynamicBytes: Int64
    public let isOffloaded: Bool
    public let fileSharingEnabled: Bool
    public let dynamicUsageUnavailable: Bool // True when iOS installd skipped/omitted DynamicDiskUsage (e.g. huge WeChat container)

    public var totalBytes: Int64 { staticBytes + dynamicBytes }
}

public struct IPhoneFileSharingItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(bundleID)::\(relativePath)" }
    public let bundleID: String
    public let appName: String
    public let relativePath: String   // e.g. "/Documents/video.mp4"
    public let fileName: String
    public let fileExtension: String
    public let isDirectory: Bool
    public let sizeBytes: Int64
}

// MARK: - Crash, Memory & Disk-Write Forensics

public struct IPhoneDiskWriteAlert: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(processName)::\(timestampText)::\(writtenMB)" }
    public let processName: String
    public let timestampText: String
    public let writtenMB: Double
    public let durationSeconds: Double
}

public struct IPhoneJetsamSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: String { fileName }
    public let fileName: String
    public let timestampText: String
    public let largestProcess: String
    public let largestProcessMB: Double
    public let killedProcesses: [String]
    public let killedSpringBoard: Bool
    public let hasThrashing: Bool
}

public struct IPhoneCrashAnalysis: Codable, Equatable, Sendable {
    public let totalLogFiles: Int
    public let totalLogBytes: Int64
    public let panicCount: Int
    public let jetsamCount: Int
    public let springBoardKilledCount: Int
    public let diskWriteAlertCount: Int
    public let cpuResourceAlertCount: Int
    public let appCrashNames: [String]
    public let topDiskWriters: [IPhoneDiskWriteAlert]
    public let recentJetsams: [IPhoneJetsamSummary]
    public let topJetsamMemoryHog: String?
    public let topJetsamMemoryHogMaxMB: Double?
    public let appleIntelligenceActive: Bool
}

public struct IPhoneProvisioningProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: String { uuid }
    public let uuid: String
    public let name: String
    public let teamName: String
    public let expirationDate: Date?

    public var isExpired: Bool {
        guard let exp = expirationDate else { return false }
        return exp < Date()
    }

    public var isExpiringSoon: Bool {
        guard let exp = expirationDate else { return false }
        return !isExpired && exp.timeIntervalSinceNow < 14 * 86400
    }
}

public struct MacLocalIOSBackup: Identifiable, Codable, Equatable, Sendable {
    public var id: String { path }
    public let path: String
    public let folderName: String
    public let deviceName: String
    public let productType: String
    public let iosVersion: String
    public let lastModified: Date
    public let sizeBytes: Int64
    public let isEncrypted: Bool
}

// MARK: - Cleanup Actions (Track A: Mac-Assisted vs Track B: On-Device Guided)

public enum IPhoneMacCleanupKind: String, Codable, Sendable {
    case offloadedZombieApp
    case activeUnusedApp
    case crashLogs
    case fileSharingDocument
    case provisioningProfile
    case macLocalBackup
}

public struct IPhoneMacCleanupItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: IPhoneMacCleanupKind
    public let title: String
    public let subtitleZH: String
    public let subtitleEN: String
    public let sizeBytes: Int64
    public let bundleID: String?
    public let relativePath: String?
    public let profileUUID: String?
    public let localPath: String?
    public let isLowRisk: Bool
    public let warningZH: String?
    public let warningEN: String?
}

public struct IPhoneGuidedCleanupTask: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let priority: String // "P0", "P1", "P2"
    public let titleZH: String
    public let titleEN: String
    public let estimatedReclaimText: String
    public let estimatedReclaimBytes: Int64
    public let stepsZH: String
    public let stepsEN: String
    public let dataSafetyZH: String
    public let dataSafetyEN: String
    public let relatedBundleID: String?
}

// MARK: - Calm Health Rating & Full Snapshot

public struct IPhoneHealthRating: Codable, Sendable {
    public let overallStars: Double
    public let band: HealthBand
    public let dimensions: [DimensionScore]
    public let headlineZH: String
    public let headlineEN: String
}

public struct IPhoneAuditSnapshot: Codable, Sendable {
    public let capturedAt: Date
    public let device: ConnectedIPhoneSummary
    public let battery: IPhoneBatteryHealth
    public let nvme: IPhoneNVMeHealth?
    public let storage: IPhoneStorageBreakdown
    public let activeApps: [IPhoneAppStorageItem]
    public let offloadedApps: [IPhoneAppStorageItem]
    public let fileSharingItems: [IPhoneFileSharingItem]
    public let crashes: IPhoneCrashAnalysis
    public let provisioningProfiles: [IPhoneProvisioningProfile]
    public let macLocalBackups: [MacLocalIOSBackup]
    public let rating: IPhoneHealthRating
    public let macCleanupItems: [IPhoneMacCleanupItem]
    public let guidedTasks: [IPhoneGuidedCleanupTask]

    public var unreportedDynamicApps: [IPhoneAppStorageItem] {
        activeApps.filter(\.dynamicUsageUnavailable)
    }

    public var totalMacCleanableBytes: Int64 {
        macCleanupItems.reduce(0) { $0 + $1.sizeBytes }
    }
}

public struct IPhoneCleanupDelta: Codable, Equatable, Sendable {
    public let beforeStrictFreeBytes: Int64
    public let afterStrictFreeBytes: Int64
    public let beforeRestoreAvailBytes: Int64
    public let afterRestoreAvailBytes: Int64
    public let beforeOffloadedCount: Int
    public let afterOffloadedCount: Int
    public let beforeLogCount: Int
    public let afterLogCount: Int

    public var strictFreeGainedBytes: Int64 { afterStrictFreeBytes - beforeStrictFreeBytes }
    public var restoreAvailGainedBytes: Int64 { afterRestoreAvailBytes - beforeRestoreAvailBytes }
}

public struct IPhoneCleanupLogEntry: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let title: String
    public let success: Bool
    public let detail: String

    public init(timestamp: Date = Date(), title: String, success: Bool, detail: String) {
        self.timestamp = timestamp
        self.title = title
        self.success = success
        self.detail = detail
    }
}
