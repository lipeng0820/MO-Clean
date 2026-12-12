import SwiftUI
import AppKit

@main
public struct MOApp: App {
    @State private var appState = MOAppState()
    @State private var l10n = LocalizationManager.shared

    public init() {}

    public var body: some Scene {
        WindowGroup {
            MORootView()
                .environment(appState)
                .environment(l10n)
                .frame(minWidth: 1080, minHeight: 700)
                .background(WindowEdgeFixer(isIntroActive: !appState.hasCompletedIntroVideo))
        }
        .defaultSize(width: 1180, height: 740)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(l10n.t("检查更新…", "Check for Updates…")) {
                    Task { await appState.updater.checkForUpdates(userInitiated: true) }
                }
            }
        }
    }
}

public struct MORootView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    @State private var isSidebarVisible: Bool = true
    @State private var hoveredSection: MOSection? = nil
    @State private var sidebarToggleHovered: Bool = false
    @State private var versionHovered: Bool = false

    private let sidebarWidth: CGFloat = 244

    private var appVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.0"
    }

    public var body: some View {
        @Bindable var bindState = state
        @Bindable var bindUpdater = state.updater

        ZStack {
            if state.hasCompletedIntroVideo {
                mainWorkspaceView
                    .transition(.opacity)
            } else {
                IntroVideoStageView(
                    onFinish: {
                        withAnimation(.easeInOut(duration: 0.55)) {
                            state.selectedSection = .onboarding
                            state.onboardingAllInOneMode = false
                            state.onboardingStep = 0
                            state.hasCompletedIntroVideo = true
                        }
                    },
                    onSkipToAllSettings: {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            state.selectedSection = .onboarding
                            state.onboardingAllInOneMode = true
                            state.hasCompletedIntroVideo = true
                        }
                    }
                )
                .ignoresSafeArea(.all)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.5), value: state.hasCompletedIntroVideo)
        .sheet(isPresented: $bindState.showAuthExecSheet) {
            PerActionAuthSheet()
                .environment(state)
                .environment(l10n)
                .interactiveDismissDisabled(state.isExecutingAction)
        }
        .sheet(isPresented: $bindUpdater.showUpdateSheet) {
            AppUpdateSheet()
                .environment(state)
                .environment(l10n)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.pruneEmptiedTrashRecords()
        }
    }

    // MARK: - Zero-Hitch GPU-Animated Sidebar + Unified Workspace

    private var mainWorkspaceView: some View {
        ZStack {
            LiquidGlassBackground()
                .ignoresSafeArea(.all)

            HStack(spacing: 0) {
                // Smooth fixed-width sliding sidebar container (zero text re-wrap, zero AppKit split-view stutter,
                // and immune to macOS List(.sidebar) safeAreaInset row-disappearing bugs)
                sidebarPanel
                    .frame(width: sidebarWidth)
                    .offset(x: isSidebarVisible ? 0 : -sidebarWidth)
                    .frame(width: isSidebarVisible ? sidebarWidth : 0, alignment: .leading)
                    .clipped()
                    .allowsHitTesting(isSidebarVisible)

                // Detail Area with Unified Top Bar
                VStack(spacing: 0) {
                    unifiedTopBar

                    Group {
                        switch state.selectedSection {
                        case .onboarding:
                            OnboardingView()
                        case .dependencies:
                            DependenciesView()
                        case .overview:
                            OverviewView()
                        case .audit:
                            AuditModulesView()
                        case .fileCleaner:
                            FileCleanerView()
                        case .iphoneCare:
                            IPhoneCareView()
                        case .aiForensics:
                            AIForensicsView()
                        case .workbench:
                            WorkbenchView()
                        case .report:
                            ExecutionReportView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
    }

    private var sidebarPanel: some View {
        VStack(spacing: 0) {
            // Brand Header (clears macOS traffic lights comfortably)
            HStack(spacing: 10) {
                MOEmblem(size: 32, interactive: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text("MO")
                        .font(.title3.weight(.bold))
                        .lineLimit(1)
                    Text(l10n.t("Mac 宁静健康管家", "Calm Mac Forensics"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 44)
            .padding(.bottom, 14)

            // Navigation Tabs — Pure SwiftUI VStack (100% always visible across every tab!)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(MOSection.allCases) { section in
                        sidebarTabButton(for: section)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }
            .scrollContentBackground(.hidden)

            Spacer(minLength: 8)

            // Raised Anti-Anxiety Principle Card
            VStack(alignment: .leading, spacing: 6) {
                Label(l10n.t("反焦虑原则", "Calm Principle"), systemImage: "leaf.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MOTheme.emerald)
                    .lineLimit(1)
                Text(l10n.s(.antiAnxietyNote))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.055) : Color.white.opacity(0.62))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08), lineWidth: 0.9)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            // Subtle Bottom-Left App Version Stamp (Click to Check for Updates) + Powered by EZmodel Credit
            HStack(alignment: .bottom, spacing: 6) {
                Button {
                    Task { await state.updater.checkForUpdates(userInitiated: true) }
                } label: {
                    HStack(spacing: 4) {
                        Text("MO v\(appVersionString)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(versionHovered || state.updater.hasAvailableUpdate ? MOTheme.sky : Color.secondary.opacity(0.68))
                        if state.updater.hasAvailableUpdate {
                            Circle()
                                .fill(MOTheme.emerald)
                                .frame(width: 6, height: 6)
                        }
                    }
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { versionHovered = $0 }
                .help(
                    state.updater.hasAvailableUpdate
                        ? l10n.t("发现新版本 v\(state.updater.availableRelease?.version ?? "") · 点击立即热更新", "New version v\(state.updater.availableRelease?.version ?? "") available · Click to update")
                        : l10n.t("点击检查在线更新 (GitHub Releases)", "Click to check for updates (GitHub Releases)")
                )

                Spacer(minLength: 6)

                EZmodelPoweredByFooter()
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .frame(maxHeight: .infinity)
        .background {
            Rectangle()
                .fill(
                    scheme == .dark
                        ? Color(red: 0.075, green: 0.098, blue: 0.145).opacity(0.88)
                        : Color(red: 0.948, green: 0.964, blue: 0.982).opacity(0.84)
                )
                .ignoresSafeArea(.all)
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08))
                .frame(width: 1)
                .ignoresSafeArea(.all)
        }
    }

    private func sidebarTabButton(for section: MOSection) -> some View {
        let isSelected = state.selectedSection == section
        let isHovered = hoveredSection == section
        let meta = sidebarMeta(for: section)

        return Button {
            state.selectedSection = section
        } label: {
            HStack(spacing: 9) {
                Image(systemName: meta.icon)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .frame(width: 18, alignment: .center)
                    .foregroundStyle(isSelected ? .white : (section == .dependencies && (state.dependencySnapshot?.missingCoreCount ?? 0) > 0 ? MOTheme.amber : MOTheme.sky))

                Text(meta.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .white : .primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badge = meta.badge {
                    Text(badge)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            isSelected
                                ? Color.white.opacity(0.24)
                                : (meta.badgeTint?.opacity(0.16) ?? Color.primary.opacity(0.08)),
                            in: Capsule()
                        )
                        .foregroundStyle(isSelected ? .white : (meta.badgeTint ?? .primary))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isSelected
                            ? AnyShapeStyle(LinearGradient(
                                colors: [Color.accentColor, Color.accentColor.opacity(0.86)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                              ))
                            : AnyShapeStyle(Color.primary.opacity(isHovered ? 0.065 : 0.0))
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredSection = hovering ? section : (hoveredSection == section ? nil : hoveredSection)
        }
    }

    private var unifiedTopBar: some View {
        HStack(spacing: 10) {
            // Fluid Sidebar Toggle Button (shifts cleanly beside macOS traffic lights when collapsed)
            Button {
                withAnimation(.snappy(duration: 0.24, extraBounce: 0.0)) {
                    isSidebarVisible.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.82))
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(sidebarToggleHovered ? 0.09 : 0.045))
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                    )
            }
            .buttonStyle(.plain)
            .keyboardShortcut("s", modifiers: [.command, .option])
            .onHover { sidebarToggleHovered = $0 }
            .help(isSidebarVisible ? l10n.t("隐藏侧边栏 (⌥⌘S)", "Hide Sidebar (⌥⌘S)") : l10n.t("展开侧边栏 (⌥⌘S)", "Show Sidebar (⌥⌘S)"))
            .padding(.leading, isSidebarVisible ? 16 : 82)

            // Full-width native macOS window drag region across empty top bar space
            WindowDragRegion()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Independent Language Selector Pill (own tooltip, zero fusion)
            languageToolbarMenu

            // Independent Run/Stop Safe Audit Pill (own tooltip, matching 30pt height)
            auditToolbarButton
        }
        .padding(.trailing, 18)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(height: 46)
    }

    private var languageToolbarMenu: some View {
        @Bindable var bindL10n = l10n
        return Menu {
            ForEach(AppLanguage.allCases) { lang in
                Button {
                    bindL10n.language = lang
                } label: {
                    HStack {
                        Text(lang.displayName)
                        if l10n.language == lang {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 12.5, weight: .medium))
                Text(l10n.language.shortToolbarLabel)
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.78))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(l10n.t("切换界面语言", "Switch Interface Language"))
    }

    @ViewBuilder
    private var auditToolbarButton: some View {
        if state.isAuditing {
            Button {
                state.stopAudit()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(l10n.s(.stopAudit))
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(MOTheme.coral, in: Capsule())
                .shadow(color: MOTheme.coral.opacity(0.24), radius: 5, y: 2)
            }
            .buttonStyle(.plain)
            .help(l10n.t("立即停止当前系统体检", "Stop Running Audit"))
        } else {
            Button {
                state.startSafeAudit(navigateToOverview: true)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "stethoscope")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(l10n.s(.runSafeAudit))
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(MOTheme.emerald, in: Capsule())
                .shadow(color: MOTheme.emerald.opacity(0.24), radius: 5, y: 2)
            }
            .buttonStyle(.plain)
            .help(l10n.t("执行防卡死只读系统体检（不修改任何文件）", "Run Freeze-Proof Read-Only System Audit"))
        }
    }

    private func sidebarMeta(for section: MOSection) -> (title: String, icon: String, badge: String?, badgeTint: Color?) {
        switch section {
        case .onboarding:
            return (l10n.s(.navOnboarding), "sparkles", nil, nil)
        case .dependencies:
            if let snap = state.dependencySnapshot {
                if snap.missingCoreCount > 0 {
                    return (l10n.s(.navDependencies), "shippingbox.fill", l10n.t("缺\(snap.missingCoreCount)", "-\(snap.missingCoreCount)"), MOTheme.amber)
                }
                if !snap.outdatedBrewFormulas.isEmpty {
                    return (l10n.s(.navDependencies), "shippingbox.fill", "↑\(snap.outdatedBrewFormulas.count)", MOTheme.sky)
                }
                // All core dependencies installed & up to date — keep sidebar clean with no redundant badge
                return (l10n.s(.navDependencies), "shippingbox.fill", nil, nil)
            }
            return (l10n.s(.navDependencies), "shippingbox.fill", nil, nil)
        case .overview:
            let star = state.currentSnapshot.map { String(format: "%.1f★", $0.rating.overallStars) }
            return (l10n.s(.navOverview), "gauge.with.dots.needle.33percent", star, MOTheme.gold)
        case .audit:
            return (l10n.s(.navAudit), "list.bullet.clipboard", nil, nil)
        case .fileCleaner:
            let selBytes = state.selectedDiskBytes
            let badgeStr: String? = selBytes > 0
                ? formatBytes(selBytes)
                : (state.activeTrashedRecordsCount > 0 ? "♻\(state.activeTrashedRecordsCount)" : nil)
            return (l10n.s(.navFileCleaner), "chart.pie.fill", badgeStr, MOTheme.emerald)
        case .iphoneCare:
            if let snap = state.iphoneSnapshot {
                let star = String(format: "%.1f★", snap.rating.overallStars)
                let tint: Color = snap.rating.overallStars >= 3.5 ? MOTheme.emerald : MOTheme.amber
                return (l10n.s(.navIPhoneCare), "iphone.gen3", star, tint)
            }
            if state.isIPhoneConnected {
                return (l10n.s(.navIPhoneCare), "iphone.gen3", "USB", MOTheme.emerald)
            }
            return (l10n.s(.navIPhoneCare), "iphone.gen3", nil, nil)
        case .aiForensics:
            return (l10n.s(.navAIForensics), "brain.head.profile", state.llmConfig.reasoningEffort == .extraHigh ? "XHigh" : nil, nil)
        case .workbench:
            let cnt = state.selectedExecutableItems.count
            return (l10n.s(.navWorkbench), "slider.horizontal.3", cnt > 0 ? "\(cnt)" : nil, nil)
        case .report:
            let cnt = state.executionLogs.count
            return (l10n.s(.navReport), "checkmark.seal", cnt > 0 ? "\(cnt)" : nil, nil)
        }
    }
}

/// Liquid Glass modal sheet for GitHub Releases checking, SHA-256 + Developer ID verification,
/// and seamless one-click in-app hot-update with graceful DMG fallback.
private struct AppUpdateSheet: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.dismiss) private var dismiss

    private var updater: AppUpdater { state.updater }

    private var isBusy: Bool {
        switch updater.phase {
        case .checking, .downloading, .verifying, .installing: return true
        default: return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                MOEmblem(size: 40, interactive: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t("MO-Clean 在线更新", "MO-Clean Software Update"))
                        .font(.headline)
                    Text(l10n.t("当前版本：v\(updater.currentVersion) · 官方源：GitHub Releases", "Current: v\(updater.currentVersion) · Source: GitHub Releases"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(l10n.t("关闭", "Close")) {
                    if !isBusy { dismiss() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isBusy)
            }

            Divider()

            switch updater.phase {
            case .idle, .checking:
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text(l10n.t("正在连接 GitHub Releases 检查最新版本…", "Checking GitHub Releases for the latest version…"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 20)

            case .upToDate(let checkedAt):
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title2)
                            .foregroundStyle(MOTheme.emerald)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l10n.t("当前已是最新版本（v\(updater.currentVersion)）", "You’re Up to Date (v\(updater.currentVersion))"))
                                .font(.subheadline.weight(.semibold))
                            Text(l10n.t("最近检查：\(checkedAt.formatted(date: .abbreviated, time: .shortened))", "Last checked: \(checkedAt.formatted(date: .abbreviated, time: .shortened))"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: 10) {
                        Button {
                            Task { await updater.checkForUpdates(userInitiated: true) }
                        } label: {
                            Label(l10n.t("重新检查", "Check Again"), systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            updater.openReleasesInBrowser()
                        } label: {
                            Label(l10n.t("查看 GitHub 发布页", "View GitHub Releases"), systemImage: "arrow.up.right.square")
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(MOTheme.sky)
                    }
                    .padding(.top, 4)
                }
                .padding(.vertical, 8)

            case .available(let release):
                releaseAvailableBody(release)

            case .downloading(let release, let progress, let received, let total):
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(l10n.t("正在下载 \(release.dmgAssetName)…", "Downloading \(release.dmgAssetName)…"))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(Int(progress * 100))%")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(MOTheme.sky)
                    }
                    ProgressView(value: progress)
                        .tint(MOTheme.sky)
                    HStack {
                        Text("\(formatBytes(received)) / \(formatBytes(total))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(l10n.t("取消下载", "Cancel Download"), role: .destructive) {
                            updater.cancelActiveUpdate()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.vertical, 10)

            case .verifying(_, let detail):
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(detail)
                            .font(.subheadline.weight(.semibold))
                        Text(l10n.t("严格核验 SHA-256 与 Apple Developer ID (PQU5QBQ649) 签名后才会替换应用。", "Verifying SHA-256 and Apple Developer ID (PQU5QBQ649) signature before installing."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 16)

            case .installing(let release):
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.t("验证通过！正在无缝替换至 v\(release.version) 并自动重启…", "Verified! Atomically updating to v\(release.version) and relaunching…"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MOTheme.emerald)
                        Text(l10n.t("请稍候 2 秒，新版 MO 将自动打开。", "MO will relaunch automatically in ~2 seconds."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 16)

            case .fallbackOpenedDMG(let release, let dmgPath):
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "externaldrive.badge.checkmark")
                            .font(.title2)
                            .foregroundStyle(MOTheme.emerald)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l10n.t("已验签并为您打开新版安装包（v\(release.version)）", "Verified & Opened Installer DMG (v\(release.version))"))
                                .font(.subheadline.weight(.semibold))
                            Text(l10n.t("由于当前 MO 位于只读或受限路径，已将通过 Apple 签名的 DMG 保存至「下载」并自动打开，直接将 MO.app 拖入 Applications 即可完成升级。", "Because this copy runs from a read-only or restricted folder, the verified DMG was saved to Downloads and opened for drag-to-Applications install."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: dmgPath)])
                    } label: {
                        Label(l10n.t("在 Finder 中显示 DMG", "Reveal DMG in Finder"), systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.vertical, 8)

            case .failed(let message, let url):
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundStyle(MOTheme.amber)
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 10) {
                        Button {
                            Task { await updater.checkForUpdates(userInitiated: true) }
                        } label: {
                            Label(l10n.t("重试", "Retry"), systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label(l10n.t("打开 GitHub 手动下载", "Open GitHub Releases"), systemImage: "arrow.up.right.square")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.sky)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .padding(22)
        .frame(width: 520)
        .interactiveDismissDisabled(isBusy)
    }

    private func releaseAvailableBody(_ release: GitHubReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("v\(release.version)")
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(MOTheme.emerald, in: Capsule())
                Text(release.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if release.dmgSizeBytes > 0 {
                    Text(formatBytes(release.dmgSizeBytes))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if !release.releaseNotes.isEmpty {
                ScrollView {
                    Text(release.releaseNotes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                }
                .frame(maxHeight: 180)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                )
            }

            HStack(spacing: 10) {
                Button {
                    updater.startHotUpdate(for: release)
                } label: {
                    Label(l10n.t("立即热更新并重启", "Download & Hot-Update Now"), systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.emerald)

                Button {
                    NSWorkspace.shared.open(release.htmlURL)
                } label: {
                    Label(l10n.t("在 GitHub 查看", "View on GitHub"), systemImage: "arrow.up.right.square")
                }
                .buttonStyle(.bordered)

                Spacer()
            }
            .padding(.top, 2)
        }
    }
}

/// Official EZmodel 2.0 Horizontal Lockup credit ("Powered by [EZmodel]").
/// Follows EZmodel VI Spec: exact #15295B Cobalt Navy (light) / crisp white (dark),
/// #2E6BFF Electric Arc interactive hover focus, zero enclosing box/shadow, clickable -> https://ezmodel.cloud.
private struct EZmodelPoweredByFooter: View {
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme
    @State private var isLogoHovered: Bool = false

    private static let ezCobaltNavy = Color(red: 21.0 / 255.0, green: 41.0 / 255.0, blue: 91.0 / 255.0) // #15295B
    private static let ezElectricArc = Color(red: 46.0 / 255.0, green: 107.0 / 255.0, blue: 255.0 / 255.0) // #2E6BFF
    private static let ezIce = Color(red: 108.0 / 255.0, green: 196.0 / 255.0, blue: 255.0 / 255.0) // #6CC4FF
    private static let officialURL = URL(string: "https://ezmodel.cloud")!

    private var logoTint: Color {
        if isLogoHovered {
            return scheme == .dark ? Self.ezIce : Self.ezElectricArc
        }
        return scheme == .dark ? Color.white.opacity(0.88) : Self.ezCobaltNavy
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 4.5) {
            Text("Powered by")
                .font(.system(size: 9.5, weight: .medium))
                .tracking(0.15)
                .foregroundStyle(.tertiary)
                .fixedSize()

            Button {
                NSWorkspace.shared.open(Self.officialURL)
            } label: {
                Image("EZmodelHorizontalLogo")
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 15.5)
                    .foregroundStyle(logoTint)
                    .padding(.bottom, 0.5)
                    .scaleEffect(isLogoHovered ? 1.04 : 1.0, anchor: .bottom)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.easeOut(duration: 0.16), value: isLogoHovered)
            .onHover { hovering in
                if hovering != isLogoHovered {
                    isLogoHovered = hovering
                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }
            }
            .onDisappear {
                if isLogoHovered {
                    isLogoHovered = false
                    NSCursor.pop()
                }
            }
            .help(l10n.t("访问 EZmodel 官网 (https://ezmodel.cloud)", "Visit EZmodel Official Website (https://ezmodel.cloud)"))
        }
        .fixedSize()
    }
}

/// Native AppKit drag region so empty areas of MO's unified top header drag the window smoothly.
private struct WindowDragRegion: NSViewRepresentable {
    final class DragNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }

    func makeNSView(context: Context) -> DragNSView {
        DragNSView()
    }

    func updateNSView(_ nsView: DragNSView, context: Context) {}
}
