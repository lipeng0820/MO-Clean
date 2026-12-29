import SwiftUI
import AppKit

// MARK: - High-Performance Native macOS Icon Cache

@MainActor
private final class FileIconCache {
    static let shared = FileIconCache()
    private var cache: [String: NSImage] = [:]

    func icon(for path: String, isDirectory: Bool) -> NSImage {
        let key: String
        if isDirectory && !path.hasSuffix(".app") && !path.hasSuffix(".bundle") && !path.hasSuffix(".photoslibrary") {
            let ext = (path as NSString).pathExtension.lowercased()
            key = ext.isEmpty ? "__folder__" : "__dir_\(ext)"
        } else {
            let ext = (path as NSString).pathExtension.lowercased()
            if ext == "app" || ext.isEmpty {
                key = path
            } else {
                key = "__ext_\(ext)"
            }
        }
        if let cached = cache[key] { return cached }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 24, height: 24)
        if cache.count > 400 { cache.removeAll(keepingCapacity: true) }
        cache[key] = img
        return img
    }
}

private enum SpaceVisualMode: String, CaseIterable, Identifiable {
    case sunburst
    case treemap
    var id: String { rawValue }
}

private enum FileSortOrder: String, CaseIterable, Identifiable {
    case sizeDesc
    case lastUsedAsc
    case useCountAsc
    case nameAsc
    case dateDesc
    var id: String { rawValue }
}

private enum AppUsageFilter: String, CaseIterable, Identifiable {
    case all
    case idle90Days
    case neverOpened
    var id: String { rawValue }
}

// MARK: - Main File Cleaner & Space Lens View

public struct FileCleanerView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n

    @State private var visualMode: SpaceVisualMode = .sunburst
    @State private var sortOrder: FileSortOrder = .sizeDesc
    @State private var appFilter: AppUsageFilter = .all
    @State private var searchQuery: String = ""
    @State private var hoveredNodeID: String? = nil
    @State private var showConfirmTrashAlert: Bool = false
    @State private var showSelectedSheet: Bool = false
    @State private var showTrashRestoreSheet: Bool = false

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            topScopeHeader
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 10)

            if state.isScanningDisk {
                scanningStage
            } else if let current = state.currentDiskNode {
                breadcrumbBar(current: current)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)

                GeometryReader { geo in
                    let spacing: CGFloat = 14
                    let innerW = max(640, geo.size.width - 40)
                    let leftW = max(310, min(430, floor(innerW * 0.41)))
                    let rightW = max(320, innerW - leftW - spacing)

                    HStack(alignment: .top, spacing: spacing) {
                        visualizationPane(current: current)
                            .frame(width: leftW, height: geo.size.height)
                            .clipped()

                        fileListPane(current: current)
                            .frame(width: rightW, height: geo.size.height)
                            .clipped()
                    }
                    .padding(.horizontal, 20)
                }
            } else {
                emptyWelcomeStage
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if state.diskRootNode != nil || state.activeTrashedRecordsCount > 0 {
                bottomActionDock
            }
        }
        .alert(
            l10n.t("确认移入系统回收站？", "Move Selected Items to Trash?"),
            isPresented: $showConfirmTrashAlert
        ) {
            Button(l10n.t("取消", "Cancel"), role: .cancel) {}
            Button(l10n.t("移入回收站", "Move to Trash"), role: .destructive) {
                Task {
                    await state.moveSelectedFilesToTrash()
                }
            }
        } message: {
            let count = state.effectiveSelectedDiskNodes.count
            let bytes = formatBytes(state.selectedDiskBytes)
            Text(l10n.t(
                "即将把 \(count) 个项目（共 \(bytes)）移入 macOS 系统回收站。如遇 App Store / 系统安装的应用程序，macOS 可能会弹出 Touch ID 或管理员密码确认。文件不会被永久粉碎，随时可一键还原至原路径。",
                "\(count) item(s) (\(bytes)) will be moved to macOS Trash. For App Store or admin-installed apps, macOS may prompt for Touch ID or password. Files can be restored anytime."
            ))
        }
        .sheet(isPresented: $showSelectedSheet) {
            SelectedFilesReviewSheet()
                .environment(state)
                .environment(l10n)
        }
        .sheet(isPresented: $showTrashRestoreSheet) {
            TrashedRestoreSheet()
                .environment(state)
                .environment(l10n)
        }
        .sheet(item: Binding(
            get: { state.activeUninstallPlan },
            set: { state.activeUninstallPlan = $0 }
        )) { plan in
            AppUninstallReviewSheet(plan: plan)
                .environment(state)
                .environment(l10n)
        }
        .sheet(item: Binding(
            get: { state.trashFailureBatch },
            set: { state.trashFailureBatch = $0 }
        )) { batch in
            TrashFailuresSheet(batch: batch)
                .environment(state)
                .environment(l10n)
        }
        .onChange(of: state.currentDiskPath) { _, _ in
            appFilter = .all
        }
        .onAppear {
            state.pruneEmptiedTrashRecords()
            state.refreshDetectedEcosystems()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.pruneEmptiedTrashRecords()
            state.refreshDetectedEcosystems()
        }
    }

    // MARK: - Top Scope Selector & Actions

    private var topScopeHeader: some View {
        GlassCard(padding: 14, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Image(systemName: "chart.pie.fill")
                                .foregroundStyle(MOTheme.emerald)
                            Text(l10n.t("空间洞察与可视化文件清理", "Space Lens & Visual File Cleaner"))
                                .font(.headline)
                        }
                        Text(l10n.t(
                            "逐层可视化查看磁盘与目录真实占用 · 支持批量勾选移入系统回收站并随时还原至原路径",
                            "Explore real APFS disk usage layer by layer · Batch-select into macOS Trash with one-click restore"
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    let hasDetectedEcosystem = state.detectedEcosystems.contains(where: \.isDetected)
                    Menu {
                        ForEach(state.detectedEcosystems.isEmpty ? AppEcosystemRegistry.detectInstalledEcosystems() : state.detectedEcosystems) { eco in
                            Button {
                                Task {
                                    await state.prepareEcosystemUninstallPlan(for: eco.id)
                                }
                            } label: {
                                Label(
                                    "\(l10n.isChinese ? eco.titleZH : eco.titleEN) — \(l10n.isChinese ? eco.summaryZH : eco.summaryEN)",
                                    systemImage: eco.isDetected ? "shield.lefthalf.filled.badge.checkmark" : "checkmark.circle"
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if state.isPreparingUninstallPlan {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "shield.lefthalf.filled")
                                    .foregroundStyle(hasDetectedEcosystem ? MOTheme.amber : MOTheme.sky)
                            }
                            Text(l10n.t("专项深度卸载", "Suite Removal"))
                            if hasDetectedEcosystem {
                                Circle()
                                    .fill(MOTheme.amber)
                                    .frame(width: 6, height: 6)
                            }
                        }
                    }
                    .menuStyle(.borderedButton)
                    .fixedSize()
                    .disabled(state.isPreparingUninstallPlan || state.isMovingToTrash)
                    .help(l10n.t("针对含独立 CLI / 虚拟机 / 伴生组件的全家桶软件执行彻底只读审查与卸载（如 Claude Desktop + Claude Code）", "Deeply scan and remove multi-component ecosystems with standalone CLI & local VMs (e.g. Claude Desktop + Claude Code)"))

                    Button {
                        showTrashRestoreSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.uturn.backward.circle.fill")
                            Text(l10n.t("回收站还原", "Trash & Restore"))
                            if state.activeTrashedRecordsCount > 0 {
                                Text("\(state.activeTrashedRecordsCount)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(MOTheme.amber.opacity(0.22), in: Capsule())
                                    .foregroundStyle(MOTheme.amber)
                            }
                        }
                    }
                    .buttonStyle(.bordered)

                    if state.isScanningDisk {
                        Button {
                            state.togglePauseDiskScan()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: state.isDiskScanPaused ? "play.circle.fill" : "pause.circle.fill")
                                Text(state.isDiskScanPaused ? l10n.t("继续扫描", "Resume") : l10n.t("暂停扫描", "Pause"))
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(state.isDiskScanPaused ? MOTheme.emerald : MOTheme.amber)

                        Button(role: .destructive) {
                            state.stopDiskScan()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "stop.circle.fill")
                                Text(l10n.t("停止扫描", "Stop Scan"))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.coral)
                    } else {
                        Button {
                            state.startDiskScan()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: state.diskRootNode == nil ? "magnifyingglass" : "arrow.clockwise")
                                Text(state.diskRootNode == nil ? l10n.t("开始扫描", "Scan Space") : l10n.t("重新扫描", "Rescan"))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.emerald)
                    }
                }

                // Preset Scope Pills + Custom Folder Picker
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(DiskScanPreset.allCases) { preset in
                            let active = state.customScanURL == nil && state.diskScanPreset == preset
                            Button {
                                state.customScanURL = nil
                                state.diskScanPreset = preset
                                state.startDiskScan()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: preset.icon)
                                        .font(.caption)
                                    Text(preset.title(l10n.isChinese))
                                        .font(.caption.weight(.medium))
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(
                                    active ? MOTheme.emerald.opacity(0.18) : Color.primary.opacity(0.05),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        active ? MOTheme.emerald.opacity(0.55) : Color.primary.opacity(0.08),
                                        lineWidth: 1
                                    )
                                )
                                .foregroundStyle(active ? MOTheme.emerald : .primary)
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            chooseCustomFolder()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.caption)
                                Text(state.customScanURL.map { $0.lastPathComponent } ?? l10n.t("选择任意目录…", "Choose Folder…"))
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                state.customScanURL != nil ? MOTheme.sky.opacity(0.18) : Color.primary.opacity(0.05),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    state.customScanURL != nil ? MOTheme.sky.opacity(0.55) : Color.primary.opacity(0.10),
                                    lineWidth: 1
                                )
                            )
                            .foregroundStyle(state.customScanURL != nil ? MOTheme.sky : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .scrollContentBackground(.hidden)

                if let msg = state.diskStatusMessage {
                    let isWarning = msg.hasPrefix("⚠")
                    HStack(spacing: 8) {
                        Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(isWarning ? MOTheme.amber : MOTheme.emerald)
                        Text(msg)
                            .font(.caption.weight(isWarning ? .medium : .regular))
                            .foregroundStyle(isWarning ? .primary : .secondary)
                            .lineLimit(2)
                        Spacer()
                    }
                    .padding(.horizontal, isWarning ? 10 : 0)
                    .padding(.vertical, isWarning ? 6 : 0)
                    .background(
                        isWarning
                            ? RoundedRectangle(cornerRadius: 8, style: .continuous).fill(MOTheme.amber.opacity(0.11))
                            : RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isWarning ? MOTheme.amber.opacity(0.32) : Color.clear, lineWidth: 0.8)
                    )
                }
            }
        }
    }

    // MARK: - Breadcrumb Navigation Bar

    private func breadcrumbBar(current: DiskNode) -> some View {
        let crumbs = state.diskBreadcrumbs
        return HStack(spacing: 10) {
            Button {
                state.navigateDiskUp()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                    Text(l10n.t("上一层", "Up"))
                        .font(.caption.weight(.medium))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .disabled(crumbs.count <= 1)
            .opacity(crumbs.count <= 1 ? 0.45 : 1.0)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(crumbs.enumerated()), id: \.element.id) { idx, node in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        let isLast = idx == crumbs.count - 1
                        Button {
                            state.currentDiskPath = node.id
                        } label: {
                            Text(node.name)
                                .font(.caption.weight(isLast ? .semibold : .regular))
                                .foregroundStyle(isLast ? .primary : .secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(isLast ? MOTheme.emerald.opacity(0.14) : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollContentBackground(.hidden)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text(formatBytes(current.sizeBytes))
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(MOTheme.emerald)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(l10n.t("\(current.children.count) 项（共 \(current.itemCount) 文件）", "\(current.children.count) items (\(current.itemCount) files)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Left Pane: Interactive Sunburst Donut & Treemap Space Lens

    private func visualizationPane(current: DiskNode) -> some View {
        let hoveredNode = current.children.first { $0.id == hoveredNodeID }

        return GlassCard(padding: 16, cornerRadius: 16, fillHeight: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(l10n.t("空间占比可视化", "Visual Space Map"))
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Picker("", selection: $visualMode) {
                        Text(l10n.t("环形图", "Sunburst")).tag(SpaceVisualMode.sunburst)
                        Text(l10n.t("矩形图", "Treemap")).tag(SpaceVisualMode.treemap)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 146)
                }

                if current.children.isEmpty || current.sizeBytes == 0 {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "tray")
                            .font(.system(size: 34))
                            .foregroundStyle(.secondary)
                        Text(l10n.t("此目录为空或占用为 0 B", "Folder is empty or uses 0 B"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    if visualMode == .sunburst {
                        SpaceSunburstChart(
                            parent: current,
                            hoveredNodeID: $hoveredNodeID,
                            selectedPaths: state.selectedFilePaths,
                            isChinese: l10n.isChinese,
                            onSelectNode: { node in
                                if node.isDrillable {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        state.drillIntoDiskNode(node)
                                    }
                                } else {
                                    state.toggleFileSelection(node)
                                }
                            },
                            onNavigateUp: {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    state.navigateDiskUp()
                                }
                            },
                            canGoUp: state.diskBreadcrumbs.count > 1
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 250)
                    } else {
                        SpaceTreemapView(
                            parent: current,
                            hoveredNodeID: $hoveredNodeID,
                            selectedPaths: state.selectedFilePaths,
                            onTapNode: { node in
                                if node.isDrillable {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        state.drillIntoDiskNode(node)
                                    }
                                } else {
                                    state.toggleFileSelection(node)
                                }
                            }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 250)
                    }

                    // Fixed-height Hover / Focus Readout Strip (Zero Layout Shift)
                    HStack(spacing: 8) {
                        if let h = hoveredNode {
                            Circle()
                                .fill(h.category.color)
                                .frame(width: 8, height: 8)
                            Text(h.displayTitle)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 4)
                            let pct = current.sizeBytes > 0 ? Double(h.sizeBytes) / Double(current.sizeBytes) * 100 : 0
                            Text("\(formatBytes(h.sizeBytes)) (\(String(format: "%.1f%%", pct)))")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(h.category.color)
                        } else {
                            Image(systemName: "cursorarrow.click.2")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(l10n.t("点击文件夹区块深入下一层 · 点击文件区块快捷勾选", "Click folder blocks to drill in · Click files to select"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Divider()

                    // Top Occupancy Legend inside Current Folder
                    Text(l10n.t("当前目录占用 TOP 分布", "Top Space Consumers Here"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(current.children.prefix(8)) { child in
                                let share = current.sizeBytes > 0 ? Double(child.sizeBytes) / Double(current.sizeBytes) : 0
                                let isHover = hoveredNodeID == child.id
                                HStack(spacing: 8) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(child.category.color)
                                        .frame(width: 10, height: 10)
                                    Text(child.displayTitle)
                                        .font(.caption.weight(isHover ? .semibold : .regular))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    Text(String(format: "%.1f%%", share * 100))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 40, alignment: .trailing)
                                    Text(formatBytes(child.sizeBytes))
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .frame(width: 68, alignment: .trailing)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    isHover ? child.category.color.opacity(0.14) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                )
                                .contentShape(Rectangle())
                                .onHover { hovering in
                                    hoveredNodeID = hovering ? child.id : (hoveredNodeID == child.id ? nil : hoveredNodeID)
                                }
                                .onTapGesture {
                                    if child.isDrillable {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            state.drillIntoDiskNode(child)
                                        }
                                    } else {
                                        state.toggleFileSelection(child)
                                    }
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
        }
    }

    // MARK: - Right Pane: High-Efficiency Selectable File & Folder List

    private func containsApplicationBundles(_ parent: DiskNode) -> Bool {
        parent.children.contains { $0.isApplicationBundle }
    }

    private func filteredAndSortedChildren(of parent: DiskNode) -> [DiskNode] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hasApps = containsApplicationBundles(parent)

        var base = parent.children
        if !trimmed.isEmpty {
            base = base.filter {
                $0.name.lowercased().contains(trimmed)
                || $0.displayTitle.lowercased().contains(trimmed)
                || ($0.appUsage?.bundleID?.lowercased().contains(trimmed) ?? false)
            }
        }

        if hasApps && appFilter != .all {
            base = base.filter { node in
                guard node.isApplicationBundle, let usage = node.appUsage else { return false }
                switch appFilter {
                case .all:         return true
                case .idle90Days:  return usage.isIdle(thresholdDays: 90)
                case .neverOpened: return usage.isNeverOpened
                }
            }
        }

        switch sortOrder {
        case .sizeDesc:
            return base.sorted { $0.sizeBytes > $1.sizeBytes }
        case .lastUsedAsc:
            return base.sorted { lhs, rhs in
                let lDate = lhs.appUsage?.lastUsedDate ?? .distantPast
                let rDate = rhs.appUsage?.lastUsedDate ?? .distantPast
                if lDate != rDate { return lDate < rDate }
                return lhs.sizeBytes > rhs.sizeBytes
            }
        case .useCountAsc:
            return base.sorted { lhs, rhs in
                let lCount = lhs.appUsage?.useCount ?? 0
                let rCount = rhs.appUsage?.useCount ?? 0
                if lCount != rCount { return lCount < rCount }
                return lhs.sizeBytes > rhs.sizeBytes
            }
        case .nameAsc:
            return base.sorted { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
        case .dateDesc:
            return base.sorted { ($0.modifiedAt ?? .distantPast) > ($1.modifiedAt ?? .distantPast) }
        }
    }

    private func fileListPane(current: DiskNode) -> some View {
        let hasApps = containsApplicationBundles(current)
        let visibleNodes = filteredAndSortedChildren(of: current)
        let maxChildSize = max(Int64(1), current.children.first?.sizeBytes ?? 1)

        return GlassCard(padding: 14, cornerRadius: 16, fillHeight: true) {
            VStack(spacing: 10) {
                // Search + Sort + Batch Selection Toolbar
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField(l10n.t("筛选当前目录…", "Filter current folder…"), text: $searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7))

                    Menu {
                        Button { sortOrder = .sizeDesc } label: {
                            HStack { Text(l10n.t("占用空间 ↓", "Size ↓")); if sortOrder == .sizeDesc { Image(systemName: "checkmark") } }
                        }
                        if hasApps {
                            Button { sortOrder = .lastUsedAsc } label: {
                                HStack { Text(l10n.t("最久未用 ↑", "Least Recently Used ↑")); if sortOrder == .lastUsedAsc { Image(systemName: "checkmark") } }
                            }
                            Button { sortOrder = .useCountAsc } label: {
                                HStack { Text(l10n.t("启动次数 ↑", "Fewest Launches ↑")); if sortOrder == .useCountAsc { Image(systemName: "checkmark") } }
                            }
                        }
                        Button { sortOrder = .nameAsc } label: {
                            HStack { Text(l10n.t("名称 A → Z", "Name A → Z")); if sortOrder == .nameAsc { Image(systemName: "checkmark") } }
                        }
                        Button { sortOrder = .dateDesc } label: {
                            HStack { Text(l10n.t("修改日期 ↓", "Modified ↓")); if sortOrder == .dateDesc { Image(systemName: "checkmark") } }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.caption2)
                            Text(sortLabel)
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                // Batch Selection & Application Usage Filter Strip
                HStack(spacing: 6) {
                    Button {
                        state.selectAllInCurrentFolder(visibleNodes)
                    } label: {
                        Label(l10n.t("全选", "All"), systemImage: "checkmark.circle")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        state.invertSelectionInCurrentFolder(visibleNodes)
                    } label: {
                        Label(l10n.t("反选", "Invert"), systemImage: "arrow.left.arrow.right.circle")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        state.clearFileSelection()
                    } label: {
                        Label(l10n.t("清空", "Clear"), systemImage: "xmark.circle")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.selectedFilePaths.isEmpty)

                    if hasApps {
                        Divider().frame(height: 14)

                        ForEach(AppUsageFilter.allCases) { filter in
                            let active = appFilter == filter
                            Button {
                                appFilter = filter
                            } label: {
                                Text(appFilterLabel(filter))
                                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(
                                        active ? MOTheme.sky.opacity(0.16) : Color.primary.opacity(0.045),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(active ? MOTheme.sky : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer()

                    Text(l10n.t("\(visibleNodes.count) 项", "\(visibleNodes.count)"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Divider()

                if visibleNodes.isEmpty {
                    VStack(spacing: 8) {
                        Spacer()
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text(l10n.t("当前目录没有匹配项", "No matching files in this folder"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(visibleNodes) { node in
                                fileRow(node: node, parentBytes: current.sizeBytes, maxSiblingBytes: maxChildSize)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
        }
    }

    private var sortLabel: String {
        switch sortOrder {
        case .sizeDesc:    return l10n.t("占用空间", "Size")
        case .lastUsedAsc: return l10n.t("最后使用", "Last Used")
        case .useCountAsc: return l10n.t("启动次数", "Launches")
        case .nameAsc:     return l10n.t("名称", "Name")
        case .dateDesc:    return l10n.t("修改日期", "Modified")
        }
    }

    private func appFilterLabel(_ filter: AppUsageFilter) -> String {
        switch filter {
        case .all:         return l10n.t("全部", "All")
        case .idle90Days:  return l10n.t("90天未用", "90d+ Idle")
        case .neverOpened: return l10n.t("从未打开", "Never")
        }
    }

    private func formattedAppUsageBadge(_ usage: AppUsageMetadata) -> (text: String, isIdleHighlight: Bool) {
        if usage.isNeverOpened {
            return (l10n.t("从未打开", "Never Opened"), true)
        }
        let recency: String
        let idleHighlight: Bool
        if let days = usage.daysSinceLastUse {
            if days == 0 {
                recency = l10n.t("今日", "Today")
                idleHighlight = false
            } else if days < 30 {
                recency = l10n.t("\(days)天前", "\(days)d ago")
                idleHighlight = false
            } else if days < 90 {
                let months = max(1, days / 30)
                recency = l10n.t("\(months)个月前", "\(months)mo ago")
                idleHighlight = false
            } else if days < 365 {
                let months = max(3, days / 30)
                recency = l10n.t("\(months)个月未用", "\(months)mo idle")
                idleHighlight = true
            } else {
                let years = days / 365
                recency = l10n.t("\(years)年以上未用", "\(years)y+ idle")
                idleHighlight = true
            }
        } else {
            recency = l10n.t("未记录", "Unknown")
            idleHighlight = true
        }

        if let count = usage.useCount, count > 0 {
            return (l10n.t("\(recency) · \(count)次", "\(recency) · \(count)×"), idleHighlight)
        }
        return (recency, idleHighlight)
    }

    private func fileRow(node: DiskNode, parentBytes: Int64, maxSiblingBytes: Int64) -> some View {
        let isSelected = state.selectedFilePaths.contains(node.id)
        let isHovered = hoveredNodeID == node.id
        let share = parentBytes > 0 ? Double(node.sizeBytes) / Double(parentBytes) : 0
        let barRatio = max(0.02, min(1.0, Double(node.sizeBytes) / Double(maxSiblingBytes)))

        return HStack(spacing: 10) {
            // Single-click checkbox (or safety shield for macOS system-protected items)
            if node.isSystemProtected {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(MOTheme.amber)
                    .frame(width: 20, height: 20)
                    .help(l10n.t("macOS 受保护关键目录，MO 已禁止直接移入回收站", "System-protected macOS path — blocked from deletion"))
            } else {
                Button {
                    state.toggleFileSelection(node)
                } label: {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(isSelected ? MOTheme.emerald : .secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }

            // Native macOS Icon
            Image(nsImage: FileIconCache.shared.icon(for: node.id, isDirectory: node.isDirectory))
                .resizable()
                .interpolation(.high)
                .frame(width: 22, height: 22)

            // File Name + Proportional Size Bar + Sub-meta
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(node.displayTitle)
                        .font(.system(size: 13, weight: isSelected || isHovered ? .semibold : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if node.isApplicationBundle, let usage = node.appUsage {
                        let badge = formattedAppUsageBadge(usage)
                        Text(badge.text)
                            .font(.system(size: 9.5, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                badge.isIdleHighlight ? MOTheme.amber.opacity(0.14) : Color.primary.opacity(0.055),
                                in: Capsule()
                            )
                            .foregroundStyle(badge.isIdleHighlight ? MOTheme.amber : .secondary)
                            .lineLimit(1)
                    } else if node.isPackage {
                        Text(l10n.t("软件包", "Bundle"))
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(MOTheme.emerald.opacity(0.14), in: Capsule())
                            .foregroundStyle(MOTheme.emerald)
                    } else if node.isDirectory {
                        Text(l10n.t("\(node.children.count) 项", "\(node.children.count)"))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                // Sleek mini occupancy bar
                GeometryReader { barGeo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.07))
                        Capsule()
                            .fill(node.category.color.opacity(isHovered || isSelected ? 0.95 : 0.72))
                            .frame(width: max(4, barGeo.size.width * barRatio))
                    }
                }
                .frame(height: 4)
            }

            Spacer(minLength: 6)

            // Size & Share
            VStack(alignment: .trailing, spacing: 1) {
                Text(formatBytes(node.sizeBytes))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                Text(String(format: "%.1f%%", share * 100))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 74, alignment: .trailing)

            // Quick Actions: Associated Files (Apps) + Finder Reveal + Folder Drill-in
            HStack(spacing: 4) {
                if node.isApplicationBundle {
                    Button {
                        Task {
                            await state.prepareAppUninstallPlan(for: node)
                        }
                    } label: {
                        Image(systemName: "square.stack.3d.up")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(isHovered ? MOTheme.sky : .secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                isHovered ? MOTheme.sky.opacity(0.14) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isPreparingUninstallPlan || state.isMovingToTrash)
                    .help(l10n.t("查看关联数据与缓存", "Inspect Associated Data"))
                }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([node.url])
                } label: {
                    Image(systemName: "arrow.up.forward.square")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(isHovered ? 0.08 : 0.0), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help(l10n.t("在访达中显示", "Reveal in Finder"))

                if node.isDrillable {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            state.drillIntoDiskNode(node)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isHovered ? MOTheme.emerald : .secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                isHovered ? MOTheme.emerald.opacity(0.14) : Color.primary.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(l10n.t("进入文件夹", "Open Folder"))
                } else {
                    Spacer().frame(width: 24)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    isSelected
                    ? MOTheme.emerald.opacity(0.13)
                    : (isHovered ? Color.primary.opacity(0.055) : Color.primary.opacity(0.02))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isSelected ? MOTheme.emerald.opacity(0.45) : Color.primary.opacity(isHovered ? 0.12 : 0.04),
                    lineWidth: 1
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            hoveredNodeID = hovering ? node.id : (hoveredNodeID == node.id ? nil : hoveredNodeID)
        }
        .onTapGesture(count: 2) {
            if node.isDrillable {
                withAnimation(.easeInOut(duration: 0.2)) {
                    state.drillIntoDiskNode(node)
                }
            }
        }
        .onTapGesture(count: 1) {
            if !node.isSystemProtected {
                state.toggleFileSelection(node)
            }
        }
    }

    // MARK: - Bottom Floating Dock

    private var bottomActionDock: some View {
        let selectedNodes = state.effectiveSelectedDiskNodes
        let totalSelected = state.selectedDiskBytes

        return HStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: selectedNodes.isEmpty ? "checkmark.circle" : "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(selectedNodes.isEmpty ? .secondary : MOTheme.emerald)

                VStack(alignment: .leading, spacing: 2) {
                    if selectedNodes.isEmpty {
                        Text(l10n.t("勾选左侧或右侧任意文件/文件夹进行手动清理统计", "Select any files or folders to compute safe reclaimable space"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 6) {
                            Text(l10n.t("已选中 \(selectedNodes.count) 个项目 · 预计移入回收站", "Selected \(selectedNodes.count) item(s) · Total"))
                                .font(.subheadline.weight(.semibold))
                            Text(formatBytes(totalSelected))
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundStyle(MOTheme.emerald)
                        }
                    }
                    Text(l10n.t("安全机制：所有删除仅移入系统废纸篓，不直接永久粉碎，随时支持一键恢复至原路径", "Safety: Deletions go to macOS Trash — never shredded directly, restorable anytime"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if !selectedNodes.isEmpty {
                Button {
                    showSelectedSheet = true
                } label: {
                    Text(l10n.t("查看已选清单 (\(selectedNodes.count))", "Review (\(selectedNodes.count))"))
                }
                .buttonStyle(.bordered)
            }

            Button {
                if state.selectedHasApplicationBundles {
                    Task {
                        await state.prepareAppUninstallPlan()
                    }
                } else {
                    showConfirmTrashAlert = true
                }
            } label: {
                HStack(spacing: 6) {
                    if state.isPreparingUninstallPlan {
                        ProgressView()
                            .controlSize(.small)
                        Text(l10n.t("索引关联数据…", "Indexing Data…"))
                    } else if state.isMovingToTrash {
                        ProgressView()
                            .controlSize(.small)
                        Text(l10n.t("正在移入废纸篓…", "Moving to Trash…"))
                    } else {
                        Image(systemName: state.selectedHasApplicationBundles ? "square.stack.3d.up.fill" : "trash.fill")
                        Text(selectedNodes.isEmpty
                             ? l10n.t("移入废纸篓", "Move to Trash")
                             : (state.selectedHasApplicationBundles
                                ? l10n.t("关联清理 (\(formatBytes(totalSelected))+)", "Clean App & Data (\(formatBytes(totalSelected))+)")
                                : l10n.t("移入废纸篓 (\(formatBytes(totalSelected)))", "Move to Trash (\(formatBytes(totalSelected)))")))
                    }
                }
                .padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(MOTheme.coral)
            .disabled(selectedNodes.isEmpty || state.isMovingToTrash || state.isPreparingUninstallPlan)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: - Empty Welcome & Scanning States

    private var emptyWelcomeStage: some View {
        EmptyGuideStage(
            topPadding: 16,
            title: l10n.t("可视化磁盘空间透视 · 告别盲删焦虑", "Visual Space Lens · Clean with Total Clarity"),
            subtitle: l10n.t(
                "点击上方任意目录即可快速构建真实 APFS 占用环图与矩形图。你可以逐层下钻定位体积大户，支持全选 / 单选 / 反选安全移入系统回收站，并可随时一键恢复至原路径。",
                "Scan any directory to inspect real APFS space via interactive Sunburst & Treemap charts. Drill down layer by layer, batch-select safely into macOS Trash, and restore anytime."
            )
        ) {
            MOEmblem(size: 48, interactive: true)
        } actions: {
            HStack(spacing: 12) {
                Button {
                    state.customScanURL = nil
                    state.diskScanPreset = .home
                    state.startDiskScan()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "house.fill")
                        Text(l10n.t("立即扫描用户主目录 (~)", "Scan Home Directory (~)"))
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.emerald)

                Button {
                    chooseCustomFolder()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.badge.plus")
                        Text(l10n.t("选择自定义文件夹…", "Pick Custom Folder…"))
                    }
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var scanningStage: some View {
        ScrollView {
            GlassCard(padding: 28, cornerRadius: 18) {
                VStack(spacing: 14) {
                    if state.isDiskScanPaused {
                        GuideIconBadge(systemName: "pause.circle.fill", tint: MOTheme.amber)
                    } else {
                        ProgressView()
                            .controlSize(.large)
                            .tint(MOTheme.emerald)
                    }

                    VStack(spacing: 5) {
                        Text(state.isDiskScanPaused
                             ? l10n.t("磁盘空间扫描已暂停", "Disk Space Scan Paused")
                             : l10n.t("正在建立本地文件空间占用树…", "Indexing Local File & Folder Occupancy…"))
                            .font(.title3.weight(.semibold))

                        if state.isDiskScanPaused {
                            Text(l10n.t("后台扫描线程已挂起，当前零 CPU 与零 SSD 读写；可随时点击继续或彻底中止。", "Background worker thread is suspended (0% CPU & disk I/O). Resume anytime or stop completely."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let p = state.diskScanProgress {
                        HStack(spacing: 16) {
                            Label(l10n.t("已扫描 \(p.scannedItems) 项", "\(p.scannedItems) items"), systemImage: "doc.on.doc")
                            Label(formatBytes(p.accumulatedBytes), systemImage: "internaldrive")
                        }
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(state.isDiskScanPaused ? MOTheme.amber : MOTheme.emerald)

                        Text(p.currentPath)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 500)
                    }

                    HStack(spacing: 10) {
                        Button {
                            state.togglePauseDiskScan()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: state.isDiskScanPaused ? "play.fill" : "pause.fill")
                                Text(state.isDiskScanPaused ? l10n.t("继续扫描", "Resume Scan") : l10n.t("暂停扫描", "Pause Scan"))
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(state.isDiskScanPaused ? MOTheme.emerald : MOTheme.amber)

                        Button(role: .destructive) {
                            state.stopDiskScan()
                        } label: {
                            Text(l10n.t("彻底中止", "Stop Scan"))
                                .font(.system(size: 13, weight: .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = l10n.t("扫描此目录", "Scan Folder")
        if panel.runModal() == .OK, let url = panel.url {
            state.startDiskScan(url: url)
        }
    }
}

// MARK: - Interactive Sunburst Donut Visualization

private struct SunburstSlice: Identifiable {
    let id: String
    let node: DiskNode?
    let title: String
    let bytes: Int64
    let startAngle: Angle
    let endAngle: Angle
    let color: Color
}

private struct DonutArcShape: Shape {
    let startAngle: Angle
    let endAngle: Angle
    let innerRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerR = min(rect.width, rect.height) * 0.47
        let innerR = outerR * innerRatio
        var p = Path()
        p.addArc(center: center, radius: outerR, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        p.addArc(center: center, radius: innerR, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        p.closeSubpath()
        return p
    }
}

private struct SpaceSunburstChart: View {
    let parent: DiskNode
    @Binding var hoveredNodeID: String?
    let selectedPaths: Set<String>
    let isChinese: Bool
    let onSelectNode: (DiskNode) -> Void
    let onNavigateUp: () -> Void
    let canGoUp: Bool

    private var slices: [SunburstSlice] {
        let total = max(Int64(1), parent.sizeBytes)
        let top = Array(parent.children.prefix(9)).filter { $0.sizeBytes > 0 }
        let topBytes = top.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let restBytes = max(Int64(0), total - topBytes)

        var rawItems: [(id: String, node: DiskNode?, title: String, bytes: Int64, color: Color)] = top.enumerated().map { idx, n in
            (n.id, n, n.displayTitle, n.sizeBytes, slicePalette(index: idx, fallback: n.category.color))
        }
        if restBytes > 0 && parent.children.count > top.count {
            rawItems.append((
                "__others__",
                nil,
                isChinese ? "其余 \(parent.children.count - top.count) 项" : "Other \(parent.children.count - top.count) items",
                restBytes,
                Color.secondary.opacity(0.32)
            ))
        }

        let gapDeg: Double = rawItems.count > 1 ? 1.8 : 0.0
        var cursor: Double = -90.0
        var out: [SunburstSlice] = []
        for item in rawItems {
            let sweep = max(1.5, (Double(item.bytes) / Double(total)) * 360.0)
            let start = cursor + gapDeg * 0.5
            let end = max(start + 0.6, cursor + sweep - gapDeg * 0.5)
            out.append(SunburstSlice(
                id: item.id,
                node: item.node,
                title: item.title,
                bytes: item.bytes,
                startAngle: .degrees(start),
                endAngle: .degrees(end),
                color: item.color
            ))
            cursor += sweep
        }
        return out
    }

    private func slicePalette(index: Int, fallback: Color) -> Color {
        let palette: [Color] = [
            Color(red: 0.14, green: 0.75, blue: 0.56),
            Color(red: 0.20, green: 0.62, blue: 0.96),
            Color(red: 0.56, green: 0.42, blue: 0.96),
            Color(red: 0.95, green: 0.64, blue: 0.16),
            Color(red: 0.94, green: 0.40, blue: 0.56),
            Color(red: 0.18, green: 0.78, blue: 0.84),
            Color(red: 0.92, green: 0.45, blue: 0.32),
            Color(red: 0.36, green: 0.72, blue: 0.42),
            Color(red: 0.48, green: 0.56, blue: 0.94)
        ]
        return index < palette.count ? palette[index] : fallback
    }

    var body: some View {
        let currentHovered = slices.first { $0.id == hoveredNodeID }

        ZStack {
            ForEach(slices) { slice in
                let isHovered = hoveredNodeID == slice.id
                let isSelected = slice.node.map { selectedPaths.contains($0.id) } ?? false

                DonutArcShape(startAngle: slice.startAngle, endAngle: slice.endAngle, innerRatio: 0.56)
                    .fill(slice.color.opacity(isHovered ? 1.0 : (isSelected ? 0.95 : 0.82)))
                    .overlay {
                        if isSelected {
                            DonutArcShape(startAngle: slice.startAngle, endAngle: slice.endAngle, innerRatio: 0.56)
                                .stroke(Color.white.opacity(0.85), lineWidth: 2)
                        }
                    }
                    .shadow(color: isHovered ? slice.color.opacity(0.45) : .clear, radius: 10)
                    .scaleEffect(isHovered ? 1.04 : 1.0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isHovered)
                    .contentShape(DonutArcShape(startAngle: slice.startAngle, endAngle: slice.endAngle, innerRatio: 0.56))
                    .onHover { hovering in
                        hoveredNodeID = hovering ? slice.id : (hoveredNodeID == slice.id ? nil : hoveredNodeID)
                    }
                    .onTapGesture {
                        if let node = slice.node {
                            onSelectNode(node)
                        }
                    }
            }

            // Center Liquid Glass Hub (tap to go up one level)
            VStack(spacing: 3) {
                if let h = currentHovered {
                    Text(h.title)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 104)
                    Text(formatBytes(h.bytes))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(h.color)
                        .monospacedDigit()
                    let pct = parent.sizeBytes > 0 ? Double(h.bytes) / Double(parent.sizeBytes) * 100 : 0
                    Text(String(format: "%.1f%%", pct))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    Text(parent.name)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 104)
                    Text(formatBytes(parent.sizeBytes))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if canGoUp {
                        Label(isChinese ? "点击返回" : "Tap Up", systemImage: "arrow.uturn.up")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(MOTheme.emerald)
                    } else {
                        Text(isChinese ? "\(parent.children.count) 项" : "\(parent.children.count) items")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 118, height: 118)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
            .onTapGesture {
                if canGoUp { onNavigateUp() }
            }
        }
    }
}

// MARK: - Proportional Rounded Treemap Visualization

private struct TreemapTile: Identifiable {
    let id: String
    let node: DiskNode
    let rect: CGRect
    let color: Color
}

private struct SpaceTreemapView: View {
    let parent: DiskNode
    @Binding var hoveredNodeID: String?
    let selectedPaths: Set<String>
    let onTapNode: (DiskNode) -> Void

    private func computeTiles(in size: CGSize) -> [TreemapTile] {
        let items = Array(parent.children.prefix(14)).filter { $0.sizeBytes > 0 }
        guard !items.isEmpty, size.width > 10, size.height > 10 else { return [] }
        var tiles: [TreemapTile] = []

        func split(_ slice: ArraySlice<DiskNode>, in rect: CGRect) {
            guard !slice.isEmpty else { return }
            if slice.count == 1, let only = slice.first {
                tiles.append(TreemapTile(id: only.id, node: only, rect: rect, color: only.category.color))
                return
            }
            let total = max(Int64(1), slice.reduce(0) { $0 + $1.sizeBytes })
            var acc: Int64 = 0
            var splitIdx = slice.startIndex
            for i in slice.indices {
                acc += slice[i].sizeBytes
                splitIdx = slice.index(after: i)
                if Double(acc) >= Double(total) * 0.48 || splitIdx == slice.endIndex {
                    break
                }
            }
            if splitIdx == slice.endIndex {
                splitIdx = slice.index(before: slice.endIndex)
            }
            let leftSlice = slice[slice.startIndex..<splitIdx]
            let rightSlice = slice[splitIdx..<slice.endIndex]
            let leftRatio = CGFloat(Double(leftSlice.reduce(0) { $0 + $1.sizeBytes }) / Double(total))

            if rect.width >= rect.height {
                let w1 = rect.width * leftRatio
                split(leftSlice, in: CGRect(x: rect.minX, y: rect.minY, width: w1, height: rect.height))
                split(rightSlice, in: CGRect(x: rect.minX + w1, y: rect.minY, width: rect.width - w1, height: rect.height))
            } else {
                let h1 = rect.height * leftRatio
                split(leftSlice, in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h1))
                split(rightSlice, in: CGRect(x: rect.minX, y: rect.minY + h1, width: rect.width, height: rect.height - h1))
            }
        }

        split(items[...], in: CGRect(origin: .zero, size: size))
        return tiles
    }

    var body: some View {
        GeometryReader { geo in
            let tiles = computeTiles(in: geo.size)
            ZStack(alignment: .topLeading) {
                ForEach(tiles) { tile in
                    let inset = tile.rect.insetBy(dx: 2, dy: 2)
                    let isHover = hoveredNodeID == tile.id
                    let isSelected = selectedPaths.contains(tile.id)

                    if inset.width > 4 && inset.height > 4 {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(tile.color.opacity(isHover ? 0.92 : (isSelected ? 0.85 : 0.68)))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? Color.white : Color.white.opacity(isHover ? 0.55 : 0.18),
                                        lineWidth: isSelected ? 2 : 0.8
                                    )
                            }
                            .overlay(alignment: .topLeading) {
                                if inset.width > 54 && inset.height > 34 {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tile.node.displayTitle)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Text(formatBytes(tile.node.sizeBytes))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.86))
                                    }
                                    .padding(6)
                                }
                            }
                            .frame(width: inset.width, height: inset.height)
                            .position(x: inset.midX, y: inset.midY)
                            .onHover { hovering in
                                hoveredNodeID = hovering ? tile.id : (hoveredNodeID == tile.id ? nil : hoveredNodeID)
                            }
                            .onTapGesture {
                                onTapNode(tile.node)
                            }
                    }
                }
            }
        }
    }
}

// MARK: - Review Selected Files Sheet

private struct SelectedFilesReviewSheet: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let nodes = state.effectiveSelectedDiskNodes

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(l10n.t("已选中待移入回收站清单", "Selected Items for Trash"))
                        .font(.headline)
                    Text(l10n.t("共 \(nodes.count) 项 · 合计 \(formatBytes(state.selectedDiskBytes))（嵌套子项已自动去重）", "\(nodes.count) item(s) · \(formatBytes(state.selectedDiskBytes)) total (nested duplicates merged)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(l10n.t("完成", "Done")) { dismiss() }
                    .buttonStyle(.bordered)
            }

            Divider()

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(nodes) { node in
                        HStack(spacing: 10) {
                            Image(nsImage: FileIconCache.shared.icon(for: node.id, isDirectory: node.isDirectory))
                                .resizable()
                                .frame(width: 20, height: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(node.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text(node.id)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(formatBytes(node.sizeBytes))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            Button {
                                state.selectedFilePaths.remove(node.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .scrollContentBackground(.hidden)

            Divider()

            HStack {
                Button(l10n.t("清空所有已选", "Clear All")) {
                    state.clearFileSelection()
                    dismiss()
                }
                .buttonStyle(.bordered)
                Spacer()
                Button {
                    let hasApps = state.selectedHasApplicationBundles
                    dismiss()
                    Task {
                        try? await Task.sleep(nanoseconds: 220_000_000)
                        if hasApps {
                            await state.prepareAppUninstallPlan()
                        } else {
                            await state.moveSelectedFilesToTrash()
                        }
                    }
                } label: {
                    Label(
                        state.selectedHasApplicationBundles
                            ? l10n.t("扫描关联文件并清理", "Review Associated Files")
                            : l10n.t("移入废纸篓", "Move to Trash"),
                        systemImage: state.selectedHasApplicationBundles ? "square.stack.3d.up.fill" : "trash.fill"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.coral)
                .disabled(nodes.isEmpty || state.isMovingToTrash || state.isPreparingUninstallPlan)
            }
        }
        .padding(20)
        .frame(width: 600, height: 440)
    }
}

// MARK: - System Trash History & One-Click Restore to Original Path Sheet

private struct TrashedRestoreSheet: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let records = state.activeTrashedRecords

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Label(l10n.t("废纸篓与原路径还原", "Trash & Restore"), systemImage: "arrow.uturn.backward.circle.fill")
                        .font(.headline)
                    Text(l10n.t(
                        "仅展示当前仍在系统废纸篓中的可还原项目，清倒废纸篓后记录自动移除",
                        "Showing restorable items currently in Trash. Records clear automatically once Trash is emptied."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(l10n.t("关闭", "Close")) { dismiss() }
                    .buttonStyle(.bordered)
            }

            HStack(spacing: 10) {
                Button {
                    state.restoreAllTrashedFiles()
                } label: {
                    Label(l10n.t("全部还原 (\(records.count))", "Restore All (\(records.count))"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.emerald)
                .disabled(records.isEmpty)

                Button {
                    state.openSystemTrashInFinder()
                } label: {
                    Label(l10n.t("打开废纸篓", "Open Trash"), systemImage: "trash")
                }
                .buttonStyle(.bordered)

                Spacer()
            }

            Divider()

            if records.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "trash.slash")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    Text(l10n.t("废纸篓中暂无可还原项目", "No restorable items in Trash"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(records) { rec in
                            HStack(spacing: 12) {
                                Image(nsImage: FileIconCache.shared.icon(for: rec.trashedPath, isDirectory: rec.isDirectory))
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 24, height: 24)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(rec.fileName)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Text(formatBytes(rec.sizeBytes))
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(l10n.t("原路径：\(rec.originalPath)", "Original: \(rec.originalPath)"))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Button {
                                    state.restoreTrashedFile(rec)
                                } label: {
                                    Label(l10n.t("还原", "Restore"), systemImage: "arrow.uturn.backward")
                                }
                                .buttonStyle(.bordered)
                                .tint(MOTheme.emerald)
                            }
                            .padding(10)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .padding(20)
        .frame(width: 680, height: 480)
        .onAppear {
            state.pruneEmptiedTrashRecords()
            state.refreshDetectedEcosystems()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.pruneEmptiedTrashRecords()
            state.refreshDetectedEcosystems()
        }
    }
}

// MARK: - Actionable Trash Failures & Permission Recovery Sheet

private struct TrashFailuresSheet: View {
    let batch: TrashFailureBatch

    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.dismiss) private var dismiss

    private var runningAppFailures: [TrashFailureItem] {
        batch.failures.filter { $0.category == .appRunning }
    }

    private var elevatableFailures: [TrashFailureItem] {
        batch.failures.filter { $0.category == .needsAppManagement || $0.category == .needsAdminPrivileges || $0.category == .userCancelled }
    }

    private var needsAppManagementSetting: Bool {
        batch.failures.contains { $0.category == .needsAppManagement }
    }

    private var automationWasDenied: Bool {
        batch.failures.contains { $0.finderAutomationDenied }
    }

    private func badgeText(for cat: TrashFailureCategory) -> String {
        switch cat {
        case .systemProtected:      return l10n.t("系统 SIP 保护", "SIP Protected")
        case .appRunning:           return l10n.t("应用运行中", "App Running")
        case .needsAppManagement:   return l10n.t("需「App 管理」权限", "App Management Needed")
        case .needsAdminPrivileges: return l10n.t("需管理员授权", "Admin Required")
        case .userCancelled:        return l10n.t("已取消授权", "Cancelled")
        case .other:                return l10n.t("移入受阻", "Blocked")
        }
    }

    private func badgeColor(for cat: TrashFailureCategory) -> Color {
        switch cat {
        case .systemProtected:      return MOTheme.coral
        case .appRunning:           return MOTheme.sky
        case .needsAppManagement:   return MOTheme.amber
        case .needsAdminPrivileges: return MOTheme.amber
        case .userCancelled:        return .secondary
        case .other:                return MOTheme.coral
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(MOTheme.amber.opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(MOTheme.amber)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l10n.t("部分项目未能直接移入回收站", "Some Items Could Not Be Moved to Trash"))
                        .font(.headline)
                    if batch.succeededCount > 0 {
                        Text(l10n.t(
                            "已成功移入 \(batch.succeededCount) 项（\(formatBytes(batch.succeededBytes))），以下 \(batch.failures.count) 项需要进一步处理：",
                            "Moved \(batch.succeededCount) item(s) (\(formatBytes(batch.succeededBytes))). \(batch.failures.count) item(s) need attention:"
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    } else {
                        Text(l10n.t(
                            "以下 \(batch.failures.count) 个项目受 macOS 权限或运行状态限制，请查看原因并一键处理：",
                            "\(batch.failures.count) item(s) were blocked by macOS permissions or active state. Choose an action below:"
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button(l10n.t("关闭", "Close")) {
                    state.trashFailureBatch = nil
                    dismiss()
                }
                .buttonStyle(.bordered)
            }

            Divider()

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(batch.failures) { item in
                        HStack(alignment: .top, spacing: 11) {
                            Image(nsImage: FileIconCache.shared.icon(for: item.node.id, isDirectory: item.node.isDirectory))
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 28, height: 28)
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(item.node.name)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text(badgeText(for: item.category))
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(badgeColor(for: item.category).opacity(0.15), in: Capsule())
                                        .foregroundStyle(badgeColor(for: item.category))
                                    Spacer()
                                    Text(formatBytes(item.node.sizeBytes))
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }

                                Text(item.node.id)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Text(item.message)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                state.revealPathInFinder(item.node.id)
                            } label: {
                                Image(systemName: "folder")
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help(l10n.t("在访达中定位", "Reveal in Finder"))
                        }
                        .padding(11)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(badgeColor(for: item.category).opacity(0.22), lineWidth: 0.8)
                        )
                    }
                }
            }
            .scrollContentBackground(.hidden)

            Divider()

            HStack(spacing: 10) {
                if needsAppManagementSetting {
                    Button {
                        state.openAppManagementSettings()
                    } label: {
                        Label(l10n.t("打开「App 管理」设置", "Open App Management"), systemImage: "gearshape.fill")
                    }
                    .buttonStyle(.bordered)
                }

                if automationWasDenied {
                    Button {
                        state.openAutomationSettings()
                    } label: {
                        Label(l10n.t("打开「自动化」设置", "Open Automation"), systemImage: "applescript")
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()

                if !runningAppFailures.isEmpty {
                    let targets = runningAppFailures
                    Button {
                        state.trashFailureBatch = nil
                        dismiss()
                        Task {
                            try? await Task.sleep(nanoseconds: 220_000_000)
                            await state.quitRunningAppsAndRetryTrash(items: targets)
                        }
                    } label: {
                        Label(l10n.t("退出应用并移入回收站", "Quit App & Move to Trash"), systemImage: "power")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.sky)
                }

                if !elevatableFailures.isEmpty {
                    let nodesToElevate = elevatableFailures.map(\.node)
                    Button {
                        state.trashFailureBatch = nil
                        dismiss()
                        Task {
                            try? await Task.sleep(nanoseconds: 220_000_000)
                            await state.retryTrashWithAdminPrivileges(nodes: nodesToElevate)
                        }
                    } label: {
                        Label(l10n.t("使用管理员密码移入废纸篓", "Move to Trash as Admin"), systemImage: "lock.open.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.coral)
                }
            }
        }
        .padding(20)
        .frame(width: 640, height: 420)
    }
}

// MARK: - Associated App Artifacts & Deep Uninstall Review Sheet

public struct AppUninstallReviewSheet: View {
    public let plan: AppUninstallPlan

    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPaths: Set<String>

    public init(plan: AppUninstallPlan) {
        self.plan = plan
        self._selectedPaths = State(initialValue: plan.defaultSelectedPaths)
    }

    private var selectedTotalBytes: Int64 {
        var total: Int64 = 0
        for art in plan.allArtifacts where selectedPaths.contains(art.id) {
            total += art.sizeBytes
        }
        for node in plan.nonAppNodes where selectedPaths.contains(node.id) {
            total += node.sizeBytes
        }
        return total
    }

    private var selectedCount: Int {
        selectedPaths.count
    }

    private func toggle(_ path: String) {
        if selectedPaths.contains(path) {
            selectedPaths.remove(path)
        } else {
            selectedPaths.insert(path)
        }
    }

    private func kindColor(_ kind: AppArtifactKind) -> Color {
        switch kind {
        case .appBundle, .companionApp: return MOTheme.emerald
        case .cliBinary: return Color(red: 0.54, green: 0.40, blue: 0.96)
        case .cliConfig: return MOTheme.amber
        case .container, .groupContainer: return MOTheme.sky
        case .appSupport: return Color(red: 0.36, green: 0.52, blue: 0.96)
        case .cache, .temp, .logs, .crashReport: return MOTheme.coral
        case .preferences, .launchItem: return Color.secondary
        case .userDocuments, .userMedia: return MOTheme.amber
        }
    }

    private func copyCommand(_ cmd: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Minimalist Professional Header
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(MOTheme.sky.opacity(0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(MOTheme.sky)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        l10n.isChinese
                            ? (plan.titleOverrideZH ?? "关联清理确认")
                            : (plan.titleOverrideEN ?? "Associated Files Review")
                    )
                    .font(.headline)
                    Text(
                        l10n.isChinese
                            ? (plan.subtitleOverrideZH ?? "已通过五层证据链索引应用本体、伴生组件、CLI、变体目录与缓存，均移入系统废纸篓并支持还原")
                            : (plan.subtitleOverrideEN ?? "Indexed primary app, helpers, CLI binaries, verified variants & caches via 5-layer proof. All items move to Trash and remain restorable.")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button(l10n.t("取消", "Cancel")) {
                    state.activeUninstallPlan = nil
                    dismiss()
                }
                .buttonStyle(.bordered)
            }

            Divider()

            if plan.allArtifacts.contains(where: { $0.isSizePermissionLimited }) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.caption)
                        .foregroundStyle(MOTheme.amber)
                    Text(l10n.t(
                        "部分沙盒容器受隐私权限限制无法深入计算体积，授予「完全磁盘访问」后可显示完整占用。",
                        "Some sandbox containers cannot be sized without Full Disk Access."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Spacer()
                    Button(l10n.t("前往授权", "Grant Access")) {
                        state.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(MOTheme.amber.opacity(0.09), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(MOTheme.amber.opacity(0.26), lineWidth: 0.8)
                )
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(plan.appGroups) { group in
                        appGroupCard(group)
                    }

                    if !plan.nonAppNodes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(l10n.t("已选其他项目", "Other Selected Items"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(plan.nonAppNodes) { node in
                                let isOn = selectedPaths.contains(node.id)
                                HStack(spacing: 10) {
                                    Button { toggle(node.id) } label: {
                                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 15))
                                            .foregroundStyle(isOn ? MOTheme.emerald : .secondary)
                                    }
                                    .buttonStyle(.plain)

                                    Image(nsImage: FileIconCache.shared.icon(for: node.id, isDirectory: node.isDirectory))
                                        .resizable()
                                        .frame(width: 18, height: 18)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(node.name)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text(node.id)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    Spacer()

                                    Text(formatBytes(node.sizeBytes))
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .monospacedDigit()
                                }
                                .padding(9)
                                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollContentBackground(.hidden)

            Divider()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(l10n.t("已选 \(selectedCount) 项 · 预计释放", "\(selectedCount) selected · Reclaim"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(formatBytes(selectedTotalBytes))
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(MOTheme.emerald)
                    }
                    Text(l10n.t("所有移除项均安全移入系统废纸篓，随时可一键还原；第三方扩展与项目文档已隔离保护", "All items move safely to macOS Trash with one-click restore; third-party extensions & project files stay protected"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Button {
                    let chosen = selectedPaths
                    state.activeUninstallPlan = nil
                    dismiss()
                    Task {
                        try? await Task.sleep(nanoseconds: 220_000_000)
                        await state.executeUninstallPlan(plan: plan, selectedPaths: chosen)
                    }
                } label: {
                    Label(
                        l10n.t("移入废纸篓 (\(formatBytes(selectedTotalBytes)))", "Move to Trash (\(formatBytes(selectedTotalBytes)))"),
                        systemImage: "trash.fill"
                    )
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.coral)
                .disabled(selectedPaths.isEmpty || state.isMovingToTrash)
            }
        }
        .padding(20)
        .frame(width: 740, height: 600)
    }

    @ViewBuilder
    private func appGroupCard(_ group: AppArtifactGroup) -> some View {
        let groupSelectedBytes = group.allArtifacts
            .filter { selectedPaths.contains($0.id) }
            .reduce(Int64(0)) { $0 + $1.sizeBytes }
        let primaryBytes = group.primaryAndCompanionArtifacts.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let dataBytes = group.dataArtifacts.reduce(Int64(0)) { $0 + $1.sizeBytes }

        VStack(alignment: .leading, spacing: 10) {
            // App / Suite Identity Row
            HStack(spacing: 10) {
                if let appNode = group.appNode {
                    Image(nsImage: FileIconCache.shared.icon(for: appNode.id, isDirectory: true))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 28, height: 28)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(MOTheme.sky.opacity(0.16))
                            .frame(width: 28, height: 28)
                        Image(systemName: "terminal.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MOTheme.sky)
                    }
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(group.displayName)
                            .font(.subheadline.weight(.semibold))
                        if let bid = group.bundleID {
                            Text(bid)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                    Text(l10n.t(
                        "应用与伴生 \(formatBytes(primaryBytes)) · CLI 与数据 \(formatBytes(dataBytes))" + (group.totalPersonalConfigBytes > 0 ? " · 个人配置 \(formatBytes(group.totalPersonalConfigBytes))" : ""),
                        "Apps \(formatBytes(primaryBytes)) · CLI & Data \(formatBytes(dataBytes))" + (group.totalPersonalConfigBytes > 0 ? " · Config \(formatBytes(group.totalPersonalConfigBytes))" : "")
                    ))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Text(formatBytes(groupSelectedBytes))
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(MOTheme.emerald)
            }

            // Advisory Notices (Spygate / Local VM / Package Managers / Shell Profile)
            if !group.advisoryNotices.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(group.advisoryNotices) { notice in
                        let tint: Color = notice.severity == .warning ? MOTheme.coral : (notice.severity == .positive ? MOTheme.emerald : MOTheme.sky)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: notice.severity == .warning ? "exclamationmark.shield.fill" : "info.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(tint)
                                Text(l10n.isChinese ? notice.titleZH : notice.titleEN)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if let cmd = notice.suggestedCommand {
                                    Button {
                                        copyCommand(cmd)
                                    } label: {
                                        Label(l10n.t("复制命令", "Copy Cmd"), systemImage: "doc.on.doc")
                                            .font(.caption2)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                            }
                            Text(l10n.isChinese ? notice.detailZH : notice.detailEN)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let cmd = notice.suggestedCommand {
                                Text(cmd)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(tint)
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(tint.opacity(0.22), lineWidth: 0.7)
                        )
                    }
                }
            }

            if group.allArtifacts.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(MOTheme.emerald)
                    Text(l10n.t("本机已非常干净，未检测到需要清理的官方应用、CLI 或缓存残余。", "Your Mac is clean — no official app, CLI, or cache residues were detected."))
                        .font(.caption)
                        .foregroundStyle(MOTheme.emerald)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MOTheme.emerald.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            // Tier 1: Primary App Bundle + Same-Team Companion Helper Apps
            if !group.primaryAndCompanionArtifacts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if group.companionAppArtifacts.count > 0 {
                        Text(l10n.t("官方应用与伴生组件（\(group.primaryAndCompanionArtifacts.count)）", "Official App & Companion Helpers (\(group.primaryAndCompanionArtifacts.count))"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(group.primaryAndCompanionArtifacts) { art in
                        artifactRow(art)
                    }
                }
            }

            // Tier 2: Official CLI, Verified Variants, Containers, Caches, Logs & LaunchAgents
            if !group.dataArtifacts.isEmpty {
                let allDataSelected = group.dataArtifacts.allSatisfy { selectedPaths.contains($0.id) }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(l10n.t("官方 CLI、关联数据与缓存（\(group.dataArtifacts.count)）", "Official CLI, Associated Data & Caches (\(group.dataArtifacts.count))"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            if allDataSelected {
                                for art in group.dataArtifacts { selectedPaths.remove(art.id) }
                            } else {
                                for art in group.dataArtifacts { selectedPaths.insert(art.id) }
                            }
                        } label: {
                            Text(allDataSelected ? l10n.t("取消全选", "Deselect") : l10n.t("全选", "Select All"))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(MOTheme.sky)
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(group.dataArtifacts) { art in
                        artifactRow(art)
                    }
                }
            } else if !group.allArtifacts.isEmpty {
                Text(l10n.t("未检测到其他关联容器或缓存", "No other associated containers or caches detected"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 4)
            }

            // Tier 3: Personal Config, Plugins & Session History (Toggleable One-Click)
            if !group.personalConfigArtifacts.isEmpty {
                let allConfigSelected = group.personalConfigArtifacts.allSatisfy { selectedPaths.contains($0.id) }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(l10n.t("官方个人配置与会话历史（\(group.personalConfigArtifacts.count)）", "Personal Config & Session History (\(group.personalConfigArtifacts.count))"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(allConfigSelected ? l10n.t("已勾选·彻底清除", "Selected · Full Purge") : l10n.t("含历史与设置", "Settings & History"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background((allConfigSelected ? MOTheme.coral : MOTheme.amber).opacity(0.14), in: Capsule())
                            .foregroundStyle(allConfigSelected ? MOTheme.coral : MOTheme.amber)
                        Spacer()
                        Button {
                            if allConfigSelected {
                                for art in group.personalConfigArtifacts { selectedPaths.remove(art.id) }
                            } else {
                                for art in group.personalConfigArtifacts { selectedPaths.insert(art.id) }
                            }
                        } label: {
                            Text(allConfigSelected ? l10n.t("保留配置", "Keep Config") : l10n.t("含配置全选", "Select All Config"))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(MOTheme.sky)
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(group.personalConfigArtifacts) { art in
                        artifactRow(art)
                    }
                }
            }

            // Tier 4: Opt-in User Documents, Media & External Tool Backups (Strictly Default Unchecked)
            if !group.userContentArtifacts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(l10n.t("用户文档与外部备份（\(group.userContentArtifacts.count)）", "User Documents & External Backups (\(group.userContentArtifacts.count))"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(l10n.t("默认保留", "Kept by Default"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(MOTheme.amber.opacity(0.14), in: Capsule())
                            .foregroundStyle(MOTheme.amber)
                    }

                    ForEach(group.userContentArtifacts) { art in
                        artifactRow(art)
                    }
                }
            }

            // Protected Third-Party Extensions & Components (Anti-False-Positive Transparency)
            if !group.protectedThirdPartyNotes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(group.protectedThirdPartyNotes) { note in
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.caption)
                                .foregroundStyle(MOTheme.emerald)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.isChinese ? note.titleZH : note.titleEN)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(l10n.isChinese ? note.reasonZH : note.reasonEN)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MOTheme.emerald.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            // Shared group protection notice (only when applicable)
            if !group.skippedSharedContainers.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "shield.checkered")
                        .font(.caption2)
                        .foregroundStyle(MOTheme.emerald)
                    Text(l10n.t(
                        "已排除与其他已安装应用共享的组容器：\(group.skippedSharedContainers.joined(separator: "、"))",
                        "Protected shared group container(s): \(group.skippedSharedContainers.joined(separator: ", "))"
                    ))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
    }

    private func artifactRow(_ art: AppAssociatedArtifact) -> some View {
        let isOn = selectedPaths.contains(art.id)
        let color = kindColor(art.kind)
        let evTag = l10n.isChinese ? art.evidenceTagZH : art.evidenceTagEN

        return HStack(spacing: 9) {
            Button {
                toggle(art.id)
            } label: {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(isOn ? MOTheme.emerald : .secondary)
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)

            Text(art.kind.shortLabel(l10n.isChinese))
                .font(.system(size: 9.5, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(color.opacity(0.14), in: Capsule())
                .foregroundStyle(color)
                .frame(minWidth: 42)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(art.name)
                        .font(.system(size: 12, weight: isOn ? .medium : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let evTag, !evTag.isEmpty {
                        Text(evTag)
                            .font(.system(size: 9, weight: .medium))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Text(abbreviatedHomePath(art.id))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 6)

            Text(art.isSizePermissionLimited ? "≥ \(formatBytes(art.sizeBytes))" : formatBytes(art.sizeBytes))
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(art.isSizePermissionLimited ? MOTheme.amber : (isOn ? .primary : .secondary))
                .monospacedDigit()

            Button {
                state.revealPathInFinder(art.id)
            } label: {
                Image(systemName: "arrow.up.forward.square")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(l10n.t("在访达中显示", "Reveal in Finder"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            isOn ? MOTheme.emerald.opacity(0.055) : Color.primary.opacity(0.02),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
    }

    private func abbreviatedHomePath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
