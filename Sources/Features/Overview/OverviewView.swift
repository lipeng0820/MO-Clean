import SwiftUI

public struct OverviewView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var moHappyPulse: Int = 0
    @State private var hoveredStar: Int? = nil
    @State private var playfulWhisper: String? = nil

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Unified 5-Phase Live Audit Progress Card when Auditing
                if state.isAuditing {
                    AuditLiveProgressCard(
                        progress: state.auditProgress,
                        phaseText: state.auditPhaseText,
                        isChinese: l10n.isChinese,
                        onStop: { state.stopAudit() }
                    )
                }

                if let snap = state.currentSnapshot {
                    // Hero Golden 5-Star Calm Health Index Card
                    GlassCard(padding: 24) {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(alignment: .top, spacing: 20) {
                                // Interactive MO Companion Emblem
                                VStack(spacing: 8) {
                                    MOEmblem(size: 56, interactive: true, happyPulse: moHappyPulse)
                                    Text(l10n.t("点我眨眼", "Tap MO"))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.top, 4)

                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 8) {
                                        Text(l10n.s(.calmIndexTitle).uppercased())
                                            .font(.caption.weight(.semibold))
                                            .tracking(1)
                                            .foregroundStyle(.secondary)

                                        Text(snap.rating.band.label(l10n.isChinese))
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 3)
                                            .background(bandColor(snap.rating.band).opacity(0.16), in: Capsule())
                                            .foregroundStyle(bandColor(snap.rating.band))
                                    }

                                    HStack(alignment: .center, spacing: 12) {
                                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                                            Text(String(format: "%.1f", snap.rating.overallStars))
                                                .font(.system(size: 46, weight: .bold, design: .rounded))
                                                .foregroundStyle(MOTheme.goldStarGradient)
                                                .monospacedDigit()
                                            Text("/ 5.0")
                                                .font(.title3)
                                                .foregroundStyle(.secondary)
                                        }

                                        FiveStarGauge(
                                            stars: snap.rating.overallStars,
                                            starSize: 24,
                                            interactive: true,
                                            isChinese: l10n.isChinese,
                                            onStarHover: { hovered in
                                                hoveredStar = hovered
                                            },
                                            onStarTapped: { tappedStar in
                                                moHappyPulse += 1
                                                playfulWhisper = whisperText(for: tappedStar)
                                            }
                                        )
                                    }

                                    // Fixed-height single-line interactive caption — ZERO layout shift on hover or tap
                                    HStack(spacing: 6) {
                                        if let h = hoveredStar {
                                            Image(systemName: "star.fill")
                                                .font(.caption2)
                                                .foregroundStyle(MOTheme.gold)
                                            Text(FiveStarGauge.tierHint(h, isChinese: l10n.isChinese))
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(MOTheme.gold)
                                                .lineLimit(1)
                                        } else if let whisper = playfulWhisper {
                                            Image(systemName: "sparkles")
                                                .font(.caption2)
                                                .foregroundStyle(MOTheme.gold)
                                            Text(whisper)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(MOTheme.gold)
                                                .lineLimit(1)
                                        } else {
                                            Text(l10n.t("悬停或轻点星级查看各档体验基准（仅作直观参考，无需刻意追满星）", "Hover or tap any star to inspect experience tiers (for clarity, not perfection chasing)"))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(height: 18, alignment: .leading)
                                    .animation(.easeInOut(duration: 0.15), value: hoveredStar)

                                    Text(l10n.isChinese ? snap.rating.gapNarrativeZH : snap.rating.gapNarrativeEN)
                                        .font(.callout)
                                        .foregroundStyle(.primary.opacity(0.9))
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                Spacer(minLength: 12)

                                VStack(alignment: .trailing, spacing: 10) {
                                    Button {
                                        state.selectedSection = .workbench
                                    } label: {
                                        Label(l10n.s(.goToWorkbench), systemImage: "slider.horizontal.3")
                                            .frame(width: 196)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(MOTheme.emerald)

                                    Button {
                                        state.selectedSection = .aiForensics
                                    } label: {
                                        Label(l10n.s(.goToAI), systemImage: "brain")
                                            .frame(width: 196)
                                    }
                                    .buttonStyle(.bordered)

                                    Text("\(snap.baseline.hardwareModel) · macOS \(snap.baseline.osVersion)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Divider()

                            APFSStorageBar(storage: snap.storage, isChinese: l10n.isChinese)
                        }
                    }

                    // Strictly Equal-Height 4-Column Quick Telemetry Strip
                    HStack(alignment: .top, spacing: 12) {
                        metricTile(
                            title: l10n.t("内置 SSD 磨损 / 温度", "SSD Wear / Temp"),
                            value: snap.smart.percentageUsed.map { "\($0)% · \(snap.smart.temperatureCelsius ?? 0)°C" } ?? (snap.smart.smartPassed ? "PASSED" : "WARN"),
                            sub: snap.smart.dataUnitsWrittenTB.map { String(format: "%.1f TB %@", $0, l10n.t("已写入", "written")) } ?? snap.smart.modelName,
                            icon: "internaldrive"
                        )
                        metricTile(
                            title: l10n.t("空闲内存 / 5m 负载", "Free RAM / Load"),
                            value: "\(snap.baseline.memoryFreePercent)% · \(String(format: "%.2f", snap.baseline.loadAvg5))",
                            sub: String(format: "Swap %.0f / %.0f MB", snap.baseline.swapUsedMB, snap.baseline.swapTotalMB),
                            icon: "memorychip"
                        )
                        metricTile(
                            title: l10n.t("进程创建速率", "PID Fork Rate"),
                            value: String(format: "%.2f /s", snap.logs.pidSpawnRatePerSecond),
                            sub: String(format: "%.0f %@", snap.logs.liveLinesPerSecond, l10n.t("条日志/秒", "logs/sec")),
                            icon: "waveform.path.ecg"
                        )
                        metricTile(
                            title: l10n.t("已核实可清垃圾", "Verified Junk"),
                            value: formatBytes(state.totalSelectedBytes),
                            sub: l10n.t("\(state.selectedExecutableItems.count) 项待你审批", "\(state.selectedExecutableItems.count) items ready"),
                            icon: "sparkles"
                        )
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    // Strictly Balanced 2-Column Five-Dimension Grid (Row 3 spans 2 cols cleanly!)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(l10n.t("五大体验维度拆解", "Five Experience Dimensions"))
                                .font(.headline)
                            Spacer()
                            Text(l10n.t("点击任意维度查看底层证据 · 点击上方金星有彩蛋", "Click any dimension to inspect · Try clicking the golden stars above"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        let dims = snap.rating.dimensions
                        if dims.count >= 5 {
                            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                                GridRow {
                                    dimensionCard(dims[0])
                                    dimensionCard(dims[1])
                                }
                                GridRow {
                                    dimensionCard(dims[2])
                                    dimensionCard(dims[3])
                                }
                                GridRow {
                                    dimensionCard(dims[4])
                                        .gridCellColumns(2)
                                }
                            }
                        }
                    }
                } else if !state.isAuditing {
                    // Unified Welcome Guide Card matching Onboarding header typography (.title3 semibold + .caption)
                    GlassCard(padding: 28, cornerRadius: 18) {
                        VStack(spacing: 14) {
                            VStack(spacing: 8) {
                                MOEmblem(size: 48, interactive: true, happyPulse: moHappyPulse)
                                FiveStarGauge(stars: 5.0, starSize: 16, interactive: true, isChinese: l10n.isChinese) { _ in
                                    moHappyPulse += 1
                                }
                            }

                            VStack(spacing: 6) {
                                Text(l10n.t("准备就绪，随时开始一次无感、防卡死的只读整机体检", "Ready for a Calm, Freeze-Proof Read-Only Audit"))
                                    .font(.title3.weight(.semibold))
                                    .multilineTextAlignment(.center)
                                Text(l10n.t("全程约 10 秒：零修改、零卡顿、不跑全盘遍历，精准读取 SSD 寿命、APFS 快照、日志刷屏、凌晨唤醒与僵尸垃圾。", "Takes ~10 seconds: strictly read-only, zero freeze risk, bounded sampling across SSD SMART, APFS snapshots, logs, overnight events & zombie junk."))
                                    .font(.caption)
                                    .lineSpacing(3)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: 520)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                state.startSafeAudit(navigateToOverview: true)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "stethoscope")
                                    Text(l10n.s(.runSafeAudit))
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 5)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.emerald)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: 640)
                    .padding(.top, 20)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(24)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
    }

    private func dimensionCard(_ dim: DimensionScore) -> some View {
        Button {
            state.selectedAuditTab = mapDimensionToTab(dim.key)
            state.selectedSection = .audit
        } label: {
            GlassCard(padding: 16, cornerRadius: 16, fillHeight: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(l10n.isChinese ? dim.nameZH : dim.nameEN)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        FiveStarGauge(stars: dim.stars, starSize: 13)
                        Text(String(format: "%.1f", dim.stars))
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(MOTheme.gold)
                    }
                    ProgressView(value: dim.stars, total: 5.0)
                        .tint(dimColor(dim.stars))
                    Text(l10n.isChinese ? dim.summaryZH : dim.summaryEN)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func metricTile(title: String, value: String, sub: String, icon: String) -> some View {
        GlassCard(padding: 14, cornerRadius: 14, fillHeight: true) {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func whisperText(for star: Int) -> String {
        switch star {
        case 1: return l10n.t("MO 悄悄说：1★ 仅在真正有死机风险时亮起，放心，我一直在守着。", "MO whispers: 1★ only appears under real freeze risk — I've got your back.")
        case 2: return l10n.t("MO 悄悄说：2★ 意味着先腾出一点呼吸空间，马上就会轻快很多。", "MO whispers: 2★ just means your Mac wants a little breathing room.")
        case 3: return l10n.t("MO 悄悄说：3★ 清理掉 1~2 个写盘大户，体验就能立刻跃升。", "MO whispers: 3★ improves dramatically after clearing just 1–2 noisy items.")
        case 4: return l10n.t("MO 悄悄说：4★ 已经是非常舒服的日常状态，完全不必强迫刷分！", "MO whispers: 4★ is already a lovely everyday sweet spot — no need to chase 5★!")
        default: return l10n.t("MO 开心眨眼：宁静无感、毫无杂音，这就是 Mac 最迷人的节奏！", "MO blinks happily: Quiet, effortless, spotless — pure Mac serenity!")
        }
    }

    private func bandColor(_ band: HealthBand) -> Color {
        switch band {
        case .effortless: return MOTheme.emerald
        case .comfortable: return MOTheme.sky
        case .strained: return MOTheme.gold
        case .atRisk: return MOTheme.coral
        }
    }

    private func dimColor(_ stars: Double) -> Color {
        if stars >= 4.2 { return MOTheme.emerald }
        if stars >= 3.2 { return MOTheme.sky }
        if stars >= 2.2 { return MOTheme.gold }
        return MOTheme.coral
    }

    private func mapDimensionToTab(_ key: String) -> AuditSubTab {
        switch key {
        case "hardware": return .hardware
        case "storage": return .storage
        case "runtime", "logging": return .logsAndProcesses
        default: return .overnightAndServices
        }
    }
}
