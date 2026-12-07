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
    }
}

public struct MORootView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    @State private var isSidebarVisible: Bool = true
    @State private var hoveredSection: MOSection? = nil
    @State private var sidebarToggleHovered: Bool = false

    private let sidebarWidth: CGFloat = 244

    private var appVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    public var body: some View {
        @Bindable var bindState = state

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

            // Subtle Bottom-Left App Version Stamp + Powered by EZmodel Credit
            HStack(alignment: .bottom, spacing: 6) {
                Text("MO v\(appVersionString)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .fixedSize()

                Spacer(minLength: 6)

                EZmodelPoweredByFooter(isChinese: l10n.isChinese)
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
                return (l10n.s(.navDependencies), "shippingbox.fill", "\(snap.coreReadyCount)/\(snap.coreTotalCount)", MOTheme.emerald)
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

/// Official EZmodel 2.0 Horizontal Lockup credit ("Powered by [EZmodel]").
/// Follows EZmodel VI Spec: exact #15295B Cobalt Navy (light) / crisp white (dark),
/// #2E6BFF Electric Arc interactive hover focus, zero enclosing box/shadow, clickable -> https://ezmodel.cloud.
private struct EZmodelPoweredByFooter: View {
    let isChinese: Bool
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
            .help(isChinese ? "访问 EZmodel 官网 (https://ezmodel.cloud)" : "Visit EZmodel Official Website (https://ezmodel.cloud)")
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
