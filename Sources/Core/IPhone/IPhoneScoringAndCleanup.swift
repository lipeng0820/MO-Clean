import Foundation

// MARK: - Local Mac iOS Backup Scanner (Works even when iPhone is disconnected!)

public enum MacLocalBackupScanner {
    public static var backupRootURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true)
    }

    public static func scanBackups() -> [MacLocalIOSBackup] {
        let fm = FileManager.default
        let root = backupRootURL
        guard let dirs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey], options: [.skipsHiddenFiles]) else {
            return []
        }

        var results: [MacLocalIOSBackup] = []
        for dir in dirs {
            guard (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let infoPlist = dir.appendingPathComponent("Info.plist")
            let manifestPlist = dir.appendingPathComponent("Manifest.plist")
            guard fm.fileExists(atPath: infoPlist.path) || fm.fileExists(atPath: manifestPlist.path) else { continue }

            var deviceName = dir.lastPathComponent
            var productType = "iPhone"
            var iosVersion = ""
            var isEncrypted = false

            if let data = try? Data(contentsOf: infoPlist),
               let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
                deviceName = (plist["Device Name"] as? String) ?? deviceName
                productType = (plist["Product Type"] as? String) ?? productType
                iosVersion = (plist["Product Version"] as? String) ?? iosVersion
            }
            if let data = try? Data(contentsOf: manifestPlist),
               let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
                isEncrypted = (plist["IsEncrypted"] as? Bool) ?? false
            }

            let modDate = (try? dir.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
            let sz = directorySizeBytes(dir)
            results.append(MacLocalIOSBackup(
                path: dir.path,
                folderName: dir.lastPathComponent,
                deviceName: deviceName,
                productType: productType,
                iosVersion: iosVersion,
                lastModified: modDate,
                sizeBytes: sz,
                isEncrypted: isEncrypted
            ))
        }
        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private static func directorySizeBytes(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: []) else {
            return 0
        }
        var total: Int64 = 0
        for case let item as URL in en {
            if let vals = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               vals.isRegularFile == true,
               let fsz = vals.fileSize {
                total += Int64(fsz)
            }
        }
        return total
    }
}

// MARK: - Anti-Anxiety Offline Scoring & Dual-Track Cleanup Synthesizer

public enum IPhoneScoringEngine {

    public static func synthesize(
        device: ConnectedIPhoneSummary,
        battery: IPhoneBatteryHealth,
        nvme: IPhoneNVMeHealth?,
        storage: IPhoneStorageBreakdown,
        activeApps: [IPhoneAppStorageItem],
        offloadedApps: [IPhoneAppStorageItem],
        fileSharingItems: [IPhoneFileSharingItem],
        crashes: IPhoneCrashAnalysis,
        provisioningProfiles: [IPhoneProvisioningProfile],
        macLocalBackups: [MacLocalIOSBackup]
    ) -> IPhoneAuditSnapshot {
        let rating = evaluateRating(
            device: device,
            battery: battery,
            nvme: nvme,
            storage: storage,
            crashes: crashes,
            profiles: provisioningProfiles
        )
        let macItems = buildMacCleanupItems(
            activeApps: activeApps,
            offloadedApps: offloadedApps,
            fileSharingItems: fileSharingItems,
            crashes: crashes,
            profiles: provisioningProfiles,
            macBackups: macLocalBackups
        )
        let guided = buildGuidedTasks(
            device: device,
            battery: battery,
            storage: storage,
            activeApps: activeApps,
            crashes: crashes
        )

        return IPhoneAuditSnapshot(
            capturedAt: Date(),
            device: device,
            battery: battery,
            nvme: nvme,
            storage: storage,
            activeApps: activeApps,
            offloadedApps: offloadedApps,
            fileSharingItems: fileSharingItems,
            crashes: crashes,
            provisioningProfiles: provisioningProfiles,
            macLocalBackups: macLocalBackups,
            rating: rating,
            macCleanupItems: macItems,
            guidedTasks: guided
        )
    }

    private static func evaluateRating(
        device: ConnectedIPhoneSummary,
        battery: IPhoneBatteryHealth,
        nvme: IPhoneNVMeHealth?,
        storage: IPhoneStorageBreakdown,
        crashes: IPhoneCrashAnalysis,
        profiles: [IPhoneProvisioningProfile]
    ) -> IPhoneHealthRating {
        // 1. Battery & Hardware (30%)
        var battStars = 5.0
        var battZH: [String] = []
        var battEN: [String] = []
        if let health = battery.nominalHealthPercent {
            if health < 75 { battStars -= 2.2 }
            else if health < 80 { battStars -= 1.4 }
            else if health < 85 { battStars -= 0.6 }
            else if health < 90 { battStars -= 0.2 }
            battZH.append(String(format: "健康度 %.0f%%", health))
            battEN.append(String(format: "Health %.0f%%", health))
        }
        if let cycles = battery.cycleCount {
            if cycles >= 1000 { battStars -= 0.6 }
            battZH.append("\(cycles) 次循环")
            battEN.append("\(cycles) cycles")
        }
        if let upo = battery.lifetimeUPOCount, upo > 0 {
            battStars -= min(1.5, Double(upo) * 0.5)
            battZH.append("\(upo) 次异常断电")
            battEN.append("\(upo) unexpected power-offs")
        }
        if crashes.panicCount > 0 {
            battStars -= min(2.0, Double(crashes.panicCount) * 0.8)
            battZH.append("\(crashes.panicCount) 次内核 Panic")
            battEN.append("\(crashes.panicCount) kernel panic(s)")
        }
        if let nvme, (nvme.usbCShortDetectCount > 0 || nvme.sanitizeFailed > 0) {
            battStars -= 0.8
        }
        battStars = clamp(battStars)
        let battDim = DimensionScore(
            key: "battery_hw",
            nameZH: "电池与底层硬件",
            nameEN: "Battery & Silicon",
            weight: 0.30,
            stars: battStars,
            summaryZH: battZH.isEmpty ? "硬件状态良好，零 Panic 与异常断电" : battZH.joined(separator: " · "),
            summaryEN: battEN.isEmpty ? "Healthy battery & flash, zero panics" : battEN.joined(separator: " · ")
        )

        // 2. Storage Headroom (35%)
        var stStars = 5.0
        let strictPct = storage.strictFreePercent
        let strictGB = Double(storage.strictFreeBytes) / 1e9
        let availGB = Double(storage.restoreAvailableBytes) / 1e9
        if strictPct < 3.5 || strictGB < 8.0 {
            stStars = 1.6
        } else if strictPct < 7.0 || strictGB < 18.0 {
            stStars = 2.6
        } else if strictPct < 12.0 || strictGB < 30.0 {
            stStars = 3.7
        } else {
            stStars = 4.9
        }
        let stDim = DimensionScore(
            key: "storage",
            nameZH: "存储空间余量",
            nameEN: "Storage Headroom",
            weight: 0.35,
            stars: clamp(stStars),
            summaryZH: String(format: "真实空闲 %.1f GB (%.1f%%) · 含可回收约 %.1f GB", strictGB, strictPct, availGB),
            summaryEN: String(format: "%.1f GB strict free (%.1f%%) · ~%.1f GB w/ purgeable", strictGB, strictPct, availGB)
        )

        // 3. Memory & Disk Stability (20%)
        var stabStars = 5.0
        var stabZH: [String] = []
        var stabEN: [String] = []
        if crashes.springBoardKilledCount > 0 {
            stabStars -= 1.4
            stabZH.append("桌面进程 SpringBoard 被内存强杀 \(crashes.springBoardKilledCount) 次")
            stabEN.append("SpringBoard killed \(crashes.springBoardKilledCount)x by Jetsam")
        } else if crashes.jetsamCount >= 5 {
            stabStars -= 0.9
            stabZH.append("近期 \(crashes.jetsamCount) 次内存强杀")
            stabEN.append("\(crashes.jetsamCount) recent Jetsam kills")
        } else if crashes.jetsamCount >= 2 {
            stabStars -= 0.4
        }
        if crashes.diskWriteAlertCount >= 4 {
            stabStars -= 0.9
            stabZH.append("\(crashes.diskWriteAlertCount) 次大流量写盘告警")
            stabEN.append("\(crashes.diskWriteAlertCount) heavy disk-write alerts")
        } else if crashes.diskWriteAlertCount >= 1 {
            stabStars -= 0.3
        }
        stabStars = clamp(stabStars)
        let stabDim = DimensionScore(
            key: "stability",
            nameZH: "内存与写盘稳定性",
            nameEN: "Memory & I/O Stability",
            weight: 0.20,
            stars: stabStars,
            summaryZH: stabZH.isEmpty ? "内存与磁盘写入平稳，无异常抖动" : stabZH.joined(separator: " · "),
            summaryEN: stabEN.isEmpty ? "Calm memory & storage I/O" : stabEN.joined(separator: " · ")
        )

        // 4. Backup & Hygiene (15%)
        var hygStars = 5.0
        var hygZH: [String] = []
        var hygEN: [String] = []
        if !device.passcodeProtected {
            hygStars -= 1.5
            hygZH.append("未设置锁屏密码")
            hygEN.append("No passcode")
        }
        if !device.cloudBackupEnabled {
            hygStars -= 0.6
            hygZH.append("未开 iCloud 备份")
            hygEN.append("iCloud Backup off")
        }
        let expiredProfiles = profiles.filter { $0.isExpired || $0.isExpiringSoon }.count
        if expiredProfiles > 0 {
            hygStars -= 0.3
            hygZH.append("\(expiredProfiles) 份过期/临期描述文件")
            hygEN.append("\(expiredProfiles) expiring profile(s)")
        }
        hygStars = clamp(hygStars)
        let hygDim = DimensionScore(
            key: "hygiene",
            nameZH: "备份与配置卫生",
            nameEN: "Backup & Hygiene",
            weight: 0.15,
            stars: hygStars,
            summaryZH: hygZH.isEmpty ? "锁屏与加密云备份均已开启，配置整洁" : hygZH.joined(separator: " · "),
            summaryEN: hygEN.isEmpty ? "Passcode & encrypted iCloud backup active" : hygEN.joined(separator: " · ")
        )

        let dims = [battDim, stDim, stabDim, hygDim]
        let overall = ((dims.reduce(0.0) { $0 + $1.stars * $1.weight }) * 10.0).rounded() / 10.0

        let band: HealthBand
        if overall >= 4.4 { band = .effortless }
        else if overall >= 3.5 { band = .comfortable }
        else if overall >= 2.5 { band = .strained }
        else { band = .atRisk }

        let weakest = dims.min(by: { $0.stars < $1.stars }) ?? stDim
        let headlineZH: String
        let headlineEN: String
        switch band {
        case .effortless:
            headlineZH = "你的 \(device.marketingName) 整体状态非常健康（硬件 \(String(format: "%.1f★", battDim.stars))），空间充裕，无需刻意折腾。"
            headlineEN = "Your \(device.marketingName) is in great shape (hardware \(String(format: "%.1f★", battDim.stars))) with plenty of headroom."
        case .comfortable:
            headlineZH = "硬件基础稳健，主要优化点在「\(weakest.nameZH)」（\(String(format: "%.1f★", weakest.stars))），按下方清单顺手清理即可更流畅。"
            headlineEN = "Hardware is solid; the main opportunity is \(weakest.nameEN) (\(String(format: "%.1f★", weakest.stars)))."
        case .strained:
            headlineZH = "物理硬件表现依然优秀（\(String(format: "%.1f★", battDim.stars))），但「\(weakest.nameZH)」（\(String(format: "%.1f★", weakest.stars))）正在拉低流畅度并加剧后台内存强杀，建议按 P0 指南释放 25+ GB。"
            headlineEN = "Hardware remains healthy (\(String(format: "%.1f★", battDim.stars))), but \(weakest.nameEN) (\(String(format: "%.1f★", weakest.stars))) is causing background memory pressure."
        case .atRisk:
            headlineZH = "「\(weakest.nameZH)」（\(String(format: "%.1f★", weakest.stars))）已触及红线（真实空闲仅 \(String(format: "%.1f GB", strictGB))），容易引发卡顿或桌面重载。请优先执行 P0 减负方案！"
            headlineEN = "\(weakest.nameEN) (\(String(format: "%.1f★", weakest.stars))) is critically tight (\(String(format: "%.1f GB", strictGB)) strict free). Follow P0 steps to recover space safely."
        }

        return IPhoneHealthRating(
            overallStars: overall,
            band: band,
            dimensions: dims,
            headlineZH: headlineZH,
            headlineEN: headlineEN
        )
    }

    private static func buildMacCleanupItems(
        activeApps: [IPhoneAppStorageItem],
        offloadedApps: [IPhoneAppStorageItem],
        fileSharingItems: [IPhoneFileSharingItem],
        crashes: IPhoneCrashAnalysis,
        profiles: [IPhoneProvisioningProfile],
        macBackups: [MacLocalIOSBackup]
    ) -> [IPhoneMacCleanupItem] {
        var items: [IPhoneMacCleanupItem] = []

        // 1. Crash & Diagnostic Logs (Safe, instant)
        if crashes.totalLogFiles > 0 && crashes.totalLogBytes >= 500_000 {
            items.append(IPhoneMacCleanupItem(
                id: "crashlogs::all",
                kind: .crashLogs,
                title: "系统崩溃与诊断日志 (\(crashes.totalLogFiles) 份)",
                subtitleZH: "清空 iPhone 上历史 .ips 崩溃、Jetsam 与分析日志，完全不影响个人数据",
                subtitleEN: "Clear historical .ips crash, Jetsam & diagnostic logs with zero user data impact",
                sizeBytes: crashes.totalLogBytes,
                bundleID: nil,
                relativePath: nil,
                profileUUID: nil,
                localPath: nil,
                isLowRisk: true,
                warningZH: nil,
                warningEN: nil
            ))
        }

        // 2. Offloaded Zombie Apps holding residual data (>= 10 MB)
        for app in offloadedApps where app.totalBytes >= 10_000_000 {
            items.append(IPhoneMacCleanupItem(
                id: "offloaded::\(app.bundleID)",
                kind: .offloadedZombieApp,
                title: app.displayName,
                subtitleZH: "已卸载的占位 App (\(app.bundleID))，本地仍残留文稿与数据",
                subtitleEN: "Offloaded placeholder app (\(app.bundleID)) still retaining residual documents/data",
                sizeBytes: app.totalBytes,
                bundleID: app.bundleID,
                relativePath: nil,
                profileUUID: nil,
                localPath: nil,
                isLowRisk: false,
                warningZH: "彻底删除后，该 App 保留在手机本地的未同步数据将一并清除",
                warningEN: "Permanently deletes residual local data for this offloaded app"
            ))
        }

        // 3. File Sharing Documents (>= 2 MB)
        for doc in fileSharingItems {
            items.append(IPhoneMacCleanupItem(
                id: "fileshare::\(doc.id)",
                kind: .fileSharingDocument,
                title: "\(doc.appName) / \(doc.fileName)",
                subtitleZH: "共享文档目录文件（\(doc.relativePath)），支持先备份到 Mac 再删除",
                subtitleEN: "File Sharing document (\(doc.relativePath)); can export to Mac before deleting",
                sizeBytes: doc.sizeBytes,
                bundleID: doc.bundleID,
                relativePath: doc.relativePath,
                profileUUID: nil,
                localPath: nil,
                isLowRisk: false,
                warningZH: "建议先点击「备份到 Mac」留底，确认无用后再从手机移除",
                warningEN: "Consider exporting a backup copy to Mac before removing from iPhone"
            ))
        }

        // 4. Large Active Apps (>= 500 MB) — user opt-in uninstall
        for app in activeApps where app.totalBytes >= 500_000_000 {
            // Never suggest uninstalling WeChat/Alipay/Messages implicitly as low risk
            items.append(IPhoneMacCleanupItem(
                id: "active::\(app.bundleID)",
                kind: .activeUnusedApp,
                title: app.displayName,
                subtitleZH: String(format: "活跃 App（本体 %.2f GB + 数据 %.2f GB）· 卸载可立省整包空间", Double(app.staticBytes)/1e9, Double(app.dynamicBytes)/1e9),
                subtitleEN: String(format: "Installed app (App %.2f GB + Data %.2f GB)", Double(app.staticBytes)/1e9, Double(app.dynamicBytes)/1e9),
                sizeBytes: app.totalBytes,
                bundleID: app.bundleID,
                relativePath: nil,
                profileUUID: nil,
                localPath: nil,
                isLowRisk: false,
                warningZH: "卸载会移除该 App 及本机数据（云端账号数据重装登录后可恢复）",
                warningEN: "Uninstalls the app and removes its local container from iPhone"
            ))
        }

        // 5. Expired / Expiring Provisioning Profiles
        for prof in profiles where prof.isExpired || prof.isExpiringSoon {
            items.append(IPhoneMacCleanupItem(
                id: "profile::\(prof.uuid)",
                kind: .provisioningProfile,
                title: prof.name,
                subtitleZH: prof.isExpired ? "已过期开发者签名描述文件" : "14 天内即将到期的开发者签名描述文件",
                subtitleEN: prof.isExpired ? "Expired developer provisioning profile" : "Provisioning profile expiring within 14 days",
                sizeBytes: 16_384,
                bundleID: nil,
                relativePath: nil,
                profileUUID: prof.uuid,
                localPath: nil,
                isLowRisk: true,
                warningZH: nil,
                warningEN: nil
            ))
        }

        // 6. Local Mac Old iOS Backups (Safe Trash)
        for bk in macBackups {
            items.append(IPhoneMacCleanupItem(
                id: "macbackup::\(bk.folderName)",
                kind: .macLocalBackup,
                title: "本机旧备份：\(bk.deviceName) (\(bk.iosVersion))",
                subtitleZH: "位于 Mac 硬盘 MobileSync/Backup，移除将安全移入 macOS 废纸篓（释放 Mac 空间）",
                subtitleEN: "Stored on Mac in MobileSync/Backup; safely moves to macOS Trash (frees Mac space)",
                sizeBytes: bk.sizeBytes,
                bundleID: nil,
                relativePath: nil,
                profileUUID: nil,
                localPath: bk.path,
                isLowRisk: false,
                warningZH: "移除前请确认你的 iCloud 备份或其他备份完好",
                warningEN: "Ensure your iCloud or other backups are up to date before trashing"
            ))
        }

        return items
    }

    private static func buildGuidedTasks(
        device: ConnectedIPhoneSummary,
        battery: IPhoneBatteryHealth,
        storage: IPhoneStorageBreakdown,
        activeApps: [IPhoneAppStorageItem],
        crashes: IPhoneCrashAnalysis
    ) -> [IPhoneGuidedCleanupTask] {
        var tasks: [IPhoneGuidedCleanupTask] = []

        // 1. Unreported Super-Apps (e.g., WeChat)
        let unreported = activeApps.filter(\.dynamicUsageUnavailable)
        if let wechat = unreported.first(where: { $0.bundleID == "com.tencent.xin" }) {
            let extraHint = crashes.topJetsamMemoryHog == "WeChat" ? "（实测已连续触发大流量写盘与 Jetsam 内存告警）" : ""
            tasks.append(IPhoneGuidedCleanupTask(
                id: "guided::wechat",
                priority: "P0",
                titleZH: "清理「微信」内部缓存与大文件\(extraHint)",
                titleEN: "Clear WeChat internal cache & large media",
                estimatedReclaimText: "预计 10 ~ 50+ GB",
                estimatedReclaimBytes: 15_000_000_000,
                stepsZH: "在 iPhone 打开 微信 → 我 → 设置 → 通用 → 存储空间 → 先点「清理缓存」，再按需清理「聊天记录」中不重要的大群视频/原图。",
                stepsEN: "On iPhone: WeChat → Me → Settings → General → Storage → Clear Cache first, then selectively prune large group videos.",
                dataSafetyZH: "仅清理「缓存」完全不影响文字聊天记录与收藏",
                dataSafetyEN: "Clearing Cache never deletes text chat history",
                relatedBundleID: wechat.bundleID
            ))
        }

        // 2. Top DynamicDiskUsage Hogs (>= 1.2 GB data)
        let cacheHints: [String: (String, String, String, String)] = [
            "com.tencent.QQMusic": (
                "QQ音乐 → 我的 → 右上角菜单 → 设置 → 清理占用空间，清空无损/听歌缓存并将缓存上限调至 2 GB。",
                "QQ Music → Settings → Clear Storage & cap audio cache to 2 GB.",
                "不影响歌单与收藏（云端同步）",
                "Playlists & favorites stay synced in cloud"
            ),
            "com.google.ios.youtube": (
                "YouTube → 我 → 下载内容，删除已看离线视频；进入 设置 → 后台播放和下载内容 → 关闭「智能下载」。",
                "YouTube → Downloads → remove watched videos, and turn off Smart Downloads in Settings.",
                "仅删离线视频缓存，不影响账号与订阅",
                "Only removes offline video files"
            ),
            "com.atebits.Tweetie2": (
                "X → 头像 → 设置和支持 → 设置和隐私 → 辅助功能、显示和语言 → 数据使用量 → 清除媒体存储与网页存储。",
                "X → Settings → Data Usage → Clear Media Storage & Web Storage.",
                "纯媒体缓存，零数据风险",
                "Pure media cache, zero data loss"
            ),
            "com.jiangjia.gif": (
                "快手 → 左上角菜单 → 设置 → 清理缓存。",
                "Kuaishou → Settings → Clear Cache.",
                "纯短视频缓存，可放心清零",
                "Pure short-video cache, safe to clear"
            ),
            "com.alipay.iphoneclient": (
                "支付宝 → 我的 → 右上角设置 → 通用 → 存储空间管理 → 清理缓存。",
                "Alipay → Me → Settings → General → Storage → Clear Cache.",
                "账单与资产均在云端，安全清理",
                "All records live in cloud, safe to clear"
            ),
            "com.xingin.discover": (
                "小红书 → 我 → 左上角菜单 → 设置 → 通用设置 → 清理缓存。",
                "Xiaohongshu → Settings → General → Clear Cache.",
                "仅清理图文缓存，不影响收藏与草稿",
                "Only clears browse cache"
            ),
            "com.zhiliaoapp.musically": (
                "TikTok → Profile → Menu → Settings and privacy → Free up space → Clear Cache & Downloads。",
                "TikTok → Settings & privacy → Free up space → Clear Cache & Downloads.",
                "不影响已发布视频与收藏",
                "Does not affect posted videos or favorites"
            ),
            "com.ss.iphone.ugc.Aweme": (
                "抖音 → 我 → 右上角菜单 → 设置 → 清理占用空间。",
                "Douyin → Settings → Free up space.",
                "纯视频缓存，可安全清理",
                "Pure cache, safe to clear"
            ),
            "com.google.chrome.ios": (
                "Chrome → 右下角三点 → 删除浏览数据 → 勾选「缓存的图片和文件」执行清理。",
                "Chrome → Menu → Delete Browsing Data → Cached Images and Files.",
                "保留书签与密码，仅清缓存",
                "Bookmarks and passwords stay intact"
            ),
            "com.tencent.mqq": (
                "QQ → 头像 → 设置 → 通用 → 存储空间 → 清理缓存数据与过期文件。",
                "QQ → Settings → General → Storage → Clear Cache.",
                "仅清缓存不影响聊天记录",
                "Clearing cache preserves chat history"
            ),
        ]

        let bigDataApps = activeApps
            .filter { $0.dynamicBytes >= 1_200_000_000 }
            .prefix(8)

        for app in bigDataApps {
            let gb = Double(app.dynamicBytes) / 1e9
            let estReclaim = Int64(Double(app.dynamicBytes) * 0.78)
            let priority = gb >= 5.0 ? "P0" : "P1"
            let hint = cacheHints[app.bundleID] ?? (
                "打开「\(app.displayName)」→ 设置 → 清理缓存 / 存储空间；若无清理入口（如银行/电商类 App），可前往 iOS 设置 → 通用 → iPhone 储存空间删除后重装。",
                "Open \(app.displayName) → Settings → Clear Cache, or reinstall if all account data is cloud-synced.",
                "建议确认本地无未同步草稿后再清理",
                "Ensure no unsynced local drafts before clearing"
            )

            tasks.append(IPhoneGuidedCleanupTask(
                id: "guided::\(app.bundleID)",
                priority: priority,
                titleZH: String(format: "瘦身「%@」文稿与缓存（当前占 %.2f GB）", app.displayName, gb),
                titleEN: String(format: "Slim down %@ data & cache (%.2f GB)", app.displayName, gb),
                estimatedReclaimText: String(format: "预计释放 %.1f ~ %.1f GB", Double(estReclaim)/1e9 * 0.7, Double(estReclaim)/1e9),
                estimatedReclaimBytes: estReclaim,
                stepsZH: hint.0,
                stepsEN: hint.1,
                dataSafetyZH: hint.2,
                dataSafetyEN: hint.3,
                relatedBundleID: app.bundleID
            ))
        }

        // 3. Reboot to trigger APFS snapshot & CacheDelete reclamation
        let purgeableGB = Double(storage.purgeableEstimatedBytes) / 1e9
        let daysSinceReboot: Double = battery.lastCleanShutdownDate.map { Date().timeIntervalSince($0) / 86400.0 } ?? 0
        if purgeableGB >= 3.0 || daysSinceReboot >= 4.0 || crashes.springBoardKilledCount > 0 {
            tasks.append(IPhoneGuidedCleanupTask(
                id: "guided::reboot_apfs",
                priority: "P0",
                titleZH: String(format: "完整重启一次 iPhone（回收 APFS 快照与 %.1f GB 可清除缓存）", purgeableGB),
                titleEN: String(format: "Restart iPhone once to reclaim APFS snapshots & %.1f GB cache", purgeableGB),
                estimatedReclaimText: String(format: "预计释放 %.1f ~ %.1f GB", max(1.0, purgeableGB * 0.6), max(2.0, purgeableGB + 3.0)),
                estimatedReclaimBytes: max(2_000_000_000, storage.purgeableEstimatedBytes),
                stepsZH: "完成上述 App 缓存清理后，长按侧边键 + 音量键滑块关机，等待 10 秒再开机。系统会自动触发 APFS 本地快照回收并重置内存碎片。",
                stepsEN: "After clearing app caches, power off completely for 10 seconds and turn back on to reclaim APFS snapshots and clear memory fragmentation.",
                dataSafetyZH: "100% 安全，零数据风险",
                dataSafetyEN: "100% safe, zero data risk",
                relatedBundleID: nil
            ))
        }

        // 4. Battery thermal / charge limit tip if peak temp high or high cycles
        if let maxT = battery.maxHistoricalTempCelsius, maxT >= 45.0 {
            tasks.append(IPhoneGuidedCleanupTask(
                id: "guided::battery_limit",
                priority: "P2",
                titleZH: String(format: "开启电池 80%%~85%% 充电上限（历史峰值温度曾达 %.1f°C）", maxT),
                titleEN: String(format: "Enable 80–85%% Charge Limit (peak temp reached %.1f°C)", maxT),
                estimatedReclaimText: "延长电池寿命",
                estimatedReclaimBytes: 0,
                stepsZH: "前往 iPhone 设置 → 电池 → 充电 → 将充电上限设为 80% 或 85%，并尽量避免无线快充时同时高负载使用。",
                stepsEN: "Settings → Battery → Charging → Set Charge Limit to 80–85% and avoid heavy use while fast wireless charging.",
                dataSafetyZH: "可显著减缓 700+ 循环后的电芯化学衰减",
                dataSafetyEN: "Reduces chemical aging beyond 700+ cycles",
                relatedBundleID: nil
            ))
        }

        return tasks
    }

    private static func clamp(_ v: Double) -> Double {
        (max(1.0, min(5.0, v)) * 10.0).rounded() / 10.0
    }
}

// MARK: - Mac-Assisted Cleanup Executor (Explicit User-Confirmed Actions)

public enum IPhoneCleanupExecutor {

    public static func execute(
        udid: String,
        items: [IPhoneMacCleanupItem],
        backupFileSharingBeforeDelete: Bool,
        onProgress: @escaping @Sendable (Int, Int, String) -> Void
    ) async -> [IPhoneCleanupLogEntry] {
        await Task.detached(priority: .userInitiated) {
            var logs: [IPhoneCleanupLogEntry] = []
            let total = items.count
            for (idx, item) in items.enumerated() {
                onProgress(idx + 1, total, item.title)

                switch item.kind {
                case .offloadedZombieApp, .activeUnusedApp:
                    guard let bid = item.bundleID else { continue }
                    let rc = mo_ios_instproxy_uninstall(udid, bid)
                    logs.append(IPhoneCleanupLogEntry(
                        title: item.title,
                        success: rc == 0,
                        detail: rc == 0
                            ? "已从 iPhone 彻底卸载 (\(bid))"
                            : "卸载失败 (错误码 \(rc)，请确认手机已解锁)"
                    ))

                case .crashLogs:
                    var removedCount: Int32 = 0
                    var removedBytes: Int64 = 0
                    let rc = mo_ios_crashlogs_clear(udid, &removedCount, &removedBytes)
                    let mb = Double(removedBytes) / 1e6
                    logs.append(IPhoneCleanupLogEntry(
                        title: item.title,
                        success: rc == 0,
                        detail: rc == 0
                            ? String(format: "已清理 %d 份历史日志，释放 %.1f MB", removedCount, mb)
                            : "清理日志失败 (错误码 \(rc))"
                    ))

                case .fileSharingDocument:
                    guard let bid = item.bundleID, let remotePath = item.relativePath else { continue }
                    if backupFileSharingBeforeDelete {
                        let backupDir = FileManager.default.homeDirectoryForCurrentUser
                            .appendingPathComponent("Downloads/MO-iPhone-Backup/\(bid)", isDirectory: true)
                        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
                        let destURL = backupDir.appendingPathComponent(URL(fileURLWithPath: remotePath).lastPathComponent)
                        let expRC = mo_ios_house_arrest_export_file(udid, bid, remotePath, destURL.path)
                        if expRC != 0 {
                            logs.append(IPhoneCleanupLogEntry(
                                title: item.title,
                                success: false,
                                detail: "备份导出到 Mac 失败 (错误码 \(expRC))，已中止删除以保护文件"
                            ))
                            continue
                        }
                    }
                    let rc = mo_ios_house_arrest_remove_path(udid, bid, remotePath)
                    logs.append(IPhoneCleanupLogEntry(
                        title: item.title,
                        success: rc == 0,
                        detail: rc == 0
                            ? (backupFileSharingBeforeDelete ? "已先备份至 ~/Downloads/MO-iPhone-Backup 并从手机删除" : "已从共享文档目录删除")
                            : "删除失败 (错误码 \(rc))"
                    ))

                case .provisioningProfile:
                    guard let uuid = item.profileUUID else { continue }
                    let rc = mo_ios_misagent_remove_profile(udid, uuid)
                    logs.append(IPhoneCleanupLogEntry(
                        title: item.title,
                        success: rc == 0,
                        detail: rc == 0 ? "已移除过期描述文件" : "移除失败 (错误码 \(rc))"
                    ))

                case .macLocalBackup:
                    guard let localPath = item.localPath else { continue }
                    do {
                        var resulting: NSURL?
                        try FileManager.default.trashItem(at: URL(fileURLWithPath: localPath), resultingItemURL: &resulting)
                        logs.append(IPhoneCleanupLogEntry(
                            title: item.title,
                            success: true,
                            detail: "已安全移入 macOS 废纸篓（随时可还原）"
                        ))
                    } catch {
                        logs.append(IPhoneCleanupLogEntry(
                            title: item.title,
                            success: false,
                            detail: "移入废纸篓失败：\(error.localizedDescription)"
                        ))
                    }
                }
            }
            return logs
        }.value
    }

    public static func exportSingleFileSharingDocument(
        udid: String,
        bundleID: String,
        remotePath: String,
        to destinationURL: URL
    ) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            mo_ios_house_arrest_export_file(udid, bundleID, remotePath, destinationURL.path) == 0
        }.value
    }
}

// MARK: - Redacted Markdown Report Generator

public enum IPhoneMarkdownExporter {
    public static func renderMarkdown(snapshot: IPhoneAuditSnapshot, aiDeepReport: String?) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"

        var md = """
        # \(snapshot.device.marketingName) 深度健康体检与清理报告

        - **生成工具**：MO-Clean（摩可灵）
        - **检测时间**：\(df.string(from: snapshot.capturedAt))
        - **设备规格**：\(snapshot.device.marketingName) (`\(snapshot.device.productType)`) · \(snapshot.device.capacityLabel) · iOS \(snapshot.device.iosVersion) (`\(snapshot.device.buildVersion)`)
        - **综合评分**：**\(String(format: "%.1f / 5.0 ★", snapshot.rating.overallStars))** — \(snapshot.rating.headlineZH)

        ---

        ## 一、电池与硬件体检

        - **当前电量**：\(snapshot.battery.currentCapacityPercent)%（\(snapshot.battery.isCharging ? "充电中" : "未充电")）
        - **电池循环次数**：\(snapshot.battery.cycleCount.map { "\($0) 次" } ?? "未知")\(snapshot.battery.operatingDays.map { String(format: "（累计通电 %.0f 天）", $0) } ?? "")
        - **电池健康度**：标称 \(snapshot.battery.nominalHealthPercent.map { String(format: "%.1f%%", $0) } ?? "未知") · 实测满充 \(snapshot.battery.measuredHealthPercent.map { String(format: "%.1f%%", $0) } ?? "未知")（\(snapshot.battery.rawMaxCapacityMAh ?? 0) / \(snapshot.battery.designCapacityMAh ?? 0) mAh）
        - **温度与稳定性**：实时 \(snapshot.battery.temperatureCelsius.map { String(format: "%.1f°C", $0) } ?? "—") · 历史峰值 \(snapshot.battery.maxHistoricalTempCelsius.map { String(format: "%.1f°C", $0) } ?? "—") · 异常断电 \(snapshot.battery.lifetimeUPOCount ?? 0) 次 · 内核 Panic \(snapshot.crashes.panicCount) 次
        """

        if let nvme = snapshot.nvme {
            md += "\n- **内置闪存**：`\(nvme.modelNumber)`（\(nvme.vendorName) · FW `\(nvme.firmwareRevision)` · 状态 `\(nvme.nandStatus)`）\n"
        }

        md += """

        ## 二、存储空间分布

        - **APFS 容器总量**：\(fmtGB(snapshot.storage.apfsTotalBytes))
        - **真实即时可用空间**：**\(fmtGB(snapshot.storage.strictFreeBytes))**（\(String(format: "%.1f%%", snapshot.storage.strictFreePercent))）
        - **含可回收缓存可用空间**：\(fmtGB(snapshot.storage.restoreAvailableBytes))（可清除缓存约 \(fmtGB(snapshot.storage.purgeableEstimatedBytes))）
        - **活跃 App（\(snapshot.activeApps.count) 个）**：本体 \(fmtGB(snapshot.storage.activeAppsStaticBytes)) + 文稿与数据 \(fmtGB(snapshot.storage.activeAppsDynamicBytes))
        - **已卸载占位 App（\(snapshot.offloadedApps.count) 个）**：滞留僵尸数据 **\(fmtGB(snapshot.storage.offloadedAppsDynamicBytes))**
        - **系统数据 / 照片 / 共享容器 / 未上报容器**：\(fmtGB(snapshot.storage.systemAndUnattributedBytes))

        ### 活跃 App 占用 Top 15

        | 排名 | App | 总计 | 本体 | 文稿与数据 |
        | :---: | :--- | ---: | ---: | ---: |
        """

        for (i, app) in snapshot.activeApps.prefix(15).enumerated() {
            let dataCol = app.dynamicUsageUnavailable ? "iOS 未上报（需手机端查看）" : fmtGB(app.dynamicBytes)
            md += "\n| \(i + 1) | \(app.displayName) | \(fmtGB(app.totalBytes)) | \(fmtGB(app.staticBytes)) | \(dataCol) |"
        }

        md += "\n\n## 三、推荐减负清单\n"
        for task in snapshot.guidedTasks {
            md += "\n- **[\(task.priority)] \(task.titleZH)**（\(task.estimatedReclaimText)）\n  - 操作：\(task.stepsZH)\n  - 安全性：\(task.dataSafetyZH)\n"
        }

        if let ai = aiDeepReport, !ai.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            md += "\n---\n\n## 四、AI 深度会诊建议\n\n\(ai)\n"
        }

        return md
    }

    private static func fmtGB(_ bytes: Int64) -> String {
        if bytes >= 1_000_000_000 {
            return String(format: "%.2f GB", Double(bytes) / 1e9)
        }
        return String(format: "%.1f MB", Double(bytes) / 1e6)
    }
}
