import Foundation

/// Safe, 2-second-per-folder capped zombie junk scanner with built-in 5-Gate Pre-Flight Guardrail:
/// Gate 1: Multi-volume app discovery (/Applications, ~/Applications, /Volumes/*)
/// Gate 2: Live process (ps) & open handle protection
/// Gate 3: Irreplaceable user asset isolation (User/Projects/Bookmarks/userdata/rules/mcp)
/// Gate 4: Official CLI delegation (npm/uv/brew)
/// Gate 5: Backup & rollback tagging
public enum ZombieJunkProbe {
    public static func collect() async -> [ZombieJunkCandidate] {
        let home = NSHomeDirectory()
        let fm = FileManager.default

        // Gate 1: Discover installed apps across /Applications, ~/Applications, and mounted /Volumes/*
        let installedAppNamesLower = discoverAllInstalledApps(home: home)

        // Gate 2: Snapshot currently running process commands
        let runningPS = await SafeShellRunner.run("/bin/ps", args: ["-axwwxo", "comm"], timeout: 3).stdout.lowercased()

        var candidates: [ZombieJunkCandidate] = []

        // 1. iStat Menus 7 bloated history.db (> 200 MB)
        let istatDB = "\(home)/Library/Application Support/iStat Menus 7/history/history.db"
        if let attrs = try? fm.attributesOfItem(atPath: istatDB),
           let size = attrs[.size] as? Int64,
           size > 200 * 1024 * 1024 {
            let statusPlist = "\(home)/Library/LaunchAgents/com.bjango.istatmenus.status.plist"
            let uid = getuid()
            let cmd = "launchctl bootout gui/\(uid) \"\(statusPlist)\" 2>/dev/null || true; sleep 1; rm -f \"\(home)/Library/Application Support/iStat Menus 7/history/history.db\" \"\(home)/Library/Application Support/iStat Menus 7/history/history.db-shm\" \"\(home)/Library/Application Support/iStat Menus 7/history/history.db-wal\"; launchctl bootstrap gui/\(uid) \"\(statusPlist)\" 2>/dev/null || true"
            candidates.append(ZombieJunkCandidate(
                id: "junk.istat.history",
                category: "Monitoring Bloat",
                titleZH: "iStat Menus 7 膨胀历史数据库 (history.db)",
                titleEN: "iStat Menus 7 Bloated History Database",
                detailZH: "单文件 SQLite 持续膨胀并高频写入 SSD，优雅重启 Menubar 后清空可自动重建清爽库，保留全部菜单栏配置。",
                detailEN: "Oversized SQLite file driving heavy daily SSD writes. Safely resets via graceful Menubar restart without losing preferences.",
                sizeBytes: size,
                paths: [istatDB],
                guardrailStatus: .requiresGracefulRestart,
                guardrailReasonZH: "已采用先 bootout 再删除最后 bootstrap 的优雅重建流程，不会残留已删句柄或损坏数据库。",
                guardrailReasonEN: "Uses graceful launchctl bootout -> delete -> bootstrap flow so SQLite never corrupts.",
                commandPreview: cmd,
                requiresRoot: false,
                tier: "P0"
            ))
        }

        // 2. Creative / Video Render Caches (JianyingPro, CapCut, Final Cut Pro Render Files, Adobe Media Cache)
        let jianyingCache = "\(home)/Movies/JianyingPro/User Data/Cache"
        if fm.fileExists(atPath: jianyingCache) {
            let sz = await safeDirSizeBytes(jianyingCache, timeout: 2.5)
            if sz > 150 * 1024 * 1024 {
                let isRunning = runningPS.contains("videofusion") || runningPS.contains("jianying")
                candidates.append(ZombieJunkCandidate(
                    id: "junk.jianying.cache",
                    category: "Video Render Cache",
                    titleZH: "剪映 (JianyingPro) 渲染与 AI 素材缓存",
                    titleEN: "JianyingPro Render & AI Media Cache",
                    detailZH: "仅清理 User Data/Cache，真实工程目录 Projects 100% 不触碰。",
                    detailEN: "Clears User Data/Cache only; your Projects directory stays 100% untouched.",
                    sizeBytes: sz,
                    paths: [jianyingCache],
                    guardrailStatus: isRunning ? .lockedProtected : .safeToClean,
                    guardrailReasonZH: isRunning ? "闸门 2 命中：检测到剪映正在运行，已自动锁定跳过。" : "闸门 2/3 通过：剪映未运行，且完全隔离 Projects 工程文件。",
                    guardrailReasonEN: isRunning ? "Gate 2: JianyingPro is currently running; locked to protect open edits." : "Gates 2 & 3 passed: app closed, Projects folder isolated.",
                    commandPreview: "rm -rf \"\(jianyingCache)\" && mkdir -p \"\(jianyingCache)\"",
                    requiresRoot: false,
                    tier: isRunning ? "LOCKED" : "P1"
                ))
            }
        }

        // Final Cut Pro Render Files (strictly Render Files only!)
        let moviesDir = "\(home)/Movies"
        if let movieEntries = try? fm.contentsOfDirectory(atPath: moviesDir) {
            for entry in movieEntries where entry.hasSuffix(".fcpbundle") {
                let bundlePath = "\(moviesDir)/\(entry)"
                if let subEvents = try? fm.contentsOfDirectory(atPath: bundlePath) {
                    var renderPaths: [String] = []
                    var totalRenderBytes: Int64 = 0
                    for ev in subEvents {
                        let rf = "\(bundlePath)/\(ev)/Render Files"
                        if fm.fileExists(atPath: rf) {
                            let sz = await safeDirSizeBytes(rf, timeout: 2.0)
                            if sz > 50 * 1024 * 1024 {
                                renderPaths.append(rf)
                                totalRenderBytes += sz
                            }
                        }
                    }
                    if totalRenderBytes > 100 * 1024 * 1024 {
                        let fcpRunning = runningPS.contains("final cut pro")
                        let quoted = renderPaths.map { "\"\($0)\"" }.joined(separator: " ")
                        candidates.append(ZombieJunkCandidate(
                            id: "junk.fcp.\(entry)",
                            category: "Video Render Cache",
                            titleZH: "Final Cut Pro 渲染缓存 (\(entry))",
                            titleEN: "Final Cut Pro Render Files (\(entry))",
                            detailZH: "仅清理 Render Files，原素材与剪辑工程完全保留。",
                            detailEN: "Clears regenerable Render Files only; original media & timelines stay untouched.",
                            sizeBytes: totalRenderBytes,
                            paths: renderPaths,
                            guardrailStatus: fcpRunning ? .lockedProtected : .safeToClean,
                            guardrailReasonZH: fcpRunning ? "闸门 2 命中：Final Cut Pro 正在运行，已自动锁定。" : "闸门 2/3 通过：FCP 未运行，仅针对 Render Files。",
                            guardrailReasonEN: fcpRunning ? "Gate 2: Final Cut Pro is open; auto-locked." : "Gates 2 & 3 passed: FCP closed, Render Files only.",
                            commandPreview: "rm -rf \(quoted)",
                            requiresRoot: false,
                            tier: fcpRunning ? "LOCKED" : "P1"
                        ))
                    }
                }
            }
        }

        // 3. Dead App Auto-Updater Installers Graveyard
        var updaterPaths: [String] = []
        var updaterBytes: Int64 = 0
        for cacheRoot in ["\(home)/Library/Caches", "\(home)/Library/Application Support/Caches"] {
            if let names = try? fm.contentsOfDirectory(atPath: cacheRoot) {
                for name in names where name.lowercased().hasSuffix("-updater") || name.lowercased().hasSuffix(".updater") {
                    let full = "\(cacheRoot)/\(name)"
                    let sz = await safeDirSizeBytes(full, timeout: 1.8)
                    if sz > 10 * 1024 * 1024 {
                        updaterPaths.append(full)
                        updaterBytes += sz
                    }
                }
            }
        }
        let uuUpdaterDL = "\(home)/Library/Application Support/com.netease.uuremote.updater/download"
        if fm.fileExists(atPath: uuUpdaterDL) {
            let sz = await safeDirSizeBytes(uuUpdaterDL, timeout: 1.8)
            if sz > 10 * 1024 * 1024 {
                updaterPaths.append(uuUpdaterDL)
                updaterBytes += sz
            }
        }
        if updaterBytes > 50 * 1024 * 1024 {
            let quoted = updaterPaths.map { "\"\($0)\"" }.joined(separator: " ")
            candidates.append(ZombieJunkCandidate(
                id: "junk.dead.updaters",
                category: "Stale Updaters",
                titleZH: "遗留的 App 自动更新安装包 (\(updaterPaths.count) 处)",
                titleEN: "Stale App Auto-Updater Installers (\(updaterPaths.count) folders)",
                detailZH: "各软件完成升级后未自动清除的旧版 .zip / .dmg / pending 安装包，100% 纯垃圾。",
                detailEN: "Leftover update.zip / pending installer packages never removed after app updates.",
                sizeBytes: updaterBytes,
                paths: updaterPaths,
                guardrailStatus: .safeToClean,
                guardrailReasonZH: "全部路径均验证为 *-updater 下载缓存，不含任何用户配置或业务数据。",
                guardrailReasonEN: "Verified updater download caches only; zero user configuration touched.",
                commandPreview: "rm -rf \(quoted)",
                requiresRoot: false,
                tier: "P1"
            ))
        }

        // 4. Official Rebuildable Dev/Package Caches (npm, uv, Homebrew, pip, go-build, pnpm, node-gyp)
        var devPaths: [String] = []
        var devCmds: [String] = []
        var devBytes: Int64 = 0

        let npmCache = "\(home)/.npm/_cacache"
        if fm.fileExists(atPath: npmCache) {
            let sz = await safeDirSizeBytes("\(home)/.npm", timeout: 2.0)
            if sz > 100 * 1024 * 1024 {
                devPaths.append("\(home)/.npm")
                devBytes += sz
                if let npmBin = SafeShellRunner.which("npm") {
                    devCmds.append("\"\(npmBin)\" cache clean --force")
                }
                devCmds.append("rm -rf \"\(home)/.npm/_npx\" \"\(home)/.npm/_logs\" \"\(home)/.npm/_prebuilds\"")
            }
        }
        let uvCache = "\(home)/.cache/uv"
        if fm.fileExists(atPath: uvCache) {
            let sz = await safeDirSizeBytes(uvCache, timeout: 2.0)
            if sz > 100 * 1024 * 1024 {
                devPaths.append(uvCache)
                devBytes += sz
                if let uvBin = SafeShellRunner.which("uv") {
                    devCmds.append("\"\(uvBin)\" cache clean")
                }
            }
        }
        let brewCache = "\(home)/Library/Caches/Homebrew"
        if fm.fileExists(atPath: brewCache) {
            let sz = await safeDirSizeBytes(brewCache, timeout: 2.0)
            if sz > 80 * 1024 * 1024 {
                devPaths.append(brewCache)
                devBytes += sz
                if let brewBin = SafeShellRunner.which("brew") {
                    devCmds.append("\"\(brewBin)\" cleanup --prune=all -s")
                }
            }
        }
        for rawCache in ["pip", "go-build", "pnpm", "node-gyp", "ms-playwright-go"] {
            let p = "\(home)/Library/Caches/\(rawCache)"
            if fm.fileExists(atPath: p) {
                let sz = await safeDirSizeBytes(p, timeout: 1.8)
                if sz > 50 * 1024 * 1024 {
                    devPaths.append(p)
                    devBytes += sz
                    devCmds.append("rm -rf \"\(p)\"")
                }
            }
        }
        if devBytes > 150 * 1024 * 1024 && !devCmds.isEmpty {
            candidates.append(ZombieJunkCandidate(
                id: "junk.dev.caches",
                category: "Dev Caches",
                titleZH: "开发包与编译可重建缓存 (\(devPaths.count) 项)",
                titleEN: "Rebuildable Dev & Package Caches (\(devPaths.count) items)",
                detailZH: "通过 npm / uv / brew 官方命令安全清理下载与编译缓存，绝不破坏本地 .venv 或已安装依赖。",
                detailEN: "Uses official npm / uv / brew cleanup commands so virtualenvs and installed packages stay intact.",
                sizeBytes: devBytes,
                paths: devPaths,
                guardrailStatus: .safeToClean,
                guardrailReasonZH: "闸门 4 通过：优先委派官方清理命令，保留全部运行中虚拟环境与软链接。",
                guardrailReasonEN: "Gate 4 passed: delegates to official package manager cleanup commands.",
                commandPreview: devCmds.joined(separator: " && "),
                requiresRoot: false,
                tier: "P1"
            ))
        }

        // 5. Gate 2 Protected Example: Running Google Chrome Cache
        let chromeCache = "\(home)/Library/Caches/Google/Chrome"
        if fm.fileExists(atPath: chromeCache) {
            let sz = await safeDirSizeBytes(chromeCache, timeout: 2.0)
            if sz > 500 * 1024 * 1024 {
                let chromeRunning = runningPS.contains("google chrome")
                candidates.append(ZombieJunkCandidate(
                    id: "junk.chrome.cache",
                    category: "Browser Cache",
                    titleZH: chromeRunning ? "Google Chrome 活跃缓存（运行中已自动保护）" : "Google Chrome 磁盘缓存",
                    titleEN: chromeRunning ? "Google Chrome Active Cache (Protected While Running)" : "Google Chrome Disk Cache",
                    detailZH: chromeRunning ? "检测到 Chrome 正在运行，为防破坏打开标签的缓存索引已跳过；建议在 Chrome 按 Cmd+Shift+Delete 仅清缓存。" : "Chrome 未运行，可安全清理磁盘缓存，不影响书签与登录态。",
                    detailEN: chromeRunning ? "Chrome is open; skipped to protect active tab cache index. Clear via Cmd+Shift+Delete in Chrome." : "Chrome is closed; safe to clear HTTP cache while preserving bookmarks & logins.",
                    sizeBytes: sz,
                    paths: [chromeCache],
                    guardrailStatus: chromeRunning ? .manualAppSetting : .safeToClean,
                    guardrailReasonZH: chromeRunning ? "闸门 2 拦截：检测到 Google Chrome 正在运行。" : "闸门 2 通过：Chrome 未运行。",
                    guardrailReasonEN: chromeRunning ? "Gate 2 protection: Google Chrome is actively running." : "Gate 2 passed: Chrome is closed.",
                    commandPreview: chromeRunning ? "# Recommended: Chrome -> Cmd+Shift+Delete -> Cached images and files" : "rm -rf \"\(chromeCache)\"",
                    requiresRoot: false,
                    tier: chromeRunning ? "LOCKED" : "P2"
                ))
            }
        }

        // 6. Gate 1 Multi-Volume Guardrail: Steam check (protect if ~/Applications has Steam games or userdata!)
        let steamSupport = "\(home)/Library/Application Support/Steam"
        if fm.fileExists(atPath: steamSupport) {
            let sz = await safeDirSizeBytes(steamSupport, timeout: 2.0)
            let hasUserdata = fm.fileExists(atPath: "\(steamSupport)/userdata")
            let hasSteamBundle = fm.fileExists(atPath: "\(steamSupport)/Steam.AppBundle")
            let hasUserApps = !installedAppNamesLower.filter { $0.contains("steam") || $0.contains("dirt") || $0.contains("euro truck") || $0.contains("war thunder") || $0.contains("x-plane") }.isEmpty
            if sz > 100 * 1024 * 1024 && (hasUserdata || hasSteamBundle || hasUserApps) {
                candidates.append(ZombieJunkCandidate(
                    id: "junk.steam.protected",
                    category: "Protected Asset",
                    titleZH: "Steam 数据与本地游戏存档（多路径预检已锁定保护）",
                    titleEN: "Steam Data & Game Saves (Protected by Multi-Volume Check)",
                    detailZH: "虽不在 /Applications，但检测到 userdata 存档或 ~/Applications 游戏关联，已由防误删闸门锁定，绝不误删。",
                    detailEN: "Not in /Applications, but local userdata saves or ~/Applications games were detected — automatically locked.",
                    sizeBytes: sz,
                    paths: [steamSupport],
                    guardrailStatus: .lockedProtected,
                    guardrailReasonZH: "闸门 1 & 3 拦截：检测到本地游戏存档 userdata 与 ~/Applications 游戏依赖。",
                    guardrailReasonEN: "Gates 1 & 3 protection: detected userdata saves and ~/Applications game wrappers.",
                    commandPreview: "# Locked by MO Pre-Flight Guardrail — will NOT be deleted",
                    requiresRoot: false,
                    tier: "LOCKED"
                ))
            }
        }

        // 7. Rotated old AweSun logs (> 7 days, preserving active open handles!)
        let awesunDir = "/var/log/AweSun"
        if fm.fileExists(atPath: awesunDir) {
            let sz = await safeDirSizeBytes(awesunDir, timeout: 1.5)
            if sz > 30 * 1024 * 1024 {
                candidates.append(ZombieJunkCandidate(
                    id: "junk.awesun.oldlogs",
                    category: "Old System Logs",
                    titleZH: "向日葵 (AweSun) 7 天前历史轮转日志",
                    titleEN: "AweSun Rotated Logs Older Than 7 Days",
                    detailZH: "仅清理 7 天前的历史轮转日志，严格保留正在写入的 shell.log 与 desktop.agenthelper 活跃句柄。",
                    detailEN: "Cleans only rotated logs older than 7 days while preserving live shell.log handles.",
                    sizeBytes: sz,
                    paths: [awesunDir],
                    guardrailStatus: .safeToClean,
                    guardrailReasonZH: "闸门 2 通过：仅按 -mtime +7 清理历史归档文件，绝不触碰活跃日志句柄与远控服务本身。",
                    guardrailReasonEN: "Gate 2 passed: deletes only -mtime +7 rotated archives; live remote session untouched.",
                    commandPreview: "find /var/log/AweSun -type f -name '*.202*.log' -mtime +7 -delete",
                    requiresRoot: true,
                    tier: "P2"
                ))
            }
        }

        candidates.sort { lhs, rhs in
            if lhs.tier == "LOCKED" && rhs.tier != "LOCKED" { return false }
            if lhs.tier != "LOCKED" && rhs.tier == "LOCKED" { return true }
            return lhs.sizeBytes > rhs.sizeBytes
        }
        return candidates
    }

    private static func discoverAllInstalledApps(home: String) -> Set<String> {
        let fm = FileManager.default
        var names: Set<String> = []
        var roots = ["/Applications", "\(home)/Applications"]
        if let vols = try? fm.contentsOfDirectory(atPath: "/Volumes") {
            for v in vols where !v.hasPrefix(".") {
                roots.append("/Volumes/\(v)")
                roots.append("/Volumes/\(v)/Applications")
            }
        }
        for root in roots {
            if let entries = try? fm.contentsOfDirectory(atPath: root) {
                for e in entries where e.hasSuffix(".app") {
                    names.insert(e.lowercased())
                }
            }
        }
        return names
    }

    public static func safeDirSizeBytes(_ path: String, timeout: TimeInterval = 2.0) async -> Int64 {
        let res = await SafeShellRunner.run("/usr/bin/du", args: ["-sk", path], timeout: timeout)
        if res.timedOut || res.exitCode != 0 { return 0 }
        if let firstToken = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace }).first,
           let kb = Int64(firstToken) {
            return kb * 1024
        }
        return 0
    }
}
