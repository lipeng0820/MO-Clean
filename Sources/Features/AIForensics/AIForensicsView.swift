import SwiftUI
import AppKit

/// Dedicated "AI 辅助诊断设置" (AI Diagnostic Setup) power center:
/// Full Base URL / API Key / Live Model-List Fetch / Gemini 4 Neon + Extra High Reasoning Effort /
/// Timeout / Privacy PII Redaction + Custom Keywords / Deep Diagnosis & Contextual Q&A.
public struct AIForensicsView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var chatInput: String = ""
    @State private var apiKeyDraft: String = ""
    @State private var savedAPIKey: String = ""
    @State private var keySaveFeedback: String? = nil

    private var hasUnsavedAPIKey: Bool {
        state.llmConfig.provider.requiresAPIKey &&
        apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines) != savedAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func reloadDraftAPIKey(for provider: LLMProviderType) {
        let loaded = KeychainStore.loadAPIKey(for: provider)
        apiKeyDraft = loaded
        savedAPIKey = loaded
        keySaveFeedback = nil
    }

    private func explicitSaveAPIKey() {
        let trimmed = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let outcome = KeychainStore.saveAPIKey(trimmed, for: state.llmConfig.provider, syncToKeychain: true)
        apiKeyDraft = trimmed
        savedAPIKey = trimmed
        switch outcome {
        case .savedLocalAndKeychain:
            keySaveFeedback = l10n.t("✓ 密钥已本地加密保存，并已同步至 macOS 钥匙串（直至手动清空）", "✓ Saved to encrypted local vault & synced to macOS Keychain")
        case .savedLocalOnly:
            keySaveFeedback = l10n.t("✓ 密钥已加密保存至本地保险箱（未写入系统钥匙串）", "✓ Saved to encrypted local vault (Keychain sync skipped)")
        case .cleared:
            keySaveFeedback = l10n.t("已清空当前提供商的本地密钥", "Cleared saved API key for this provider")
        }
    }

    public var body: some View {
        @Bindable var bindState = state

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header & Recommended Gemini 4 Neon + Extra High Card
                GlassCard(padding: 20) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Label(l10n.s(.navAIForensics), systemImage: "brain.head.profile")
                                .font(.title3.weight(.semibold))
                            Spacer()
                            Button {
                                state.applyRecommendedGeminiNeonPreset()
                                reloadDraftAPIKey(for: state.llmConfig.provider)
                            } label: {
                                Label(l10n.t("推荐预设：Gemini 4 Neon + Extra High", "Recommended: Gemini 4 Neon + Extra High"), systemImage: "sparkles")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.gold)
                            .controlSize(.small)
                        }

                        // Slim 1-line Safety Advisory Strip (keeps focus on mode selection without banner stacking)
                        HStack(spacing: 8) {
                            Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(MOTheme.gold)
                            Text(l10n.t(
                                "推荐 Gemini 4 Neon + Extra High 推理强度：精准识别 macOS 进程树与快照归属，避免弱模型误判清理风险。",
                                "Recommended: Gemini 4 Neon + Extra High reasoning to prevent unsafe misjudgment on macOS system trees."
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(MOTheme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(MOTheme.gold.opacity(0.22), lineWidth: 0.8)
                        )

                        // Mutually Exclusive Side-by-Side Mode Switcher (Active = Luminous, Inactive = Softly Dimmed)
                        let apiProvForSummary = state.llmConfig.provider.usesLocalACPHarness ? state.lastAPIProvider : state.llmConfig.provider
                        let apiSavedKeyForSummary = !KeychainStore.loadAPIKey(for: apiProvForSummary).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        let apiModelForSummary = state.llmConfig.provider.usesLocalACPHarness
                            ? (state.providerProfiles[apiProvForSummary.rawValue]?.model ?? apiProvForSummary.defaultModel)
                            : state.llmConfig.model

                        AIConnectionModeSelector(
                            isAntigravitySelected: state.llmConfig.provider.usesLocalACPHarness,
                            antigravityStatus: state.antigravityStatus,
                            apiProvider: apiProvForSummary,
                            apiHasSavedKey: apiSavedKeyForSummary,
                            apiModelName: apiModelForSummary,
                            onSelectAntigravity: {
                                Task { await state.selectAIModeAntigravity() }
                            },
                            onSelectAPI: {
                                state.selectAIModeAPI()
                                reloadDraftAPIKey(for: state.llmConfig.provider)
                            }
                        )

                        // Single Focused Configuration Stage (NEVER shows Antigravity & API forms at the same time)
                        if state.llmConfig.provider.usesLocalACPHarness {
                            AntigravityActiveConfigPanel(
                                status: state.antigravityStatus,
                                model: $bindState.llmConfig.model,
                                fetchedModels: state.fetchedModels,
                                isFetchingModels: state.isFetchingModels,
                                onConnectOrRetry: {
                                    Task { await state.connectAntigravityNeonPreset() }
                                },
                                onRefreshStatus: {
                                    Task { await state.refreshAntigravityStatus(force: true) }
                                },
                                onFetchModels: {
                                    Task { await state.fetchAvailableModels(apiKey: "") }
                                },
                                onOpenTerminalLogin: {
                                    state.openAntigravityTerminalLogin()
                                }
                            )
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                ProviderOfficialWebsiteStrip(
                                    provider: state.llmConfig.provider,
                                    hasAPIKey: !apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                )

                                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                                    GridRow {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(l10n.t("模型提供商 (Provider)", "Provider")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                            GlassDropdownMenu(
                                                selection: state.llmConfig.provider,
                                                options: LLMProviderType.apiAndOllamaProviders,
                                                titleForOption: { $0.menuTitle(l10n.isChinese) },
                                                isOptionDisabled: { !$0.isAvailable }
                                            ) { p in
                                                state.switchLLMProvider(to: p)
                                                reloadDraftAPIKey(for: p)
                                            }
                                        }

                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("API Base URL").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                            TextField("https://...", text: $bindState.llmConfig.baseURL)
                                                .textFieldStyle(.roundedBorder)
                                                .font(.system(size: 12, design: .monospaced))
                                        }
                                    }

                                    GridRow {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(state.llmConfig.provider.requiresAPIKey ? l10n.t("API Key（点击保存后持久化 · 启动不弹窗）", "API Key (Saved on Click · Zero Launch Prompt)") : l10n.t("本地 Ollama（无需 API Key）", "Local Ollama (No API Key)"))
                                                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                                if hasUnsavedAPIKey {
                                                    Text(l10n.t("未保存", "Unsaved"))
                                                        .font(.system(size: 10, weight: .semibold))
                                                        .foregroundStyle(MOTheme.amber)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 1)
                                                        .background(MOTheme.amber.opacity(0.14), in: Capsule())
                                                }
                                            }
                                            HStack(spacing: 8) {
                                                SecureField(state.llmConfig.provider.requiresAPIKey ? "sk-... / AIza..." : "Local 127.0.0.1:11434", text: $apiKeyDraft)
                                                    .textFieldStyle(.roundedBorder)
                                                    .disabled(!state.llmConfig.provider.requiresAPIKey)
                                                    .onChange(of: apiKeyDraft) { _, _ in
                                                        if hasUnsavedAPIKey {
                                                            keySaveFeedback = nil
                                                        }
                                                    }
                                                if state.llmConfig.provider.requiresAPIKey {
                                                    if hasUnsavedAPIKey {
                                                        Button(l10n.t("保存密钥", "Save Key")) {
                                                            explicitSaveAPIKey()
                                                        }
                                                        .buttonStyle(.borderedProminent)
                                                        .tint(MOTheme.sky)
                                                    } else {
                                                        Button(l10n.t("保存密钥", "Save Key")) {
                                                            explicitSaveAPIKey()
                                                        }
                                                        .buttonStyle(.bordered)
                                                    }
                                                }
                                            }
                                        }

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(l10n.t("模型选择 (Model ID)", "Model Selection")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                                Spacer()
                                                Button {
                                                    Task {
                                                        await state.fetchAvailableModels(apiKey: apiKeyDraft)
                                                        savedAPIKey = KeychainStore.loadAPIKey(for: state.llmConfig.provider)
                                                    }
                                                } label: {
                                                    if state.isFetchingModels {
                                                        ProgressView().controlSize(.mini)
                                                    } else {
                                                        Label(l10n.t("拉取 Model List", "Fetch Model List"), systemImage: "arrow.triangle.2.circlepath")
                                                            .font(.caption2.weight(.semibold))
                                                    }
                                                }
                                                .buttonStyle(.borderless)
                                                .foregroundStyle(MOTheme.sky)
                                                .disabled(state.isFetchingModels)
                                            }

                                            HStack(spacing: 8) {
                                                TextField("gemini-4-neon", text: $bindState.llmConfig.model)
                                                    .textFieldStyle(.roundedBorder)
                                                    .font(.system(size: 12, design: .monospaced))

                                                if !state.fetchedModels.isEmpty {
                                                    Menu {
                                                        ForEach(state.fetchedModels.prefix(60), id: \.self) { m in
                                                            Button(m) { state.llmConfig.model = m }
                                                        }
                                                    } label: {
                                                        Label(l10n.t("选择 (\(state.fetchedModels.count))", "List (\(state.fetchedModels.count))"), systemImage: "chevron.down.circle")
                                                            .font(.caption)
                                                    }
                                                    .menuStyle(.borderedButton)
                                                    .fixedSize()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        // Reasoning Effort + Timeout Row
                        HStack(alignment: .top, spacing: 18) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(l10n.t("推理强度 (Reasoning Effort)", "Reasoning Effort"))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    if !state.llmConfig.reasoningEffort.isRecommendedForSystemAudit {
                                        Text(l10n.t("· 风险提示：建议开启 High / Extra High", "· Caution: High / Extra High recommended"))
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(MOTheme.amber)
                                    }
                                }
                                Picker("Reasoning", selection: $bindState.llmConfig.reasoningEffort) {
                                    ForEach(ReasoningEffort.allCases) { eff in
                                        Text(eff.shortLabel).tag(eff)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text(l10n.t("超时上限：\(state.llmConfig.requestTimeoutSeconds) 秒", "Timeout: \(state.llmConfig.requestTimeoutSeconds)s"))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Stepper("", value: $bindState.llmConfig.requestTimeoutSeconds, in: 30...240, step: 15)
                                    .labelsHidden()
                            }
                            .frame(width: 140, alignment: .leading)
                        }

                        // Action Buttons Row
                        HStack(spacing: 12) {
                            Button {
                                Task { await state.runDeepAIAnalysis(apiKeyOverride: apiKeyDraft) }
                            } label: {
                                if state.isRunningAI {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text(l10n.t("正在深度推理...", "Analyzing..."))
                                    }
                                } else {
                                    Label(l10n.t("启动 AI 辅助深度诊断", "Run AI Deep Diagnosis"), systemImage: "sparkles")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                            .disabled(state.currentSnapshot == nil || state.isRunningAI)

                            BreathingConnectivityButton(
                                title: l10n.t("测试连通性", "Test Connection"),
                                shouldBreathe: state.shouldBreatheConnectivity(apiKey: apiKeyDraft),
                                isTesting: state.isTestingAIConnection,
                                isVerified: state.isConnectionVerified(apiKey: apiKeyDraft)
                            ) {
                                Task {
                                    await state.testAIConnection(apiKey: apiKeyDraft)
                                    savedAPIKey = KeychainStore.loadAPIKey(for: state.llmConfig.provider)
                                }
                            }

                            Button {
                                state.showPayloadPreview.toggle()
                            } label: {
                                Label(
                                    state.showPayloadPreview ? l10n.t("收起脱敏数据预览", "Hide Payload") : l10n.t("预览发送的脱敏数据", "Inspect Payload"),
                                    systemImage: "eye"
                                )
                            }
                            .buttonStyle(.bordered)
                            .disabled(state.currentSnapshot == nil)

                            Spacer()

                            if !state.llmConfig.provider.usesLocalACPHarness {
                                Button(role: .destructive) {
                                    state.clearCurrentAIConfig()
                                    apiKeyDraft = ""
                                    savedAPIKey = ""
                                    keySaveFeedback = nil
                                } label: {
                                    Label(l10n.t("清空配置", "Clear Config"), systemImage: "trash")
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        if let feedback = keySaveFeedback {
                            Text(feedback)
                                .font(.caption2)
                                .foregroundStyle(feedback.hasPrefix("✓") ? MOTheme.emerald : .secondary)
                        }
                        if let st = state.fetchModelsStatus {
                            Text(st).font(.caption).foregroundStyle(st.hasPrefix("✓") ? MOTheme.emerald : MOTheme.amber)
                        }
                        if let conn = state.aiConnectionStatus {
                            Text(conn).font(.caption).foregroundStyle(conn.hasPrefix("✓") ? MOTheme.emerald : MOTheme.coral)
                        }
                        if let err = state.aiErrorMessage {
                            Text("⚠ \(err)").font(.caption).foregroundStyle(MOTheme.coral)
                        }
                    }
                }

                // Privacy Redaction Settings Card
                GlassCard(padding: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(l10n.t("隐私脱敏与安全边界", "Privacy Redaction & Safety Boundary"), systemImage: "lock.shield")
                                .font(.headline)
                            Spacer()
                            Toggle(l10n.t("发送前自动脱敏 PII（用户名 / IP / 邮箱）", "Auto-Redact PII (User / IP / Email)"), isOn: $bindState.llmConfig.redactSensitiveFields)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }

                        HStack(spacing: 10) {
                            Text(l10n.t("额外自定义脱敏词（逗号分隔）：", "Custom Redaction Keywords:"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField(l10n.t("例如：公司名, 私有项目名, 内网域名", "e.g. CompanyName, SecretRepo, InternalHost"), text: $bindState.llmConfig.customRedactionKeywords)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                        }

                        if state.showPayloadPreview, let snap = state.currentSnapshot {
                            let jsonText = PrivacyRedactor.buildRedactedAuditJSON(
                                from: snap,
                                redactEnabled: state.llmConfig.redactSensitiveFields,
                                extraKeywords: state.llmConfig.customRedactionKeywords
                            )
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(l10n.t("即将发送的结构化脱敏 JSON 预览", "Exact Redacted JSON Payload Preview"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MOTheme.emerald)
                                    Spacer()
                                    Text("\(jsonText.utf8.count) bytes")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                ScrollView {
                                    Text(jsonText)
                                        .font(.system(size: 11, design: .monospaced))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(height: 190)
                                .padding(10)
                                .background(Color.black.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }

                // Deep AI Synthesis Output
                if !state.aiDeepReport.isEmpty {
                    GlassCard(padding: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(l10n.t("AI 辅助深度诊断报告（\(state.llmConfig.model) · \(state.llmConfig.reasoningEffort.shortLabel)）", "AI Diagnostic Synthesis (\(state.llmConfig.model) · \(state.llmConfig.reasoningEffort.shortLabel))"), systemImage: "doc.richtext")
                                .font(.headline)
                            MOMarkdownView(state.aiDeepReport, fontSize: 13, accentColor: MOTheme.emerald, blockSpacing: 8)
                        }
                    }
                }

                // Contextual Interactive Q&A
                GlassCard(padding: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(l10n.t("基于本次体检快照的上下文追问", "Contextual Q&A on Current Audit Snapshot"), systemImage: "bubble.left.and.bubble.right")
                            .font(.headline)

                        if state.aiChatMessages.isEmpty {
                            Text(l10n.t("例如提问：“我必须保留多套远控，如何避免进程风暴？” 或 “哪个自启项可以放心删？”", "Example: \"I need multiple remote tools — how do I stop the fork storm without uninstalling them?\""))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(state.aiChatMessages) { msg in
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
                                                MOMarkdownView(msg.text, fontSize: 13, accentColor: MOTheme.emerald, blockSpacing: 7)
                                            }
                                        }
                                        .padding(12)
                                        .background(
                                            (msg.isUser ? MOTheme.sky.opacity(0.16) : Color.primary.opacity(0.06)),
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        )
                                        if !msg.isUser { Spacer(minLength: 48) }
                                    }
                                }
                            }
                        }

                        HStack {
                            TextField(l10n.t("输入你的疑问，按回车发送...", "Ask a question about your Mac..."), text: $chatInput)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { sendChat() }
                            Button(l10n.t("发送", "Send")) { sendChat() }
                                .buttonStyle(.borderedProminent)
                                .tint(MOTheme.sky)
                                .disabled(chatInput.trimmingCharacters(in: .whitespaces).isEmpty || state.currentSnapshot == nil || state.isRunningAI)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1020)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .onAppear {
            reloadDraftAPIKey(for: state.llmConfig.provider)
        }
    }

    private func sendChat() {
        let q = chatInput
        chatInput = ""
        Task { await state.sendAIChatMessage(q, apiKeyOverride: apiKeyDraft) }
    }
}
