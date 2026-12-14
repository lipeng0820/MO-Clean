import SwiftUI

public struct AuditModulesView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme
    @State private var selectedDiskWriteDayIndex: Int = 0
    @State private var selectedForensicsTab: ForensicsTab = .persistent
    @State private var expandedAlertGroups: Set<String> = []
    @State private var showAllAlertGroups: Bool = false

    public init() {}

    private enum ForensicsTab: Hashable {
        case persistent
        case alerts
    }

    private struct GroupedDiskWriteAlert: Identifiable {
        let id: String
        let command: String
        let coalitionLabel: String?
        let patternLabelZH: String
        let patternLabelEN: String
        let peakWritesMB: Double
        let peakDurationSeconds: Double
        let latestTimeText: String
        let hottestStack: String
        let items: [DiskWriteAlertSummary]
    }

    public var body: some View {
        @Bindable var bindState = state

        VStack(spacing: 0) {
            // Segmented Clinical Module Picker
            HStack {
                Picker("Module", selection: $bindState.selectedAuditTab) {
                    Text(l10n.t("硬件与 SSD", "Hardware & SSD")).tag(AuditSubTab.hardware)
                    Text(l10n.t("空间与快照", "Storage & APFS")).tag(AuditSubTab.storage)
                    Text(l10n.t("日志与进程", "Logs & Processes")).tag(AuditSubTab.logsAndProcesses)
                    Text(l10n.t("凌晨与自启项", "Overnight & Launchd")).tag(AuditSubTab.overnightAndServices)
                    Text(l10n.t("僵尸系统垃圾", "Zombie Junk")).tag(AuditSubTab.zombieJunk)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 10)

            if state.isAuditing && state.currentSnapshot == nil {
                ScrollView {
                    AuditLiveProgressCard(
                        progress: state.auditProgress,
                        phaseText: state.auditPhaseText,
                        isChinese: l10n.isChinese,
                        onStop: { state.stopAudit() }
                    )
                    .frame(maxWidth: 740)
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                .scrollContentBackground(.hidden)
            } else if let snap = state.currentSnapshot {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if state.isAuditing {
                            AuditLiveProgressCard(
                                progress: state.auditProgress,
                                phaseText: state.auditPhaseText,
                                isChinese: l10n.isChinese,
                                onStop: { state.stopAudit() }
                            )
                        }

                        switch state.selectedAuditTab {
                        case .hardware:
                            hardwareSection(snap)
                        case .storage:
                            storageSection(snap)
                        case .logsAndProcesses:
                            logsSection(snap)
                        case .overnightAndServices:
                            overnightSection(snap)
                        case .zombieJunk:
                            junkSection(snap)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 1040)
                    .frame(maxWidth: .infinity)
                }
                .scrollContentBackground(.hidden)
            } else {
                EmptyGuideStage(
                    topPadding: 18,
                    title: l10n.t("尚未采集本机分板块体检数据", "No Audit Telemetry Collected Yet"),
                    subtitle: l10n.t(
                        "点击下方按钮执行一次全机安全只读体检（100% 只读、无需授权密码），MO 将同步采集全部 5 大板块的原始硬件寿命、空间快照与系统日志证据。",
                        "Run a full read-only audit (100% read-only, no password needed) to collect telemetry across all 5 clinical modules simultaneously."
                    )
                ) {
                    GuideIconBadge(systemName: "list.bullet.clipboard", tint: MOTheme.sky)
                } actions: {
                    Button {
                        state.startSafeAudit(navigateToOverview: false)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "stethoscope")
                            Text(l10n.s(.runSafeAudit))
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.emerald)
                }
            }
        }
    }

    // MARK: - 1. Hardware & SSD

    private func hardwareSection(_ snap: AuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label(snap.smart.modelName, systemImage: "internaldrive.fill")
                            .font(.headline)
                        Spacer()
                        Text(snap.smart.smartPassed ? "SMART PASSED" : "SMART WARNING")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background((snap.smart.smartPassed ? MOTheme.emerald : MOTheme.coral).opacity(0.16), in: Capsule())
                            .foregroundStyle(snap.smart.smartPassed ? MOTheme.emerald : MOTheme.coral)
                    }

                    // Strictly symmetric 4x2 SMART Grid
                    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                        GridRow {
                            kvBox(l10n.t("已用寿命 (Wear)", "Percentage Used"), snap.smart.percentageUsed.map { "\($0)%" } ?? "N/A")
                            kvBox(l10n.t("备用块 (Spare)", "Available Spare"), snap.smart.availableSpare.map { "\($0)%" } ?? "N/A")
                            kvBox(l10n.t("SSD 温度", "Temperature"), snap.smart.temperatureCelsius.map { "\($0)°C" } ?? "N/A")
                            kvBox(l10n.t("累计写入 (TBW)", "Data Written"), snap.smart.dataUnitsWrittenTB.map { String(format: "%.1f TB", $0) } ?? "N/A")
                        }
                        GridRow {
                            kvBox(l10n.t("累计读取", "Data Read"), snap.smart.dataUnitsReadTB.map { String(format: "%.1f TB", $0) } ?? "N/A")
                            kvBox(l10n.t("通电时长", "Power On Hours"), snap.smart.powerOnHours.map { "\($0) h" } ?? "N/A")
                            kvBox(l10n.t("异常关机", "Unsafe Shutdowns"), snap.smart.unsafeShutdowns.map { "\($0) / \(snap.smart.powerCycles ?? 0)" } ?? "N/A")
                            kvBox(l10n.t("介质错误", "Media Errors"), snap.smart.mediaErrors.map { "\($0)" } ?? "0")
                        }
                    }
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(l10n.t("系统安全基线与网络优先级", "Security Baseline & Network Priority"), systemImage: "lock.shield")
                        .font(.headline)
                    HStack(spacing: 12) {
                        boolChip("SIP", ok: snap.securityNet.sipEnabled)
                        boolChip("FileVault", ok: snap.securityNet.fileVaultOn)
                        boolChip("Gatekeeper", ok: snap.securityNet.gatekeeperEnabled)
                        boolChip(l10n.t("无热节流", "No Throttling"), ok: !snap.securityNet.thermalWarning)
                        boolChip(l10n.t("0 第三方 KEXT", "0 3rd-Party KEXTs"), ok: snap.securityNet.thirdPartyKexts.isEmpty)
                    }
                    Divider()
                    Text(l10n.t("网卡服务顺序：", "Network Service Order: ") + snap.securityNet.networkServiceOrder.prefix(5).joined(separator: " → "))
                        .font(.system(size: 12, design: .monospaced))
                    if snap.securityNet.wifiAheadOfActiveEthernet {
                        Label(l10n.t("检测到 Wi-Fi 优先级排在已连接的有线网卡之前，建议在工作台调整为 Ethernet 优先。", "Wi-Fi is ranked ahead of active wired Ethernet. Reorder in Workbench."), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(MOTheme.amber)
                    }
                }
            }
        }
    }

    // MARK: - 2. Storage & APFS

    private func storageSection(_ snap: AuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassCard {
                APFSStorageBar(storage: snap.storage, isChinese: l10n.isChinese)
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(l10n.t("时间机器备份目标 (\(snap.storage.tmDestinations.count))", "Time Machine Destinations (\(snap.storage.tmDestinations.count))"), systemImage: "externaldrive.badge.timemachine")
                            .font(.headline)
                        Spacer()
                        if snap.storage.tmRunning {
                            Text(l10n.t("正在备份中", "Backup Active"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MOTheme.sky)
                        }
                    }
                    if snap.storage.tmDestinations.isEmpty {
                        Text(l10n.t("未配置时间机器目标。", "No Time Machine destinations configured."))
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(snap.storage.tmDestinations) { d in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(d.name) (\(d.kind))").font(.subheadline.weight(.medium))
                                    if let u = d.url {
                                        Text(u).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if let q = d.quota {
                                    Text(q).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(l10n.t("APFS 本地快照列表 (\(snap.storage.snapshots.count))", "APFS Local Snapshots (\(snap.storage.snapshots.count))"), systemImage: "clock.arrow.circlepath")
                        .font(.headline)
                    if snap.storage.snapshots.isEmpty {
                        Text(l10n.t("当前没有本地快照占用空间。", "No local APFS snapshots present."))
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(snap.storage.snapshots) { s in
                            HStack {
                                Text(s.name).font(.system(size: 12, design: .monospaced))
                                Spacer()
                                if s.isDataless {
                                    Text("dataless")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(MOTheme.sky.opacity(0.16), in: Capsule())
                                        .foregroundStyle(MOTheme.sky)
                                }
                                if s.isStale {
                                    Text(l10n.t("超过 48 小时", "Stale >48h"))
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(MOTheme.amber.opacity(0.16), in: Capsule())
                                        .foregroundStyle(MOTheme.amber)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3. Logs & Processes

    private func logsSection(_ snap: AuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                kvBox(l10n.t("日均统一日志", "Daily Unified Logs"), String(format: "%.2f GB/day", snap.logs.dailyAverageGB))
                kvBox(l10n.t("实时日志速率", "Live Log Stream"), String(format: "%.0f /s", snap.logs.liveLinesPerSecond))
                kvBox(l10n.t("PID 创建速率", "PID Spawn Rate"), String(format: "%.2f /s", snap.logs.pidSpawnRatePerSecond))
                kvBox(l10n.t("logd 隔离次数", "logd Quarantines"), "\(snap.logs.quarantineCount)")
            }
            .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 16) {
                GlassCard(fillHeight: true) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(l10n.t("历史统一日志 Top 制造者", "Top Unified Log Emitters"), systemImage: "doc.text.magnifyingglass")
                            .font(.headline)
                        ForEach(snap.logs.topLogEmitters.prefix(10)) { e in
                            HStack {
                                Text(e.processName).font(.system(size: 12, design: .monospaced)).lineLimit(1)
                                Spacer()
                                Text(String(format: "%.0f MB (%.1f%%)", e.sizeMB, e.sharePercent))
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                GlassCard(fillHeight: true) {
                    let reports = snap.logs.dailyDiskWriteReports
                    let safeIdx = min(selectedDiskWriteDayIndex, max(0, reports.count - 1))
                    let activeReport = reports.isEmpty ? nil : reports[safeIdx]
                    let activeWriters = activeReport?.writers ?? snap.logs.topDailyDiskWriters

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 8) {
                            Label(l10n.t("24h SSD 写盘 Top 大户", "24h Top SSD Writers"), systemImage: "externaldrive.fill.badge.exclamationmark")
                                .font(.headline)
                            Spacer()
                            if reports.count > 1 {
                                Menu {
                                    ForEach(Array(reports.enumerated()), id: \.element.id) { idx, rep in
                                        Button {
                                            selectedDiskWriteDayIndex = idx
                                        } label: {
                                            HStack {
                                                Text(idx == 0
                                                     ? l10n.t("\(rep.dateRangeLabel)（最新）", "\(rep.dateRangeLabel) (Latest)")
                                                     : rep.dateRangeLabel)
                                                if idx == safeIdx {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "calendar")
                                            .font(.caption2)
                                        Text(activeReport.map { safeIdx == 0 ? l10n.t("\($0.shortDateLabel) · 最新", "\($0.shortDateLabel) · Latest") : $0.shortDateLabel } ?? "")
                                            .font(.caption.weight(.medium))
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                                .help(l10n.t("切换查看近 7 天 24 小时 SSD 写盘报告", "Switch between the last 7 daily 24h SSD write reports"))
                            }
                        }

                        if let rep = activeReport {
                            HStack(spacing: 6) {
                                Text(l10n.t("统计区间：\(rep.dateRangeLabel)", "Window: \(rep.dateRangeLabel)"))
                                Text("·")
                                Text(String(format: l10n.t("总计 %.1f GB（十进制）", "Total %.1f GB (SI)"), rep.totalWrittenGB))
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }

                        if activeWriters.isEmpty {
                            Text(l10n.t("暂无超限写盘报告。", "No daily disk-write reports found."))
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            ForEach(activeWriters.prefix(10)) { w in
                                HStack(spacing: 6) {
                                    Text(w.processName)
                                        .font(.system(size: 12, design: .monospaced))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    if !w.attributedChildren.isEmpty {
                                        let childTotal = w.attributedChildren.reduce(0.0) { $0 + $1.writtenGB }
                                        let firstChild = w.attributedChildren[0].processName
                                        let extra = w.attributedChildren.count - 1
                                        let pillText = extra > 0
                                            ? l10n.t("含 \(firstChild) 等 \(String(format: "%.1f", childTotal))G", "+\(firstChild) & \(extra) (\(String(format: "%.1f", childTotal))G)")
                                            : l10n.t("含 \(firstChild) \(String(format: "%.1f", childTotal))G", "+\(firstChild) \(String(format: "%.1f", childTotal))G")
                                        let detailList = w.attributedChildren.map { "\($0.processName): \(String(format: "%.2f", $0.writtenGB)) GB" }.joined(separator: ", ")
                                        Text(pillText)
                                            .font(.system(size: 9, weight: .semibold))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(MOTheme.amber.opacity(0.16), in: Capsule())
                                            .foregroundStyle(MOTheme.amber)
                                            .help(l10n.t("按 Resource Coalition 已将子进程写入合并归账至宿主应用：\(detailList)", "Child utility writes merged by Resource Coalition: \(detailList)"))
                                    } else if w.segmentCount > 1 {
                                        Text(l10n.t("\(w.segmentCount)段合并", "\(w.segmentCount) segs"))
                                            .font(.system(size: 9, weight: .semibold))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(MOTheme.sky.opacity(0.14), in: Capsule())
                                            .foregroundStyle(MOTheme.sky)
                                            .help(l10n.t("该进程在此 24 小时报告中出现 \(w.segmentCount) 段采样（共 \(w.samples) 步），已自动累加", "Merged \(w.segmentCount) segments (\(w.samples) samples) for this process in this 24h report"))
                                    }
                                    Spacer(minLength: 4)
                                    Text(String(format: "%.2f GB", w.writtenGB))
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(w.writtenGB >= 10 ? MOTheme.amber : .secondary)
                                        .help(l10n.t("\(w.samples) 次采样步长", "\(w.samples) microstackshot samples"))
                                }
                            }
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            diskWriteForensicsCard(snap)

            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    Label(l10n.t("当前 CPU Top 进程（自动识别疑似僵死空转）", "Top Live CPU Processes"), systemImage: "cpu")
                        .font(.headline)
                    ForEach(snap.baseline.topCPUProcesses.prefix(12)) { p in
                        HStack {
                            Text("PID \(p.pid)").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).frame(width: 72, alignment: .leading)
                            Text(p.command).font(.system(size: 12, weight: p.isSuspectedZombieSpinner ? .bold : .regular)).lineLimit(1)
                            if p.isSuspectedZombieSpinner {
                                Text(l10n.t("疑似满核僵死", "Suspected Spinner"))
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(MOTheme.coral.opacity(0.18), in: Capsule())
                                    .foregroundStyle(MOTheme.coral)
                            }
                            Spacer()
                            Text(String(format: "%.1f%% CPU · %.0f MB · %@", p.cpuPercent, p.rssMB, p.elapsed))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func diskWriteForensicsCard(_ snap: AuditSnapshot) -> some View {
        let loops = snap.logs.shipItLoops
        let persistentNonSys = snap.logs.persistentDiskWriters.filter {
            !$0.isSystemExpected && ($0.totalGB >= 15.0 || $0.highWriteDays >= 2 || $0.latestDayGB >= 10.0)
        }
        let alerts = snap.logs.diskWriteAlerts
        let groupedAlerts = groupDiskWriteAlerts(alerts)
        let effectiveTab: ForensicsTab = {
            if persistentNonSys.isEmpty && !groupedAlerts.isEmpty { return .alerts }
            if groupedAlerts.isEmpty && !persistentNonSys.isEmpty { return .persistent }
            return selectedForensicsTab
        }()

        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Clean Header + Segmented View Switcher
                HStack(alignment: .center, spacing: 10) {
                    Label(
                        l10n.t("SSD 异常写盘深度取证", "SSD Write Forensics"),
                        systemImage: "waveform.path.ecg.rectangle"
                    )
                    .font(.headline)

                    Spacer(minLength: 8)

                    if !persistentNonSys.isEmpty && !groupedAlerts.isEmpty {
                        HStack(spacing: 4) {
                            forensicsTabPill(
                                title: l10n.t("7 天写盘排行", "7d Top Writers"),
                                count: persistentNonSys.count,
                                isSelected: effectiveTab == .persistent,
                                tint: MOTheme.sky
                            ) {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    selectedForensicsTab = .persistent
                                }
                            }

                            forensicsTabPill(
                                title: l10n.t("单进程告警", "Process Alerts"),
                                count: alerts.count,
                                isSelected: effectiveTab == .alerts,
                                tint: MOTheme.amber
                            ) {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    selectedForensicsTab = .alerts
                                }
                            }
                        }
                        .padding(3)
                        .background(Color.primary.opacity(scheme == .dark ? 0.07 : 0.05), in: Capsule())
                    } else if !alerts.isEmpty {
                        Text(l10n.t("\(alerts.count) 条写盘告警", "\(alerts.count) write alerts"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(MOTheme.amber.opacity(0.16), in: Capsule())
                            .foregroundStyle(MOTheme.amber)
                    }
                }

                if loops.isEmpty && persistentNonSys.isEmpty && alerts.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.shield.fill")
                            .foregroundStyle(MOTheme.emerald)
                        Text(l10n.t(
                            "近 7 天未检测到更新写盘循环或持续高写应用，SSD 写入状态平稳。",
                            "No auto-updater write loops or sustained heavy SSD writers detected over the last 7 days."
                        ))
                        .font(.caption)
                        .foregroundStyle(MOTheme.emerald)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MOTheme.emerald.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    // 2. At-a-Glance KPI Summary Strip
                    HStack(spacing: 10) {
                        forensicsStatTile(
                            label: l10n.t("持续高写应用", "Sustained Writers"),
                            value: l10n.t("\(persistentNonSys.count) 项", "\(persistentNonSys.count)"),
                            footnote: l10n.t("已合并子进程归属", "Coalition-merged"),
                            tint: persistentNonSys.contains(where: { $0.totalGB >= 50 }) ? MOTheme.coral : MOTheme.sky,
                            isActive: effectiveTab == .persistent && !persistentNonSys.isEmpty
                        ) {
                            if !persistentNonSys.isEmpty {
                                withAnimation(.easeInOut(duration: 0.18)) { selectedForensicsTab = .persistent }
                            }
                        }

                        if !loops.isEmpty {
                            let dailyWaste = loops.reduce(0.0) { $0 + $1.estimatedDailyWasteGB }
                            forensicsStatTile(
                                label: l10n.t("更新循环异常", "Updater Loops"),
                                value: l10n.t("\(loops.count) 项", "\(loops.count)"),
                                footnote: String(format: l10n.t("日耗约 %.1f GB", "~%.1f GB/day"), dailyWaste),
                                tint: MOTheme.coral,
                                isActive: false
                            )
                        } else if let top = persistentNonSys.first {
                            forensicsStatTile(
                                label: l10n.t("7 天累计最高", "7d Peak Total"),
                                value: String(format: "%.1f GB", top.totalGB),
                                footnote: top.displayName,
                                tint: top.totalGB >= 50 ? MOTheme.coral : MOTheme.amber,
                                isActive: false
                            )
                        } else if let peak = groupedAlerts.first {
                            forensicsStatTile(
                                label: l10n.t("单次写入峰值", "Single-Alert Peak"),
                                value: formatDiskWriteMB(peak.peakWritesMB),
                                footnote: peak.command,
                                tint: MOTheme.amber,
                                isActive: false
                            )
                        }

                        forensicsStatTile(
                            label: l10n.t("单进程超限告警", "Violation Alerts"),
                            value: l10n.t("\(alerts.count) 条", "\(alerts.count)"),
                            footnote: l10n.t("聚合自 \(groupedAlerts.count) 个进程", "\(groupedAlerts.count) processes"),
                            tint: alerts.isEmpty ? MOTheme.emerald : MOTheme.amber,
                            isActive: effectiveTab == .alerts && !groupedAlerts.isEmpty
                        ) {
                            if !groupedAlerts.isEmpty {
                                withAnimation(.easeInOut(duration: 0.18)) { selectedForensicsTab = .alerts }
                            }
                        }
                    }

                    // 3. Priority Action Banner: Active Electron / Squirrel ShipIt Loops
                    if !loops.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(loops) { loop in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 8) {
                                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                            .foregroundStyle(MOTheme.coral)
                                        Text(loop.appName)
                                            .font(.subheadline.weight(.semibold))
                                        if let cur = loop.installedVersion, let pend = loop.pendingVersion, cur != pend {
                                            Text("\(cur) → \(pend)")
                                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(MOTheme.sky.opacity(0.14), in: Capsule())
                                                .foregroundStyle(MOTheme.sky)
                                        }
                                        Text(l10n.t("自动更新写盘循环", "Updater Loop"))
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(MOTheme.coral.opacity(0.16), in: Capsule())
                                            .foregroundStyle(MOTheme.coral)
                                        Spacer()
                                        Text(String(format: l10n.t("日耗 ~%.1f GB", "~%.1f GB/day"), loop.estimatedDailyWasteGB))
                                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                                            .foregroundStyle(MOTheme.coral)
                                    }

                                    HStack(spacing: 10) {
                                        Text(l10n.t("24h 触发 \(loop.requestsLast24h) 次", "\(loop.requestsLast24h)x in 24h"))
                                        Text("·")
                                        Text(String(format: l10n.t("估算累计 ~%.0f GB", "Est. ~%.0f GB total"), loop.estimatedLifetimeWasteGB))
                                        Text("·")
                                        Text(l10n.t("建议：完全退出并重启该应用完成更新", "Fix: Quit & relaunch app to apply update"))
                                            .foregroundStyle(.primary.opacity(0.85))
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                }
                                .padding(11)
                                .background(MOTheme.coral.opacity(0.08), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(MOTheme.coral.opacity(0.22), lineWidth: 1)
                                )
                            }
                        }
                    }

                    // 4. Tab Content: Clean Visual Ranked Table OR Grouped Alert Drawer
                    if effectiveTab == .persistent, !persistentNonSys.isEmpty {
                        persistentWritersTable(persistentNonSys)
                    } else if !groupedAlerts.isEmpty {
                        groupedAlertsTable(groupedAlerts)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func persistentWritersTable(_ writers: [PersistentDiskWriter]) -> some View {
        let topList = Array(writers.prefix(6))
        let maxGB = max(topList.first?.totalGB ?? 1.0, 1.0)

        VStack(spacing: 0) {
            // Aligned Table Header
            HStack(spacing: 12) {
                Text(l10n.t("应用与写入成因", "Application & Cause"))
                Spacer()
                Text(l10n.t("7 天累计", "7d Total"))
                    .frame(width: 82, alignment: .trailing)
                Text(l10n.t("单日峰值", "Peak Day"))
                    .frame(width: 68, alignment: .trailing)
                Text(l10n.t("高写 (≥8G)", "≥8G Days"))
                    .frame(width: 72, alignment: .trailing)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(scheme == .dark ? 0.05 : 0.035))

            ForEach(Array(topList.enumerated()), id: \.element.id) { idx, w in
                Divider().opacity(0.35)

                let severityColor: Color = w.totalGB >= 50 ? MOTheme.coral : (w.totalGB >= 25 ? MOTheme.amber : MOTheme.sky)
                let ratio = min(max(w.totalGB / maxGB, 0.06), 1.0)

                HStack(alignment: .center, spacing: 12) {
                    // Left: Rank + Name + Cause Pill + Proportional Bar
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 7) {
                            Text("\(idx + 1)")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(severityColor)
                                .frame(width: 18, height: 18)
                                .background(severityColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                            Text(w.displayName)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1)

                            if let cause = l10n.isChinese ? w.rootCauseTagZH : w.rootCauseTagEN {
                                Text(cause)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(MOTheme.amber.opacity(0.13), in: Capsule())
                                    .foregroundStyle(MOTheme.amber)
                                    .lineLimit(1)
                            }
                        }

                        // Visual Proportional Heat Bar
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(scheme == .dark ? 0.08 : 0.06))
                                Capsule()
                                    .fill(severityColor.opacity(0.75))
                                    .frame(width: max(8, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 4)
                        .padding(.leading, 25)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Aligned Numeric Columns
                    Text(String(format: "%.1f GB", w.totalGB))
                        .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(w.totalGB >= 50 ? MOTheme.coral : .primary)
                        .frame(width: 82, alignment: .trailing)

                    Text(String(format: "%.1f GB", w.peakDayGB))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 68, alignment: .trailing)

                    Group {
                        if w.highWriteDays > 0 {
                            Text(l10n.t("\(w.highWriteDays) 天", "\(w.highWriteDays)d"))
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background((w.highWriteDays >= 3 ? MOTheme.coral : MOTheme.amber).opacity(0.14), in: Capsule())
                                .foregroundStyle(w.highWriteDays >= 3 ? MOTheme.coral : MOTheme.amber)
                        } else {
                            Text("—")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(width: 72, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func groupedAlertsTable(_ groups: [GroupedDiskWriteAlert]) -> some View {
        let visibleGroups = showAllAlertGroups ? groups : Array(groups.prefix(5))

        VStack(spacing: 0) {
            // Aligned Table Header
            HStack(spacing: 10) {
                Text(l10n.t("进程与特征（点击行可展开热点堆栈）", "Process & Pattern (Click row for stack trace)"))
                Spacer()
                Text(l10n.t("单次峰值", "Peak Write"))
                    .frame(width: 74, alignment: .trailing)
                Text(l10n.t("时长", "Span"))
                    .frame(width: 48, alignment: .trailing)
                Text(l10n.t("最近时间", "Latest"))
                    .frame(width: 82, alignment: .trailing)
                Color.clear.frame(width: 14, height: 1)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(scheme == .dark ? 0.05 : 0.035))

            ForEach(visibleGroups) { group in
                let isExpanded = expandedAlertGroups.contains(group.id)
                let peakColor: Color = group.peakWritesMB >= 8000 ? MOTheme.coral : (group.peakWritesMB >= 4000 ? MOTheme.amber : .primary)

                Divider().opacity(0.35)

                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            if isExpanded {
                                expandedAlertGroups.remove(group.id)
                            } else {
                                expandedAlertGroups.insert(group.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Text(group.command)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .lineLimit(1)

                                if group.items.count > 1 {
                                    Text("×\(group.items.count)")
                                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1.5)
                                        .background(MOTheme.sky.opacity(0.15), in: Capsule())
                                        .foregroundStyle(MOTheme.sky)
                                }

                                Text(l10n.isChinese ? group.patternLabelZH : group.patternLabelEN)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.065), in: Capsule())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(formatDiskWriteMB(group.peakWritesMB))
                                .font(.system(size: 12, weight: .bold).monospacedDigit())
                                .foregroundStyle(peakColor)
                                .frame(width: 74, alignment: .trailing)

                            Text(formatAlertDuration(group.peakDurationSeconds))
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)

                            Text(group.latestTimeText)
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 82, alignment: .trailing)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .frame(width: 14)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 6) {
                            if let coal = group.coalitionLabel {
                                HStack(spacing: 6) {
                                    Text(l10n.t("归属宿主", "Coalition"))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(coal)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(MOTheme.sky)
                                        .textSelection(.enabled)
                                }
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(l10n.t("热点调用栈", "Hot Call Stack"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text(cleanStackHint(group.hottestStack))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            }

                            if group.items.count > 1 {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(l10n.t("近期触发记录（共 \(group.items.count) 次）", "Recent Alerts (\(group.items.count) total)"))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    ForEach(group.items.prefix(4)) { item in
                                        HStack(spacing: 8) {
                                            Text(item.endTimeText)
                                                .foregroundStyle(.secondary)
                                            Text("·")
                                                .foregroundStyle(.tertiary)
                                            Text(formatDiskWriteMB(item.writesMB))
                                                .fontWeight(.semibold)
                                            Text("/ \(formatAlertDuration(item.durationSeconds))")
                                                .foregroundStyle(.secondary)
                                        }
                                        .font(.system(size: 10.5).monospacedDigit())
                                    }
                                }
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(scheme == .dark ? 0.045 : 0.03), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                    }
                }
            }

            if groups.count > 5 {
                Divider().opacity(0.35)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showAllAlertGroups.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(
                            showAllAlertGroups
                                ? l10n.t("收起列表", "Show Less")
                                : l10n.t("展开其余 \(groups.count - 5) 个进程", "Show \(groups.count - 5) More Processes")
                        )
                        Image(systemName: showAllAlertGroups ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(MOTheme.sky)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08), lineWidth: 1)
        )
    }

    private func forensicsTabPill(
        title: String,
        count: Int,
        isSelected: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        (isSelected ? tint : Color.primary).opacity(isSelected ? 0.20 : 0.08),
                        in: Capsule()
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                isSelected ? (scheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.92)) : Color.clear,
                in: Capsule()
            )
            .foregroundStyle(isSelected ? .primary : .secondary)
        }
        .buttonStyle(.plain)
    }

    private func forensicsStatTile(
        label: String,
        value: String,
        footnote: String,
        tint: Color,
        isActive: Bool,
        action: (() -> Void)? = nil
    ) -> some View {
        let tile = VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 16, weight: .bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
            Text(footnote)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            tint.opacity(isActive ? (scheme == .dark ? 0.12 : 0.09) : (scheme == .dark ? 0.055 : 0.04)),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(tint.opacity(isActive ? 0.34 : 0.12), lineWidth: 1)
        )

        return Group {
            if let action {
                Button(action: action) { tile }
                    .buttonStyle(.plain)
            } else {
                tile
            }
        }
    }

    private func groupDiskWriteAlerts(_ alerts: [DiskWriteAlertSummary]) -> [GroupedDiskWriteAlert] {
        var bucket: [String: [DiskWriteAlertSummary]] = [:]
        var order: [String] = []
        for a in alerts {
            let key = a.command
            if bucket[key] == nil {
                order.append(key)
            }
            bucket[key, default: []].append(a)
        }

        let groups: [GroupedDiskWriteAlert] = order.compactMap { key in
            guard let items = bucket[key], let first = items.first else { return nil }
            let peakItem = items.max(by: { $0.writesMB < $1.writesMB }) ?? first
            let coal: String? = {
                guard let c = first.coalitionLabel,
                      c.contains("."),
                      c.lowercased() != first.bundleID?.lowercased() else { return nil }
                return c
            }()
            return GroupedDiskWriteAlert(
                id: key,
                command: first.command,
                coalitionLabel: coal,
                patternLabelZH: peakItem.patternLabelZH,
                patternLabelEN: peakItem.patternLabelEN,
                peakWritesMB: peakItem.writesMB,
                peakDurationSeconds: peakItem.durationSeconds,
                latestTimeText: first.endTimeText,
                hottestStack: peakItem.heaviestStackHint,
                items: items
            )
        }
        return groups.sorted { lhs, rhs in
            if abs(lhs.peakWritesMB - rhs.peakWritesMB) > 100 {
                return lhs.peakWritesMB > rhs.peakWritesMB
            }
            return lhs.items.count > rhs.items.count
        }
    }

    private func formatDiskWriteMB(_ mb: Double) -> String {
        if mb >= 1000.0 {
            return String(format: "%.2f GB", mb / 1000.0)
        }
        return String(format: "%.0f MB", mb)
    }

    private func formatAlertDuration(_ seconds: Double) -> String {
        if seconds < 60 {
            return "\(max(1, Int(round(seconds))))s"
        }
        if seconds < 3600 {
            return "\(Int(round(seconds / 60.0)))m"
        }
        return String(format: "%.1fh", seconds / 3600.0)
    }

    private func cleanStackHint(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<deduplicated_symbol> → ") {
            let stripped = String(trimmed.dropFirst("<deduplicated_symbol> → ".count))
            if !stripped.isEmpty { return stripped }
        }
        if trimmed.hasPrefix("<deduplicated_symbol> -> ") {
            let stripped = String(trimmed.dropFirst("<deduplicated_symbol> -> ".count))
            if !stripped.isEmpty { return stripped }
        }
        return trimmed
    }

    // MARK: - 4. Overnight & Launchd

    private func overnightSection(_ snap: AuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(l10n.t("凌晨 00:00 ~ 05:59 分小时日志活动", "Overnight Activity (00:00 – 05:59)"), systemImage: "moon.stars")
                        .font(.headline)
                    ForEach(snap.overnight.overnightHours) { h in
                        HStack {
                            Text(String(format: "0%d:00", h.hour))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .frame(width: 52, alignment: .leading)
                            Text(String(format: "%.0f MB", h.logMB))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(h.logMB > 180 ? MOTheme.amber : .secondary)
                                .frame(width: 70, alignment: .trailing)
                            Text(h.topActivity)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                }
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(l10n.t("异常/僵尸后台服务 (\(snap.overnight.orphanedDaemonsAndAgents.count) 孤立 · \(snap.overnight.failingAgents.count) 报错)", "Orphaned & Failing Launch Services"), systemImage: "gearshape.2")
                        .font(.headline)
                    if snap.overnight.orphanedDaemonsAndAgents.isEmpty && snap.overnight.failingAgents.isEmpty {
                        Text(l10n.t("所有后台自启项均状态干净，未发现报错或已卸载残留。", "All LaunchDaemons & LaunchAgents look clean."))
                            .font(.caption).foregroundStyle(MOTheme.emerald)
                    } else {
                        ForEach(snap.overnight.orphanedDaemonsAndAgents) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.label).font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    Text(item.plistPath).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(item.isEmptyPlist ? "Empty <dict/>" : "Missing Binary")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(MOTheme.amber.opacity(0.16), in: Capsule())
                                    .foregroundStyle(MOTheme.amber)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 5. Zombie Junk

    private func junkSection(_ snap: AuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if snap.junkCandidates.isEmpty {
                GlassCard {
                    Label(l10n.t("专项僵尸垃圾扫描非常干净！未发现大容量膨胀库、剪辑渲染缓存或死升级包。", "Zombie junk scan is spotless — no oversized bloat DBs, render caches, or dead updaters found."), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(MOTheme.emerald)
                }
            } else {
                ForEach(snap.junkCandidates) { j in
                    GlassCard(padding: 16, cornerRadius: 16) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Text(l10n.isChinese ? j.titleZH : j.titleEN)
                                        .font(.subheadline.weight(.semibold))
                                    GuardrailBadge(status: j.guardrailStatus, isChinese: l10n.isChinese)
                                }
                                Text(l10n.isChinese ? j.detailZH : j.detailEN)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(l10n.isChinese ? j.guardrailReasonZH : j.guardrailReasonEN)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(formatBytes(j.sizeBytes))
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                        }
                    }
                }
            }
        }
    }

    private func kvBox(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 16, weight: .semibold, design: .monospaced))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func boolChip(_ label: String, ok: Bool) -> some View {
        Label(label, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background((ok ? MOTheme.emerald : MOTheme.amber).opacity(0.14), in: Capsule())
            .foregroundStyle(ok ? MOTheme.emerald : MOTheme.amber)
    }
}
