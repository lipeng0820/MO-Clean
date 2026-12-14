import SwiftUI
import AppKit

/// Standalone, self-contained "iPhone 体检" (iPhone Care) page.
/// Combines zero-dependency native libimobiledevice diagnostics, minimalist visual storage & battery cards,
/// dual-track cleanup (Mac-assisted execution + guided on-device checklist), and parallel privacy-redacted AI diagnosis.
public struct IPhoneCareView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    private enum WorkspaceTab: String, CaseIterable, Identifiable {
        case macCleanup
        case guidedTasks
        case stabilityAndApps
        case aiConsult

        var id: String { rawValue }
    }

    private enum MacFilter: String, CaseIterable, Identifiable {
        case all
        case offloaded
        case activeApps
        case sharedDocs
        case logsAndProfiles
        case macBackups

        var id: String { rawValue }
    }

    @State private var activeTab: WorkspaceTab = .macCleanup
    @State private var macFilter: MacFilter = .all
    @State private var searchText: String = ""
    @State private var backupSharedDocsBeforeDelete: Bool = true
    @State private var showCleanupConfirmAlert: Bool = false
    @State private var chatInput: String = ""

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let snap = state.iphoneSnapshot {
                    connectedDashboard(snap)
                } else if state.isScanningIPhone {
                    scanningCard
                } else {
                    emptyOrPairingStage
                }
            }
            .padding(24)
            .frame(maxWidth: 1080)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .onAppear {
            state.syncIPhoneDebugLogs()
            if !state.isScanningIPhone {
                Task { await state.refreshIPhoneConnection() }
            }
        }
        .alert(
            l10n.t("确认执行选中的电脑端清理？", "Confirm Selected Mac-Assisted Cleanups?"),
            isPresented: $showCleanupConfirmAlert
        ) {
            Button(l10n.t("取消", "Cancel"), role: .cancel) {}
            Button(l10n.t("确认清理", "Clean Now"), role: .destructive) {
                Task {
                    await state.executeSelectedIPhoneCleanups(backupSharedDocs: backupSharedDocsBeforeDelete)
                }
            }
        } message: {
            Text(l10n.t(
                "即将处理 \(state.selectedIPhoneCleanupItems.count) 项（约 \(formatBytes(state.selectedIPhoneCleanupBytes))）。App 卸载与手机端删除不可撤销，共享文件将按你的开关先备份至 ~/Downloads/MO-iPhone-Backup，Mac 本地旧备份将安全移入废纸篓。",
                "About to process \(state.selectedIPhoneCleanupItems.count) item(s) (~\(formatBytes(state.selectedIPhoneCleanupBytes))). App uninstalls on iPhone are permanent; Mac local backups move safely to Trash."
            ))
        }
    }

    // MARK: - 1. Empty / Pairing / Scanning States

    private var emptyOrPairingStage: some View {
        VStack(alignment: .leading, spacing: 18) {
            GlassCard(padding: 28) {
                VStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [MOTheme.sky.opacity(0.22), MOTheme.emerald.opacity(0.16)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 78, height: 78)
                        Image(systemName: connectionIconName)
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(connectionIconTint)
                    }

                    VStack(spacing: 6) {
                        Text(connectionHeadline)
                            .font(.title2.weight(.semibold))
                            .multilineTextAlignment(.center)
                        Text(connectionSubheadline)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 620)
                    }

                    if let err = state.iphoneScanError {
                        Text("⚠ \(err)")
                            .font(.caption)
                            .foregroundStyle(MOTheme.coral)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(MOTheme.coral.opacity(0.10), in: Capsule())
                    }

                    HStack(spacing: 12) {
                        if case .ready = state.iphoneConnectionState {
                            Button {
                                state.startIPhoneAudit()
                            } label: {
                                Label(l10n.t("开始深度只读体检", "Start Deep Read-Only Checkup"), systemImage: "stethoscope")
                                    .font(.callout.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                            .controlSize(.large)
                        } else if case .needsTrustOrUnlock = state.iphoneConnectionState {
                            Button {
                                state.startIPhoneAudit()
                            } label: {
                                Label(l10n.t("我已解锁并信任 · 开始体检", "Unlocked & Trusted · Start Checkup"), systemImage: "checkmark.shield")
                                    .font(.callout.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.sky)
                            .controlSize(.large)
                        }

                        Button {
                            Task { await state.refreshIPhoneConnection() }
                        } label: {
                            Label(l10n.t("刷新连接状态", "Refresh USB Status"), systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button {
                            state.syncIPhoneDebugLogs()
                            withAnimation(.easeInOut(duration: 0.16)) {
                                state.showIPhoneDebugLogs.toggle()
                            }
                        } label: {
                            Label(l10n.t("诊断日志", "Logs"), systemImage: "doc.text.magnifyingglass")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }

                    Divider().padding(.vertical, 4)

                    HStack(spacing: 14) {
                        capabilityPill(
                            icon: "battery.100percent.bolt",
                            tint: MOTheme.emerald,
                            title: l10n.t("底层硬件与电池体检", "Hardware & Battery"),
                            desc: l10n.t("循环次数 · 实测容量 · 温度 · NVMe", "Cycles · Raw mAh · Thermal · NVMe")
                        )
                        capabilityPill(
                            icon: "internaldrive",
                            tint: MOTheme.sky,
                            title: l10n.t("双轨空间减负清理", "Dual-Track Cleanup"),
                            desc: l10n.t("僵尸占位 App 批量清理 + 手机引导", "Mac batch cleanup + on-device guide")
                        )
                        capabilityPill(
                            icon: "sparkles",
                            tint: MOTheme.gold,
                            title: l10n.t("基础 + AI 并行诊断", "Base + AI Parallel"),
                            desc: l10n.t("零配置可用 · 脱敏 AI 精准定位", "Works offline · Redacted AI advisor")
                        )
                    }
                }
                .frame(maxWidth: .infinity)
            }

            if state.showIPhoneDebugLogs {
                diagnosticLogCard
            }

            if !state.macLocalIOSBackups.isEmpty {
                localBackupsStandaloneCard
            }
        }
    }

    private var connectionIconName: String {
        switch state.iphoneConnectionState {
        case .disconnected: return "iphone.gen3"
        case .needsTrustOrUnlock: return "lock.iphone"
        case .ready: return "iphone.gen3.radiowaves.left.and.right"
        }
    }

    private var connectionIconTint: Color {
        switch state.iphoneConnectionState {
        case .disconnected: return MOTheme.sky
        case .needsTrustOrUnlock: return MOTheme.amber
        case .ready: return MOTheme.emerald
        }
    }

    private var connectionHeadline: String {
        switch state.iphoneConnectionState {
        case .disconnected:
            return l10n.t("接入 iPhone，开启免越狱深度体检与空间减负", "Connect Your iPhone for Deep Health & Storage Diagnostics")
        case .needsTrustOrUnlock:
            return l10n.t("已检测到 iPhone · 等待屏幕解锁与信任授权", "iPhone Detected · Unlock & Trust Required")
        case .ready(let dev):
            return l10n.t("已连接：\(dev.deviceName)（\(dev.marketingName) · \(dev.capacityLabel)）", "Connected: \(dev.deviceName) (\(dev.marketingName) · \(dev.capacityLabel))")
        }
    }

    private var connectionSubheadline: String {
        switch state.iphoneConnectionState {
        case .disconnected:
            return l10n.t(
                "使用数据线将 iPhone 连接至本机 Mac。MO-Clean 已内置原生通信驱动，无需安装 Xcode、Python 或额外插件，体检阶段 100% 只读零改动。",
                "Plug your iPhone into this Mac via USB. MO-Clean bundles native drivers out of the box—no Xcode or plugins needed. Diagnostics are 100% read-only."
            )
        case .needsTrustOrUnlock(_, let reason):
            return l10n.t(reason, "Please unlock your iPhone screen and tap \"Trust This Computer\", then click Start Checkup.")
        case .ready(let dev):
            return l10n.t(
                "iOS \(dev.iosVersion) · 当前电量 \(dev.batteryPercent)% · 点击下方按钮立即扫描电池健康度、App 精确占用、僵尸数据与系统写盘/内存稳定性。",
                "iOS \(dev.iosVersion) · Battery \(dev.batteryPercent)% · Click below to inspect battery health, exact app sizes, offloaded residual data, and stability logs."
            )
        }
    }

    private func capabilityPill(icon: String, tint: Color, title: String, desc: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption.weight(.semibold))
                Text(desc).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.primary.opacity(scheme == .dark ? 0.05 : 0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var localBackupsStandaloneCard: some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(l10n.t("本机 Mac 上发现历史 iOS 本地备份", "Legacy Local iOS Backups Found on This Mac"), systemImage: "externaldrive.badge.timemachine")
                        .font(.headline)
                    Spacer()
                    let totalBytes = state.macLocalIOSBackups.reduce(Int64(0)) { $0 + $1.sizeBytes }
                    Text(formatBytes(totalBytes))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(MOTheme.amber)
                }
                ForEach(state.macLocalIOSBackups) { bk in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(bk.deviceName) · \(IPhoneModelCatalog.marketingName(for: bk.productType)) · iOS \(bk.iosVersion)")
                                .font(.callout.weight(.medium))
                            Text(bk.path)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(formatBytes(bk.sizeBytes))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        Button(role: .destructive) {
                            state.trashMacLocalBackup(bk)
                        } label: {
                            Label(l10n.t("移入废纸篓", "Move to Trash"), systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(10)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private var scanningCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassCard(padding: 28) {
                VStack(spacing: 16) {
                    HStack {
                        Label(l10n.t("正在进行 iPhone 深度只读体检…", "Running Read-Only iPhone Checkup…"), systemImage: "waveform.path.ecg")
                            .font(.title3.weight(.semibold))
                        Spacer()
                        Button {
                            state.syncIPhoneDebugLogs()
                            withAnimation(.easeInOut(duration: 0.16)) {
                                state.showIPhoneDebugLogs.toggle()
                            }
                        } label: {
                            Label(l10n.t("诊断日志", "Logs"), systemImage: "doc.text.magnifyingglass")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(role: .destructive) {
                            state.stopIPhoneAudit()
                        } label: {
                            Label(l10n.t("中止扫描", "Stop"), systemImage: "stop.circle")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    ProgressView(value: state.iphoneScanProgress)
                        .progressViewStyle(.linear)
                        .tint(MOTheme.emerald)

                    HStack {
                        Text(l10n.isChinese ? state.iphoneScanPhaseZH : state.iphoneScanPhaseEN)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((state.iphoneScanProgress * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(MOTheme.emerald)
                    }
                }
            }

            if state.showIPhoneDebugLogs {
                diagnosticLogCard
            }
        }
    }

    private var diagnosticLogCard: some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Label(l10n.t("iPhone 诊断运行日志", "iPhone Diagnostics Log"), systemImage: "terminal")
                        .font(.callout.weight(.semibold))
                    Text("~/Library/Logs/MO/iphone-care.log")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        state.syncIPhoneDebugLogs()
                    } label: {
                        Label(l10n.t("刷新", "Refresh"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        state.copyIPhoneLogsToClipboard()
                    } label: {
                        Label(l10n.t("复制", "Copy"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        state.openIPhoneLogFile()
                    } label: {
                        Label(l10n.t("打开日志文件", "Reveal File"), systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            state.showIPhoneDebugLogs = false
                        }
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if state.iphoneDebugLogs.isEmpty {
                    Text(l10n.t("暂无运行日志。连接 iPhone 或点击开始体检后，每一步耗时与设备事件都会实时记录于此（已自动脱敏 UDID）。", "No log entries yet. Connect an iPhone or start a checkup to record redacted diagnostic telemetry here."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(state.iphoneDebugLogs.suffix(120).enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(line.contains("ERROR") || line.contains("err=") || line.contains("removed") ? MOTheme.coral : .secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(10)
                    }
                    .frame(maxHeight: 220)
                    .background(Color.primary.opacity(scheme == .dark ? 0.12 : 0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    // MARK: - 2. Connected Visual Dashboard

    private func connectedDashboard(_ snap: IPhoneAuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Top Hero Card: Device Identity + Calm Rating + Quick Actions
            topSummaryCard(snap)

            // Visible Error Banner (e.g., if a rescan hit USB disconnect or lock screen)
            if let err = state.iphoneScanError {
                GlassCard(padding: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(MOTheme.coral)
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(MOTheme.coral)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(l10n.t("查看日志", "Logs")) {
                            state.syncIPhoneDebugLogs()
                            withAnimation(.easeInOut(duration: 0.16)) {
                                state.showIPhoneDebugLogs = true
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        Button {
                            state.iphoneScanError = nil
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                }
            }

            // USB Link Instability Auto-Recovery Advisory Banner
            if let usbNotice = state.iphoneUSBStabilityNotice {
                GlassCard(padding: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "cable.connector.horizontal")
                            .foregroundStyle(MOTheme.amber)
                        Text(usbNotice)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(l10n.t("日志", "Logs")) {
                            state.syncIPhoneDebugLogs()
                            withAnimation(.easeInOut(duration: 0.16)) {
                                state.showIPhoneDebugLogs = true
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        Button {
                            state.iphoneUSBStabilityNotice = nil
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                }
            }

            // Collapsible Diagnostic Logs Card
            if state.showIPhoneDebugLogs {
                diagnosticLogCard
            }

            // Post-Cleanup Before/After Delta Banner
            if let delta = state.iphoneCleanupDelta {
                cleanupDeltaBanner(delta)
            }

            // Live Scanning Banner if re-scanning while keeping previous report visible
            if state.isScanningIPhone {
                GlassCard(padding: 14) {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text(l10n.isChinese ? state.iphoneScanPhaseZH : state.iphoneScanPhaseEN)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((state.iphoneScanProgress * 100).rounded()))%")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        Button(l10n.t("取消", "Cancel")) { state.stopIPhoneAudit() }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                }
            }

            // Visual Core Dual Cards: Storage Stacked Bar + Battery & Hardware Ring
            HStack(alignment: .top, spacing: 16) {
                storageVisualCard(snap)
                batteryAndHardwareCard(snap)
            }

            // Segmented Workspace Selector
            workspaceTabBar(snap)

            // Active Workspace Content
            switch activeTab {
            case .macCleanup:
                macCleanupWorkspace(snap)
            case .guidedTasks:
                guidedTasksWorkspace(snap)
            case .stabilityAndApps:
                stabilityAndAppsWorkspace(snap)
            case .aiConsult:
                aiConsultWorkspace(snap)
            }
        }
    }

    private func topSummaryCard(_ snap: IPhoneAuditSnapshot) -> some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MOTheme.accentGradient)
                            .frame(width: 44, height: 44)
                        Image(systemName: "iphone.gen3")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(snap.device.marketingName)
                                .font(.title3.weight(.bold))
                            Text(snap.device.capacityLabel)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(MOTheme.sky.opacity(0.15), in: Capsule())
                                .foregroundStyle(MOTheme.sky)
                            Text("iOS \(snap.device.iosVersion)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            Circle()
                                .fill(state.isIPhoneConnected ? MOTheme.emerald : MOTheme.amber)
                                .frame(width: 7, height: 7)
                            Text(state.isIPhoneConnected ? l10n.t("USB 已连接", "USB Connected") : l10n.t("已断开（显示上次快照）", "Disconnected (Last Snapshot)"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(l10n.isChinese ? snap.rating.headlineZH : snap.rating.headlineEN)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 10)

                    // Calm Star Badge
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .foregroundStyle(MOTheme.goldStarGradient)
                            Text(String(format: "%.1f", snap.rating.overallStars))
                                .font(.title2.weight(.bold).monospacedDigit())
                        }
                        Text(bandLabel(snap.rating.band))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(bandColor(snap.rating.band))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(bandColor(snap.rating.band).opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                    VStack(spacing: 6) {
                        Button {
                            state.startIPhoneAudit(markPostCleanup: state.iphonePreCleanupSnapshot != nil)
                        } label: {
                            Label(l10n.t("重新体检", "Rescan"), systemImage: "arrow.clockwise")
                                .frame(minWidth: 88)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.emerald)
                        .controlSize(.small)
                        .disabled(!state.isIPhoneConnected || state.isScanningIPhone)

                        Button {
                            state.exportIPhoneMarkdownReport()
                        } label: {
                            Label(l10n.t("导出报告", "Export"), systemImage: "square.and.arrow.up")
                                .frame(minWidth: 88)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                // 4-Dimension Calm Score Pills
                HStack(spacing: 10) {
                    ForEach(snap.rating.dimensions) { dim in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(starColor(dim.stars))
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(l10n.isChinese ? dim.nameZH : dim.nameEN)
                                        .font(.caption.weight(.semibold))
                                    Text(String(format: "%.1f★", dim.stars))
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(starColor(dim.stars))
                                }
                                Text(l10n.isChinese ? dim.summaryZH : dim.summaryEN)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(scheme == .dark ? 0.05 : 0.035), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    private func cleanupDeltaBanner(_ delta: IPhoneCleanupDelta) -> some View {
        let gained = max(delta.strictFreeGainedBytes, delta.restoreAvailGainedBytes)
        let offDelta = delta.beforeOffloadedCount - delta.afterOffloadedCount
        let logDelta = delta.beforeLogCount - delta.afterLogCount
        return GlassCard(padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(MOTheme.emerald)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t("清理复验对比", "Post-Cleanup Verification"))
                        .font(.callout.weight(.semibold))
                    Text(l10n.t(
                        "真实空闲变化：\(signedBytes(delta.strictFreeGainedBytes)) · 综合可用变化：\(signedBytes(delta.restoreAvailGainedBytes))\(offDelta > 0 ? " · 清除僵尸 App \(offDelta) 个" : "")\(logDelta > 0 ? " · 清理日志 \(logDelta) 份" : "")",
                        "Strict free delta: \(signedBytes(delta.strictFreeGainedBytes)) · Restore avail delta: \(signedBytes(delta.restoreAvailGainedBytes))\(gained > 0 ? " · Space reclaimed!" : "")"
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }

    // MARK: - 3. Core Visual Cards (Storage Bar & Battery Ring)

    private func storageVisualCard(_ snap: IPhoneAuditSnapshot) -> some View {
        let st = snap.storage
        let total = max(Double(st.apfsTotalBytes), 1.0)
        let activeBytes = st.activeAppsStaticBytes + st.activeAppsDynamicBytes
        let offBytes = st.offloadedAppsStaticBytes + st.offloadedAppsDynamicBytes
        let mediaLogBytes = st.mediaAnalysisBytes + st.booksBytes + st.downloadsBytes + st.crashLogsBytes
        let sysOtherBytes = st.systemAndUnattributedBytes + st.systemPartitionBytes
        let purgeableBytes = st.purgeableEstimatedBytes
        let strictFreeBytes = st.strictFreeBytes

        let segments: [(String, Int64, Color)] = [
            (l10n.t("活跃 App (\(snap.activeApps.count))", "Active Apps"), activeBytes, MOTheme.sky),
            (l10n.t("僵尸占位 (\(snap.offloadedApps.count))", "Offloaded"), offBytes, MOTheme.amber),
            (l10n.t("媒体分析/日志", "Media & Logs"), mediaLogBytes, Color.purple),
            (l10n.t("系统数据/照片/未上报", "System / Photos / Other"), sysOtherBytes, Color.indigo.opacity(0.75)),
            (l10n.t("可回收缓存", "Purgeable"), purgeableBytes, MOTheme.emerald.opacity(0.45)),
            (l10n.t("真实空闲", "Strict Free"), strictFreeBytes, MOTheme.emerald),
        ]

        return GlassCard(padding: 18, fillHeight: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(l10n.t("存储空间构成", "Storage Breakdown"), systemImage: "internaldrive")
                        .font(.headline)
                    Spacer()
                    Text(String(format: "%.1f%% ", st.strictFreePercent) + l10n.t("真实空闲", "strict free"))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((st.strictFreePercent < 5 ? MOTheme.coral : (st.strictFreePercent < 10 ? MOTheme.amber : MOTheme.emerald)).opacity(0.16), in: Capsule())
                        .foregroundStyle(st.strictFreePercent < 5 ? MOTheme.coral : (st.strictFreePercent < 10 ? MOTheme.amber : MOTheme.emerald))
                }

                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(formatBytes(strictFreeBytes))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(st.strictFreePercent < 5 ? MOTheme.coral : MOTheme.emerald)
                        Text(l10n.t("真实即时空闲", "Strict Free"))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Divider().frame(height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(formatBytes(st.restoreAvailableBytes))
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                        Text(l10n.t("含可回收缓存", "Incl. Purgeable"))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Divider().frame(height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(formatBytes(st.apfsTotalBytes))
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(l10n.t("APFS 可用总盘", "APFS Container"))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }

                // Multi-segment Visual Stacked Bar
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                            let frac = max(0, Double(seg.1) / total)
                            if frac > 0.004 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(seg.2)
                                    .frame(width: max(4, (geo.size.width - 10) * frac))
                                    .help("\(seg.0): \(formatBytes(seg.1))")
                            }
                        }
                    }
                }
                .frame(height: 16)
                .padding(3)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                // Legend Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                        HStack(spacing: 6) {
                            Circle().fill(seg.2).frame(width: 7, height: 7)
                            Text(seg.0).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(formatBytes(seg.1)).font(.system(size: 11, weight: .semibold, design: .monospaced))
                        }
                    }
                }

                // Unreported super-app blind-spot notice (e.g. WeChat)
                if !snap.unreportedDynamicApps.isEmpty {
                    let names = snap.unreportedDynamicApps.prefix(3).map(\.displayName).joined(separator: "、")
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption)
                            .foregroundStyle(MOTheme.amber)
                            .padding(.top, 1)
                        Text(l10n.t(
                            "注：\(names) 的数据容器被 iOS 跳过上报，其真实体积计入上方「系统数据/未上报」中，建议在手机「设置 → iPhone 储存空间」中核对。",
                            "Note: iOS skipped DynamicDiskUsage for \(names); their data is counted under System/Other above. Check iOS Settings → iPhone Storage."
                        ))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .background(MOTheme.amber.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
                }
            }
        }
    }

    private func batteryAndHardwareCard(_ snap: IPhoneAuditSnapshot) -> some View {
        let batt = snap.battery
        let nominal = batt.nominalHealthPercent ?? 0
        let measured = batt.measuredHealthPercent ?? nominal
        let ringColor: Color = nominal >= 85 ? MOTheme.emerald : (nominal >= 80 ? MOTheme.sky : MOTheme.amber)

        return GlassCard(padding: 18, fillHeight: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(l10n.t("电池与底层硬件", "Battery & Silicon"), systemImage: "battery.100percent.bolt")
                        .font(.headline)
                    Spacer()
                    Text("\(batt.currentCapacityPercent)% \(batt.isCharging ? (l10n.isChinese ? "充电中" : "Charging") : "")")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(MOTheme.emerald)
                }

                HStack(spacing: 16) {
                    // Minimalist Health Gauge Ring
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.10), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: CGFloat(min(1.0, max(0.0, nominal / 100.0))))
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 1) {
                            Text(nominal > 0 ? String(format: "%.0f%%", nominal) : "—")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                            Text(l10n.t("标称健康", "Nominal"))
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 86, height: 86)

                    // 4 Hardware Metric Cells
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        metricCell(
                            title: l10n.t("循环次数", "Cycle Count"),
                            value: batt.cycleCount.map { "\($0)" } ?? "—",
                            sub: batt.operatingDays.map { String(format: l10n.isChinese ? "通电 %.0f 天" : "%.0f days", $0) } ?? ""
                        )
                        metricCell(
                            title: l10n.t("实测满充", "Raw Capacity"),
                            value: measured > 0 ? String(format: "%.1f%%", measured) : "—",
                            sub: (batt.rawMaxCapacityMAh != nil && batt.designCapacityMAh != nil) ? "\(batt.rawMaxCapacityMAh!)/\(batt.designCapacityMAh!) mAh" : ""
                        )
                        metricCell(
                            title: l10n.t("实时 / 峰值温度", "Live / Peak Temp"),
                            value: batt.temperatureCelsius.map { String(format: "%.1f°C", $0) } ?? "—",
                            sub: batt.maxHistoricalTempCelsius.map { String(format: l10n.isChinese ? "峰值 %.1f°C" : "Max %.1f°C", $0) } ?? ""
                        )
                        metricCell(
                            title: l10n.t("Panic / 异常断电", "Panics / UPO"),
                            value: "\(snap.crashes.panicCount) / \(batt.lifetimeUPOCount ?? 0)",
                            sub: (snap.crashes.panicCount == 0 && (batt.lifetimeUPOCount ?? 0) == 0) ? l10n.t("硬件极稳健", "Rock solid") : l10n.t("需留意硬件日志", "Check logs")
                        )
                    }
                }

                Divider()

                HStack(spacing: 12) {
                    if let nvme = snap.nvme {
                        Label("\(nvme.modelNumber) (\(nvme.vendorName))", systemImage: "cpu")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Text("FW \(nvme.firmwareRevision) · \(nvme.nandStatus)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(MOTheme.emerald)
                    } else {
                        Label(l10n.t("原生硬件底层遥测已就绪", "Native hardware telemetry active"), systemImage: "checkmark.shield")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func metricCell(title: String, value: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 14, weight: .bold, design: .rounded))
            if !sub.isEmpty {
                Text(sub).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(scheme == .dark ? 0.05 : 0.035), in: RoundedRectangle(cornerRadius: 9))
    }

    // MARK: - 4. Workspace Segmented Tab Bar

    private func workspaceTabBar(_ snap: IPhoneAuditSnapshot) -> some View {
        HStack(spacing: 8) {
            segButton(.macCleanup, icon: "desktopcomputer", title: l10n.t("电脑端可代劳清理", "Mac-Assisted Cleanup"), badge: "\(snap.macCleanupItems.count)")
            segButton(.guidedTasks, icon: "iphone.and.arrow.forward", title: l10n.t("手机端减负指南", "On-Device Guide"), badge: "\(snap.guidedTasks.count)")
            segButton(.stabilityAndApps, icon: "chart.bar.doc.horizontal", title: l10n.t("App 榜与稳定性", "Apps & Stability"), badge: nil)
            segButton(.aiConsult, icon: "sparkles", title: l10n.t("AI 深度会诊", "AI Advisor"), badge: state.iphoneAIDeepReport.isEmpty ? nil : "✓")
            Spacer()
            Button {
                state.syncIPhoneDebugLogs()
                withAnimation(.easeInOut(duration: 0.16)) {
                    state.showIPhoneDebugLogs.toggle()
                }
            } label: {
                Label(l10n.t("诊断日志", "Logs"), systemImage: "terminal")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func segButton(_ tab: WorkspaceTab, icon: String, title: String, badge: String?) -> some View {
        let selected = activeTab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) { activeTab = tab }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(selected ? Color.white.opacity(0.22) : Color.primary.opacity(0.08), in: Capsule())
                }
            }
            .foregroundStyle(selected ? .white : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                selected
                    ? AnyShapeStyle(tab == .aiConsult ? MOTheme.goldStarGradient : MOTheme.accentGradient)
                    : AnyShapeStyle(Color.primary.opacity(scheme == .dark ? 0.07 : 0.05)),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 5. Tab A: Mac-Assisted Cleanup

    private func macCleanupWorkspace(_ snap: IPhoneAuditSnapshot) -> some View {
        let filtered = filteredMacItems(snap.macCleanupItems)
        return VStack(alignment: .leading, spacing: 14) {
            GlassCard(padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        filterPill(.all, l10n.t("全部", "All"))
                        filterPill(.offloaded, l10n.t("僵尸占位 App", "Offloaded"))
                        filterPill(.activeApps, l10n.t("活跃大 App", "Active Apps"))
                        filterPill(.sharedDocs, l10n.t("共享文档", "Shared Docs"))
                        filterPill(.logsAndProfiles, l10n.t("日志/描述文件", "Logs/Profiles"))
                        filterPill(.macBackups, l10n.t("本机旧备份", "Mac Backups"))
                        Spacer()
                        TextField(l10n.t("搜索名称 / Bundle ID…", "Filter…"), text: $searchText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 190)
                            .controlSize(.small)
                    }

                    // Bulk Action Bar
                    HStack(spacing: 12) {
                        Button(l10n.t("全选当前列表", "Select Filtered")) {
                            for item in filtered { state.selectedIPhoneCleanupIDs.insert(item.id) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(l10n.t("清空勾选", "Clear")) {
                            state.selectedIPhoneCleanupIDs.removeAll()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Toggle(l10n.t("删共享文档前先备份到 Mac", "Backup shared docs before delete"), isOn: $backupSharedDocsBeforeDelete)
                            .toggleStyle(.checkbox)
                            .font(.caption)

                        Spacer()

                        if state.isExecutingIPhoneCleanup {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(state.iphoneCleanupProgressText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Button(role: .destructive) {
                                showCleanupConfirmAlert = true
                            } label: {
                                Label(
                                    l10n.t(
                                        "执行选中清理 (\(state.selectedIPhoneCleanupItems.count) 项 · \(formatBytes(state.selectedIPhoneCleanupBytes)))",
                                        "Clean Selected (\(state.selectedIPhoneCleanupItems.count) · \(formatBytes(state.selectedIPhoneCleanupBytes)))"
                                    ),
                                    systemImage: "trash.circle.fill"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.coral)
                            .controlSize(.small)
                            .disabled(state.selectedIPhoneCleanupItems.isEmpty || !state.isIPhoneConnected)
                        }
                    }

                    Divider()

                    if filtered.isEmpty {
                        Text(l10n.t("当前筛选条件下没有可清理条目。", "No cleanable items match this filter."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 16)
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(filtered) { item in
                                macCleanupRow(item)
                            }
                        }
                    }
                }
            }

            if !state.iphoneCleanupLogs.isEmpty {
                GlassCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(l10n.t("最近执行记录", "Recent Execution Log"), systemImage: "list.bullet.rectangle")
                            .font(.subheadline.weight(.semibold))
                        ForEach(state.iphoneCleanupLogs.prefix(10)) { log in
                            HStack(spacing: 8) {
                                Image(systemName: log.success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(log.success ? MOTheme.emerald : MOTheme.coral)
                                Text(log.title).font(.caption.weight(.medium))
                                Text("— \(log.detail)").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                            }
                        }
                    }
                }
            }
        }
    }

    private func macCleanupRow(_ item: IPhoneMacCleanupItem) -> some View {
        let isChecked = state.selectedIPhoneCleanupIDs.contains(item.id)
        let aiRecord = state.iphoneItemAINotes[item.id]
        let isAsking = state.askingIPhoneItemID == item.id

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    if isChecked { state.selectedIPhoneCleanupIDs.remove(item.id) }
                    else { state.selectedIPhoneCleanupIDs.insert(item.id) }
                } label: {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 16))
                        .foregroundStyle(isChecked ? MOTheme.emerald : .secondary)
                }
                .buttonStyle(.plain)

                Image(systemName: iconForKind(item.kind))
                    .foregroundStyle(colorForKind(item.kind))
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.callout.weight(.medium))
                        if item.isLowRisk {
                            Text(l10n.t("零风险", "Safe"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(MOTheme.emerald.opacity(0.15), in: Capsule())
                                .foregroundStyle(MOTheme.emerald)
                        }
                    }
                    Text(l10n.isChinese ? item.subtitleZH : item.subtitleEN)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                Text(formatBytes(item.sizeBytes))
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(item.sizeBytes >= 500_000_000 ? MOTheme.amber : .primary)

                if item.kind == .fileSharingDocument {
                    Button {
                        Task { await state.exportIPhoneSharedDocument(item) }
                    } label: {
                        Label(l10n.t("导出备份", "Export"), systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                Button {
                    Task {
                        await state.askAIForIPhoneItem(
                            cacheKey: item.id,
                            title: item.title,
                            category: item.kind.rawValue,
                            sizeBytes: item.sizeBytes,
                            contextNote: item.subtitleEN
                        )
                    }
                } label: {
                    if isAsking {
                        ProgressView().controlSize(.mini)
                    } else {
                        Label(aiRecord == nil ? l10n.t("问问 AI", "Ask AI") : l10n.t("再问 AI", "Re-Ask"), systemImage: "sparkles")
                    }
                }
                .buttonStyle(.bordered)
                .tint(MOTheme.gold)
                .controlSize(.mini)
                .disabled(isAsking || !state.isAIConfiguredForIPhone)
                .help(state.isAIConfiguredForIPhone ? l10n.t("让 AI 评估这项删了会不会丢数据", "Ask AI whether this is safe to remove") : l10n.t("请先在「AI 辅助诊断」配置模型或开启 Ollama", "Configure an AI model or Ollama first"))
            }

            if let aiRecord {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption)
                        .foregroundStyle(MOTheme.gold)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 5) {
                        MOMarkdownView(aiRecord.note, fontSize: 12, accentColor: MOTheme.gold, blockSpacing: 5)
                        Text("MO AI · \(aiRecord.model)")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(9)
                .background(MOTheme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            }
        }
        .padding(10)
        .background(Color.primary.opacity(scheme == .dark ? 0.045 : 0.03), in: RoundedRectangle(cornerRadius: 11))
    }

    private func filterPill(_ f: MacFilter, _ title: String) -> some View {
        let sel = macFilter == f
        return Button(title) { macFilter = f }
            .font(.caption.weight(sel ? .semibold : .regular))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(sel ? MOTheme.sky.opacity(0.20) : Color.primary.opacity(0.05), in: Capsule())
            .foregroundStyle(sel ? MOTheme.sky : .secondary)
            .buttonStyle(.plain)
    }

    private func filteredMacItems(_ items: [IPhoneMacCleanupItem]) -> [IPhoneMacCleanupItem] {
        items.filter { item in
            let matchFilter: Bool
            switch macFilter {
            case .all: matchFilter = true
            case .offloaded: matchFilter = (item.kind == .offloadedZombieApp)
            case .activeApps: matchFilter = (item.kind == .activeUnusedApp)
            case .sharedDocs: matchFilter = (item.kind == .fileSharingDocument)
            case .logsAndProfiles: matchFilter = (item.kind == .crashLogs || item.kind == .provisioningProfile)
            case .macBackups: matchFilter = (item.kind == .macLocalBackup)
            }
            guard matchFilter else { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return true }
            return item.title.lowercased().contains(q)
                || (item.bundleID?.lowercased().contains(q) ?? false)
                || item.subtitleZH.lowercased().contains(q)
        }
    }

    // MARK: - 6. Tab B: On-Device Guided Checklist

    private func guidedTasksWorkspace(_ snap: IPhoneAuditSnapshot) -> some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Label(l10n.t("手机端安全减负清单（受 iOS 沙盒保护的大头缓存）", "On-Device Guided Cleanup (iOS Sandboxed App Caches)"), systemImage: "checklist")
                            .font(.headline)
                        Text(l10n.t(
                            "受苹果安全机制限制，第三方 App 内部私有缓存只能由你在 iPhone 内清理。按下方顺序逐项打勾完成后，点击「复验空间」即可量化前后释放成果。",
                            "Due to iOS sandboxing, private caches inside apps must be cleared on-device. Check off items as you go, then click Verify Reclaimed Space."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        if state.iphonePreCleanupSnapshot == nil {
                            state.iphonePreCleanupSnapshot = snap
                        }
                        state.startIPhoneAudit(markPostCleanup: true)
                    } label: {
                        Label(l10n.t("清完复验空间", "Verify Reclaimed Space"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.emerald)
                    .controlSize(.small)
                    .disabled(!state.isIPhoneConnected || state.isScanningIPhone)
                }

                Divider()

                VStack(spacing: 10) {
                    ForEach(snap.guidedTasks) { task in
                        guidedTaskCard(task)
                    }
                }
            }
        }
    }

    private func guidedTaskCard(_ task: IPhoneGuidedCleanupTask) -> some View {
        let done = state.completedIPhoneGuidedIDs.contains(task.id)
        let aiRecord = state.iphoneItemAINotes[task.id]
        let isAsking = state.askingIPhoneItemID == task.id
        let pColor: Color = task.priority == "P0" ? MOTheme.coral : (task.priority == "P1" ? MOTheme.amber : MOTheme.sky)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    if done { state.completedIPhoneGuidedIDs.remove(task.id) }
                    else { state.completedIPhoneGuidedIDs.insert(task.id) }
                } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18))
                        .foregroundStyle(done ? MOTheme.emerald : .secondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 1)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(task.priority)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(pColor.opacity(0.16), in: Capsule())
                            .foregroundStyle(pColor)

                        Text(l10n.isChinese ? task.titleZH : task.titleEN)
                            .font(.callout.weight(.semibold))
                            .strikethrough(done)
                            .foregroundStyle(done ? .secondary : .primary)

                        Spacer()

                        Text(task.estimatedReclaimText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MOTheme.emerald)
                    }

                    Text(l10n.isChinese ? task.stepsZH : task.stepsEN)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(done ? 0.5 : 0.88))
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Label(l10n.isChinese ? task.dataSafetyZH : task.dataSafetyEN, systemImage: "shield.checkered")
                            .font(.caption2)
                            .foregroundStyle(MOTheme.emerald)

                        Spacer()

                        Button {
                            Task {
                                await state.askAIForIPhoneItem(
                                    cacheKey: task.id,
                                    title: task.titleEN,
                                    category: "OnDeviceGuidedTask (\(task.priority))",
                                    sizeBytes: task.estimatedReclaimBytes,
                                    contextNote: task.stepsEN
                                )
                            }
                        } label: {
                            if isAsking {
                                ProgressView().controlSize(.mini)
                            } else {
                                Label(l10n.t("问问 AI 怎么清更安全", "Ask AI for Safer Tips"), systemImage: "sparkles")
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(MOTheme.gold)
                        .controlSize(.mini)
                        .disabled(isAsking || !state.isAIConfiguredForIPhone)
                    }
                }
            }

            if let aiRecord {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles").font(.caption).foregroundStyle(MOTheme.gold).padding(.top, 2)
                    MOMarkdownView(aiRecord.note, fontSize: 12, accentColor: MOTheme.gold, blockSpacing: 5)
                }
                .padding(9)
                .background(MOTheme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            }
        }
        .padding(12)
        .background(Color.primary.opacity(scheme == .dark ? 0.045 : 0.03), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 7. Tab C: Stability Forensics & Top Apps

    private func stabilityAndAppsWorkspace(_ snap: IPhoneAuditSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                // Active Apps Top 15 Visual Bar Ranking
                GlassCard(padding: 18, fillHeight: true) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(l10n.t("活跃 App 体积 Top 15", "Top 15 Active Apps by Size"), systemImage: "square.stack.3d.up")
                            .font(.headline)
                        let maxBytes = max(Double(snap.activeApps.first?.totalBytes ?? 1), 1.0)
                        ForEach(Array(snap.activeApps.prefix(15).enumerated()), id: \.element.id) { idx, app in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("\(idx + 1). \(app.displayName)")
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if app.dynamicUsageUnavailable {
                                        Text(l10n.t("本体 \(formatBytes(app.staticBytes)) · 数据未上报", "App \(formatBytes(app.staticBytes)) · Data skipped"))
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(MOTheme.amber)
                                    } else {
                                        Text("\(formatBytes(app.totalBytes)) (\(l10n.t("数据", "Data") ) \(formatBytes(app.dynamicBytes)))")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.primary.opacity(0.07))
                                        Capsule()
                                            .fill(app.totalBytes >= 5_000_000_000 ? MOTheme.coral : (app.totalBytes >= 2_000_000_000 ? MOTheme.amber : MOTheme.sky))
                                            .frame(width: max(6, g.size.width * CGFloat(Double(app.totalBytes) / maxBytes)))
                                    }
                                }
                                .frame(height: 5)
                            }
                        }
                    }
                }

                // Disk Writes, Jetsam & Backup Hygiene
                GlassCard(padding: 18, fillHeight: true) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(l10n.t("稳定性、高频写盘与内存压力", "Stability, Disk Writes & Memory"), systemImage: "waveform.path.ecg")
                            .font(.headline)

                        // Quick Counters
                        HStack(spacing: 10) {
                            miniStat(l10n.t("内核 Panic", "Panics"), "\(snap.crashes.panicCount)", snap.crashes.panicCount == 0 ? MOTheme.emerald : MOTheme.coral)
                            miniStat(l10n.t("Jetsam 强杀", "Jetsam"), "\(snap.crashes.jetsamCount)", snap.crashes.jetsamCount >= 5 ? MOTheme.amber : MOTheme.sky)
                            miniStat(l10n.t("写盘超限", "Disk Writes"), "\(snap.crashes.diskWriteAlertCount)", snap.crashes.diskWriteAlertCount >= 3 ? MOTheme.amber : MOTheme.sky)
                        }

                        if snap.crashes.springBoardKilledCount > 0 {
                            Text(l10n.t(
                                "⚠ 检测到桌面主进程 SpringBoard 被内存强杀 \(snap.crashes.springBoardKilledCount) 次（常见表现为偶发黑屏转圈重载），主因是剩余空间过紧叠加内存大户（\(snap.crashes.topJetsamMemoryHog ?? "—") 峰值 \(Int(snap.crashes.topJetsamMemoryHogMaxMB ?? 0)) MB）。",
                                "⚠ SpringBoard was killed \(snap.crashes.springBoardKilledCount)x due to memory pressure (top process: \(snap.crashes.topJetsamMemoryHog ?? "—") at \(Int(snap.crashes.topJetsamMemoryHogMaxMB ?? 0)) MB)."
                            ))
                            .font(.caption)
                            .foregroundStyle(MOTheme.coral)
                            .padding(9)
                            .background(MOTheme.coral.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
                        }

                        if !snap.crashes.topDiskWriters.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(l10n.t("近期闪存写盘超限记录", "Recent Heavy Disk-Write Alerts"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                ForEach(snap.crashes.topDiskWriters.prefix(6)) { w in
                                    HStack {
                                        Text(w.processName).font(.caption.weight(.medium))
                                        Spacer()
                                        Text(String(format: "%.2f GB", w.writtenMB / 1000.0))
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(w.writtenMB >= 2000 ? MOTheme.coral : MOTheme.amber)
                                        Text("(\(Int(w.durationSeconds / 60))m)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 5) {
                            Text(l10n.t("备份与系统特性", "Backup & System Context"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            HStack {
                                Text(l10n.t("iCloud 加密云备份", "Encrypted iCloud Backup")).font(.caption)
                                Spacer()
                                Text(snap.device.cloudBackupEnabled ? (snap.device.lastCloudBackupDate.map { relativeDate($0) } ?? l10n.t("已开启", "Enabled")) : l10n.t("未开启", "Off"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(snap.device.cloudBackupEnabled ? MOTheme.emerald : MOTheme.amber)
                            }
                            HStack {
                                Text(l10n.t("上次电脑本地备份", "Last Local Mac Backup")).font(.caption)
                                Spacer()
                                Text(snap.device.lastLocalBackupDate.map { relativeDate($0) } ?? l10n.t("无记录", "None"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if snap.crashes.appleIntelligenceActive {
                                HStack {
                                    Text("Apple Intelligence").font(.caption)
                                    Spacer()
                                    Text(l10n.t("已启用（端侧模型约占 7~12 GB）", "Active (~7–12 GB on-device models)"))
                                        .font(.caption2)
                                        .foregroundStyle(MOTheme.sky)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func miniStat(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(tint)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - 8. Tab D: Parallel AI Deep Consult (Self-Contained in iPhone Page)

    private func aiConsultWorkspace(_ snap: IPhoneAuditSnapshot) -> some View {
        @Bindable var bindState = state

        return VStack(alignment: .leading, spacing: 14) {
            GlassCard(padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(l10n.t("iPhone 专属 AI 深度会诊（隐私脱敏并行增强）", "iPhone Parallel AI Deep Consult (Privacy-Redacted)"), systemImage: "sparkles")
                                .font(.headline)
                            Text(l10n.t(
                                "当前模型：\(state.llmConfig.provider.rawValue) · \(state.llmConfig.model) (\(state.llmConfig.reasoningEffort.shortLabel)) · 绝不上传 UDID/序列号/个人文件名",
                                "Active Model: \(state.llmConfig.provider.rawValue) · \(state.llmConfig.model) (\(state.llmConfig.reasoningEffort.shortLabel)) · Zero UDID/serial/filenames uploaded"
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()

                        if !state.isAIConfiguredForIPhone {
                            Button {
                                state.selectedSection = .aiForensics
                            } label: {
                                Label(l10n.t("前往配置 AI 模型", "Configure AI Model"), systemImage: "slider.horizontal.3")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.gold)
                            .controlSize(.small)
                        } else {
                            Button {
                                Task { await state.runIPhoneDeepAIAnalysis() }
                            } label: {
                                if state.isRunningIPhoneAI {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label(
                                        state.iphoneAIDeepReport.isEmpty ? l10n.t("一键 AI 深度会诊", "Run AI Deep Diagnosis") : l10n.t("重新生成 AI 会诊", "Re-Run Diagnosis"),
                                        systemImage: "brain.head.profile"
                                    )
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.gold)
                            .controlSize(.small)
                            .disabled(state.isRunningIPhoneAI)
                        }

                        Button {
                            bindState.showIPhoneAIPayloadPreview.toggle()
                        } label: {
                            Label(state.showIPhoneAIPayloadPreview ? l10n.t("收起脱敏预览", "Hide JSON") : l10n.t("预览脱敏数据", "Inspect JSON"), systemImage: "eye")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if let err = state.iphoneAIError {
                        Text("⚠ \(err)").font(.caption).foregroundStyle(MOTheme.coral)
                    }

                    if !state.isAIConfiguredForIPhone || state.llmConfig.provider == .antigravityACP {
                        AntigravityQuickConnectCard(
                            status: state.antigravityStatus,
                            isActiveProvider: state.llmConfig.provider == .antigravityACP,
                            currentModel: state.llmConfig.model,
                            onConnectNeon: {
                                Task { await state.connectAntigravityNeonPreset() }
                            },
                            onRefreshStatus: {
                                Task { await state.refreshAntigravityStatus(force: true) }
                            },
                            onOpenTerminalLogin: {
                                state.openAntigravityTerminalLogin()
                            }
                        )
                    }

                    if state.showIPhoneAIPayloadPreview {
                        let json = PrivacyRedactor.buildRedactedIPhoneAuditJSON(
                            from: snap,
                            redactEnabled: state.llmConfig.redactSensitiveFields,
                            extraKeywords: state.llmConfig.customRedactionKeywords
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(l10n.t("发送至 AI 的严格脱敏 JSON（不含 UDID / 序列号 / 手机号 / 文件名）", "Exact Redacted Payload (No UDID / Serial / Filenames)"))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(MOTheme.emerald)
                                Spacer()
                                Text("\(json.utf8.count) bytes").font(.caption2.monospaced()).foregroundStyle(.secondary)
                            }
                            ScrollView {
                                Text(json)
                                    .font(.system(size: 11, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(height: 170)
                            .padding(10)
                            .background(Color.black.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }

                    // Quick Prompt Chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            quickPromptChip(l10n.t("如何最安全地腾出 30 GB 且绝对不丢聊天记录？", "Safest way to free 30 GB without losing chats?"))
                            quickPromptChip(l10n.t("我的电池还需要更换吗？还能用多久？", "Does my battery need replacement soon?"))
                            quickPromptChip(l10n.t("为什么手机最近偶发卡顿或桌面重载？", "Why does my iPhone lag or respring occasionally?"))
                            quickPromptChip(l10n.t("哪些已卸载的僵尸 App 最值得彻底清理？", "Which offloaded apps are safest to permanently remove?"))
                        }
                    }
                }
            }

            if !state.iphoneAIDeepReport.isEmpty {
                GlassCard(padding: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(l10n.t("AI 深度会诊结论", "AI Deep Diagnosis Report"), systemImage: "doc.richtext")
                            .font(.headline)
                        MOMarkdownView(state.iphoneAIDeepReport, fontSize: 13, accentColor: MOTheme.gold, blockSpacing: 8)
                    }
                }
            }

            // Interactive Follow-up Q&A
            GlassCard(padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Label(l10n.t("围绕当前 iPhone 体检数据继续追问", "Ask Follow-Up Questions"), systemImage: "bubble.left.and.bubble.right")
                        .font(.subheadline.weight(.semibold))

                    if !state.iphoneAIChatMessages.isEmpty {
                        VStack(spacing: 10) {
                            ForEach(state.iphoneAIChatMessages) { msg in
                                HStack {
                                    if msg.isUser { Spacer(minLength: 48) }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(msg.isUser ? l10n.t("你", "You") : "MO AI")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        if msg.isUser {
                                            Text(msg.text)
                                                .font(.callout)
                                                .textSelection(.enabled)
                                                .fixedSize(horizontal: false, vertical: true)
                                        } else {
                                            MOMarkdownView(msg.text, fontSize: 13, accentColor: MOTheme.gold, blockSpacing: 7)
                                        }
                                    }
                                    .padding(11)
                                    .background(
                                        msg.isUser ? MOTheme.sky.opacity(0.16) : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                    if !msg.isUser { Spacer(minLength: 48) }
                                }
                            }
                        }
                    }

                    HStack {
                        TextField(l10n.t("输入你的问题，例如“系统数据怎么安全降下来？”", "Ask anything about your iPhone health or storage…"), text: $chatInput)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { sendChat() }
                        Button(l10n.t("发送", "Send")) { sendChat() }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.sky)
                            .disabled(chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || state.isRunningIPhoneAI || !state.isAIConfiguredForIPhone)
                    }
                }
            }
        }
    }

    private func quickPromptChip(_ prompt: String) -> some View {
        Button {
            Task { await state.sendIPhoneAIChatMessage(prompt) }
        } label: {
            Text(prompt)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(MOTheme.gold.opacity(0.11), in: Capsule())
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .disabled(state.isRunningIPhoneAI || !state.isAIConfiguredForIPhone)
    }

    private func sendChat() {
        let q = chatInput
        chatInput = ""
        Task { await state.sendIPhoneAIChatMessage(q) }
    }

    // MARK: - Helpers

    private func formatBytes(_ bytes: Int64) -> String {
        let absVal = abs(Double(bytes))
        if absVal >= 1e9 { return String(format: "%.2f GB", Double(bytes) / 1e9) }
        if absVal >= 1e6 { return String(format: "%.1f MB", Double(bytes) / 1e6) }
        if absVal >= 1e3 { return String(format: "%.0f KB", Double(bytes) / 1e3) }
        return "\(bytes) B"
    }

    private func signedBytes(_ bytes: Int64) -> String {
        let sign = bytes >= 0 ? "+" : "-"
        return "\(sign)\(formatBytes(abs(bytes)))"
    }

    private func relativeDate(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df.string(from: date)
    }

    private func starColor(_ stars: Double) -> Color {
        if stars >= 4.2 { return MOTheme.emerald }
        if stars >= 3.2 { return MOTheme.sky }
        if stars >= 2.3 { return MOTheme.amber }
        return MOTheme.coral
    }

    private func bandColor(_ band: HealthBand) -> Color {
        switch band {
        case .effortless: return MOTheme.emerald
        case .comfortable: return MOTheme.sky
        case .strained: return MOTheme.amber
        case .atRisk: return MOTheme.coral
        }
    }

    private func bandLabel(_ band: HealthBand) -> String {
        switch band {
        case .effortless: return l10n.t("状态充裕", "Effortless")
        case .comfortable: return l10n.t("顺畅健康", "Comfortable")
        case .strained: return l10n.t("空间承压", "Strained")
        case .atRisk: return l10n.t("空间告急", "Action Needed")
        }
    }

    private func iconForKind(_ kind: IPhoneMacCleanupKind) -> String {
        switch kind {
        case .offloadedZombieApp: return "icloud.and.arrow.down"
        case .activeUnusedApp: return "app.badge"
        case .crashLogs: return "doc.text.magnifyingglass"
        case .fileSharingDocument: return "folder.badge.person.crop"
        case .provisioningProfile: return "signature"
        case .macLocalBackup: return "externaldrive.badge.timemachine"
        }
    }

    private func colorForKind(_ kind: IPhoneMacCleanupKind) -> Color {
        switch kind {
        case .offloadedZombieApp: return MOTheme.amber
        case .activeUnusedApp: return MOTheme.sky
        case .crashLogs: return MOTheme.emerald
        case .fileSharingDocument: return Color.purple
        case .provisioningProfile: return MOTheme.gold
        case .macLocalBackup: return MOTheme.coral
        }
    }
}
