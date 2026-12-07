import SwiftUI
import AppKit
import UniformTypeIdentifiers

public struct ExecutionReportView: View {
    @Environment(MOAppState.self) private var state
    @Environment(LocalizationManager.self) private var l10n
    @State private var exportNotice: String?

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header & Export Controls
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.s(.executionReportTitle))
                            .font(.title3.weight(.semibold))
                        Text(l10n.t("客观量化治理前后对比，支持 APFS 空间立即兑现与历史备份一键还原。", "Objective before-vs-after verification with APFS snapshot thinning and 1-click config rollback."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if state.currentSnapshot != nil {
                        Button {
                            exportMarkdownReport()
                        } label: {
                            Label(l10n.s(.exportMarkdownBtn), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if let note = exportNotice {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(MOTheme.emerald)
                }

                // Before vs After Quantitative Comparison Card
                if let cmp = state.comparison {
                    GlassCard(padding: 20) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Label(l10n.t("治理前后量化复验对比", "Before vs After Verification"), systemImage: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundStyle(MOTheme.emerald)
                                Spacer()
                                HStack(spacing: 8) {
                                    Text(String(format: "%.1f★", cmp.before.rating.overallStars))
                                        .font(.system(size: 16, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .strikethrough()
                                    Image(systemName: "arrow.right")
                                        .foregroundStyle(.secondary)
                                    Text(String(format: "%.1f★", cmp.after.rating.overallStars))
                                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                                        .foregroundStyle(MOTheme.emerald)
                                    FiveStarGauge(stars: cmp.after.rating.overallStars, starSize: 15)
                                }
                            }

                            Divider()

                            compareRow(
                                l10n.t("系统盘严格空闲 (Strict Free)", "Strict Free Disk Space"),
                                String(format: "%.2f GB", cmp.before.storage.strictFreeGB),
                                String(format: "%.2f GB", cmp.after.storage.strictFreeGB),
                                delta: String(format: "%+.2f GB", cmp.after.storage.strictFreeGB - cmp.before.storage.strictFreeGB)
                            )
                            compareRow(
                                l10n.t("可回收总可用空间 (Important)", "Important Available Space"),
                                String(format: "%.2f GB", cmp.before.storage.importantAvailableGB),
                                String(format: "%.2f GB", cmp.after.storage.importantAvailableGB),
                                delta: String(format: "%+.2f GB", cmp.after.storage.importantAvailableGB - cmp.before.storage.importantAvailableGB)
                            )
                            compareRow(
                                l10n.t("磁盘文件数 (Inodes)", "Filesystem Inodes"),
                                cmp.before.storage.inodeUsedText,
                                cmp.after.storage.inodeUsedText,
                                delta: "—"
                            )
                            compareRow(
                                l10n.t("空闲内存比例", "Free Memory %"),
                                "\(cmp.before.baseline.memoryFreePercent)%",
                                "\(cmp.after.baseline.memoryFreePercent)%",
                                delta: "\(cmp.after.baseline.memoryFreePercent - cmp.before.baseline.memoryFreePercent)%"
                            )
                            compareRow(
                                l10n.t("5 分钟平均负载 (Load Avg)", "Load Average (5m)"),
                                String(format: "%.2f", cmp.before.baseline.loadAvg5),
                                String(format: "%.2f", cmp.after.baseline.loadAvg5),
                                delta: String(format: "%+.2f", cmp.after.baseline.loadAvg5 - cmp.before.baseline.loadAvg5)
                            )
                            compareRow(
                                l10n.t("全机进程创建速率", "PID Fork Rate"),
                                String(format: "%.2f /s", cmp.before.logs.pidSpawnRatePerSecond),
                                String(format: "%.2f /s", cmp.after.logs.pidSpawnRatePerSecond),
                                delta: String(format: "%+.2f /s", cmp.after.logs.pidSpawnRatePerSecond - cmp.before.logs.pidSpawnRatePerSecond)
                            )
                        }
                    }
                }

                // APFS Snapshot Thinning Helper Card (when Purgeable > 10 GB)
                if let snap = state.currentSnapshot, snap.storage.purgeableEstimatedGB >= 8.0 {
                    GlassCard {
                        HStack(spacing: 14) {
                            Image(systemName: "clock.arrow.2.circlepath")
                                .font(.title2)
                                .foregroundStyle(MOTheme.sky)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(l10n.t(
                                    "检测到约 \(String(format: "%.1f GB", snap.storage.purgeableEstimatedGB)) 空间暂被 APFS 本地快照锁住",
                                    "Detected ~\(String(format: "%.1f GB", snap.storage.purgeableEstimatedGB)) held by local APFS snapshots"
                                ))
                                .font(.subheadline.weight(.semibold))
                                Text(l10n.t(
                                    "你可以等 24 小时由系统自动释放，或现在通过密码验证运行苹果官方 tmutil thinlocalsnapshots 立即兑现物理空间（不影响 NAS 备份）。",
                                    "macOS releases this automatically after 24h, or run Apple's official tmutil thinlocalsnapshots now (never touches NAS backups)."
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(l10n.s(.thinSnapshotsBtn)) {
                                state.requestThinSnapshots()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(MOTheme.sky)
                        }
                    }
                }

                // Execution Audit Trail
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(l10n.t("操作执行审计记录 (\(state.executionLogs.count))", "Execution Audit Trail (\(state.executionLogs.count))"), systemImage: "terminal")
                            .font(.headline)

                        if state.executionLogs.isEmpty {
                            Text(l10n.t("尚未执行任何修改动作。所有体检均保持 100% 只读。", "No modifications executed yet. Everything remains 100% read-only."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(state.executionLogs) { entry in
                                DisclosureGroup {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("$ \(entry.command)")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(MOTheme.sky)
                                        ForEach(Array(entry.outputLines.suffix(12).enumerated()), id: \.offset) { _, l in
                                            Text(l).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                } label: {
                                    HStack {
                                        outcomeBadge(entry.outcome)
                                        Text(entry.itemTitle).font(.subheadline.weight(.medium))
                                        Spacer()
                                        Text(entry.startedAt, style: .time)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }

                // Backup Vault & 1-Click Rollback
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(l10n.s(.backupVaultTitle), systemImage: "archivebox.fill")
                            .font(.headline)

                        if state.backupVault.isEmpty {
                            Text(l10n.t("当停用或移除任何 LaunchAgents / LaunchDaemons 时，原文件会自动归档到此保险箱以便一键还原。", "Any disabled LaunchAgent/LaunchDaemon plist is automatically archived here for 1-click restoration."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(state.backupVault) { rec in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(URL(fileURLWithPath: rec.originalPath).lastPathComponent)
                                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        Text(rec.originalPath)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button(l10n.s(.rollbackAction)) {
                                        state.requestRestoreBackup(rec)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1020)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
    }

    private func compareRow(_ title: String, _ before: String, _ after: String, delta: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(before).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary).frame(width: 110, alignment: .trailing)
            Text(after).font(.system(size: 12, weight: .semibold, design: .monospaced)).frame(width: 110, alignment: .trailing)
            Text(delta).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(MOTheme.emerald).frame(width: 90, alignment: .trailing)
        }
    }

    private func outcomeBadge(_ o: ExecutionOutcome) -> some View {
        let (label, color): (String, Color) = {
            switch o {
            case .succeeded: return ("OK", MOTheme.emerald)
            case .interrupted: return ("STOPPED", MOTheme.amber)
            case .failed: return ("ERR", MOTheme.coral)
            case .skipped: return ("SKIP", .secondary)
            default: return ("RUN", MOTheme.sky)
            }
        }()
        return Text(label)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private func exportMarkdownReport() {
        guard let snap = state.currentSnapshot else { return }
        let md = ReportExporter.generateMarkdown(snapshot: snap, comparison: state.comparison, isChinese: l10n.isChinese)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.plainText]
        panel.nameFieldStringValue = "MO_Health_Report.md"
        if panel.runModal() == .OK, let url = panel.url {
            try? md.write(to: url, atomically: true, encoding: .utf8)
            exportNotice = l10n.t("✓ 已导出报告至 \(url.path)", "✓ Exported report to \(url.path)")
        }
    }
}
