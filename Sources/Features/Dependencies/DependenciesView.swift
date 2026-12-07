import SwiftUI
import AppKit

/// Dedicated Sidebar Dependency & Plugin Lifecycle Manager.
/// Shows completeness score, explains bundled vs Homebrew-managed architecture,
/// and supports live-streamed Install, Batch Auto-Fill, Check Updates, Upgrade Single,
/// Upgrade All, Safe Uninstall (with confirmation), and instant Cancel.
public struct DependenciesView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n

    @State private var confirmUninstallDep: ManagedDependency? = nil
    @State private var copiedBrewCmdToast: Bool = false
    @State private var showBuiltinsExpanded: Bool = true

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                completenessHeroCard

                if let banner = state.dependencyStatusBanner {
                    HStack(spacing: 8) {
                        Image(systemName: banner.hasPrefix("⚠") ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(banner.hasPrefix("⚠") ? MOTheme.amber : MOTheme.emerald)
                        Text(banner)
                            .font(.callout)
                        Spacer()
                        Button {
                            state.dependencyStatusBanner = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        (banner.hasPrefix("⚠") ? MOTheme.amber : MOTheme.emerald).opacity(0.11),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder((banner.hasPrefix("⚠") ? MOTheme.amber : MOTheme.emerald).opacity(0.28), lineWidth: 1)
                    )
                }

                // Live Streaming Console Panel when running or logs present
                if state.isDependencyBusy || !state.dependencyInstallLogs.isEmpty {
                    liveConsoleCard
                }

                // Managed External Dependencies & Plugins List
                if let snap = state.dependencySnapshot {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(l10n.t("外部依赖与 Homebrew 插件管理", "Managed External Dependencies & Homebrew Plugins"))
                                .font(.headline)
                            Spacer()
                            if let checkedAt = snap.checkedUpdatesAt {
                                Text(l10n.t(
                                    "上次检查更新：\(checkedAt.formatted(date: .omitted, time: .shortened))",
                                    "Checked updates: \(checkedAt.formatted(date: .omitted, time: .shortened))"
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }

                        ForEach(snap.dependencies) { dep in
                            dependencyRowCard(dep, snapshot: snap)
                        }
                    }

                    // Transparent Inventory: macOS Built-in Tools & Auto-Detected Dev Tools
                    nativeToolsReferenceCard(snap)
                } else {
                    GlassCard(padding: 30) {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(l10n.t("正在检测本机依赖完整度与版本信息…", "Inspecting dependency completeness & versions…"))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .onAppear {
            if state.dependencySnapshot == nil {
                Task { await state.refreshReadiness(checkUpdates: false) }
            }
        }
        .alert(
            l10n.t("确认通过 Homebrew 卸载此插件？", "Uninstall Plugin via Homebrew?"),
            isPresented: Binding(
                get: { confirmUninstallDep != nil },
                set: { if !$0 { confirmUninstallDep = nil } }
            )
        ) {
            Button(l10n.t("取消", "Cancel"), role: .cancel) {
                confirmUninstallDep = nil
            }
            Button(l10n.t("确认卸载", "Uninstall"), role: .destructive) {
                if let dep = confirmUninstallDep, let formula = dep.brewFormula {
                    confirmUninstallDep = nil
                    Task { await state.uninstallBrewFormula(formula) }
                }
            }
        } message: {
            if let dep = confirmUninstallDep {
                Text(l10n.t(
                    "将运行 `brew uninstall \(dep.brewFormula ?? "")` 卸载「\(dep.nameZH)」。卸载后 MO 仍可正常降级运行，你随时可在此页面一键重新装回。",
                    "This runs `brew uninstall \(dep.brewFormula ?? "")` for \(dep.nameEN). MO will gracefully fall back and you can reinstall anytime with 1 click."
                ))
            }
        }
    }

    // MARK: - Completeness Hero & Bulk Actions

    private var completenessHeroCard: some View {
        let snap = state.dependencySnapshot
        let pct = snap?.completenessPercent ?? 0
        let missingBrew = snap?.missingRecommendedFormulas ?? []
        let outdatedCount = snap?.outdatedBrewFormulas.count ?? 0
        let managedCount = snap?.homebrewManagedFormulas.count ?? 0
        let hasBrew = snap?.homebrewPath != nil

        return GlassCard(padding: 20, cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 16) {
                    // Completeness Ring
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.08), lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: CGFloat(pct) / 100.0)
                            .stroke(
                                pct == 100 ? MOTheme.emerald : MOTheme.gold,
                                style: StrokeStyle(lineWidth: 6, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.4), value: pct)
                        Text("\(pct)%")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .frame(width: 60, height: 60)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(l10n.t("依赖完整度与插件管理中心", "Dependency Completeness & Plugin Manager"))
                                .font(.title3.weight(.semibold))
                            if let snap {
                                Text(snap.missingCoreCount == 0
                                     ? l10n.t("核心完整 (\(snap.coreReadyCount)/\(snap.coreTotalCount))", "Complete (\(snap.coreReadyCount)/\(snap.coreTotalCount))")
                                     : l10n.t("缺失 \(snap.missingCoreCount) 项核心环境", "\(snap.missingCoreCount) Core Item(s) Missing"))
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3)
                                    .background((snap.missingCoreCount == 0 ? MOTheme.emerald : MOTheme.amber).opacity(0.15), in: Capsule())
                                    .foregroundStyle(snap.missingCoreCount == 0 ? MOTheme.emerald : MOTheme.amber)
                            }
                        }

                        Text(l10n.t(
                            "MO 约 90% 的体检探针直接调用 macOS 原生系统工具（开箱即用）；硬件底层 SMART（smartmontools）与离线 AI（Ollama）未静态打包进 App，而是通过 Homebrew 动态安装、更新与卸载，确保安装包轻巧并可持续获取最新适配。",
                            "~90% of MO's probes use built-in macOS tools out of the box. Hardware SMART (smartmontools) and offline AI (Ollama) are dynamically managed via Homebrew rather than statically bundled, keeping MO lean and always updatable."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                // Bulk Action Bar: Check Updates · Auto-Fill Missing · Upgrade All
                HStack(spacing: 10) {
                    Button {
                        Task { await state.refreshReadiness(checkUpdates: true) }
                    } label: {
                        if state.isCheckingDependencyUpdates {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(l10n.t("正在检查完整度与版本更新…", "Checking completeness & updates…"))
                            }
                        } else {
                            Label(l10n.t("检查完整度与更新", "Check Completeness & Updates"), systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(state.isCheckingDependencies || state.isDependencyBusy)

                    if !missingBrew.isEmpty && hasBrew {
                        Button {
                            Task { await state.installAllMissingRecommendedDependencies() }
                        } label: {
                            Label(l10n.t("一键补全全部缺失插件 (\(missingBrew.count))", "Install All Missing (\(missingBrew.count))"), systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.emerald)
                        .disabled(state.isDependencyBusy)
                    } else if !hasBrew {
                        Button {
                            DependencyInspector.openOfficialHomebrewInstallerInTerminal()
                        } label: {
                            Label(l10n.t("引导安装 Homebrew 前置环境", "Install Homebrew Prerequisite"), systemImage: "terminal.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.sky)
                    }

                    if hasBrew && managedCount > 0 {
                        Button {
                            Task { await state.upgradeAllBrewDependencies() }
                        } label: {
                            Label(
                                outdatedCount > 0
                                    ? l10n.t("全部更新 (\(outdatedCount) 项有新版)", "Upgrade All (\(outdatedCount) outdated)")
                                    : l10n.t("全部更新 Homebrew 插件", "Upgrade All Managed Plugins"),
                                systemImage: "arrow.up.circle.fill"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(outdatedCount > 0 ? MOTheme.sky : MOTheme.emerald.opacity(0.85))
                        .disabled(state.isDependencyBusy)
                    }

                    Spacer()
                }
            }
        }
    }

    // MARK: - Live Streaming Terminal Output Card

    private var liveConsoleCard: some View {
        GlassCard(padding: 16, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if let label = state.activeDependencyOpLabel {
                        ProgressView().controlSize(.small)
                        Text(label)
                            .font(.subheadline.weight(.semibold))
                    } else {
                        Image(systemName: "terminal")
                            .foregroundStyle(MOTheme.emerald)
                        Text(l10n.t("最近一次插件操作终端输出", "Latest Plugin Operation Output"))
                            .font(.subheadline.weight(.semibold))
                    }
                    Spacer()
                    if state.isDependencyBusy {
                        Button(role: .destructive) {
                            state.cancelDependencyOperation()
                        } label: {
                            Label(l10n.t("立即中止", "Interrupt"), systemImage: "stop.circle.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.coral)
                        .controlSize(.small)
                    } else {
                        Button(l10n.t("收起日志", "Clear Log")) {
                            state.dependencyInstallLogs = []
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(state.dependencyInstallLogs.enumerated()), id: \.offset) { idx, line in
                                Text(line)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(line.hasPrefix("$ ") ? MOTheme.emerald : .white.opacity(0.9))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(idx)
                            }
                        }
                        .padding(10)
                    }
                    .frame(height: 150)
                    .background(Color(red: 0.06, green: 0.08, blue: 0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onChange(of: state.dependencyInstallLogs.count) { _, newCount in
                        if newCount > 0 {
                            proxy.scrollTo(newCount - 1, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Single Managed Dependency Card

    private func dependencyRowCard(_ dep: ManagedDependency, snapshot: DependencyAuditSnapshot) -> some View {
        let isBusyThis = state.activeDependencyTargetID == dep.brewFormula || state.activeDependencyTargetID == "__all__"

        return GlassCard(padding: 18, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: iconForDependency(dep))
                        .font(.title3)
                        .foregroundStyle(dep.isInstalled ? MOTheme.emerald : (dep.kind == .optional ? .secondary : MOTheme.amber))
                        .frame(width: 26)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(l10n.isChinese ? dep.nameZH : dep.nameEN)
                                .font(.headline)

                            Text(dep.kind.label(l10n.isChinese))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(kindBadgeColor(dep.kind).opacity(0.14), in: Capsule())
                                .foregroundStyle(kindBadgeColor(dep.kind))

                            statusBadge(for: dep)
                        }

                        if let path = dep.binaryPath, dep.isInstalled {
                            Text(path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Spacer()

                    // Per-Dependency Action Controls (Install / Upgrade Single / Uninstall / Guide)
                    actionControls(for: dep, snapshot: snapshot, isBusyThis: isBusyThis)
                }

                Text(l10n.isChinese ? dep.roleZH : dep.roleEN)
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)

                if !dep.isInstalled {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(l10n.isChinese ? dep.fallbackZH : dep.fallbackEN)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if case .externalStandalone = dep.source, dep.brewFormula != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield")
                            .font(.caption)
                            .foregroundStyle(MOTheme.sky)
                        Text(l10n.t(
                            "检测到该工具通过官方独立安装包（非 Homebrew）安装，MO 已直接复用，不会干扰其原有更新通道。",
                            "Detected standalone installation outside Homebrew — MO reuses it directly without conflicting with its native updater."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                if dep.id == "homebrew" && !dep.isInstalled {
                    HStack(spacing: 8) {
                        if !snapshot.xcodeCLTInstalled {
                            Button {
                                DependencyInspector.triggerXcodeCLTInstall()
                            } label: {
                                Label(l10n.t("先安装 Xcode Command Line Tools", "Install Xcode Command Line Tools"), systemImage: "hammer")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        Button {
                            DependencyInspector.copyHomebrewInstallCommand()
                            copiedBrewCmdToast = true
                        } label: {
                            Label(
                                copiedBrewCmdToast ? l10n.t("✓ 已复制官方安装命令", "✓ Command Copied") : l10n.t("复制官方安装命令", "Copy Official Command"),
                                systemImage: "doc.on.doc"
                            )
                            .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func actionControls(for dep: ManagedDependency, snapshot: DependencyAuditSnapshot, isBusyThis: Bool) -> some View {
        HStack(spacing: 8) {
            if dep.id == "homebrew" {
                if !dep.isInstalled {
                    Button {
                        DependencyInspector.openOfficialHomebrewInstallerInTerminal()
                    } label: {
                        Label(l10n.t("在终端安装", "Install in Terminal"), systemImage: "terminal")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.sky)
                } else {
                    Button {
                        Task { await state.refreshReadiness(checkUpdates: true) }
                    } label: {
                        Label(l10n.t("检查更新", "Check Updates"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(state.isDependencyBusy || state.isCheckingDependencies)
                }
            } else if let formula = dep.brewFormula {
                if !dep.isInstalled {
                    if snapshot.homebrewPath != nil {
                        Button {
                            Task { await state.installBrewFormula(formula) }
                        } label: {
                            if isBusyThis {
                                ProgressView().controlSize(.small)
                            } else {
                                Label(l10n.t("一键安装", "Install"), systemImage: "arrow.down.circle.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(dep.kind == .recommended ? MOTheme.emerald : MOTheme.sky)
                        .disabled(state.isDependencyBusy)
                    } else {
                        Text(l10n.t("需先安装 Homebrew", "Needs Homebrew"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if dep.source.isHomebrewManaged {
                    // Single-Plugin Update (单独更新)
                    Button {
                        Task { await state.upgradeBrewFormula(formula) }
                    } label: {
                        if isBusyThis {
                            ProgressView().controlSize(.small)
                        } else {
                            Label(
                                dep.hasUpdateAvailable
                                    ? l10n.t("单独更新 → \(dep.availableUpdateVersion ?? "")", "Upgrade → \(dep.availableUpdateVersion ?? "")")
                                    : l10n.t("单独更新", "Upgrade"),
                                systemImage: "arrow.up.circle"
                            )
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(dep.hasUpdateAvailable ? MOTheme.sky : nil)
                    .disabled(state.isDependencyBusy)

                    // Safe Uninstall (卸载)
                    Button(role: .destructive) {
                        confirmUninstallDep = dep
                    } label: {
                        Label(l10n.t("卸载", "Uninstall"), systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .tint(MOTheme.coral)
                    .disabled(state.isDependencyBusy)
                } else if let path = dep.binaryPath {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    } label: {
                        Label(l10n.t("定位程序", "Reveal"), systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func statusBadge(for dep: ManagedDependency) -> some View {
        let (text, color): (String, Color) = {
            if dep.hasUpdateAvailable, let latest = dep.availableUpdateVersion {
                let cur = dep.source.versionText ?? ""
                return (l10n.t("可更新 \(cur) → \(latest)", "Update \(cur) → \(latest)"), MOTheme.sky)
            }
            switch dep.source {
            case .homebrewManaged(let v):
                return (v.isEmpty ? l10n.t("已就绪 (Homebrew)", "Ready (Homebrew)") : "v\(v) · Homebrew", MOTheme.emerald)
            case .externalStandalone(let v):
                return (v.isEmpty ? l10n.t("已就绪 (独立版)", "Ready (Standalone)") : l10n.t("v\(v) · 独立版", "v\(v) · Standalone"), MOTheme.emerald)
            case .missing:
                return (l10n.t("未安装", "Not Installed"), dep.kind == .optional ? .secondary : MOTheme.amber)
            }
        }()

        return Text(text)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }

    // MARK: - Built-In macOS Tools & Auto-Detected Dev Tools Reference

    private func nativeToolsReferenceCard(_ snap: DependencyAuditSnapshot) -> some View {
        GlassCard(padding: 18, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showBuiltinsExpanded.toggle()
                    }
                } label: {
                    HStack {
                        Label(l10n.t("macOS 原生内置探针与自动发现工具（免安装）", "Built-In macOS System Probes & Auto-Detected Tools"), systemImage: "checkmark.shield.fill")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(l10n.t("\(snap.builtinTools.filter(\.isAvailable).count)/\(snap.builtinTools.count) 系统原生就绪", "\(snap.builtinTools.filter(\.isAvailable).count)/\(snap.builtinTools.count) Built-in Ready"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MOTheme.emerald)
                        Image(systemName: showBuiltinsExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                if showBuiltinsExpanded {
                    Divider()

                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        ForEach(Array(stride(from: 0, to: snap.builtinTools.count, by: 2)), id: \.self) { i in
                            GridRow {
                                nativeToolTile(snap.builtinTools[i])
                                if i + 1 < snap.builtinTools.count {
                                    nativeToolTile(snap.builtinTools[i + 1])
                                } else {
                                    Color.clear
                                }
                            }
                        }
                    }

                    Divider()

                    Text(l10n.t("按需自动发现的开发者缓存工具（仅当本机已安装时用于安全清理对应缓存，普通用户完全无需安装）：", "Auto-detected developer cache CLIs (only used if already installed on your Mac — never required):"))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        ForEach(snap.devCacheTools) { tool in
                            nativeToolTile(tool)
                        }
                    }
                }
            }
        }
    }

    private func nativeToolTile(_ tool: NativeSystemTool) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tool.isAvailable ? MOTheme.emerald : Color.secondary.opacity(0.35))
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                Text(tool.name)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                Text(l10n.isChinese ? tool.roleZH : tool.roleEN)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func iconForDependency(_ dep: ManagedDependency) -> String {
        switch dep.id {
        case "homebrew":      return "shippingbox.fill"
        case "smartmontools": return "internaldrive.fill"
        case "ollama":        return "cpu.fill"
        default:              return "puzzlepiece.extension.fill"
        }
    }

    private func kindBadgeColor(_ kind: DependencyKind) -> Color {
        switch kind {
        case .prerequisite: return MOTheme.sky
        case .recommended:  return MOTheme.emerald
        case .optional:     return .secondary
        }
    }
}
