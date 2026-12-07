import SwiftUI
import AppKit

public struct OnboardingView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var apiKeyInput: String = ""
    @State private var savedAPIKey: String = ""
    @State private var keySaveFeedback: String? = nil

    private var hasUnsavedAPIKey: Bool {
        state.llmConfig.provider.requiresAPIKey &&
        apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines) != savedAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func reloadDraftAPIKey(for provider: LLMProviderType) {
        let loaded = KeychainStore.loadAPIKey(for: provider)
        apiKeyInput = loaded
        savedAPIKey = loaded
        keySaveFeedback = nil
    }

    private func explicitSaveAPIKey() {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let outcome = KeychainStore.saveAPIKey(trimmed, for: state.llmConfig.provider, syncToKeychain: true)
        apiKeyInput = trimmed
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
        onboardingContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) {
                OnboardingFeedbackBubble(isChinese: l10n.isChinese)
                    .padding(.trailing, 24)
                    .padding(.bottom, 22)
            }
            .onAppear {
                reloadDraftAPIKey(for: state.llmConfig.provider)
            }
    }

    private var onboardingContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Clean Symmetric Header + Mode Switcher
                GlassCard(padding: 20) {
                    HStack(spacing: 16) {
                        MOEmblem(size: 46, interactive: true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l10n.s(.onboardingTitle))
                                .font(.title3.weight(.semibold))
                            Text(l10n.s(.onboardingSubtitle))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                state.replayIntroVideo()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "play.circle")
                                        .font(.system(size: 12, weight: .medium))
                                    Text(l10n.t("重播开场动画", "Replay Intro"))
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 11)
                                .frame(height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.primary.opacity(0.055))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.8)
                                )
                            }
                            .buttonStyle(.plain)

                            // Exact height-matched (28pt) segmented switcher aligned with Replay Intro button
                            HStack(spacing: 2) {
                                onboardingModeSegment(title: l10n.t("3 步引导", "3-Step Guide"), isActive: !state.onboardingAllInOneMode) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        state.onboardingAllInOneMode = false
                                    }
                                }
                                onboardingModeSegment(title: l10n.t("全部展开", "All Settings"), isActive: state.onboardingAllInOneMode) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        state.onboardingAllInOneMode = true
                                    }
                                }
                            }
                            .padding(2)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.055))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.8)
                            )
                        }
                    }
                }

                // Warm, Non-Forced Backup Reminder (Requirement #4)
                if !state.hasAcknowledgedBackupNotice {
                    backupWarmNoticeCard
                }

                if state.onboardingAllInOneMode {
                    // Balanced All-in-One Mode (strictly uniform equal-height sections!)
                    step1DependenciesSection
                    step2QuickAISection
                    step3IntentAndStartSection
                } else {
                    // CleanMac-Style 3-Step Progressive Guided Wizard
                    wizardStepperHeader

                    Group {
                        switch state.onboardingStep {
                        case 0:
                            step1DependenciesSection
                        case 1:
                            step2QuickAISection
                        default:
                            step3IntentAndStartSection
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: state.onboardingStep)

                    // Wizard Footer Navigation
                    HStack {
                        if state.onboardingStep > 0 {
                            Button {
                                withAnimation { state.onboardingStep -= 1 }
                            } label: {
                                Label(l10n.t("上一步", "Back"), systemImage: "chevron.left")
                            }
                            .buttonStyle(.bordered)
                        }

                        Spacer()

                        if state.onboardingStep < 2 {
                            Button(l10n.t("跳过此步", "Skip Step")) {
                                withAnimation { state.onboardingStep += 1 }
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)

                            Button {
                                withAnimation { state.onboardingStep += 1 }
                            } label: {
                                Label(l10n.t("下一步", "Next Step"), systemImage: "chevron.right")
                                    .labelStyle(.titleAndIcon)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                        } else {
                            Button {
                                state.startSafeAudit(navigateToOverview: true)
                            } label: {
                                Label(l10n.t("完成引导，开始首次安全只读体检", "Finish & Run First Safe Audit"), systemImage: "stethoscope")
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(24)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Warm Backup Reminder Banner (Non-Forced)

    private var backupWarmNoticeCard: some View {
        GlassCard(padding: 16, cornerRadius: 16) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "externaldrive.badge.timemachine")
                    .font(.title2)
                    .foregroundStyle(MOTheme.gold)
                    .frame(width: 34)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l10n.t("首次使用温馨提示：建议确认 Time Machine 或重要数据已备份", "Friendly Reminder: Confirm Time Machine or Critical Backups"))
                        .font(.subheadline.weight(.semibold))
                    Text(l10n.t(
                        "MO 的体检阶段 100% 只读，清理阶段也配备五道防误删闸门与回滚保险箱；但任何磁盘清理都存在极小概率的不可预知风险。建议在首次清理前确认重要资料已有备份（本提示非强制）。",
                        "Audits are 100% read-only and cleanup uses 5 safety guardrails + a Rollback Vault, yet any system cleanup carries minor risk. We warmly recommend having Time Machine or key backups ready (optional)."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button(l10n.t("我知道了", "Got It")) {
                    withAnimation { state.hasAcknowledgedBackupNotice = true }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    // MARK: - 3-Step Visual Stepper

    private var wizardStepperHeader: some View {
        let steps: [(Int, String, String)] = [
            (0, l10n.t("1 · 硬件探针与权限", "1 · Probes & Access"), "internaldrive"),
            (1, l10n.t("2 · AI 辅助诊断模型", "2 · AI Model Setup"), "brain"),
            (2, l10n.t("3 · 备份偏好与开检", "3 · Intent & Start"), "sparkles")
        ]

        return HStack(spacing: 12) {
            ForEach(steps, id: \.0) { idx, title, icon in
                let isCurrent = state.onboardingStep == idx
                let isPast = state.onboardingStep > idx
                Button {
                    withAnimation { state.onboardingStep = idx }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isPast ? "checkmark.circle.fill" : icon)
                            .foregroundStyle(isCurrent ? MOTheme.emerald : (isPast ? MOTheme.sky : .secondary))
                        Text(title)
                            .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                            .foregroundStyle(isCurrent ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isCurrent ? MOTheme.emerald.opacity(0.14) : Color.primary.opacity(0.04))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(isCurrent ? MOTheme.emerald.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Step 1: Dependency Auto-Fill Banner + Symmetric Twin Cards (Hardware + FDA)

    private var step1DependenciesSection: some View {
        let snap = state.dependencySnapshot
        let missingBrew = snap?.missingRecommendedFormulas ?? (state.smartctlPath == nil ? ["smartmontools"] : [])

        return VStack(alignment: .leading, spacing: 14) {
            // Completeness & New-Mac Auto-Completion Banner
            GlassCard(padding: 16, cornerRadius: 16) {
                HStack(spacing: 14) {
                    Image(systemName: missingBrew.isEmpty && state.homebrewPath != nil ? "checkmark.seal.fill" : "shippingbox.fill")
                        .font(.title2)
                        .foregroundStyle(missingBrew.isEmpty && state.homebrewPath != nil ? MOTheme.emerald : MOTheme.sky)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.t(
                            "本机环境完整度：\(snap?.completenessPercent ?? 0)%（缺失插件可随时在侧边栏「依赖与插件」补全或更新）",
                            "Environment Completeness: \(snap?.completenessPercent ?? 0)% (manage, update or uninstall anytime in Dependencies)"
                        ))
                        .font(.subheadline.weight(.semibold))

                        Text(l10n.t(
                            "新设备缺失 Homebrew 插件也不影响启动：MO 核心体检 90% 基于 macOS 原生工具，补全推荐插件后可解锁 100% 硬件寿命与深度能力。",
                            "New Macs work right away: ~90% of MO uses built-in macOS tools; installing recommended Homebrew plugins unlocks 100% hardware telemetry."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !missingBrew.isEmpty && state.homebrewPath != nil {
                        Button {
                            Task { await state.installAllMissingRecommendedDependencies() }
                        } label: {
                            if state.isDependencyBusy {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text(l10n.t("正在补全…", "Installing…"))
                                }
                            } else {
                                Label(l10n.t("一键补全缺失插件", "Auto-Install Missing"), systemImage: "arrow.down.circle.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.emerald)
                        .disabled(state.isDependencyBusy)
                    } else if state.homebrewPath == nil {
                        Button {
                            DependencyInspector.openOfficialHomebrewInstallerInTerminal()
                        } label: {
                            Label(l10n.t("引导安装 Homebrew", "Install Homebrew"), systemImage: "terminal")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.sky)
                    }

                    Button {
                        state.selectedSection = .dependencies
                    } label: {
                        Label(l10n.t("管理全部插件 →", "Manage Plugins →"), systemImage: "shippingbox")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    // Left Card: smartctl
                    GlassCard(padding: 20, fillHeight: true) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label(l10n.t("NVMe SSD SMART 探针", "NVMe SSD SMART Probe"), systemImage: "internaldrive.fill")
                                    .font(.headline)
                                Spacer()
                                statusPill(ok: state.smartctlPath != nil, okText: l10n.t("已就绪", "Ready"), warnText: l10n.t("推荐补全", "Recommended"))
                            }

                            Text(state.smartctlPath != nil
                                 ? l10n.t("已检测到 `\(state.smartctlPath!)`，可精确读取磨损百分比、SSD 温度、累计写入 TBW 与异常关机计数。", "Detected `\(state.smartctlPath!)` — exact wear %, temperature, TBW & unsafe shutdowns enabled.")
                                 : l10n.t("未检测到 `smartctl`（不影响基础体检，将自动降级使用 diskutil）。通过 Homebrew 安装 smartmontools 可解锁完整 SSD 寿命指标。", "`smartctl` not found (basic diskutil still works). Install smartmontools via Homebrew for exact wear % & TBW."))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            if state.smartctlPath == nil {
                                if state.homebrewPath != nil {
                                    HStack(spacing: 8) {
                                        Button {
                                            Task { await state.installBrewFormula("smartmontools") }
                                        } label: {
                                            if state.isInstallingSmartctl {
                                                HStack(spacing: 6) {
                                                    ProgressView().controlSize(.small)
                                                    Text(l10n.t("正在安装...", "Installing..."))
                                                }
                                            } else {
                                                Label(l10n.s(.onboardingInstallSmartctl), systemImage: "arrow.down.circle.fill")
                                            }
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(MOTheme.sky)
                                        .disabled(state.isDependencyBusy)

                                        if state.isDependencyBusy {
                                            Button(l10n.t("中止", "Cancel"), role: .destructive) {
                                                state.cancelDependencyOperation()
                                            }
                                            .buttonStyle(.bordered)
                                        }
                                    }
                                } else {
                                    Button {
                                        DependencyInspector.openOfficialHomebrewInstallerInTerminal()
                                    } label: {
                                        Label(l10n.t("先在终端安装 Homebrew", "Install Homebrew First"), systemImage: "terminal")
                                    }
                                    .buttonStyle(.bordered)
                                }
                            } else {
                                HStack {
                                    Label(l10n.t("硬件底层寿命探针工作正常", "Hardware SMART telemetry active"), systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(MOTheme.emerald)
                                    Spacer()
                                    Button(l10n.t("检查更新 / 卸载", "Update / Manage")) {
                                        state.selectedSection = .dependencies
                                    }
                                    .buttonStyle(.borderless)
                                    .font(.caption)
                                    .foregroundStyle(MOTheme.sky)
                                }
                            }
                        }
                    }

                    // Right Card: Full Disk Access
                    GlassCard(padding: 20, fillHeight: true) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label(l10n.t("完全磁盘访问权限 (FDA)", "Full Disk Access (FDA)"), systemImage: "lock.open.display")
                                    .font(.headline)
                                Spacer()
                                statusPill(ok: state.hasFullDiskAccess, okText: l10n.t("已授权", "Granted"), warnText: l10n.t("可选增强", "Optional"))
                            }

                            Text(l10n.t(
                                "授予完全磁盘访问后，MO 可只读核查时间机器备份列表、受保护容器与完整系统日志统计。即使暂不授权，依然可以流畅完成 90% 的核心审计。",
                                "Unlocks Time Machine backup metadata and protected container sizes. 90% of diagnostics still work smoothly without FDA."
                            ))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            HStack(spacing: 10) {
                                Button {
                                    state.openFullDiskAccessSettings()
                                } label: {
                                    Label(l10n.s(.onboardingOpenFDA), systemImage: "gear")
                                }
                                .buttonStyle(.bordered)

                                Button {
                                    Task { await state.refreshReadiness(checkUpdates: false) }
                                } label: {
                                    Label(l10n.t("刷新检测", "Re-check"), systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Step 2: AI Quick Config (BaseURL + Key + Fetch Models + Gemini 4 Neon Extra High + Link to Full AI Tab)

    private var step2QuickAISection: some View {
        @Bindable var bindState = state

        return GlassCard(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    Label(l10n.t("AI 辅助诊断模型配置（可选，强烈推荐）", "AI Diagnostic Model Setup (Recommended)"), systemImage: "brain.head.profile")
                        .font(.headline)
                    Spacer()
                    Button {
                        state.selectedSection = .aiForensics
                    } label: {
                        Label(l10n.t("前往「AI 辅助诊断设置」高级调优 →", "Open Full AI Diagnostic Setup →"), systemImage: "slider.horizontal.3")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                // Recommended Gemini 4 Neon + Extra High Safety Banner (Requirement #3)
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.title3)
                        .foregroundStyle(MOTheme.gold)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.t("强烈建议优先选用 Gemini 4 Neon 并开启 Extra High 推理强度", "Recommended: Gemini 4 Neon with Extra High Reasoning Effort"))
                            .font(.subheadline.weight(.semibold))
                        Text(l10n.t(
                            "macOS 内核日志关联与防误删可行性研判高度依赖模型的深层推理能力。较弱的模型或低推理强度可能误判系统文件归属并引发不可预知的数据风险。",
                            "Deep macOS log correlation and safe-deletion verification require top-tier reasoning. Weaker models or low reasoning effort risk misclassifying critical system state."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button(l10n.t("一键套用推荐", "Apply Preset")) {
                        state.applyRecommendedGeminiNeonPreset()
                        reloadDraftAPIKey(for: state.llmConfig.provider)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.gold)
                    .controlSize(.small)
                }
                .padding(12)
                .background(MOTheme.gold.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(MOTheme.gold.opacity(0.28), lineWidth: 1)
                )

                // Structured Clean 2-Column Form Grid
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                    GridRow {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l10n.t("模型提供商", "Provider")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            GlassDropdownMenu(
                                selection: state.llmConfig.provider,
                                options: LLMProviderType.allCases,
                                titleForOption: { $0.menuTitle(l10n.isChinese) },
                                isOptionDisabled: { !$0.isAvailable }
                            ) { p in
                                state.switchLLMProvider(to: p)
                                reloadDraftAPIKey(for: p)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("API Base URL").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                TextField("https://...", text: $bindState.llmConfig.baseURL)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12, design: .monospaced))
                                if let siteURL = state.llmConfig.provider.officialWebsiteURL {
                                    Button {
                                        NSWorkspace.shared.open(siteURL)
                                    } label: {
                                        Label(l10n.t("前往官网", "Website"), systemImage: "arrow.up.right.square")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                    .fixedSize()
                                    .help(siteURL.absoluteString)
                                }
                            }
                        }
                    }

                    GridRow {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(state.llmConfig.provider.requiresAPIKey ? l10n.t("API Key（点击保存后持久化 · 启动不弹窗）", "API Key (Saved on Click · Zero Launch Prompt)") : l10n.t("本地服务无需 Key", "Local — No API Key Needed"))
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
                                SecureField(state.llmConfig.provider.requiresAPIKey ? "sk-... / AIza..." : "Ollama Local", text: $apiKeyInput)
                                    .textFieldStyle(.roundedBorder)
                                    .disabled(!state.llmConfig.provider.requiresAPIKey)
                                    .onChange(of: apiKeyInput) { _, _ in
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
                                Text(l10n.t("选择模型（支持拉取列表或手填）", "Model (Fetch List or Type)")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    Task {
                                        await state.fetchAvailableModels(apiKey: apiKeyInput)
                                        savedAPIKey = KeychainStore.loadAPIKey(for: state.llmConfig.provider)
                                    }
                                } label: {
                                    if state.isFetchingModels {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Label(l10n.t("拉取模型列表", "Fetch Models"), systemImage: "arrow.triangle.2.circlepath")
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
                                        ForEach(state.fetchedModels.prefix(40), id: \.self) { m in
                                            Button(m) { state.llmConfig.model = m }
                                        }
                                    } label: {
                                        Label(l10n.t("列表 (\(state.fetchedModels.count))", "Pick (\(state.fetchedModels.count))"), systemImage: "chevron.down.circle")
                                            .font(.caption)
                                    }
                                    .menuStyle(.borderedButton)
                                    .fixedSize()
                                }
                            }
                        }
                    }
                }

                // Reasoning Effort Picker
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(l10n.t("推理强度 (Reasoning Effort)", "Reasoning Effort"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !state.llmConfig.reasoningEffort.isRecommendedForSystemAudit {
                            Label(l10n.t("当前推理强度偏低，系统日志研判建议开启 High 或 Extra High", "Low reasoning effort — High or Extra High is recommended for system safety"), systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(MOTheme.amber)
                        }
                    }
                    Picker("Reasoning", selection: $bindState.llmConfig.reasoningEffort) {
                        ForEach(ReasoningEffort.allCases) { effort in
                            Text(effort.shortLabel).tag(effort)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                // Quick Connectivity Test (with breathing icon cue) + Clear Config
                HStack(spacing: 10) {
                    BreathingConnectivityButton(
                        title: l10n.t("测试连通性", "Test Connection"),
                        shouldBreathe: state.shouldBreatheConnectivity(apiKey: apiKeyInput),
                        isTesting: state.isTestingAIConnection,
                        isVerified: state.isConnectionVerified(apiKey: apiKeyInput)
                    ) {
                        Task {
                            await state.testAIConnection(apiKey: apiKeyInput)
                            savedAPIKey = KeychainStore.loadAPIKey(for: state.llmConfig.provider)
                        }
                    }

                    Button(role: .destructive) {
                        state.clearCurrentAIConfig()
                        apiKeyInput = ""
                        savedAPIKey = ""
                        keySaveFeedback = nil
                    } label: {
                        Label(l10n.t("清空配置", "Clear Config"), systemImage: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()
                }

                if let status = state.fetchModelsStatus {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(status.hasPrefix("✓") ? MOTheme.emerald : MOTheme.amber)
                }
                if let conn = state.aiConnectionStatus {
                    Text(conn)
                        .font(.caption)
                        .foregroundStyle(conn.hasPrefix("✓") ? MOTheme.emerald : MOTheme.amber)
                }
                if let feedback = keySaveFeedback {
                    Text(feedback)
                        .font(.caption2)
                        .foregroundStyle(feedback.hasPrefix("✓") ? MOTheme.emerald : .secondary)
                }
            }
        }
    }

    // MARK: - Step 3: Intent Profile & Final Launch

    private var step3IntentAndStartSection: some View {
        @Bindable var bindState = state

        return GlassCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Label(l10n.t("个性化习惯校准（反焦虑评分基准）", "Workflow Intent Calibration (Anti-Anxiety Rubric)"), systemImage: "leaf.fill")
                    .font(.headline)
                    .foregroundStyle(MOTheme.emerald)

                Toggle(l10n.t("我需要保留多套远程桌面作为断线冗余（不对多远控本身扣分，仅检测异常 fork 风暴）", "I intentionally keep multiple remote desktop tools for redundancy"), isOn: $bindState.intentProfile.keepMultipleRemoteTools)
                Toggle(l10n.t("这台 Mac 作为常驻主机允许通宵不休眠（sleep=0 属正常，仅排查异常写盘与音频泄漏）", "This Mac runs 24/7 as a workstation/server (sleep=0 is intentional)"), isOn: $bindState.intentProfile.allowAlwaysAwakeServer)

                Divider()

                HStack {
                    Text(l10n.t("全部设置均随时可在左侧「首次引导与依赖」或「AI 辅助诊断设置」中修改。", "All preferences remain editable anytime in Onboarding or AI Diagnostic Setup."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if state.onboardingAllInOneMode {
                        Button {
                            state.startSafeAudit(navigateToOverview: true)
                        } label: {
                            Label(l10n.s(.runSafeAudit), systemImage: "stethoscope")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MOTheme.emerald)
                    }
                }
            }
        }
    }

    private func onboardingModeSegment(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? .white : .primary.opacity(0.78))
                .padding(.horizontal, 11)
                .frame(height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isActive ? Color.accentColor : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func statusPill(ok: Bool, okText: String, warnText: String) -> some View {
        Text(ok ? okText : warnText)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background((ok ? MOTheme.emerald : MOTheme.amber).opacity(0.16), in: Capsule())
            .foregroundStyle(ok ? MOTheme.emerald : MOTheme.amber)
    }
}

// MARK: - Floating Feedback Bubble (Hover-to-Expand X & Mail Satellite Bubbles)

private struct OnboardingFeedbackBubble: View {
    let isChinese: Bool
    @Environment(\.colorScheme) private var scheme

    @State private var isExpanded: Bool = false
    @State private var isHoveringContainer: Bool = false
    @State private var hoveredChannel: FeedbackChannel? = nil
    @State private var collapseTask: Task<Void, Never>? = nil
    @State private var cursorPushed: Bool = false

    private enum FeedbackChannel {
        case x
        case mail
    }

    private static let xURL = URL(string: "https://x.com/lipeng0820")!

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            if isExpanded {
                satelliteBubbleRow(
                    channel: .x,
                    label: isChinese ? "在 X 上联系我" : "Follow on X",
                    subtitle: "@lipeng0820",
                    gradient: LinearGradient(
                        colors: scheme == .dark
                            ? [Color(red: 0.16, green: 0.18, blue: 0.22), Color(red: 0.09, green: 0.10, blue: 0.13)]
                            : [Color(red: 0.13, green: 0.15, blue: 0.19), Color(red: 0.05, green: 0.07, blue: 0.09)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    glow: Color.black.opacity(scheme == .dark ? 0.45 : 0.22)
                ) {
                    XBrandLogoShape()
                        .fill(Color.white, style: FillStyle(eoFill: true))
                        .frame(width: 16, height: 16)
                } action: {
                    NSWorkspace.shared.open(Self.xURL)
                }
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.72, anchor: .bottomTrailing).combined(with: .opacity).combined(with: .offset(y: 12)),
                    removal: .scale(scale: 0.80, anchor: .bottomTrailing).combined(with: .opacity)
                ))

                satelliteBubbleRow(
                    channel: .mail,
                    label: isChinese ? "发送反馈邮件" : "Email Feedback",
                    subtitle: "【MO问题反馈】",
                    gradient: LinearGradient(
                        colors: [Color(red: 0.18, green: 0.42, blue: 1.0), Color(red: 0.22, green: 0.74, blue: 0.97)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    glow: Color(red: 0.18, green: 0.56, blue: 1.0).opacity(0.32)
                ) {
                    Image(systemName: "envelope.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                } action: {
                    openFeedbackMail()
                }
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.76, anchor: .bottomTrailing).combined(with: .opacity).combined(with: .offset(y: 8)),
                    removal: .scale(scale: 0.82, anchor: .bottomTrailing).combined(with: .opacity)
                ))
            }

            // Primary Floating Feedback Orb (custom MO speech-bubble visor glyph)
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.08, green: 0.80, blue: 0.72),
                                Color(red: 0.14, green: 0.56, blue: 0.96)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 46, height: 46)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.68), Color.white.opacity(0.16)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.15
                            )
                    )
                    .shadow(
                        color: Color(red: 0.10, green: 0.62, blue: 0.90).opacity(isExpanded ? 0.46 : 0.30),
                        radius: isExpanded ? 14 : 9,
                        y: isExpanded ? 5 : 4
                    )

                MOFeedbackLogoGlyph(isExpanded: isExpanded)
                    .frame(width: 24, height: 24)
            }
            .scaleEffect(isExpanded ? 1.06 : 1.0)
            .contentShape(Circle())
            .help(isChinese ? "悬停联系作者与反馈问题" : "Hover to send feedback via X or Email")
            .onTapGesture {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                    isExpanded.toggle()
                }
            }
        }
        .padding(.top, isExpanded ? 6 : 0)
        .padding(.leading, isExpanded ? 6 : 0)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHoveringContainer = hovering
            collapseTask?.cancel()
            if hovering {
                if !cursorPushed {
                    NSCursor.pointingHand.push()
                    cursorPushed = true
                }
                withAnimation(.spring(response: 0.30, dampingFraction: 0.76)) {
                    isExpanded = true
                }
            } else {
                if cursorPushed {
                    NSCursor.pop()
                    cursorPushed = false
                }
                collapseTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 170_000_000)
                    guard !Task.isCancelled, !isHoveringContainer else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        isExpanded = false
                        hoveredChannel = nil
                    }
                }
            }
        }
        .onDisappear {
            collapseTask?.cancel()
            if cursorPushed {
                NSCursor.pop()
                cursorPushed = false
            }
        }
    }

    private func satelliteBubbleRow<Icon: View>(
        channel: FeedbackChannel,
        label: String,
        subtitle: String,
        gradient: LinearGradient,
        glow: Color,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredChannel == channel
        return Button(action: action) {
            HStack(spacing: 9) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(label)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(scheme == .dark ? Color(red: 0.11, green: 0.14, blue: 0.20).opacity(0.94) : Color.white.opacity(0.92))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            isHovered ? MOTheme.sky.opacity(0.55) : Color.primary.opacity(scheme == .dark ? 0.14 : 0.09),
                            lineWidth: 0.9
                        )
                )
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.28 : 0.09), radius: 8, y: 3)

                ZStack {
                    Circle()
                        .fill(gradient)
                        .frame(width: 40, height: 40)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(isHovered ? 0.72 : 0.35), lineWidth: 1)
                        )
                        .shadow(color: glow, radius: isHovered ? 10 : 6, y: 3)
                    icon()
                }
                .scaleEffect(isHovered ? 1.09 : 1.0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isHovered)
        .onHover { hovering in
            hoveredChannel = hovering ? channel : (hoveredChannel == channel ? nil : hoveredChannel)
        }
    }

    private func openFeedbackMail() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "lipeng0820@gmail.com"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let body = isChinese
            ? "你好，我在使用 MO-Clean（摸可零）v\(appVersion) 时想反馈以下问题或建议：\n\n• macOS 版本：\(osVersion)\n• 具体描述：\n"
            : "Hi! Feedback for MO-Clean v\(appVersion):\n\n• macOS: \(osVersion)\n• Details:\n"
        components.queryItems = [
            URLQueryItem(name: "subject", value: "【MO问题反馈】"),
            URLQueryItem(name: "body", value: body)
        ]
        if let url = components.url {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Custom-drawn MO feedback icon: sleek white speech bubble carrying MO's signature twin glowing eyes visor.
private struct MOFeedbackLogoGlyph: View {
    let isExpanded: Bool

    var body: some View {
        ZStack {
            SpeechBubbleShape()
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.10), radius: 1.5, y: 1)

            // Signature mini MO visor inside the speech bubble
            Capsule(style: .continuous)
                .fill(Color(red: 0.06, green: 0.13, blue: 0.24))
                .frame(width: 14.5, height: 7.4)
                .offset(y: -1.4)

            HStack(spacing: 3.4) {
                Capsule(style: .continuous)
                    .fill(Color(red: 0.34, green: 0.96, blue: 0.92))
                    .frame(width: 3.3, height: isExpanded ? 4.0 : 3.1)
                Capsule(style: .continuous)
                    .fill(Color(red: 0.34, green: 0.96, blue: 0.92))
                    .frame(width: 3.3, height: isExpanded ? 4.0 : 3.1)
            }
            .offset(y: -1.4)
            .animation(.spring(response: 0.26, dampingFraction: 0.72), value: isExpanded)
        }
    }
}

/// Smooth rounded chat-bubble silhouette with a crisp bottom-right tail.
private struct SpeechBubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let bubbleRect = CGRect(x: rect.minX + w * 0.05, y: rect.minY + h * 0.08, width: w * 0.90, height: h * 0.72)
        var p = Path(roundedRect: bubbleRect, cornerRadius: bubbleRect.height * 0.40, style: .continuous)

        // Subtle curved pointer tail at bottom-right
        p.move(to: CGPoint(x: rect.minX + w * 0.62, y: bubbleRect.maxY - 1.5))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + w * 0.87, y: rect.maxY - h * 0.06),
            control: CGPoint(x: rect.minX + w * 0.74, y: rect.maxY - h * 0.05)
        )
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + w * 0.80, y: bubbleRect.maxY - 3.5),
            control: CGPoint(x: rect.minX + w * 0.84, y: bubbleRect.maxY + 1.2)
        )
        p.closeSubpath()
        return p
    }
}

/// Official geometric X (formerly Twitter) brand mark vector shape (24×24 normalized).
private struct XBrandLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var p = Path()
        // Outer outline + inner counter using even-odd fill or two crisp polygons:
        // Stroke-bar 1 (top-right to bottom-left thin solid slash)
        p.move(to: pt(18.244, 2.25))
        p.addLine(to: pt(21.552, 2.25))
        p.addLine(to: pt(14.325, 10.51))
        p.addLine(to: pt(22.827, 21.75))
        p.addLine(to: pt(16.17, 21.75))
        p.addLine(to: pt(10.956, 14.933))
        p.addLine(to: pt(4.99, 21.75))
        p.addLine(to: pt(1.68, 21.75))
        p.addLine(to: pt(9.41, 12.915))
        p.addLine(to: pt(1.254, 2.25))
        p.addLine(to: pt(8.08, 2.25))
        p.addLine(to: pt(12.793, 8.481))
        p.closeSubpath()

        // Inner hollow parallelogram cutout (drawn counter-clockwise for non-zero winding!)
        p.move(to: pt(17.083, 19.77))
        p.addLine(to: pt(5.326, 4.126))
        p.addLine(to: pt(7.159, 4.126))
        p.addLine(to: pt(18.916, 19.77))
        p.closeSubpath()

        return p
    }
}
