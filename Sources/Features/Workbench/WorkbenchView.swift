import SwiftUI

/// Strictly layout-bounded Master-Detail Intervention Workbench.
/// Fixes horizontal/vertical overflow from long commands or multi-path items,
/// isolates scrolling in each pane, and docks the execution bar cleanly via safeAreaInset.
public struct WorkbenchView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var askingAIItemID: String?

    public var body: some View {
        Group {
            if state.isAuditing {
                auditingWorkbenchView
            } else if state.interventions.isEmpty {
                emptyWorkbenchView
            } else {
                populatedWorkbenchView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var auditingWorkbenchView: some View {
        ScrollView {
            AuditLiveProgressCard(
                progress: state.auditProgress,
                phaseText: state.auditPhaseText,
                isChinese: l10n.isChinese,
                onStop: { state.stopAudit() }
            )
            .frame(maxWidth: 740)
            .padding(.horizontal, 24)
            .padding(.top, 44)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyWorkbenchView: some View {
        EmptyGuideStage(
            topPadding: 44,
            title: state.currentSnapshot == nil
                ? l10n.t("安全干预工作台需基于「全机只读体检」生成待清理清单", "Intervention Workbench Populates From a Full Audit")
                : l10n.t("当前系统非常干净，暂无需干预的清理项", "Your Mac Is Spotless — No Cleanup Needed"),
            subtitle: state.currentSnapshot == nil
                ? l10n.t(
                    "工作台本身不执行孤立扫描，也绝不会静默修改任何文件。执行一次全机只读体检（无需管理员密码）后，MO 会同步生成「体检总览」「分板块体检清单」，并将筛选出的安全可干预项自动汇总至此供你逐项把关。",
                    "The Workbench never runs a hidden isolated scan or alters files silently. Running a full read-only audit (no password required) populates Overview, Audit Findings, and gathers safe candidate actions right here for your review."
                )
                : l10n.t(
                    "最新全机只读体检未发现急需清理的异常大户或高风险残留，你可以随时查阅分板块原始数据。",
                    "The latest full read-only audit found no urgent cleanup candidates. You can inspect raw telemetry anytime."
                )
        ) {
            GuideIconBadge(
                systemName: state.currentSnapshot == nil ? "slider.horizontal.3" : "checkmark.seal.fill",
                tint: state.currentSnapshot == nil ? MOTheme.sky : MOTheme.emerald
            )
        } bodyExtra: {
            if state.currentSnapshot == nil {
                HStack(spacing: 8) {
                    workflowPill("1", l10n.t("全机只读体检", "Full Read-Only Audit"), active: true)
                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                    workflowPill("2", l10n.t("汇总至工作台", "Populate Workbench"), active: false)
                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                    workflowPill("3", l10n.t("逐项密码鉴权执行", "Per-Action Auth Run"), active: false)
                }
            }
        } actions: {
            if state.currentSnapshot == nil {
                Button {
                    state.startSafeAudit(navigateToOverview: true)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "stethoscope")
                        Text(l10n.t("前往「体检总览」开始全机只读体检 →", "Go to Overview & Run Full Audit →"))
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.emerald)
            } else {
                Button {
                    state.selectedSection = .audit
                } label: {
                    Label(l10n.t("查看分板块体检原始详情", "Inspect Audit Findings"), systemImage: "list.bullet.clipboard")
                        .font(.system(size: 13.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func workflowPill(_ num: String, _ title: String, active: Bool) -> some View {
        HStack(spacing: 5) {
            Text(num)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .frame(width: 16, height: 16)
                .background((active ? MOTheme.emerald : Color.secondary).opacity(0.20), in: Circle())
                .foregroundStyle(active ? MOTheme.emerald : .secondary)
            Text(title)
                .font(.caption.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? .primary : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(active ? 0.06 : 0.03), in: Capsule())
    }

    private var populatedWorkbenchView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Fixed Top Header
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.s(.workbenchTitle))
                            .font(.title3.weight(.semibold))
                        Text(l10n.s(.workbenchSubtitle))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let snap = state.currentSnapshot {
                        Button {
                            state.selectedSection = .audit
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.caption2)
                                Text(l10n.t(
                                    "来源：全机只读体检 \(snap.timestamp.formatted(date: .omitted, time: .shortened)) · 查看分板块证据 →",
                                    "Source: Full Audit \(snap.timestamp.formatted(date: .omitted, time: .shortened)) · View Findings →"
                                ))
                                .font(.caption2.weight(.medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(MOTheme.sky.opacity(0.12), in: Capsule())
                            .foregroundStyle(MOTheme.sky)
                        }
                        .buttonStyle(.plain)
                    }
                    if !state.hasAcknowledgedBackupNotice {
                        Label(l10n.t("温馨提醒：首次清理前建议确认已有 Time Machine 备份", "Tip: Confirm Time Machine backup before first cleanup"), systemImage: "externaldrive.badge.timemachine")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(MOTheme.gold.opacity(0.14), in: Capsule())
                            .foregroundStyle(MOTheme.gold)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 12)

            // Strictly Geometry-Bounded 2-Column Split (cannot overflow horizontally or collapse!)
            GeometryReader { geo in
                let inspectorWidth: CGFloat = min(370, max(310, geo.size.width * 0.38))
                let listWidth: CGFloat = max(300, geo.size.width - inspectorWidth - 16)

                HStack(alignment: .top, spacing: 16) {
                    // Left Scrollable List
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(state.interventions) { item in
                                workbenchRow(item)
                            }
                        }
                        .padding(.bottom, 16)
                    }
                    .scrollContentBackground(.hidden)
                    .frame(width: listWidth, height: geo.size.height)
                    .clipped()

                    // Right Scrollable Pre-Flight Inspector
                    if let active = activeInspectorItem {
                        ScrollView {
                            inspectorPanel(active)
                                .padding(.bottom, 16)
                        }
                        .scrollContentBackground(.hidden)
                        .frame(width: inspectorWidth, height: geo.size.height)
                        .clipped()
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Native Floating Glass Execution Dock
            GlassCard(padding: 14, cornerRadius: 16) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.t(
                            "已选中 \(state.selectedExecutableItems.count) 项 · 预计释放 \(formatBytes(state.totalSelectedBytes))",
                            "Selected \(state.selectedExecutableItems.count) item(s) · Est. reclaim \(formatBytes(state.totalSelectedBytes))"
                        ))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()

                        Text(l10n.t(
                            "每项执行前都会单独校验本机密码、实时展示命令执行输出，并支持全程随时打断。",
                            "Each action verifies your Mac password freshly, streams live terminal output, and can be interrupted anytime."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        state.beginGuidedExecution()
                    } label: {
                        Label(l10n.s(.executeSelected), systemImage: "lock.open.fill")
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.emerald)
                    .disabled(state.selectedExecutableItems.isEmpty)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
    }

    private var activeInspectorItem: InterventionItem? {
        if let id = state.selectedWorkbenchItemID,
           let hit = state.interventions.first(where: { $0.id == id }) {
            return hit
        }
        return state.interventions.first
    }

    private func workbenchRow(_ item: InterventionItem) -> some View {
        let isFocused = activeInspectorItem?.id == item.id
        return GlassCard(padding: 14, cornerRadius: 14) {
            HStack(alignment: .top, spacing: 12) {
                if item.isLocked {
                    Image(systemName: "lock.shield.fill")
                        .font(.title3)
                        .foregroundStyle(MOTheme.amber)
                        .frame(width: 22)
                        .help(l10n.t("五道预检已自动锁定保护", "Locked by Pre-Flight Guardrails"))
                } else {
                    Toggle("", isOn: Binding(
                        get: { item.isSelected && !item.isWhitelisted },
                        set: { _ in state.toggleSelection(for: item.id) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                    .disabled(item.isWhitelisted)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(l10n.isChinese ? item.titleZH : item.titleEN)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(item.isWhitelisted ? .secondary : .primary)
                            .strikethrough(item.isWhitelisted)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        if item.estimatedReclaimBytes > 0 {
                            Text(formatBytes(item.estimatedReclaimBytes))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .fixedSize()
                        }
                    }

                    Text(l10n.isChinese ? item.impactZH : item.impactEN)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        GuardrailBadge(status: item.guardrailStatus, isChinese: l10n.isChinese)
                        Text(item.tier)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                        if item.requiresRoot {
                            Label("Admin", systemImage: "key.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        if item.isWhitelisted {
                            Text(l10n.t("已加白名单", "Whitelisted"))
                                .font(.caption2)
                                .foregroundStyle(MOTheme.sky)
                        }
                    }
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isFocused ? MOTheme.sky : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            state.selectedWorkbenchItemID = item.id
        }
    }

    private func inspectorPanel(_ item: InterventionItem) -> some View {
        GlassCard(padding: 16, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(l10n.s(.inspectorTitle).uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !item.isLocked {
                        Button(item.isWhitelisted ? l10n.t("移出白名单", "Un-whitelist") : l10n.t("永久忽略", "Whitelist")) {
                            state.toggleWhitelist(for: item.id)
                        }
                        .font(.caption)
                        .buttonStyle(.borderless)
                    }
                }

                Text(l10n.isChinese ? item.titleZH : item.titleEN)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)

                inspectorBlock(l10n.t("精确涉及路径 (\(item.paths.count))", "Exact Paths (\(item.paths.count))")) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(item.paths.prefix(20).enumerated()), id: \.offset) { _, p in
                            Text("• \(p)")
                                .font(.system(size: 11, design: .monospaced))
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                }

                inspectorBlock(l10n.t("五道本地关联预检结论", "Pre-Flight Guardrail Proof")) {
                    Text(l10n.isChinese ? item.guardrailProofZH : item.guardrailProofEN)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }

                inspectorBlock(l10n.t("回滚与安全承诺", "Rollback Guarantee")) {
                    Text(l10n.isChinese ? item.rollbackHintZH : item.rollbackHintEN)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }

                inspectorBlock(l10n.t("将由 MO 直接执行的命令", "Exact Command MO Will Run")) {
                    Text(item.command)
                        .font(.system(size: 11, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                // Per-Item AI Feasibility Co-Pilot (persisted locally + refreshable)
                VStack(alignment: .leading, spacing: 8) {
                    let cachedRecord = state.feasibilityRecord(for: item)
                    let displayNote = item.aiFeasibilityNote ?? cachedRecord?.note
                    let hasAnswered = (displayNote != nil) && !(displayNote?.hasPrefix("⚠") ?? false)

                    HStack {
                        Label(l10n.t("AI 可行性复核", "AI Feasibility Co-Pilot"), systemImage: "brain")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Button {
                            askingAIItemID = item.id
                            Task {
                                await state.askAIFeasibility(for: item.id)
                                askingAIItemID = nil
                            }
                        } label: {
                            if askingAIItemID == item.id {
                                HStack(spacing: 5) {
                                    ProgressView().controlSize(.mini)
                                    Text(l10n.t("分析中…", "Asking…"))
                                        .font(.caption)
                                }
                            } else {
                                Label(
                                    hasAnswered
                                        ? l10n.t("再问 AI 能不能删", "Re-ask AI")
                                        : l10n.t("问问 AI 能不能删", "Ask AI if Safe"),
                                    systemImage: hasAnswered ? "arrow.clockwise" : "sparkles"
                                )
                                .font(.caption)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(askingAIItemID == item.id)
                        .help(hasAnswered
                              ? l10n.t("重新询问当前配置的 AI 模型并刷新结论", "Re-query AI and refresh the feasibility verdict")
                              : l10n.t("由 AI 结合路径与进程背景研判是否可安全删除", "Ask AI whether this item is safe to remove"))
                    }

                    if let note = displayNote {
                        let isWarning = note.hasPrefix("⚠")
                        VStack(alignment: .leading, spacing: 8) {
                            MOMarkdownView(
                                note,
                                fontSize: 12,
                                accentColor: isWarning ? MOTheme.amber : MOTheme.emerald,
                                blockSpacing: 6
                            )

                            if let rec = cachedRecord, !isWarning {
                                HStack(spacing: 5) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 9))
                                        .foregroundStyle(MOTheme.emerald.opacity(0.85))
                                    Text("\(rec.model) · \(rec.askedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(.top, 2)
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            (isWarning ? MOTheme.amber : MOTheme.emerald).opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    }
                }
            }
        }
    }

    private func inspectorBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                .clipped()
        }
    }
}
