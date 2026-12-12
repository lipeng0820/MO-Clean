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
                Divider()
                Button(
                    appState.isTestModeActive
                        ? l10n.t("退出本地测试模式 (重置 Mock)", "Exit Local UI Test Mode (Reset Mocks)")
                        : l10n.t("开启本地测试模式与 Web 测试面板…", "Enable Local UI Test Mode & Web Panel…")
                ) {
                    appState.toggleTestMode(openBrowser: true)
                }
                .keyboardShortcut("t", modifiers: [.command, .option])

                if appState.isTestModeActive {
                    Button(l10n.t("打开本地 Web 测试面板 (127.0.0.1)", "Open Local Web Test Panel (127.0.0.1)")) {
                        appState.openTestPanelInBrowser()
                    }
                }
            }
        }
    }
}

public struct MORootView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    @State private var hoveredSection: MOSection? = nil
    @State private var sidebarToggleHovered: Bool = false

    private let sidebarWidth: CGFloat = 244

    private var appVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.2.1"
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
                    .offset(x: state.isSidebarVisible ? 0 : -sidebarWidth)
                    .frame(width: state.isSidebarVisible ? sidebarWidth : 0, alignment: .leading)
                    .clipped()
                    .allowsHitTesting(state.isSidebarVisible)
                    .animation(.snappy(duration: 0.24, extraBounce: 0.0), value: state.isSidebarVisible)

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

            // Bottom-Left Two-Tier Update Indicator + Powered by EZmodel Credit
            HStack(alignment: .bottom, spacing: 6) {
                BottomLeftUpdatePill(
                    appVersion: appVersionString,
                    tier: state.updater.reminderTier,
                    latestVersion: state.updater.availableRelease?.version,
                    versionsBehind: state.updater.versionsBehindCount
                ) {
                    state.updater.openUpdateSheetForAvailableOrCheck()
                }

                Spacer(minLength: 4)

                EZmodelPoweredByFooter()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottomLeading) {
            if state.hasCompletedIntroVideo,
               state.updater.reminderTier == .tier2Bubble,
               let release = state.updater.availableRelease {
                Tier2UpdateCalloutBubble(
                    currentVersion: appVersionString,
                    latestVersion: release.version,
                    versionsBehind: state.updater.versionsBehindCount,
                    onUpdateNow: {
                        state.updater.openUpdateSheetForAvailableOrCheck()
                    },
                    onDismiss: {
                        withAnimation(.snappy(duration: 0.22)) {
                            state.updater.dismissTier2Bubble()
                        }
                    }
                )
                .padding(.leading, 12)
                .padding(.bottom, 42)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .bottom)
                            .combined(with: .opacity)
                            .combined(with: .scale(scale: 0.96, anchor: .bottomLeading)),
                        removal: .opacity.combined(with: .scale(scale: 0.96, anchor: .bottomLeading))
                    )
                )
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.84), value: state.updater.reminderTier)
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
                    state.isSidebarVisible.toggle()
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
            .help(state.isSidebarVisible ? l10n.t("隐藏侧边栏 (⌥⌘S)", "Hide Sidebar (⌥⌘S)") : l10n.t("展开侧边栏 (⌥⌘S)", "Show Sidebar (⌥⌘S)"))
            .padding(.leading, state.isSidebarVisible ? 16 : 82)

            // Full-width native macOS window drag region across empty top bar space
            WindowDragRegion()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Active Local UI Test Mode Badge (only visible when user explicitly enabled --test-mode or ⌥⌘T)
            if state.isTestModeActive {
                HStack(spacing: 6) {
                    Button {
                        state.openTestPanelInBrowser()
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(MOTheme.gold)
                                .frame(width: 6, height: 6)
                            Text("TEST :\(String(state.testServerPort))")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(MOTheme.gold)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(MOTheme.gold.opacity(0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(MOTheme.gold.opacity(0.45), lineWidth: 0.9))
                    }
                    .buttonStyle(.plain)
                    .help(l10n.t("打开本地 Web 测试面板 (http://127.0.0.1:\(state.testServerPort))", "Open Local Web Test Panel"))

                    Button {
                        state.stopTestMode()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(l10n.t("退出测试模式并还原真实状态", "Exit Test Mode & Reset Mocks"))
                }
            }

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
        if updater.isTerminatingForUpdate { return false }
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

/// Tier 1 & Tier 2 bottom-left version indicator with exquisite Liquid Shimmer highlight and gentle breathing pulse.
private struct BottomLeftUpdatePill: View {
    let appVersion: String
    let tier: UpdateReminderTier
    let latestVersion: String?
    let versionsBehind: Int
    let onTap: () -> Void

    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    @State private var isHovered: Bool = false
    @State private var breathe: Bool = false
    @State private var shimmerOffset: CGFloat = -1.2

    private var isHighlighted: Bool {
        tier != .none
    }

    private var isTier2: Bool {
        tier == .tier2Bubble
    }

    private var pillGradient: LinearGradient {
        if isTier2 {
            return LinearGradient(
                colors: scheme == .dark
                    ? [MOTheme.gold.opacity(0.32), MOTheme.emerald.opacity(0.28)]
                    : [MOTheme.gold.opacity(0.22), MOTheme.emerald.opacity(0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: scheme == .dark
                ? [MOTheme.emerald.opacity(0.30), MOTheme.sky.opacity(0.28)]
                : [MOTheme.emerald.opacity(0.18), MOTheme.sky.opacity(0.16)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var borderGradient: LinearGradient {
        if isTier2 {
            return LinearGradient(
                colors: [MOTheme.gold.opacity(isHovered ? 0.92 : 0.72), MOTheme.emerald.opacity(isHovered ? 0.85 : 0.55)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [MOTheme.emerald.opacity(isHovered ? 0.92 : 0.68), MOTheme.sky.opacity(isHovered ? 0.92 : 0.62)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var accentTint: Color {
        if isTier2 {
            return scheme == .dark ? Color(red: 1.0, green: 0.84, blue: 0.36) : Color(red: 0.72, green: 0.44, blue: 0.02)
        }
        return scheme == .dark ? Color(red: 0.34, green: 0.94, blue: 0.76) : Color(red: 0.04, green: 0.50, blue: 0.42)
    }

    var body: some View {
        Button(action: onTap) {
            if isHighlighted, let latest = latestVersion {
                HStack(spacing: 4.5) {
                    ZStack {
                        Circle()
                            .fill((isTier2 ? MOTheme.gold : MOTheme.emerald).opacity(breathe ? 0.38 : 0.12))
                            .frame(width: 9.5, height: 9.5)
                            .scaleEffect(breathe ? 1.28 : 0.85)
                        Circle()
                            .fill(isTier2 ? MOTheme.gold : MOTheme.emerald)
                            .frame(width: 5.5, height: 5.5)
                    }

                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(isTier2 ? MOTheme.gold : MOTheme.emerald)

                    Text("v\(latest)")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentTint)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(pillGradient)
                        .overlay(
                            // Single-shot restrained 45-degree specular glass shimmer on reveal
                            GeometryReader { geo in
                                LinearGradient(
                                    colors: [.clear, Color.white.opacity(scheme == .dark ? 0.34 : 0.65), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: geo.size.width * 0.55)
                                .rotationEffect(.degrees(22))
                                .offset(x: shimmerOffset * geo.size.width)
                            }
                            .clipShape(Capsule())
                        )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(borderGradient, lineWidth: isHovered ? 1.25 : 1.0)
                )
                .shadow(
                    color: (isTier2 ? MOTheme.gold : MOTheme.emerald).opacity(isHovered ? 0.34 : 0.20),
                    radius: isHovered ? 9 : 6,
                    x: 0,
                    y: 2
                )
                .scaleEffect(isHovered ? 1.035 : 1.0)
                .fixedSize()
                .contentShape(Capsule())
            } else {
                HStack(spacing: 4) {
                    Text("MO v\(appVersion)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(isHovered ? MOTheme.sky : Color.secondary.opacity(0.68))
                }
                .padding(.vertical, 3)
                .fixedSize()
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: tier)
        .onHover { hovering in
            if hovering != isHovered {
                isHovered = hovering
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        .onDisappear {
            if isHovered {
                isHovered = false
                NSCursor.pop()
            }
        }
        .onAppear {
            if isHighlighted { triggerEntranceShimmerAndBreathe() }
        }
        .onChange(of: tier) { _, newTier in
            if newTier != .none {
                triggerEntranceShimmerAndBreathe()
            } else {
                breathe = false
            }
        }
        .help(helpTooltip)
    }

    private var helpTooltip: String {
        if let latest = latestVersion, isHighlighted {
            return l10n.t(
                "发现新版本 v\(latest)（已落后 \(versionsBehind) 个版本，当前 v\(appVersion)）· 点击一键无感热更新",
                "New version v\(latest) available (\(versionsBehind) release(s) ahead of v\(appVersion)) · Click to update"
            )
        }
        return l10n.t("当前版本 v\(appVersion) · 点击检查在线更新 (GitHub Releases)", "Current v\(appVersion) · Click to check for updates (GitHub Releases)")
    }

    private func triggerEntranceShimmerAndBreathe() {
        shimmerOffset = -1.2
        withAnimation(.easeInOut(duration: 0.95).delay(0.18)) {
            shimmerOffset = 1.6
        }
        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
            breathe = true
        }
    }
}

/// Tier 2 restrained non-modal Liquid Glass callout bubble anchored directly above the bottom-left pill.
/// Only appears when >= 2 published releases behind; never steals focus or obscures the main workspace.
private struct Tier2UpdateCalloutBubble: View {
    let currentVersion: String
    let latestVersion: String
    let versionsBehind: Int
    let onUpdateNow: () -> Void
    let onDismiss: () -> Void

    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center, spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(MOTheme.gold.opacity(scheme == .dark ? 0.24 : 0.18))
                            .frame(width: 22, height: 22)
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(MOTheme.gold)
                    }

                    Text(l10n.t("已有 \(versionsBehind) 个新版本可用", "\(versionsBehind) Updates Available"))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .background(Color.primary.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(l10n.t("稍后提醒", "Remind me later"))
                }

                Text(l10n.t(
                    "当前 v\(currentVersion) → 最新 v\(latestVersion)，升级即可体验最新功能与安全修复。",
                    "v\(currentVersion) → v\(latestVersion). Update now for the latest features and fixes."
                ))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button(action: onUpdateNow) {
                        Label(l10n.t("立即查看更新", "View Update"), systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(MOTheme.accentGradient, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onDismiss) {
                        Text(l10n.t("稍后提醒", "Later"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)
                }
                .padding(.top, 1)
            }
            .padding(12)
            .frame(width: 220, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [Color(red: 0.145, green: 0.185, blue: 0.258).opacity(0.97), Color(red: 0.105, green: 0.135, blue: 0.195).opacity(0.96)]
                                : [Color.white.opacity(0.96), Color(red: 0.962, green: 0.980, blue: 0.996).opacity(0.95)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                MOTheme.gold.opacity(scheme == .dark ? 0.52 : 0.45),
                                MOTheme.emerald.opacity(scheme == .dark ? 0.42 : 0.34),
                                Color.white.opacity(scheme == .dark ? 0.14 : 0.80)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.05
                    )
            )
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.42 : 0.14), radius: 16, x: 0, y: 6)

            // Precision anchored downward pointer aiming at the bottom-left update pill
            CalloutTailShape()
                .fill(scheme == .dark ? Color(red: 0.112, green: 0.145, blue: 0.208).opacity(0.96) : Color(red: 0.968, green: 0.984, blue: 0.996).opacity(0.95))
                .frame(width: 14, height: 7)
                .overlay(
                    CalloutTailStrokeShape()
                        .stroke(MOTheme.emerald.opacity(scheme == .dark ? 0.42 : 0.34), lineWidth: 1)
                )
                .padding(.leading, 26)
                .offset(y: -1)
        }
    }
}

private struct CalloutTailShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

private struct CalloutTailStrokeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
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
