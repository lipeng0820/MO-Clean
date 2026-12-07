import SwiftUI

/// Per-action macOS password authentication gate + live streaming PTY execution terminal
/// with immediate red Interrupt button (Ctrl-C over PTY + process termination).
public struct PerActionAuthSheet: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var password: String = ""

    public var body: some View {
        ZStack {
            LiquidGlassBackground()

            VStack(alignment: .leading, spacing: 16) {
                // Top Progress & Title
                HStack {
                    MOEmblem(size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.s(.authTitle))
                            .font(.headline)
                        Text(l10n.t(
                            "第 \(min(state.currentQueueIndex + 1, max(1, state.pendingQueue.count))) / \(max(1, state.pendingQueue.count)) 项 · 每一步独立验证本机密码",
                            "Action \(min(state.currentQueueIndex + 1, max(1, state.pendingQueue.count))) of \(max(1, state.pendingQueue.count)) · Fresh password verification required per action"
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if state.isExecutingAction {
                        Button(role: .destructive) {
                            state.interruptRunningAction()
                        } label: {
                            Label(l10n.s(.interruptNow), systemImage: "hand.raised.octagon.fill")
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.coral)
                    } else {
                        Button {
                            state.closeAuthSheet()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let item = state.activeAuthItem {
                    // Action Details Card
                    GlassCard(padding: 14, cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(l10n.isChinese ? item.titleZH : item.titleEN)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                GuardrailBadge(status: item.guardrailStatus, isChinese: l10n.isChinese)
                            }
                            Text(l10n.isChinese ? item.impactZH : item.impactEN)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Text("$ \(item.requiresRoot ? "sudo " : "")\(item.command)")
                                .font(.system(size: 11, design: .monospaced))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                                .textSelection(.enabled)
                        }
                    }

                    // Password Input (shown before executing current action)
                    if state.activeExecOutcome == .pending {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(l10n.s(.authSubtitle))
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Image(systemName: "key.fill")
                                    .foregroundStyle(MOTheme.sky)
                                SecureField(l10n.s(.authPasswordPlaceholder), text: $password)
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit { triggerExecute() }
                            }

                            if let err = state.activeAuthError {
                                Text("⚠ \(err)")
                                    .font(.caption)
                                    .foregroundStyle(MOTheme.coral)
                            }
                        }
                    }

                    // Live Streaming Terminal Console
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label(l10n.t("实时命令执行终端", "Live Execution Console"), systemImage: "terminal")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if state.isExecutingAction {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.mini)
                                    Text(l10n.t("正在执行 · 随时可点右上角打断", "Running · Interruptible anytime"))
                                        .font(.caption2)
                                        .foregroundStyle(MOTheme.sky)
                                }
                            }
                        }

                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 3) {
                                    if state.activeStreamLines.isEmpty {
                                        Text(l10n.t("等待密码验证后开始流式输出...", "Waiting for password verification to begin live output..."))
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    } else {
                                        ForEach(Array(state.activeStreamLines.enumerated()), id: \.offset) { idx, line in
                                            Text(line)
                                                .font(.system(size: 11.5, design: .monospaced))
                                                .foregroundStyle(lineColor(line))
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .textSelection(.enabled)
                                                .id(idx)
                                        }
                                    }
                                }
                                .padding(10)
                            }
                            .frame(minHeight: 165, maxHeight: 220)
                            .background(Color(red: 0.05, green: 0.07, blue: 0.10), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                            )
                            .onChange(of: state.activeStreamLines.count) { _, newCount in
                                if newCount > 0 {
                                    withAnimation(.easeOut(duration: 0.15)) {
                                        proxy.scrollTo(newCount - 1, anchor: .bottom)
                                    }
                                }
                            }
                        }
                    }

                    // Bottom Action Bar
                    HStack {
                        if state.activeExecOutcome == .pending {
                            Button(l10n.t("跳过此项", "Skip Item")) {
                                password = ""
                                state.skipCurrentQueueItem()
                            }
                            .buttonStyle(.bordered)

                            Spacer()

                            Button(l10n.s(.authCancel)) {
                                password = ""
                                state.closeAuthSheet()
                            }
                            .buttonStyle(.borderless)

                            Button {
                                triggerExecute()
                            } label: {
                                Label(l10n.s(.authConfirmRun), systemImage: "lock.open.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                            .disabled(password.isEmpty || state.isExecutingAction)
                        } else if state.isExecutingAction {
                            Spacer()
                            Button(role: .destructive) {
                                state.interruptRunningAction()
                            } label: {
                                Label(l10n.s(.interruptNow), systemImage: "stop.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.coral)
                        } else {
                            let isLast = state.currentQueueIndex + 1 >= state.pendingQueue.count || state.activeExecOutcome == .interrupted
                            Spacer()
                            Button {
                                password = ""
                                state.proceedToNextOrFinish()
                            } label: {
                                Label(
                                    isLast ? l10n.t("完成并运行前后对比复验", "Finish & Run Verification Audit") : l10n.t("继续下一项（重新验证密码）", "Next Action (Re-Verify Password)"),
                                    systemImage: isLast ? "checkmark.seal.fill" : "arrow.right.circle.fill"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                        }
                    }
                }
            }
            .padding(22)
        }
        .frame(width: 680, height: 560)
    }

    private func triggerExecute() {
        let pw = password
        password = "" // Clear SwiftUI TextField state immediately
        Task {
            await state.authenticateAndExecuteCurrent(password: pw)
        }
    }

    private func lineColor(_ line: String) -> Color {
        if line.hasPrefix("[MO] ✓") { return MOTheme.emerald }
        if line.hasPrefix("[MO] ⚡") || line.hasPrefix("[MO] ⚠") { return MOTheme.amber }
        if line.hasPrefix("$ ") { return MOTheme.sky }
        return Color.white.opacity(0.88)
    }
}
