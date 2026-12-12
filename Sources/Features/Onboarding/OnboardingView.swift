import SwiftUI
import AppKit

public struct OnboardingView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var apiKeyInput: String = ""
    @State private var savedAPIKey: String = ""
    @State private var keySaveFeedback: String? = nil
    @State private var viewportHeight: CGFloat = 700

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
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear { viewportHeight = geo.size.height }
                        .onChange(of: geo.size.height) { _, newH in viewportHeight = newH }
                }
            )
            .overlay(alignment: .bottomTrailing) {
                OnboardingFeedbackBubble(availableHeight: viewportHeight)
                    .padding(.trailing, 24)
            }
            .onAppear {
                reloadDraftAPIKey(for: state.llmConfig.provider)
                state.refreshSystemPermissions()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                state.refreshSystemPermissions()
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
                    step1PermissionsSection
                    step2QuickAISection
                    step3IntentAndStartSection
                } else {
                    // CleanMac-Style 3-Step Progressive Guided Wizard
                    wizardStepperHeader

                    Group {
                        switch state.onboardingStep {
                        case 0:
                            step1PermissionsSection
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
            (0, l10n.t("1 · 系统隐私授权", "1 · System Permissions"), "lock.shield"),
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

    // MARK: - Step 1: Unified macOS System Privacy Permissions Hub (Drag-to-Grant + All TCC Scopes)

    private var step1PermissionsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Industry Best-Practice Interactive Drag-and-Drop Banner (CleanMyMac / Pearcleaner / DaisyDisk pattern)
            GlassCard(padding: 18, cornerRadius: 16) {
                HStack(alignment: .center, spacing: 16) {
                    DraggableMOAppIconTile()

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(l10n.t("快速授权技巧：直接拖入 MO.app 图标到系统设置", "Quick Grant Tip: Drag MO.app Directly into System Settings"))
                                .font(.subheadline.weight(.semibold))
                            statusPill(
                                ok: state.hasFullDiskAccess,
                                okText: l10n.t("完全磁盘访问已就绪", "FDA Active"),
                                warnText: l10n.t("待授权增强", "Optional Setup")
                            )
                        }
                        Text(l10n.t(
                            "macOS 默认不会在「完全磁盘访问」或「App 管理」列表里自动列出未授权应用。点击下方任一「打开设置」按钮后，直接按住左侧 MO 图标拖进系统设置列表并打开开关即可；切回本窗口将自动刷新授权状态。",
                            "macOS hides ungranted apps from Privacy lists by default. Click any Open Settings button below, then drag the MO icon on the left straight into the System Settings list and toggle it on — status refreshes automatically when you return."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            Button {
                                state.revealMOAppInFinder()
                            } label: {
                                Label(l10n.t("在 Finder 中定位 MO.app", "Reveal MO.app in Finder"), systemImage: "folder")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button {
                                state.copyMOAppBundlePath()
                            } label: {
                                Label(
                                    state.appPathCopiedNotice ? l10n.t("✓ 已复制应用路径", "✓ App Path Copied") : l10n.t("复制路径 (⌘⇧G 粘贴)", "Copy Path (⌘⇧G)"),
                                    systemImage: state.appPathCopiedNotice ? "checkmark" : "doc.on.doc"
                                )
                                .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button {
                                state.refreshSystemPermissions()
                            } label: {
                                Label(l10n.t("刷新状态", "Re-check"), systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(MOTheme.sky)
                        }
                        .padding(.top, 2)
                    }

                    Spacer(minLength: 0)
                }
            }

            // Unified 2×2 macOS Privacy & Security Permission Matrix
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    // 1. Full Disk Access (Privacy_AllFiles)
                    permissionCard(
                        icon: "lock.open.display",
                        iconColor: MOTheme.emerald,
                        title: l10n.t("完全磁盘访问权限", "Full Disk Access"),
                        badgeOK: state.hasFullDiskAccess,
                        badgeOKText: l10n.t("已授权", "Granted"),
                        badgeWarnText: l10n.t("强烈推荐", "Recommended"),
                        description: l10n.t(
                            "用于只读核查 Time Machine 快照、系统诊断/写盘日志（/Library/Logs/DiagnosticReports）、受保护容器与全盘空间扫描。暂不授权也可完成约 90% 的基础检测。",
                            "Enables read-only inspection of Time Machine snapshots, system write logs (/Library/Logs/DiagnosticReports), protected containers, and full disk visualization."
                        ),
                        buttonTitle: l10n.t("打开「完全磁盘访问」设置", "Open Full Disk Access"),
                        prominent: !state.hasFullDiskAccess
                    ) {
                        state.openFullDiskAccessSettings()
                    }

                    // 2. App Management (Privacy_AppBundles)
                    permissionCard(
                        icon: "app.badge.checkmark",
                        iconColor: MOTheme.sky,
                        title: l10n.t("App 管理权限", "App Management"),
                        badgeOK: false,
                        badgeOKText: l10n.t("已配置", "Configured"),
                        badgeWarnText: l10n.t("扫描软件推荐", "For App Cleanup"),
                        description: l10n.t(
                            "在「文件清理」中扫描 /Applications 软件体积、将废弃 App 安全移入系统回收站或管理软件本体时，macOS 会要求此项授权。可直接把上方 MO 图标拖入该列表。",
                            "Required by macOS when scanning /Applications bundles, trashing unused apps in File Cleaner, or updating application bundles. Drag the MO icon above into this list."
                        ),
                        buttonTitle: l10n.t("打开「App 管理」设置", "Open App Management"),
                        prominent: false
                    ) {
                        state.openAppManagementSettings()
                    }
                }

                GridRow {
                    // 3. Files & Folders (Privacy_FilesAndFolders)
                    permissionCard(
                        icon: "folder.badge.gearshape",
                        iconColor: MOTheme.gold,
                        title: l10n.t("文件和文件夹", "Files & Folders"),
                        badgeOK: state.hasFullDiskAccess,
                        badgeOKText: l10n.t("已由全盘访问覆盖", "Covered by FDA"),
                        badgeWarnText: l10n.t("按需弹窗授权", "Prompted on Scan"),
                        description: l10n.t(
                            "用于扫描「桌面」「文稿」「下载」及外接磁盘卷（/Volumes/*）的占用情况与跨卷防误删核验。若已授予「完全磁盘访问」，系统会自动涵盖此项，无需重复开启。",
                            "Used to scan Desktop, Documents, Downloads, and external /Volumes/* drives. Automatically covered once Full Disk Access is granted."
                        ),
                        buttonTitle: l10n.t("打开「文件和文件夹」设置", "Open Files & Folders"),
                        prominent: false
                    ) {
                        state.openFilesAndFoldersSettings()
                    }

                    // 4. Automation (Privacy_Automation)
                    permissionCard(
                        icon: "terminal.fill",
                        iconColor: Color.secondary,
                        title: l10n.t("自动化（终端）", "Automation (Terminal)"),
                        badgeOK: state.homebrewPath != nil,
                        badgeOKText: l10n.t("当前无需开启", "Not Needed Now"),
                        badgeWarnText: l10n.t("仅装 Homebrew 时", "Homebrew Install Only"),
                        description: l10n.t(
                            "仅当本机尚未安装 Homebrew、点击由 MO 自动拉起系统「终端」执行官方安装脚本时才会按需弹窗请求。本机已有 Homebrew 时全程不会触发。",
                            "Only requested on demand if Homebrew is missing and you launch the guided Terminal installer. Never needed when Homebrew is already installed."
                        ),
                        buttonTitle: l10n.t("打开「自动化」设置", "Open Automation"),
                        prominent: false
                    ) {
                        state.openAutomationSettings()
                    }
                }
            }

            // Bottom Privacy Assurance + Clean Link to Dependencies Tab (Zero Duplicate Dependency UI)
            HStack(spacing: 10) {
                Image(systemName: "hand.raised.shield.fill")
                    .font(.caption)
                    .foregroundStyle(MOTheme.emerald)
                Text(l10n.t(
                    "最小权限承诺：MO 绝不申请摄像头、麦克风、录屏、通讯录、定位或辅助功能等任何无关权限。",
                    "Least-Privilege Promise: MO never requests Camera, Microphone, Screen Recording, Contacts, Location, or Accessibility."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Button {
                    state.selectedSection = .dependencies
                } label: {
                    Label(l10n.t("前往「依赖与插件」管理 smartctl / Ollama →", "Manage smartctl & Ollama in Dependencies →"), systemImage: "shippingbox")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(MOTheme.sky)
            }
            .padding(.horizontal, 4)
        }
    }

    private func permissionCard(
        icon: String,
        iconColor: Color,
        title: String,
        badgeOK: Bool,
        badgeOKText: String,
        badgeWarnText: String,
        description: String,
        buttonTitle: String,
        prominent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        GlassCard(padding: 18, fillHeight: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(iconColor)
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 4)
                    statusPill(ok: badgeOK, okText: badgeOKText, warnText: badgeWarnText)
                }

                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 6)

                if prominent {
                    Button(action: action) {
                        Label(buttonTitle, systemImage: "gear")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.emerald)
                    .controlSize(.small)
                } else {
                    Button(action: action) {
                        Label(buttonTitle, systemImage: "gear")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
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
                        Label(l10n.t("前往「AI 辅助诊断」高级调优 →", "Open AI Diagnostics →"), systemImage: "slider.horizontal.3")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                // Slim 1-line Recommended Preset Strip
                HStack(spacing: 8) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MOTheme.gold)
                    Text(l10n.t(
                        "推荐 Gemini 4 Neon + Extra High 推理强度，提升底层日志关联与防误删研判准确度。",
                        "Recommended: Gemini 4 Neon + Extra High reasoning for accurate macOS log & cleanup safety analysis."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    Spacer(minLength: 6)
                    Button(l10n.t("一键套用推荐", "Apply Preset")) {
                        state.applyRecommendedGeminiNeonPreset()
                        reloadDraftAPIKey(for: state.llmConfig.provider)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MOTheme.gold)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(MOTheme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(MOTheme.gold.opacity(0.22), lineWidth: 0.8)
                )

                // Mutually Exclusive Side-by-Side Mode Switcher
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

                // Single Active Configuration Stage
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
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        ProviderOfficialWebsiteStrip(
                            provider: state.llmConfig.provider,
                            hasAPIKey: !apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )

                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                            GridRow {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(l10n.t("模型提供商", "Provider")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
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

                    if !state.llmConfig.provider.usesLocalACPHarness {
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
                    }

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
                    Text(l10n.t("全部设置均随时可在左侧「首次引导与授权」或「AI 辅助诊断」中修改。", "All preferences remain editable anytime in Onboarding & Access or AI Diagnostics."))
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

// MARK: - Draggable MO.app Icon Tile (Drag Straight Into macOS Privacy Lists)

private struct DraggableMOAppIconTile: View {
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme
    @State private var isHovered: Bool = false

    private var appIcon: NSImage {
        NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    }

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 52, height: 52)
                .shadow(color: MOTheme.sky.opacity(isHovered ? 0.34 : 0.16), radius: isHovered ? 10 : 5, y: 3)
                .scaleEffect(isHovered ? 1.05 : 1.0)

            HStack(spacing: 3) {
                Image(systemName: "hand.draw.fill")
                    .font(.system(size: 9))
                Text(l10n.t("按住拖拽", "Drag Me"))
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(MOTheme.sky)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 96)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(scheme == .dark ? Color.white.opacity(isHovered ? 0.09 : 0.05) : Color.white.opacity(isHovered ? 0.88 : 0.68))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    MOTheme.sky.opacity(isHovered ? 0.65 : 0.35),
                    style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onDrag {
            NSItemProvider(object: Bundle.main.bundleURL as NSURL)
        }
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onHover { hovering in
            if hovering != isHovered {
                isHovered = hovering
                if hovering {
                    NSCursor.openHand.push()
                } else {
                    NSCursor.pop()
                }
            }
        }
        .onDisappear {
            if isHovered {
                isHovered = false
                NSCursor.pop()
            }
        }
        .help(l10n.t("按住此 MO 图标并直接拖入「系统设置 → 隐私与安全性」列表中", "Drag this MO icon directly into the macOS Privacy & Security list"))
    }
}

// MARK: - Floating Feedback Bubble (Pure Circular MO Centerpiece + 1:1 Layout-Backed Y-Axis Drag + Hover X & Mail)

private struct OnboardingFeedbackBubble: View {
    let availableHeight: CGFloat
    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    @State private var isExpanded: Bool = false
    @State private var isHoveringContainer: Bool = false
    @State private var hoveredChannel: FeedbackChannel? = nil
    @State private var collapseTask: Task<Void, Never>? = nil

    // Strictly Y-axis lift in points above the resting bottom margin (0 = bottom-right, positive = higher up).
    // Hybrid Zero-Jitter Positioning:
    // - During active drag, `.padding(.bottom, ...)` stays 100% STATIC (zero mid-drag relayout / jitter!)
    //   while `.offset(y:)` translates strictly on the GPU using immutable global `NSEvent.mouseLocation.y`.
    // - On mouseUp, `savedLift` commits and `liveDelta` resets to `0` atomically inside a non-animated
    //   Transaction, shifting real layout & hit-test bounds with 0.0pt visual jump for unlimited drags.
    @State private var savedLift: CGFloat = max(0, CGFloat(UserDefaults.standard.double(forKey: "mo.onboarding.feedback.ylift")))
    @State private var liveDelta: CGFloat = 0
    @State private var isDragging: Bool = false

    private enum FeedbackChannel {
        case x
        case mail
    }

    private static let xURL = URL(string: "https://x.com/lipeng0820")!
    private static let restingBottomMargin: CGFloat = 22

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.2.0"
    }

    /// Maximum safe upward lift so neither the orb nor the 2 expanded satellite bubbles ever clip off the top edge.
    private var maxAllowedLift: CGFloat {
        // Reserve 22pt bottom + 48pt orb + ~118pt expanded satellite bubbles + 52pt top clearance = 240pt
        max(0, availableHeight - 240)
    }

    private func clampedLift(_ raw: CGFloat) -> CGFloat {
        min(maxAllowedLift, max(0, raw))
    }

    private var clampedSavedLift: CGFloat {
        clampedLift(savedLift)
    }

    private var liveGPUOffsetY: CGFloat {
        guard isDragging else { return 0 }
        let target = clampedLift(clampedSavedLift + liveDelta)
        return -(target - clampedSavedLift)
    }

    private func performWithoutAnimation(_ body: () -> Void) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx, body)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            if isExpanded && !isDragging {
                satelliteBubbleRow(
                    channel: .x,
                    label: l10n.t("在 X 上联系我", "Follow on X"),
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
                    label: l10n.t("发送反馈邮件", "Email Feedback"),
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

            // Primary Floating Feedback Orb: Pure edge-to-edge circular MO centerpiece (zero squircle corners!)
            ZStack(alignment: .bottomTrailing) {
                // Seamless full-bleed circular MO visor centerpiece (matches MO.app icon identity cleanly)
                ZStack {
                    Circle()
                        .fill(MOTheme.accentGradient)
                        .frame(width: 48, height: 48)

                    // Center dark-navy MO visor pill
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(red: 0.055, green: 0.098, blue: 0.155))
                        .frame(width: 31, height: 17.5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
                        )

                    // Twin luminous MO cyan eyes
                    HStack(spacing: 6.5) {
                        Capsule(style: .continuous)
                            .fill(Color(red: 0.38, green: 0.96, blue: 0.92))
                            .frame(width: 6.2, height: (isExpanded && !isDragging) ? 7.2 : 6.0)
                            .shadow(color: Color(red: 0.34, green: 0.96, blue: 0.92).opacity(0.65), radius: 2.5)
                        Capsule(style: .continuous)
                            .fill(Color(red: 0.38, green: 0.96, blue: 0.92))
                            .frame(width: 6.2, height: (isExpanded && !isDragging) ? 7.2 : 6.0)
                            .shadow(color: Color(red: 0.34, green: 0.96, blue: 0.92).opacity(0.65), radius: 2.5)
                    }
                    .animation(.spring(response: 0.24, dampingFraction: 0.74), value: isExpanded)
                }
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.75), Color.white.opacity(0.20)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.25
                        )
                )
                .shadow(
                    color: MOTheme.sky.opacity(isDragging ? 0.50 : (isExpanded ? 0.42 : 0.30)),
                    radius: isDragging ? 15 : (isExpanded ? 12 : 8),
                    y: isDragging ? 6 : 4
                )

                // Subtle chat indicator badge at bottom-right
                ZStack {
                    Circle()
                        .fill(scheme == .dark ? Color(red: 0.09, green: 0.13, blue: 0.20) : Color.white)
                        .frame(width: 17, height: 17)
                    Image(systemName: "ellipsis.bubble.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(MOTheme.sky)
                }
                .shadow(color: Color.black.opacity(0.16), radius: 2, y: 1)
                .offset(x: 2, y: 2)
            }
            .frame(width: 48, height: 48)
            .overlay(alignment: .leading) {
                if isExpanded || isDragging {
                    Image(systemName: "arrow.up.and.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(scheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.88))
                        )
                        .overlay(
                            Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
                        )
                        .fixedSize()
                        .offset(x: -30)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                FeedbackOrbDragOverlay(
                    helpText: l10n.t("悬停展开反馈入口 · 上下拖动可调整位置", "Hover for feedback options · Drag vertically to reposition"),
                    onDragChanged: { deltaY in
                        performWithoutAnimation {
                            if !isDragging {
                                isDragging = true
                                isExpanded = false
                                hoveredChannel = nil
                                collapseTask?.cancel()
                            }
                            liveDelta = deltaY
                        }
                    },
                    onDragEnded: { deltaY in
                        let finalLift = clampedLift(clampedSavedLift + deltaY)
                        performWithoutAnimation {
                            savedLift = finalLift
                            liveDelta = 0
                            isDragging = false
                        }
                        UserDefaults.standard.set(Double(finalLift), forKey: "mo.onboarding.feedback.ylift")
                    },
                    onTap: {
                        guard !isDragging else { return }
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                            isExpanded.toggle()
                        }
                    }
                )
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHoveringContainer = hovering
            collapseTask?.cancel()
            guard !isDragging else { return }
            if hovering {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.76)) {
                    isExpanded = true
                }
            } else {
                collapseTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 170_000_000)
                    guard !Task.isCancelled, !isHoveringContainer, !isDragging else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        isExpanded = false
                        hoveredChannel = nil
                    }
                }
            }
        }
        // Static resting layout padding during drag + pure GPU offset for exact 1:1 zero-jitter motion.
        // On drag end, both update atomically so layout & AppKit hit-testing track permanently with 0.0pt jump.
        .padding(.bottom, Self.restingBottomMargin + clampedSavedLift)
        .offset(x: 0, y: liveGPUOffsetY)
        .onAppear {
            savedLift = clampedLift(savedLift)
        }
        .onChange(of: availableHeight) { _, _ in
            let clamped = clampedLift(savedLift)
            if clamped != savedLift {
                savedLift = clamped
            }
        }
        .onDisappear {
            collapseTask?.cancel()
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
        let body = l10n.t(
            "你好，我在使用 MO-Clean（摩可灵）v\(appVersion) 时想反馈以下问题或建议：\n\n• macOS 版本：\(osVersion)\n• 具体描述：\n",
            "Hi! Feedback for MO-Clean v\(appVersion):\n\n• macOS: \(osVersion)\n• Details:\n"
        )
        components.queryItems = [
            URLQueryItem(name: "subject", value: "【MO问题反馈】"),
            URLQueryItem(name: "body", value: body)
        ]
        if let url = components.url {
            NSWorkspace.shared.open(url)
        }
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

/// Native AppKit drag/click overlay for the floating feedback orb.
/// Reads immutable macOS WindowServer screen coordinates (`NSEvent.mouseLocation.y`) directly on
/// `mouseDown`/`mouseDragged`/`mouseUp`, guaranteeing exact 1.0:1.0 cursor tracking with zero
/// SwiftUI `.local` coordinate-space feedback oscillation or mid-drag relayout jitter.
private struct FeedbackOrbDragOverlay: NSViewRepresentable {
    let helpText: String
    let onDragChanged: (CGFloat) -> Void
    let onDragEnded: (CGFloat) -> Void
    let onTap: () -> Void

    func makeNSView(context: Context) -> FeedbackOrbDragNSView {
        let view = FeedbackOrbDragNSView()
        view.toolTip = helpText
        view.onDragChanged = onDragChanged
        view.onDragEnded = onDragEnded
        view.onTap = onTap
        return view
    }

    func updateNSView(_ nsView: FeedbackOrbDragNSView, context: Context) {
        nsView.toolTip = helpText
        nsView.onDragChanged = onDragChanged
        nsView.onDragEnded = onDragEnded
        nsView.onTap = onTap
    }
}

private final class FeedbackOrbDragNSView: NSView {
    var onDragChanged: ((CGFloat) -> Void)?
    var onDragEnded: ((CGFloat) -> Void)?
    var onTap: (() -> Void)?

    private var dragStartScreenY: CGFloat?
    private var didDrag: Bool = false

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview else { return super.hitTest(point) }
        let local = convert(point, from: superview)
        let cx = bounds.midX
        let cy = bounds.midY
        let dx = local.x - cx
        let dy = local.y - cy
        let r = min(bounds.width, bounds.height) * 0.5 + 3.0
        return (dx * dx + dy * dy <= r * r) ? self : nil
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        dragStartScreenY = NSEvent.mouseLocation.y
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startY = dragStartScreenY else { return }
        let deltaY = NSEvent.mouseLocation.y - startY
        if !didDrag {
            guard abs(deltaY) >= 2.5 else { return }
            didDrag = true
            NSCursor.resizeUpDown.set()
        }
        onDragChanged?(deltaY)
    }

    override func mouseUp(with event: NSEvent) {
        guard let startY = dragStartScreenY else { return }
        let finalDeltaY = NSEvent.mouseLocation.y - startY
        let wasDrag = didDrag
        dragStartScreenY = nil
        didDrag = false

        if wasDrag {
            onDragEnded?(finalDeltaY)
            window?.invalidateCursorRects(for: self)
            let local = convert(event.locationInWindow, from: nil)
            if bounds.contains(local) {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        } else {
            onTap?()
        }
    }
}
