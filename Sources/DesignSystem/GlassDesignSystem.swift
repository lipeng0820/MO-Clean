import SwiftUI
import AppKit

// MARK: - Spatial Liquid Glass Design System (Red Dot Edition)

public enum MOTheme {
    public static let accentGradient = LinearGradient(
        colors: [Color(red: 0.10, green: 0.72, blue: 0.56), Color(red: 0.14, green: 0.62, blue: 0.92)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    public static let goldStarGradient = LinearGradient(
        colors: [
            Color(red: 1.00, green: 0.90, blue: 0.42),
            Color(red: 0.97, green: 0.69, blue: 0.11),
            Color(red: 0.85, green: 0.49, blue: 0.04)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    public static let gold = Color(red: 0.96, green: 0.68, blue: 0.12)
    public static let emerald = Color(red: 0.12, green: 0.73, blue: 0.54)
    public static let sky = Color(red: 0.16, green: 0.64, blue: 0.94)
    public static let amber = Color(red: 0.92, green: 0.62, blue: 0.14)
    public static let coral = Color(red: 0.90, green: 0.32, blue: 0.36)
}

/// Eliminates any macOS NSWindow white bottom/edge bleed by synchronizing the native window surface.
/// Uses an idempotent coordinator so AppKit window mutations only fire on actual state changes
/// (preventing mid-animation relayout hitches when toggling the sidebar).
public struct WindowEdgeFixer: NSViewRepresentable {
    @Environment(\.colorScheme) private var scheme
    public var isIntroActive: Bool

    public init(isIntroActive: Bool = false) {
        self.isIntroActive = isIntroActive
    }

    public final class Coordinator {
        var lastIntro: Bool?
        var lastIsDark: Bool?
        weak var lastWindow: NSWindow?
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let coord = context.coordinator
        let intro = isIntroActive
        let isDark = (scheme == .dark)
        DispatchQueue.main.async {
            applyIfNeeded(to: view.window, coordinator: coord, intro: intro, isDark: isDark)
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        let coord = context.coordinator
        let intro = isIntroActive
        let isDark = (scheme == .dark)
        if coord.lastWindow === nsView.window && coord.lastIntro == intro && coord.lastIsDark == isDark {
            return
        }
        DispatchQueue.main.async {
            applyIfNeeded(to: nsView.window, coordinator: coord, intro: intro, isDark: isDark)
        }
    }

    private func applyIfNeeded(to window: NSWindow?, coordinator: Coordinator, intro: Bool, isDark: Bool) {
        guard let window else { return }
        if coordinator.lastWindow === window && coordinator.lastIntro == intro && coordinator.lastIsDark == isDark {
            return
        }
        coordinator.lastWindow = window
        coordinator.lastIntro = intro
        coordinator.lastIsDark = isDark

        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
        }
        if !window.titlebarAppearsTransparent {
            window.titlebarAppearsTransparent = true
        }
        if window.titleVisibility != .hidden {
            window.titleVisibility = .hidden
        }
        if window.titlebarSeparatorStyle != .none {
            window.titlebarSeparatorStyle = .none
        }
        if let tb = window.toolbar, tb.isVisible {
            tb.isVisible = false
        }
        // Keep NSWindow opaque so macOS WindowServer uses the full GPU compositing fast path
        // (avoids expensive per-frame alpha compositing & window shadow recalculations during animations).
        if !window.isOpaque {
            window.isOpaque = true
        }
        window.backgroundColor = (intro || isDark)
            ? NSColor(red: 0.055, green: 0.075, blue: 0.115, alpha: 1.0)
            : NSColor(red: 0.955, green: 0.970, blue: 0.988, alpha: 1.0)
    }
}

/// Native macOS Spatial Liquid Glass ambient canvas (covers full edge-to-edge without white seams).
public struct LiquidGlassBackground: View {
    @Environment(\.colorScheme) private var scheme

    public init() {}

    public var body: some View {
        ZStack {
            if scheme == .dark {
                Color(red: 0.055, green: 0.075, blue: 0.115)
            } else {
                Color(red: 0.955, green: 0.970, blue: 0.988)
            }

            RadialGradient(
                colors: [
                    MOTheme.emerald.opacity(scheme == .dark ? 0.17 : 0.10),
                    Color.clear
                ],
                center: UnitPoint(x: 0.16, y: 0.14),
                startRadius: 20,
                endRadius: 560
            )

            RadialGradient(
                colors: [
                    MOTheme.sky.opacity(scheme == .dark ? 0.15 : 0.09),
                    Color.clear
                ],
                center: UnitPoint(x: 0.86, y: 0.18),
                startRadius: 20,
                endRadius: 520
            )

            RadialGradient(
                colors: [
                    MOTheme.gold.opacity(scheme == .dark ? 0.08 : 0.06),
                    Color.clear
                ],
                center: UnitPoint(x: 0.52, y: 0.90),
                startRadius: 10,
                endRadius: 500
            )
        }
        .drawingGroup(opaque: true)
        .ignoresSafeArea(.all)
    }
}

/// Concentric Spatial Liquid Glass card using pure GPU-composited translucent gradients & specular rims
/// (eliminates per-card live NSVisualEffectView / CABackdropLayer WindowServer stalls during
/// NavigationSplitView sidebar expand/collapse and high-refresh scrolling).
public struct GlassCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let fillHeight: Bool
    private let content: () -> Content

    public init(
        padding: CGFloat = 18,
        cornerRadius: CGFloat = 18,
        fillHeight: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.fillHeight = fillHeight
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [
                                    Color(red: 0.125, green: 0.160, blue: 0.225).opacity(0.84),
                                    Color(red: 0.090, green: 0.118, blue: 0.172).opacity(0.78)
                                ]
                                : [
                                    Color.white.opacity(0.84),
                                    Color(red: 0.968, green: 0.978, blue: 0.992).opacity(0.74)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(scheme == .dark ? 0.22 : 0.94),
                                        Color.primary.opacity(scheme == .dark ? 0.07 : 0.08)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: Color.black.opacity(scheme == .dark ? 0.22 : 0.045), radius: 7, x: 0, y: 2)
            }
    }
}

/// Original minimalist geometric MO robot-visor emblem with playful blinking & happy expression!
public struct MOEmblem: View {
    public let size: CGFloat
    public var interactive: Bool = false
    public var happyPulse: Int = 0

    @State private var isHappy: Bool = false
    @State private var isBlinking: Bool = false
    @State private var isHovering: Bool = false

    public init(size: CGFloat = 28, interactive: Bool = false, happyPulse: Int = 0) {
        self.size = size
        self.interactive = interactive
        self.happyPulse = happyPulse
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(MOTheme.accentGradient)
                .frame(width: size, height: size)

            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .fill(Color(red: 0.06, green: 0.10, blue: 0.15))
                .frame(width: size * 0.72, height: size * 0.40)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: max(0.8, size * 0.015))
                )

            HStack(spacing: size * 0.14) {
                eyeView
                eyeView
            }
        }
        .scaleEffect(isHappy ? 1.10 : (isHovering ? 1.05 : 1.0))
        .shadow(color: (isHappy ? MOTheme.gold : MOTheme.sky).opacity(0.32), radius: isHappy ? 10 : 6, y: 2)
        .animation(.spring(response: 0.32, dampingFraction: 0.55), value: isHappy)
        .animation(.easeInOut(duration: 0.12), value: isBlinking)
        .animation(.easeOut(duration: 0.18), value: isHovering)
        .onHover { hover in
            guard interactive else { return }
            isHovering = hover
            if hover { triggerBlink() }
        }
        .onTapGesture {
            guard interactive else { return }
            triggerHappy()
        }
        .onChange(of: happyPulse) { _, _ in
            triggerHappy()
        }
    }

    @ViewBuilder
    private var eyeView: some View {
        if isHappy {
            // Joyful ^ ^ curved eyes
            Image(systemName: "chevron.up")
                .font(.system(size: size * 0.16, weight: .bold))
                .foregroundStyle(Color(red: 1.0, green: 0.88, blue: 0.45))
        } else {
            Capsule()
                .fill(Color(red: 0.45, green: 0.96, blue: 0.90))
                .frame(width: size * 0.16, height: isBlinking ? max(1.5, size * 0.03) : size * 0.12)
        }
    }

    private func triggerBlink() {
        isBlinking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            isBlinking = false
        }
    }

    private func triggerHappy() {
        isHappy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            isHappy = false
        }
    }
}

/// Lustrous Golden 5-Star Gauge with staggered spring cascade, hover tooltips,
/// and playful golden sparkle burst on click!
public struct FiveStarGauge: View {
    public let stars: Double
    public let starSize: CGFloat
    public var interactive: Bool = false
    public var isChinese: Bool = true
    public var onStarHover: ((Int?) -> Void)? = nil
    public var onStarTapped: ((Int) -> Void)? = nil

    @State private var revealedCount: Double = 0
    @State private var hoveredStar: Int? = nil
    @State private var burstStar: Int? = nil
    @State private var burstProgress: CGFloat = 0

    public init(
        stars: Double,
        starSize: CGFloat = 18,
        interactive: Bool = false,
        isChinese: Bool = true,
        onStarHover: ((Int?) -> Void)? = nil,
        onStarTapped: ((Int) -> Void)? = nil
    ) {
        self.stars = stars
        self.starSize = starSize
        self.interactive = interactive
        self.isChinese = isChinese
        self.onStarHover = onStarHover
        self.onStarTapped = onStarTapped
    }

    public var body: some View {
        HStack(spacing: starSize * 0.24) {
            ForEach(1...5, id: \.self) { idx in
                let effectiveStars = interactive ? revealedCount : stars
                let fraction = max(0.0, min(1.0, effectiveStars - Double(idx - 1)))
                let isHovered = hoveredStar == idx
                let isBursting = burstStar == idx

                ZStack {
                    // Playful golden sparkle burst particles on click (pure visual, zero layout shift)
                    if isBursting {
                        ForEach(0..<8, id: \.self) { p in
                            let angle = Double(p) * (.pi / 4.0)
                            let dist = (starSize * 0.95) * burstProgress
                            Circle()
                                .fill(MOTheme.gold)
                                .frame(width: max(3, starSize * 0.16), height: max(3, starSize * 0.16))
                                .offset(x: cos(angle) * dist, y: sin(angle) * dist)
                                .opacity(Double(1.0 - burstProgress))
                        }
                    }

                    // Base empty star
                    Image(systemName: "star.fill")
                        .font(.system(size: starSize))
                        .foregroundStyle(Color.primary.opacity(0.14))

                    // Lustrous golden continuous-fill star
                    Image(systemName: "star.fill")
                        .font(.system(size: starSize))
                        .foregroundStyle(MOTheme.goldStarGradient)
                        .mask(
                            GeometryReader { geo in
                                Rectangle()
                                    .frame(width: geo.size.width * fraction)
                            }
                        )
                        .shadow(
                            color: fraction > 0.1 ? MOTheme.gold.opacity(isHovered ? 0.72 : 0.40) : .clear,
                            radius: isHovered ? 9 : 4,
                            y: 1
                        )
                }
                .frame(width: starSize * 1.18, height: starSize * 1.18)
                .scaleEffect(isBursting ? 1.24 : (isHovered ? 1.15 : 1.0))
                .rotationEffect(.degrees(isBursting ? 8 : (isHovered ? -3 : 0)))
                .animation(.spring(response: 0.26, dampingFraction: 0.56), value: isHovered)
                .animation(.spring(response: 0.24, dampingFraction: 0.48), value: isBursting)
                .contentShape(Rectangle())
                .onHover { hovering in
                    guard interactive else { return }
                    let next: Int? = hovering ? idx : (hoveredStar == idx ? nil : hoveredStar)
                    hoveredStar = next
                    onStarHover?(next)
                }
                .onTapGesture {
                    guard interactive else { return }
                    triggerBurst(at: idx)
                    onStarTapped?(idx)
                }
            }
        }
        .fixedSize()
        .onAppear {
            animateCascade()
        }
        .onChange(of: stars) { _, _ in
            animateCascade()
        }
    }

    public static func tierHint(_ idx: Int, isChinese: Bool) -> String {
        switch idx {
        case 1: return isChinese ? "1★ 告急：易触发卡顿或 Swap 耗尽" : "1★ At Risk: High freeze / swap pressure"
        case 2: return isChinese ? "2★ 偏紧：建议优先处理 P0 止血项" : "2★ Tight: Prioritize P0 headroom items"
        case 3: return isChinese ? "3★ 隐性承压：存在后台写盘或日志噪音" : "3★ Strained: Background write / log noise"
        case 4: return isChinese ? "4★ 舒适良好：日常丝滑，不必强追满星" : "4★ Comfortable: Smooth everyday rhythm"
        default: return isChinese ? "5★ 从容无感：空间充裕、宁静零压力" : "5★ Effortless: Quiet, generous breathing room"
        }
    }

    private func animateCascade() {
        guard interactive else {
            revealedCount = stars
            return
        }
        revealedCount = 0
        withAnimation(.spring(response: 0.75, dampingFraction: 0.78).delay(0.08)) {
            revealedCount = stars
        }
    }

    private func triggerBurst(at idx: Int) {
        burstStar = idx
        burstProgress = 0
        withAnimation(.easeOut(duration: 0.52)) {
            burstProgress = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.56) {
            if burstStar == idx { burstStar = nil }
        }
    }
}

/// Full-width, strictly left-aligned native macOS dropdown field matching `TextField(.roundedBorder)` geometry,
/// with optional per-option disabled state (renders natively grayed out in macOS menus).
public struct GlassDropdownMenu<Option: Identifiable & Hashable>: View {
    @Environment(\.colorScheme) private var scheme
    public let selection: Option
    public let options: [Option]
    public let titleForOption: (Option) -> String
    public let isOptionDisabled: (Option) -> Bool
    public let onSelect: (Option) -> Void

    public init(
        selection: Option,
        options: [Option],
        titleForOption: @escaping (Option) -> String,
        isOptionDisabled: @escaping (Option) -> Bool = { _ in false },
        onSelect: @escaping (Option) -> Void
    ) {
        self.selection = selection
        self.options = options
        self.titleForOption = titleForOption
        self.isOptionDisabled = isOptionDisabled
        self.onSelect = onSelect
    }

    public var body: some View {
        Menu {
            ForEach(options) { opt in
                let disabled = isOptionDisabled(opt)
                Button {
                    if !disabled {
                        onSelect(opt)
                    }
                } label: {
                    HStack {
                        Text(titleForOption(opt))
                        if opt == selection && !disabled {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                .disabled(disabled)
            }
        } label: {
            HStack(spacing: 8) {
                Text(titleForOption(selection))
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 26, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.16 : 0.14), lineWidth: 0.8)
            )
        }
        .menuStyle(.borderlessButton)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 3-segment APFS capacity bar: Real Data · Purgeable Snapshots · Strict Free.
public struct APFSStorageBar: View {
    public let storage: StorageAPFSInfo
    public let isChinese: Bool

    public var body: some View {
        let total = max(1.0, storage.totalCapacityGB)
        let realRatio = min(1.0, max(0, storage.realDataEstimatedGB / total))
        let purgeRatio = min(1.0 - realRatio, max(0, storage.purgeableEstimatedGB / total))
        let freeRatio = max(0, 1.0 - realRatio - purgeRatio)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isChinese ? "内置 SSD 空间分布" : "Internal SSD Allocation")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(String(format: "%.1f GB %@ · %.1f GB %@ · %.1f GB %@",
                            storage.realDataEstimatedGB, isChinese ? "真实数据" : "Real",
                            storage.purgeableEstimatedGB, isChinese ? "可清除" : "Purgeable",
                            storage.strictFreeGB, isChinese ? "严格空闲" : "Strict Free"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.55))
                        .frame(width: max(4, geo.size.width * realRatio))
                    if purgeRatio > 0.005 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(MOTheme.gold)
                            .frame(width: max(4, geo.size.width * purgeRatio))
                    }
                    RoundedRectangle(cornerRadius: 4)
                        .fill(MOTheme.emerald)
                        .frame(width: max(4, geo.size.width * freeRatio))
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())

            HStack(spacing: 16) {
                legendDot(Color.secondary.opacity(0.6), isChinese ? "真实有效数据" : "Real Data")
                legendDot(MOTheme.gold, isChinese ? "APFS 可清除/快照" : "Purgeable / Snapshots")
                legendDot(MOTheme.emerald, isChinese ? "严格空闲 (建议 >15%)" : "Strict Free (>15% ideal)")
                Spacer()
                Text("Inodes: \(storage.inodeUsedText)")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).foregroundStyle(.secondary)
        }
    }
}

public struct GuardrailBadge: View {
    public let status: GuardrailStatus
    public let isChinese: Bool

    public var body: some View {
        let (text, color, icon): (String, Color, String) = {
            switch status {
            case .safeToClean:
                return (isChinese ? "纯缓存零风险" : "Zero-Risk Cache", MOTheme.emerald, "checkmark.shield.fill")
            case .reversibleWithBackup:
                return (isChinese ? "自动备份可回滚" : "Backed Up · Reversible", MOTheme.sky, "arrow.uturn.backward.circle.fill")
            case .requiresGracefulRestart:
                return (isChinese ? "优雅重启重建" : "Graceful Restart", MOTheme.sky, "arrow.triangle.2.circlepath.circle.fill")
            case .lockedProtected:
                return (isChinese ? "五道预检已锁定保护" : "Protected by Guardrail", MOTheme.amber, "lock.shield.fill")
            case .manualAppSetting:
                return (isChinese ? "运行中 · 建议界面设置" : "Running · Manual Guide", MOTheme.amber, "hand.raised.fill")
            }
        }()

        Label(text, systemImage: icon)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
    }
}

/// Unified animated 5-phase live audit progress card shared across Overview, Audit Findings, and Workbench,
/// clearly showing that one read-only global scan synchronously populates all three views.
public struct AuditLiveProgressCard: View {
    public let progress: Double
    public let phaseText: String
    public let isChinese: Bool
    public let onStop: () -> Void

    @State private var pulse: Bool = false

    public init(progress: Double, phaseText: String, isChinese: Bool, onStop: @escaping () -> Void) {
        self.progress = progress
        self.phaseText = phaseText
        self.isChinese = isChinese
        self.onStop = onStop
    }

    private var activeStepIndex: Int {
        if progress < 0.22 { return 0 }
        if progress < 0.44 { return 1 }
        if progress < 0.68 { return 2 }
        if progress < 0.82 { return 3 }
        return 4
    }

    private var steps: [(icon: String, zh: String, en: String)] {
        [
            ("cpu", "系统负载基线", "System Baseline"),
            ("internaldrive", "SSD 与快照", "SSD & APFS"),
            ("waveform.path.ecg", "日志与进程", "Logs & Fork Rate"),
            ("moon.stars", "凌晨与自启项", "Overnight & Agents"),
            ("sparkles", "僵尸垃圾预检", "Zombie Guardrails")
        ]
    }

    public var body: some View {
        GlassCard(padding: 20, cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(MOTheme.emerald.opacity(0.18))
                            .frame(width: 44, height: 44)
                            .scaleEffect(pulse ? 1.18 : 0.92)
                            .opacity(pulse ? 0.25 : 0.75)
                            .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
                        MOEmblem(size: 34, interactive: false)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(isChinese ? "正在执行全机安全只读体检…" : "Running Full Read-Only System Audit…")
                                .font(.headline)
                            Text("\(Int(progress * 100))%")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(MOTheme.emerald)
                                .monospacedDigit()
                        }
                        Text(phaseText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(role: .destructive, action: onStop) {
                        Label(isChinese ? "停止体检" : "Stop", systemImage: "stop.circle.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(MOTheme.coral)
                }

                // Animated smooth progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(MOTheme.accentGradient)
                            .frame(width: max(10, geo.size.width * min(1.0, max(0.03, progress))))
                            .animation(.easeInOut(duration: 0.35), value: progress)
                    }
                }
                .frame(height: 6)

                // Live 5-Phase Stepper Pills
                HStack(spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, item in
                        let isDone = idx < activeStepIndex
                        let isCurrent = idx == activeStepIndex

                        HStack(spacing: 5) {
                            if isDone {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(MOTheme.emerald)
                            } else if isCurrent {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: item.icon)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Text(isChinese ? item.zh : item.en)
                                .font(.caption2.weight(isCurrent ? .semibold : .medium))
                                .foregroundStyle(isDone || isCurrent ? .primary : .secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background(
                            isCurrent
                            ? MOTheme.emerald.opacity(0.14)
                            : (isDone ? MOTheme.emerald.opacity(0.06) : Color.primary.opacity(0.035)),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isCurrent ? MOTheme.emerald.opacity(0.45) : Color.primary.opacity(0.06),
                                lineWidth: 0.8
                            )
                        )
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "shield.checkered")
                        .font(.caption2)
                        .foregroundStyle(MOTheme.emerald)
                    Text(isChinese
                         ? "全程 100% 只读采集、无需密码、不改动任何文件 · 完成后将同步更新「体检总览」「分板块体检清单」及「安全干预工作台」"
                         : "100% read-only · No password or file changes · Results populate Overview, Audit Findings & Intervention Workbench together")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .onAppear { pulse = true }
    }
}

/// Unified Red Dot empty/onboarding guide card enforcing identical card width,
/// upper-middle visual elevation, icon badge scale, and 21pt/13.5pt typography across all tabs.
public struct EmptyGuideStage<Header: View, BodyExtra: View, Actions: View>: View {
    public let topPadding: CGFloat
    public let title: String
    public let subtitle: String
    private let header: () -> Header
    private let bodyExtra: () -> BodyExtra
    private let actions: () -> Actions

    public init(
        topPadding: CGFloat = 44,
        title: String,
        subtitle: String,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder bodyExtra: @escaping () -> BodyExtra = { EmptyView() },
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.topPadding = topPadding
        self.title = title
        self.subtitle = subtitle
        self.header = header
        self.bodyExtra = bodyExtra
        self.actions = actions
    }

    public var body: some View {
        ScrollView {
            GlassCard(padding: 28, cornerRadius: 18) {
                VStack(spacing: 14) {
                    header()

                    VStack(spacing: 6) {
                        Text(title)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.center)

                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .lineSpacing(3)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 520)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    bodyExtra()

                    actions()
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 24)
            .padding(.top, topPadding)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Consistent 48×48 translucent squircle icon badge matching the Onboarding header emblem scale.
public struct GuideIconBadge: View {
    public let systemName: String
    public let tint: Color

    public init(systemName: String, tint: Color) {
        self.systemName = systemName
        self.tint = tint
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(tint.opacity(0.14))
                .frame(width: 48, height: 48)
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                .frame(width: 48, height: 48)
            Image(systemName: systemName)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(tint)
        }
    }
}

/// Connectivity test button whose antenna icon gently breathes/pulses whenever an API key
/// has been entered and not yet verified, guiding the user to run a quick connectivity check.
public struct BreathingConnectivityButton: View {
    public let title: String
    public let shouldBreathe: Bool
    public let isTesting: Bool
    public let isVerified: Bool
    public let disabled: Bool
    public let action: () -> Void

    @State private var breathePhase: Bool = false

    public init(
        title: String,
        shouldBreathe: Bool,
        isTesting: Bool,
        isVerified: Bool,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.shouldBreathe = shouldBreathe
        self.isTesting = isTesting
        self.isVerified = isVerified
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isTesting {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    ZStack {
                        if shouldBreathe {
                            Circle()
                                .fill(MOTheme.emerald.opacity(breathePhase ? 0.34 : 0.08))
                                .frame(width: 20, height: 20)
                                .scaleEffect(breathePhase ? 1.22 : 0.86)
                        }
                        Image(systemName: isVerified ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(isVerified ? MOTheme.emerald : (shouldBreathe ? MOTheme.emerald : .primary))
                            .opacity(shouldBreathe ? (breathePhase ? 1.0 : 0.45) : 1.0)
                    }
                    .frame(width: 18, height: 18)
                }
                Text(title)
            }
        }
        .buttonStyle(.bordered)
        .tint(shouldBreathe || isVerified ? MOTheme.emerald : nil)
        .disabled(disabled || isTesting)
        .onAppear {
            updateAnimation()
        }
        .onChange(of: shouldBreathe) { _, _ in
            updateAnimation()
        }
    }

    private func updateAnimation() {
        if shouldBreathe {
            breathePhase = false
            withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                breathePhase = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                breathePhase = false
            }
        }
    }
}

/// Prominent, provider-aware onboarding strip that guides first-time users directly to the selected
/// model provider's official console/signup page to register, top up, and create an API key.
/// Highlights prominently while API Key is empty, then calms down cleanly once configured.
public struct ProviderOfficialWebsiteStrip: View {
    public let provider: LLMProviderType
    public let hasAPIKey: Bool

    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme
    @State private var isHovered: Bool = false

    public init(provider: LLMProviderType, hasAPIKey: Bool) {
        self.provider = provider
        self.hasAPIKey = hasAPIKey
    }

    private var needsAttention: Bool {
        provider.requiresAPIKey && !hasAPIKey
    }

    private var headlineText: String {
        switch provider {
        case .antigravityACP:
            return l10n.t("Google Antigravity 官方 ACP 协议（本机免填 Key · 零接触 OAuth 凭证）", "Google Antigravity Official ACP (No API Key · Zero OAuth Access)")
        case .uTokenMe:
            return needsAttention
                ? l10n.t("首次配置 uToken.me？前往官网注册账户并获取 API Key", "First time with uToken.me? Sign up & get your API Key")
                : l10n.t("uToken.me 官方平台（账户管理、充值与密钥管理）", "uToken.me Official Console (Account, Billing & Keys)")
        case .gemini:
            return needsAttention
                ? l10n.t("首次配置 Google Gemini？前往 Google AI Studio 免费申请 API Key", "First time with Google Gemini? Get an API Key in AI Studio")
                : l10n.t("Google AI Studio 控制台（管理 Gemini API Key 与配额）", "Google AI Studio Console (Manage Gemini Keys & Quota)")
        case .openai:
            return needsAttention
                ? l10n.t("首次配置 OpenAI？前往官方控制台创建并复制 API Key", "First time with OpenAI? Create your API Key in Platform")
                : l10n.t("OpenAI Platform 控制台（账单与 API Key 管理）", "OpenAI Platform Console (Billing & API Keys)")
        case .openrouter:
            return needsAttention
                ? l10n.t("首次配置 OpenRouter？前往官网注册并生成聚合 API Key", "First time with OpenRouter? Register & create an API Key")
                : l10n.t("OpenRouter 官方控制台（余额与多模型密钥管理）", "OpenRouter Official Console (Credits & Keys)")
        case .ollama:
            return l10n.t("本地 Ollama 离线推理（无需 API Key，可在官网或「依赖与插件」安装）", "Local Ollama Offline Mode (No API Key required — install via Website or Dependencies)")
        case .anthropic:
            return l10n.t("Anthropic 官方控制台", "Anthropic Official Console")
        }
    }

    private var subtitleText: String {
        switch provider {
        case .antigravityACP:
            return l10n.t(
                "严格遵循 Google Antigravity 服务条款 Section 6，通过官方 ACP 协议驱动本机未修改 agy 运行时（--sandbox + Plan 只读模式）。",
                "Strictly compliant with Google Antigravity Terms Section 6: drives unmodified local agy via official ACP (--sandbox + read-only plan mode)."
            )
        case .uTokenMe:
            return l10n.t(
                "点击右侧按钮打开 uToken.me 注册并生成 sk-... 密钥，复制粘贴到下方即可使用（Base URL 已自动配好）。",
                "Open uToken.me to sign up and copy your sk-... key into the field below (Base URL is pre-filled)."
            )
        case .gemini:
            return l10n.t(
                "点击右侧按钮打开 Google AI Studio，点击「Create API Key」复制 AIza... 密钥填入下方。",
                "Open Google AI Studio, click Create API Key, and paste your AIza... key below."
            )
        case .openai:
            return l10n.t(
                "点击右侧按钮打开 OpenAI API Keys 页面创建新密钥，粘贴至下方并点击「保存密钥」。",
                "Open OpenAI API Keys to generate a new secret key and paste it below."
            )
        case .openrouter:
            return l10n.t(
                "点击右侧按钮进入 OpenRouter Keys 页面创建 sk-or-... 密钥，支持聚合调用多家旗舰模型。",
                "Open OpenRouter Keys to create a unified sk-or-... key for multi-provider models."
            )
        case .ollama:
            return l10n.t(
                "默认连接本地 http://127.0.0.1:11434，数据 100% 留在本机不出网。",
                "Connects locally to http://127.0.0.1:11434 — 100% offline on your Mac."
            )
        case .anthropic:
            return l10n.t("暂不可用，请选择上方其他模型提供商。", "Currently unavailable — please choose another provider.")
        }
    }

    private var ctaTitle: String {
        if provider == .antigravityACP {
            return l10n.t("Antigravity 官网", "Antigravity Docs")
        }
        if !provider.requiresAPIKey {
            return l10n.t("前往 Ollama 官网", "Visit Ollama")
        }
        return needsAttention
            ? l10n.t("前往 \(provider.rawValue) 获取密钥", "Get \(provider.rawValue) Key")
            : l10n.t("前往 \(provider.rawValue) 官网", "Open \(provider.rawValue)")
    }

    private var configuredStripBackground: LinearGradient {
        if scheme == .dark {
            return LinearGradient(
                colors: [MOTheme.sky.opacity(0.085), Color.white.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [Color(red: 0.935, green: 0.978, blue: 1.0).opacity(0.92), Color.white.opacity(0.84)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var configuredIconColor: Color {
        scheme == .dark
            ? Color(red: 0.44, green: 0.82, blue: 1.0)
            : Color(red: 0.09, green: 0.50, blue: 0.82)
    }

    private var configuredButtonTextColor: Color {
        scheme == .dark
            ? Color(red: 0.54, green: 0.87, blue: 1.0)
            : Color(red: 0.07, green: 0.44, blue: 0.76)
    }

    public var body: some View {
        if let siteURL = provider.officialWebsiteURL {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            needsAttention
                                ? MOTheme.sky.opacity(scheme == .dark ? 0.22 : 0.16)
                                : MOTheme.sky.opacity(scheme == .dark ? 0.15 : 0.11)
                        )
                        .frame(width: 34, height: 34)
                    Image(systemName: needsAttention ? "key.viewfinder" : "globe")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(needsAttention ? MOTheme.sky : configuredIconColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(headlineText)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(subtitleText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Button {
                    NSWorkspace.shared.open(siteURL)
                } label: {
                    HStack(spacing: 6) {
                        Text(ctaTitle)
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: needsAttention ? "arrow.up.right.circle.fill" : "arrow.up.right")
                            .font(.system(size: needsAttention ? 13 : 11, weight: .bold))
                    }
                    .foregroundStyle(needsAttention ? Color.white : configuredButtonTextColor)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(
                        ZStack {
                            if needsAttention {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: isHovered
                                                ? [Color(red: 0.17, green: 0.68, blue: 0.99), Color(red: 0.11, green: 0.55, blue: 0.93)]
                                                : [Color(red: 0.13, green: 0.63, blue: 0.96), Color(red: 0.09, green: 0.50, blue: 0.89)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            } else if scheme == .dark {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(MOTheme.sky.opacity(isHovered ? 0.24 : 0.15))
                            } else {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.white.opacity(isHovered ? 0.98 : 0.92))
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(MOTheme.sky.opacity(isHovered ? 0.14 : 0.08))
                            }
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                needsAttention
                                    ? Color.white.opacity(0.28)
                                    : MOTheme.sky.opacity(isHovered ? (scheme == .dark ? 0.54 : 0.46) : (scheme == .dark ? 0.34 : 0.28)),
                                lineWidth: 1
                            )
                    )
                    .shadow(
                        color: needsAttention
                            ? MOTheme.sky.opacity(isHovered ? 0.36 : 0.22)
                            : (scheme == .dark ? Color.black.opacity(0.18) : MOTheme.sky.opacity(isHovered ? 0.14 : 0.08)),
                        radius: needsAttention ? (isHovered ? 8 : 5) : 4,
                        y: needsAttention ? 2 : 1.5
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .scaleEffect(isHovered ? 1.018 : 1.0)
                .animation(.easeOut(duration: 0.14), value: isHovered)
                .onHover { isHovered = $0 }
                .help(siteURL.absoluteString)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(
                ZStack {
                    if needsAttention {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MOTheme.sky.opacity(scheme == .dark ? 0.13 : 0.085))
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(configuredStripBackground)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        needsAttention
                            ? MOTheme.sky.opacity(scheme == .dark ? 0.42 : 0.30)
                            : MOTheme.sky.opacity(scheme == .dark ? 0.22 : 0.20),
                        lineWidth: 1
                    )
            )
        }
    }
}

/// Side-by-side mutually exclusive AI connection mode switcher:
/// Left Card = Local Google Antigravity (Official ACP, zero API key)
/// Right Card = API Key / Local Ollama
/// Active card stays crisp & luminous; inactive card gracefully dims/desaturates so only one mode
/// owns focus while the alternative remains discoverable and 1-click switchable.
public struct AIConnectionModeSelector: View {
    public let isAntigravitySelected: Bool
    public let antigravityStatus: AntigravityConnectionStatus
    public let apiProvider: LLMProviderType
    public let apiHasSavedKey: Bool
    public let apiModelName: String
    public let onSelectAntigravity: () -> Void
    public let onSelectAPI: () -> Void

    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme
    @State private var hoveredLeft: Bool = false
    @State private var hoveredRight: Bool = false

    public init(
        isAntigravitySelected: Bool,
        antigravityStatus: AntigravityConnectionStatus,
        apiProvider: LLMProviderType,
        apiHasSavedKey: Bool,
        apiModelName: String,
        onSelectAntigravity: @escaping () -> Void,
        onSelectAPI: @escaping () -> Void
    ) {
        self.isAntigravitySelected = isAntigravitySelected
        self.antigravityStatus = antigravityStatus
        self.apiProvider = apiProvider
        self.apiHasSavedKey = apiHasSavedKey
        self.apiModelName = apiModelName
        self.onSelectAntigravity = onSelectAntigravity
        self.onSelectAPI = onSelectAPI
    }

    public var body: some View {
        HStack(spacing: 12) {
            modeCard(
                isSelected: isAntigravitySelected,
                isHovered: hoveredLeft,
                accent: MOTheme.emerald,
                secondaryAccent: MOTheme.sky,
                icon: antigravityStatus.isReady ? "bolt.shield.fill" : "bolt.fill",
                title: l10n.t("本机 Antigravity · 免 Key", "Local Antigravity · No Key"),
                subtitle: l10n.t("官方 ACP 协议直连 Gemini 4 Neon，零接触 OAuth 凭证", "Official ACP to Gemini 4 Neon · Zero OAuth touch"),
                statusText: antigravityCompactStatus,
                statusTint: antigravityStatusTint,
                action: onSelectAntigravity
            )
            .onHover { h in
                hoveredLeft = h
            }

            modeCard(
                isSelected: !isAntigravitySelected,
                isHovered: hoveredRight,
                accent: MOTheme.sky,
                secondaryAccent: Color.accentColor,
                icon: apiProvider == .ollama ? "desktopcomputer" : "key.fill",
                title: l10n.t("API Key / 本地 Ollama", "API Key / Local Ollama"),
                subtitle: l10n.t("Gemini · uToken.me · OpenAI · OpenRouter · Ollama", "Gemini · uToken.me · OpenAI · OpenRouter · Ollama"),
                statusText: apiCompactStatus,
                statusTint: (apiHasSavedKey || !apiProvider.requiresAPIKey) ? MOTheme.sky : MOTheme.amber,
                action: onSelectAPI
            )
            .onHover { h in
                hoveredRight = h
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: isAntigravitySelected)
    }

    private var antigravityCompactStatus: String {
        switch antigravityStatus {
        case .ready(let info):
            if let p5 = info.gemini5hRemainingPercent {
                return l10n.t("✓ 已登录 \(info.tierName) · 5h 余量 \(p5)%", "✓ \(info.tierName) · 5h quota \(p5)%")
            }
            return l10n.t("✓ 已登录 \(info.tierName) · 就绪", "✓ \(info.tierName) · Ready")
        case .connecting:
            return l10n.t("正在检测本机 ACP 连接…", "Checking local ACP…")
        case .notAuthenticated:
            return l10n.t("已安装 agy · 需先完成登录", "agy installed · Sign-in required")
        case .notInstalled:
            return l10n.t("未检测到本机 agy CLI", "agy CLI not installed")
        case .error:
            return l10n.t("ACP 连接异常 · 点击排查", "ACP error · Click to inspect")
        case .unknown:
            return l10n.t("点击检测本机 Antigravity", "Click to detect Antigravity")
        }
    }

    private var antigravityStatusTint: Color {
        switch antigravityStatus {
        case .ready: return MOTheme.emerald
        case .notAuthenticated: return MOTheme.amber
        case .error: return MOTheme.coral
        default: return .secondary
        }
    }

    private var apiCompactStatus: String {
        if apiProvider == .ollama {
            return l10n.t("本地离线：Ollama · \(apiModelName)", "Local Offline: Ollama · \(apiModelName)")
        }
        if apiHasSavedKey {
            return l10n.t("✓ 已配置：\(apiProvider.rawValue) · \(apiModelName)", "✓ Configured: \(apiProvider.rawValue) · \(apiModelName)")
        }
        return l10n.t("当前选择：\(apiProvider.rawValue) · 待填写密钥", "Selected: \(apiProvider.rawValue) · Key needed")
    }

    private func modeCard(
        isSelected: Bool,
        isHovered: Bool,
        accent: Color,
        secondaryAccent: Color,
        icon: String,
        title: String,
        subtitle: String,
        statusText: String,
        statusTint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? accent.opacity(scheme == .dark ? 0.24 : 0.16) : Color.primary.opacity(0.06))
                            .frame(width: 28, height: 28)
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isSelected ? accent : .secondary)
                    }

                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if isSelected {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(accent)
                                .frame(width: 6, height: 6)
                            Text(l10n.t("使用中", "Active"))
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accent.opacity(0.14), in: Capsule())
                    } else {
                        Text(isHovered ? l10n.t("点击切换", "Switch") : l10n.t("未启用", "Inactive"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(isHovered ? accent : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(isHovered ? 0.08 : 0.045), in: Capsule())
                    }
                }

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Circle()
                        .fill(isSelected ? statusTint : Color.secondary.opacity(0.45))
                        .frame(width: 5.5, height: 5.5)
                    Text(statusText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(isSelected ? statusTint : .secondary)
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(
                        isSelected
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: scheme == .dark
                                        ? [accent.opacity(0.15), Color(red: 0.13, green: 0.17, blue: 0.24).opacity(0.92)]
                                        : [Color.white.opacity(0.96), accent.opacity(0.06)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            : AnyShapeStyle(
                                Color.primary.opacity(scheme == .dark ? (isHovered ? 0.055 : 0.03) : (isHovered ? 0.04 : 0.022))
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [accent.opacity(0.82), secondaryAccent.opacity(0.65)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            : AnyShapeStyle(Color.primary.opacity(isHovered ? 0.18 : 0.09)),
                        lineWidth: isSelected ? 1.5 : 0.9
                    )
            )
            .shadow(
                color: isSelected ? accent.opacity(scheme == .dark ? 0.22 : 0.12) : .clear,
                radius: isSelected ? 8 : 0,
                x: 0,
                y: 2
            )
            .saturation(isSelected ? 1.0 : (isHovered ? 0.85 : 0.25))
            .opacity(isSelected ? 1.0 : (isHovered ? 0.92 : 0.62))
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.16), value: isHovered)
    }
}

/// Focused detail panel rendered ONLY when the user selects the Local Antigravity (ACP) mode.
/// Cleanly surfaces runtime health, compliance badges, live quota, login/install guidance, and model picker
/// without any API Key / Base URL clutter.
public struct AntigravityActiveConfigPanel: View {
    public let status: AntigravityConnectionStatus
    @Binding public var model: String
    public let fetchedModels: [String]
    public let isFetchingModels: Bool
    public let onConnectOrRetry: () -> Void
    public let onRefreshStatus: () -> Void
    public let onFetchModels: () -> Void
    public let onOpenTerminalLogin: () -> Void

    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme

    private static let officialURL = URL(string: "https://antigravity.google")!
    @State private var showCompliancePopover: Bool = false

    public init(
        status: AntigravityConnectionStatus,
        model: Binding<String>,
        fetchedModels: [String],
        isFetchingModels: Bool,
        onConnectOrRetry: @escaping () -> Void,
        onRefreshStatus: @escaping () -> Void,
        onFetchModels: @escaping () -> Void,
        onOpenTerminalLogin: @escaping () -> Void
    ) {
        self.status = status
        self._model = model
        self.fetchedModels = fetchedModels
        self.isFetchingModels = isFetchingModels
        self.onConnectOrRetry = onConnectOrRetry
        self.onRefreshStatus = onRefreshStatus
        self.onFetchModels = onFetchModels
        self.onOpenTerminalLogin = onOpenTerminalLogin
    }

    private var tint: Color {
        switch status {
        case .ready: return MOTheme.emerald
        case .connecting, .unknown: return MOTheme.sky
        case .notAuthenticated: return MOTheme.amber
        case .notInstalled: return .secondary
        case .error: return MOTheme.coral
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Runtime Status + Action Row
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(scheme == .dark ? 0.20 : 0.13))
                        .frame(width: 34, height: 34)
                    if case .connecting = status {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: statusIcon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(statusHeadline)
                            .font(.system(size: 12.5, weight: .semibold))
                        if case .ready(let info) = status {
                            Text(info.tierName)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(MOTheme.emerald.opacity(0.16), in: Capsule())
                                .foregroundStyle(MOTheme.emerald)
                        }
                    }
                    Text(statusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                statusActions
            }

            // Compliance & Live Quota Pills + Clean Model Selector (only when ready)
            if case .ready(let info) = status {
                HStack(spacing: 8) {
                    tagPill("checkmark.shield", l10n.t("官方 ACP · 零接触 OAuth", "Official ACP · Zero OAuth"), MOTheme.emerald)
                    tagPill("lock.doc", l10n.t("沙箱 + Plan 只读", "Sandbox + Plan Read-Only"), MOTheme.sky)
                    if let p5 = info.gemini5hRemainingPercent {
                        tagPill("gauge.with.dots.needle.67percent", l10n.t("Gemini 5h 余量 \(p5)%", "5h Quota \(p5)%"), p5 <= 25 ? MOTheme.amber : MOTheme.emerald)
                    }
                    if let pw = info.geminiWeeklyRemainingPercent {
                        tagPill("calendar", l10n.t("周余量 \(pw)%", "Weekly \(pw)%"), pw <= 25 ? MOTheme.amber : .secondary)
                    }
                    Spacer(minLength: 0)
                    AntigravityComplianceButton(isPresented: $showCompliancePopover)
                    Text("agy v\(info.serverVersion)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }

                Divider().opacity(0.6)

                // Model Selection (clean single row, no URL or API Key fields)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(l10n.t("Antigravity 模型选择（默认推荐 gemini-4-neon）", "Antigravity Model (Recommended: gemini-4-neon)"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(action: onFetchModels) {
                            if isFetchingModels {
                                ProgressView().controlSize(.mini)
                            } else {
                                Label(l10n.t("刷新可用模型", "Refresh Models"), systemImage: "arrow.triangle.2.circlepath")
                                    .font(.caption2.weight(.semibold))
                            }
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(MOTheme.sky)
                        .disabled(isFetchingModels)
                    }

                    HStack(spacing: 8) {
                        TextField("gemini-4-neon", text: $model)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))

                        let choices = fetchedModels.isEmpty ? info.availableModels : fetchedModels
                        if !choices.isEmpty {
                            Menu {
                                ForEach(choices, id: \.self) { m in
                                    Button(m) { model = m }
                                }
                            } label: {
                                Label(l10n.t("选择 (\(choices.count))", "Pick (\(choices.count))"), systemImage: "chevron.down.circle")
                                    .font(.caption)
                            }
                            .menuStyle(.borderedButton)
                            .fixedSize()
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    tagPill("checkmark.shield", l10n.t("官方 ACP 协议 · 零接触 OAuth", "Official ACP · Zero OAuth"), MOTheme.emerald)
                    tagPill("lock.doc", l10n.t("沙箱 + Plan 只读边界", "Sandbox + Plan Read-Only"), MOTheme.sky)
                    Spacer(minLength: 0)
                    AntigravityComplianceButton(isPresented: $showCompliancePopover)
                }
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(scheme == .dark ? Color.white.opacity(0.035) : Color.primary.opacity(0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(scheme == .dark ? 0.28 : 0.22), lineWidth: 0.95)
        )
    }

    private var statusIcon: String {
        switch status {
        case .ready: return "checkmark.seal.fill"
        case .notAuthenticated: return "person.badge.key.fill"
        case .notInstalled: return "arrow.down.app"
        case .error: return "exclamationmark.triangle.fill"
        default: return "bolt.shield.fill"
        }
    }

    private var statusHeadline: String {
        switch status {
        case .ready:
            return l10n.t("本机 Antigravity ACP 运行时已就绪", "Local Antigravity ACP Runtime Ready")
        case .connecting:
            return l10n.t("正在握手本机 Antigravity ACP 服务…", "Handshaking with Local Antigravity ACP…")
        case .notAuthenticated:
            return l10n.t("已检测到 agy CLI，请先在终端完成官方登录", "agy CLI Found — Complete Official Sign-In First")
        case .notInstalled:
            return l10n.t("当前 Mac 未安装 Antigravity CLI（agy）", "Antigravity CLI (agy) Not Installed on This Mac")
        case .error:
            return l10n.t("本机 Antigravity ACP 握手失败", "Antigravity ACP Handshake Failed")
        case .unknown:
            return l10n.t("等待检测本机 Antigravity 运行环境", "Ready to Detect Local Antigravity Runtime")
        }
    }

    private var statusDetail: String {
        switch status {
        case .ready(let info):
            return l10n.t("驱动未修改官方二进制：\(info.binaryPath)，无需填写 API Key。", "Running unmodified official binary: \(info.binaryPath). No API key needed.")
        case .connecting(let path):
            return l10n.t("校验运行时与本机登录态：\(path)", "Verifying runtime & sign-in state: \(path)")
        case .notAuthenticated:
            return l10n.t("点击右侧按钮拉起终端执行官方 agy login（MO 绝不接触你的 OAuth 凭证），登录完毕点击「重新检测」即可。", "Click to run official `agy login` in Terminal (MO never touches OAuth tokens), then click Recheck.")
        case .notInstalled:
            return l10n.t("安装官方 Antigravity CLI 并登录后即可免 Key 使用 Gemini 4 Neon；或点击上方右侧卡片切换回 API Key / Ollama。", "Install official Antigravity CLI to use Gemini 4 Neon via ACP, or click the right card above to use API Key / Ollama.")
        case .error(_, let msg):
            return msg
        case .unknown:
            return l10n.t("点击右侧按钮立即校验本机 Antigravity 登录态与可用模型。", "Click to check local Antigravity sign-in and available models.")
        }
    }

    @ViewBuilder
    private var statusActions: some View {
        switch status {
        case .ready:
            Button(action: onRefreshStatus) {
                Label(l10n.t("刷新状态", "Refresh"), systemImage: "arrow.clockwise")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        case .connecting:
            EmptyView()
        case .notAuthenticated:
            HStack(spacing: 8) {
                Button(action: onOpenTerminalLogin) {
                    Label(l10n.t("打开终端登录 (agy login)", "Sign In (agy login)"), systemImage: "terminal")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.amber)
                .controlSize(.small)

                Button(action: onRefreshStatus) {
                    Label(l10n.t("重新检测", "Recheck"), systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        case .notInstalled:
            HStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.open(Self.officialURL)
                } label: {
                    Label(l10n.t("前往官网安装", "Get Antigravity"), systemImage: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.sky)
                .controlSize(.small)

                Button(action: onRefreshStatus) {
                    Label(l10n.t("重新检测", "Recheck"), systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        case .error, .unknown:
            Button(action: onConnectOrRetry) {
                Label(l10n.t("立即检测连接", "Connect Now"), systemImage: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(MOTheme.sky)
            .controlSize(.small)
        }
    }

    private func tagPill(_ icon: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.11), in: Capsule())
    }
}

/// Compliant Google Antigravity Quick-Connect Card (kept compact for iPhone Care unconfigured state).
/// Surfaces all local states gracefully: Ready & Active, Ready (1-click switch), Connecting,
/// Installed but Not Logged In (`agy login`), Not Installed, and Error.
public struct AntigravityQuickConnectCard: View {
    public let status: AntigravityConnectionStatus
    public let isActiveProvider: Bool
    public let currentModel: String
    public let onConnectNeon: () -> Void
    public let onRefreshStatus: () -> Void
    public let onOpenTerminalLogin: () -> Void

    @Environment(LocalizationManager.self) private var l10n
    @Environment(\.colorScheme) private var scheme
    @State private var isCTAEnabledHover: Bool = false
    @State private var showCompliancePopover: Bool = false

    private static let officialURL = URL(string: "https://antigravity.google")!

    public init(
        status: AntigravityConnectionStatus,
        isActiveProvider: Bool,
        currentModel: String,
        onConnectNeon: @escaping () -> Void,
        onRefreshStatus: @escaping () -> Void,
        onOpenTerminalLogin: @escaping () -> Void
    ) {
        self.status = status
        self.isActiveProvider = isActiveProvider
        self.currentModel = currentModel
        self.onConnectNeon = onConnectNeon
        self.onRefreshStatus = onRefreshStatus
        self.onOpenTerminalLogin = onOpenTerminalLogin
    }

    private var accentColor: Color {
        switch status {
        case .ready: return isActiveProvider ? MOTheme.emerald : MOTheme.sky
        case .connecting: return MOTheme.sky
        case .notAuthenticated: return MOTheme.amber
        case .error: return MOTheme.coral
        case .notInstalled, .unknown: return MOTheme.sky
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(accentColor.opacity(scheme == .dark ? 0.22 : 0.14))
                        .frame(width: 38, height: 38)
                    Group {
                        switch status {
                        case .connecting:
                            ProgressView().controlSize(.small)
                        case .ready:
                            Image(systemName: isActiveProvider ? "checkmark.seal.fill" : "bolt.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(accentColor)
                        case .notAuthenticated:
                            Image(systemName: "person.badge.key.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(MOTheme.amber)
                        case .error:
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(MOTheme.coral)
                        case .notInstalled:
                            Image(systemName: "arrow.down.app")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.secondary)
                        case .unknown:
                            Image(systemName: "bolt.shield.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(MOTheme.sky)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(headline)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        if case .ready(let info) = status {
                            Text(info.tierName)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(MOTheme.emerald.opacity(0.16), in: Capsule())
                                .foregroundStyle(MOTheme.emerald)
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                trailingActionControls
            }

            // Compliance + Live Quota footer strip when ready or active
            if case .ready(let info) = status {
                HStack(spacing: 8) {
                    compliancePill(
                        icon: "checkmark.shield",
                        text: l10n.t("官方 ACP 协议 · 不接触 OAuth 凭证", "Official ACP · Zero OAuth Touch"),
                        tint: MOTheme.emerald
                    )
                    compliancePill(
                        icon: "lock.doc",
                        text: l10n.t("沙箱 + Plan 只读模式", "Sandbox + Read-Only Plan"),
                        tint: MOTheme.sky
                    )
                    if let p5 = info.gemini5hRemainingPercent {
                        compliancePill(
                            icon: "gauge.with.dots.needle.67percent",
                            text: l10n.t("Gemini 5h 余量 \(p5)%", "5h Quota \(p5)%"),
                            tint: p5 <= 25 ? MOTheme.amber : MOTheme.emerald
                        )
                    }
                    if let pw = info.geminiWeeklyRemainingPercent {
                        compliancePill(
                            icon: "calendar",
                            text: l10n.t("周余量 \(pw)%", "Weekly \(pw)%"),
                            tint: pw <= 25 ? MOTheme.amber : .secondary
                        )
                    }
                    Spacer(minLength: 0)
                    AntigravityComplianceButton(isPresented: $showCompliancePopover)
                    Text("v\(info.serverVersion)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: scheme == .dark
                            ? [accentColor.opacity(status.isReady ? 0.14 : 0.09), Color.white.opacity(0.03)]
                            : [accentColor.opacity(status.isReady ? 0.09 : 0.055), Color.white.opacity(0.82)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(accentColor.opacity(scheme == .dark ? 0.36 : 0.28), lineWidth: 1)
        )
    }

    private var headline: String {
        switch status {
        case .ready:
            return isActiveProvider
                ? l10n.t("已通过官方 ACP 接入 Antigravity · \(currentModel)", "Connected via Official Antigravity ACP · \(currentModel)")
                : l10n.t("本机已登录 Antigravity · 一键免 Key 使用 Gemini 4 Neon", "Local Antigravity Signed In · 1-Click Gemini 4 Neon")
        case .connecting:
            return l10n.t("正在通过官方 ACP 协议握手本机 Antigravity…", "Connecting to local Antigravity via official ACP…")
        case .notAuthenticated:
            return l10n.t("已检测到本机 Antigravity CLI，尚未登录账号", "Antigravity CLI Detected · Sign-In Required")
        case .notInstalled:
            return l10n.t("本机未检测到 Antigravity CLI（agy）", "Local Antigravity CLI (agy) Not Detected")
        case .error:
            return l10n.t("Antigravity ACP 连接异常", "Antigravity ACP Connection Error")
        case .unknown:
            return l10n.t("快速接入本机 Antigravity（Gemini 4 Neon · 官方 ACP）", "Quick-Connect Local Antigravity (Gemini 4 Neon · ACP)")
        }
    }

    private var subtitle: String {
        switch status {
        case .ready(let info):
            return isActiveProvider
                ? l10n.t("当前直接使用本机官方运行环境（\(info.binaryPath)），Mac 诊断与 iPhone 深度会诊均已就绪。", "Using your unmodified local runtime (\(info.binaryPath)) for Mac & iPhone AI diagnostics.")
                : l10n.t("点击右侧按钮自动切换至官方 ACP 协议并启用 Gemini 4 Neon + Extra High，无需填写 API Key。", "Click to switch to official ACP with Gemini 4 Neon + Extra High — no API key needed.")
        case .connecting(let path):
            return l10n.t("正在校验未修改的官方运行时与登录状态：\(path)", "Verifying unmodified local runtime & sign-in state: \(path)")
        case .notAuthenticated:
            return l10n.t("请先在终端完成官方登录（MO 绝不接触你的 OAuth 凭证），登录完毕点击「重新检测」即可启用。", "Complete Google's official CLI login in Terminal (MO never touches OAuth tokens), then click Recheck.")
        case .notInstalled:
            return l10n.t("若你已有 Google Antigravity 账号，安装官方 CLI 后可合规免 Key 使用 Gemini 4 Neon；也可继续使用下方 API Key 或本地 Ollama。", "Install official Antigravity CLI to use Gemini 4 Neon compliantly via ACP, or continue using API keys / Ollama below.")
        case .error(_, let msg):
            return msg
        case .unknown:
            return l10n.t("若本机已安装并登录 Antigravity，点击即可通过官方 ACP 协议免 Key 接入 Gemini 4 Neon。", "If Antigravity is installed and signed in on this Mac, connect Gemini 4 Neon compliantly via ACP.")
        }
    }

    @ViewBuilder
    private var trailingActionControls: some View {
        switch status {
        case .ready:
            if isActiveProvider {
                Button(action: onRefreshStatus) {
                    Label(l10n.t("刷新状态", "Refresh"), systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Button(action: onConnectNeon) {
                    Label(l10n.t("一键接入 Neon", "Connect Neon"), systemImage: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(MOTheme.accentGradient, in: Capsule())
                        .scaleEffect(isCTAEnabledHover ? 1.03 : 1.0)
                }
                .buttonStyle(.plain)
                .onHover { isCTAEnabledHover = $0 }
                .animation(.easeOut(duration: 0.14), value: isCTAEnabledHover)
            }

        case .connecting:
            EmptyView()

        case .notAuthenticated:
            HStack(spacing: 8) {
                Button(action: onOpenTerminalLogin) {
                    Label(l10n.t("打开终端登录 (agy login)", "Sign In (agy login)"), systemImage: "terminal")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(MOTheme.amber)
                .controlSize(.small)

                Button(action: onRefreshStatus) {
                    Label(l10n.t("重新检测", "Recheck"), systemImage: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

        case .notInstalled:
            HStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.open(Self.officialURL)
                } label: {
                    Label(l10n.t("安装 Antigravity", "Get Antigravity"), systemImage: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(action: onRefreshStatus) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(l10n.t("重新检测本机 agy CLI", "Recheck local agy CLI"))
            }

        case .error:
            Button(action: onConnectNeon) {
                Label(l10n.t("重试接入", "Retry"), systemImage: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(MOTheme.coral)
            .controlSize(.small)

        case .unknown:
            Button(action: onConnectNeon) {
                Label(l10n.t("一键接入 Gemini 4 Neon", "Connect Gemini 4 Neon"), systemImage: "bolt.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(MOTheme.accentGradient, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func compliancePill(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(tint.opacity(0.11), in: Capsule())
    }
}

/// Restrained clickable badge opening a Liquid Glass popover with Google's primary official
/// Antigravity FAQ, ACP integration docs, and Terms of Service links endorsing MO-Clean's usage.
private struct AntigravityComplianceButton: View {
    @Binding var isPresented: Bool
    @Environment(LocalizationManager.self) private var l10n
    @State private var isHovered: Bool = false

    private static let faqURL = URL(string: "https://antigravity.google/docs/faq")!
    private static let acpDocsURL = URL(string: "https://antigravity.google/docs/cli/acp")!
    private static let termsURL = URL(string: "https://antigravity.google/terms")!

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(l10n.t("Google 官方合规依据", "Google Policy Proof"))
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(MOTheme.sky)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(MOTheme.sky.opacity(isHovered ? 0.19 : 0.11), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(MOTheme.sky.opacity(isHovered ? 0.45 : 0.25), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MOTheme.emerald)
                    Text(l10n.t("Google Antigravity 官方合规背书", "Official Google Antigravity Compliance"))
                        .font(.system(size: 13, weight: .bold))
                }

                Text(l10n.t(
                    "Google 官方 FAQ 明确许可：允许第三方界面通过官方 Agent Client Protocol（ACP）驱动本机未经修改的 Antigravity 运行时（agy acp）。登录态、模型推理与配额完全由本机官方运行时独立完成，MO 绝不接触或复用任何 OAuth 令牌。",
                    "Google's official FAQ explicitly permits wrapping the unmodified Antigravity runtime via the Agent Client Protocol (agy acp). Authentication, inference, and quota remain strictly inside Google's official CLI — MO never accesses OAuth tokens."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 5) {
                    bulletRow(l10n.t("仅启动未修改官方二进制 `agy acp --sandbox`", "Runs unmodified official `agy acp --sandbox` only"))
                    bulletRow(l10n.t("强制 `plan` 只读模式 + 隔离空目录 + 拒绝非预期写权限", "Forces read-only `plan` mode + empty workspace + denies writes"))
                    bulletRow(l10n.t("仅限个人本机使用，绝不改装代理或共享账号", "Personal local desktop use only — never a proxy or shared pool"))
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text(l10n.t("点击核验 Google 一手官方文档：", "Verify via Google Official Sources:"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)

                    officialLinkRow(
                        title: l10n.t("Google Antigravity 官方 FAQ（第三方与 ACP 政策原文）", "Official FAQ — Third-Party Software & ACP Policy"),
                        subtitle: "antigravity.google/docs/faq",
                        url: Self.faqURL
                    )
                    officialLinkRow(
                        title: l10n.t("Google Antigravity 官方 ACP 接入指南（agy acp）", "Official CLI ACP Guide (agy acp)"),
                        subtitle: "antigravity.google/docs/cli/acp",
                        url: Self.acpDocsURL
                    )
                    officialLinkRow(
                        title: l10n.t("Google Antigravity 附加服务条款（Terms of Service）", "Antigravity Additional Terms of Service"),
                        subtitle: "antigravity.google/terms",
                        url: Self.termsURL
                    )
                }
            }
            .padding(16)
            .frame(width: 390)
        }
    }

    private func bulletRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(MOTheme.emerald)
                .padding(.top, 2)
            Text(text)
                .font(.caption2)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func officialLinkRow(title: String, subtitle: String, url: URL) -> some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MOTheme.sky)
                }
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .font(.caption)
                    .foregroundStyle(MOTheme.sky)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

public func formatBytes(_ bytes: Int64) -> String {
    if bytes <= 0 { return "0 B" }
    let gb = Double(bytes) / 1e9
    if gb >= 1.0 { return String(format: "%.2f GB", gb) }
    let mb = Double(bytes) / 1e6
    if mb >= 1.0 { return String(format: "%.1f MB", mb) }
    let kb = Double(bytes) / 1e3
    return String(format: "%.0f KB", kb)
}

// MARK: - CJK-Safe Native SwiftUI Markdown Renderer

/// Native, zero-dependency Markdown renderer tailored for AI diagnostic & feasibility replies.
/// Correctly parses headings, ordered/unordered lists, fenced code blocks, blockquotes, pipe tables,
/// horizontal dividers, links, inline code pills, and CJK-adjacent bold/italic (`**这是什么**：`, `**Antigravity**(及`)
/// where standard CommonMark flanking rules frequently fail on Chinese punctuation.
public struct MOMarkdownView: View {
    public let text: String
    public var fontSize: CGFloat
    public var accentColor: Color
    public var blockSpacing: CGFloat

    public init(
        _ text: String,
        fontSize: CGFloat = 12,
        accentColor: Color = MOTheme.emerald,
        blockSpacing: CGFloat = 6
    ) {
        self.text = text
        self.fontSize = fontSize
        self.accentColor = accentColor
        self.blockSpacing = blockSpacing
    }

    public var body: some View {
        let blocks = MOMarkdownParser.parseBlocks(text)
        VStack(alignment: .leading, spacing: blockSpacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { idx, block in
                blockView(block, isFirst: idx == 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func blockView(_ block: MOMarkdownBlock, isFirst: Bool) -> some View {
        switch block {
        case .heading(let level, let content):
            let headingSize: CGFloat = switch level {
            case 1: fontSize + 4
            case 2: fontSize + 2.5
            case 3: fontSize + 1.5
            default: fontSize + 0.5
            }
            Text(MOMarkdownParser.parseInline(content, fontSize: headingSize, baseBold: true))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, isFirst ? 0 : (level <= 2 ? 6 : 3))

        case .orderedListItem(let marker, let indent, let content):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(marker)
                    .font(.system(size: fontSize, weight: .semibold).monospacedDigit())
                    .foregroundStyle(accentColor)
                    .frame(minWidth: 16, alignment: .trailing)
                Text(MOMarkdownParser.parseInline(content, fontSize: fontSize))
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, CGFloat(min(indent, 3)) * 14)

        case .unorderedListItem(let indent, let content):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(accentColor)
                    .frame(width: 12, alignment: .center)
                Text(MOMarkdownParser.parseInline(content, fontSize: fontSize))
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, CGFloat(min(indent, 3)) * 14)

        case .blockquote(let content):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accentColor.opacity(0.65))
                    .frame(width: 2.5)
                Text(MOMarkdownParser.parseInline(content, fontSize: fontSize))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

        case .codeBlock(let language, let code):
            VStack(alignment: .leading, spacing: 4) {
                if let lang = language, !lang.isEmpty {
                    Text(lang)
                        .font(.system(size: max(9.5, fontSize - 2.5), weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(size: max(10.5, fontSize - 1), design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .table(let headers, let rows):
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                        Text(MOMarkdownParser.parseInline(h, fontSize: max(10.5, fontSize - 0.5), baseBold: true))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.06))

                ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                    Divider().opacity(0.45)
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(0..<headers.count, id: \.self) { cIdx in
                            let cell = cIdx < row.count ? row[cIdx] : ""
                            Text(MOMarkdownParser.parseInline(cell, fontSize: max(10.5, fontSize - 0.5)))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(rIdx % 2 == 1 ? Color.primary.opacity(0.025) : Color.clear)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            )

        case .divider:
            Divider().opacity(0.55).padding(.vertical, 2)

        case .paragraph(let content):
            Text(MOMarkdownParser.parseInline(content, fontSize: fontSize))
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

public enum MOMarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case orderedListItem(marker: String, indent: Int, text: String)
    case unorderedListItem(indent: Int, text: String)
    case blockquote(text: String)
    case codeBlock(language: String?, code: String)
    case table(headers: [String], rows: [[String]])
    case divider
    case paragraph(text: String)
}

public enum MOMarkdownParser {
    public static func parseBlocks(_ raw: String) -> [MOMarkdownBlock] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var blocks: [MOMarkdownBlock] = []
        var paragraphBuffer: [String] = []
        var i = 0

        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            let joined = paragraphBuffer.joined(separator: "\n")
            if !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks.append(.paragraph(text: joined))
            }
            paragraphBuffer.removeAll()
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Blank line
            if trimmed.isEmpty {
                flushParagraph()
                i += 1
                continue
            }

            // Fenced code block ```
            if trimmed.hasPrefix("```") {
                flushParagraph()
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(.codeBlock(language: lang.isEmpty ? nil : lang, code: codeLines.joined(separator: "\n")))
                continue
            }

            // Horizontal divider (---, ***, ___)
            if isDividerLine(trimmed) {
                flushParagraph()
                blocks.append(.divider)
                i += 1
                continue
            }

            // Heading (# ... ######)
            if let (level, title) = parseHeading(trimmed) {
                flushParagraph()
                blocks.append(.heading(level: level, text: title))
                i += 1
                continue
            }

            // Markdown pipe table
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flushParagraph()
                let headers = splitTableRow(trimmed)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    guard !rowTrimmed.isEmpty && rowTrimmed.contains("|") else { break }
                    rows.append(splitTableRow(rowTrimmed))
                    i += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            // Blockquote (> ...)
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quoteLines: [String] = []
                while i < lines.count {
                    let qTrim = lines[i].trimmingCharacters(in: .whitespaces)
                    guard qTrim.hasPrefix(">") else { break }
                    var content = String(qTrim.dropFirst())
                    if content.hasPrefix(" ") { content.removeFirst() }
                    quoteLines.append(content)
                    i += 1
                }
                blocks.append(.blockquote(text: quoteLines.joined(separator: "\n")))
                continue
            }

            // Ordered list item (1. / 1) / 1、)
            if let (marker, indent, content) = parseOrderedListItem(line) {
                flushParagraph()
                blocks.append(.orderedListItem(marker: marker, indent: indent, text: content))
                i += 1
                continue
            }

            // Unordered list item (- / * / + / •)
            if let (indent, content) = parseUnorderedListItem(line) {
                flushParagraph()
                blocks.append(.unorderedListItem(indent: indent, text: content))
                i += 1
                continue
            }

            // Regular paragraph line
            paragraphBuffer.append(trimmed)
            i += 1
        }

        flushParagraph()
        return blocks
    }

    private static func leadingIndentLevel(_ line: String) -> Int {
        var spaces = 0
        for ch in line {
            if ch == " " { spaces += 1 }
            else if ch == "\t" { spaces += 2 }
            else { break }
        }
        return spaces / 2
    }

    private static func isDividerLine(_ trimmed: String) -> Bool {
        guard trimmed.count >= 3 else { return false }
        let stripped = trimmed.filter { !$0.isWhitespace }
        guard stripped.count >= 3, let first = stripped.first, first == "-" || first == "*" || first == "_" else {
            return false
        }
        return stripped.allSatisfy { $0 == first }
    }

    private static func parseHeading(_ trimmed: String) -> (Int, String)? {
        var hashes = 0
        for ch in trimmed {
            if ch == "#" { hashes += 1 } else { break }
        }
        guard (1...6).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        let title = rest.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : (hashes, title)
    }

    private static func parseOrderedListItem(_ line: String) -> (String, Int, String)? {
        let indent = leadingIndentLevel(line)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        var idx = trimmed.startIndex
        var digits = ""
        while idx < trimmed.endIndex, trimmed[idx].isASCII && trimmed[idx].isNumber, digits.count < 3 {
            digits.append(trimmed[idx])
            idx = trimmed.index(after: idx)
        }
        guard !digits.isEmpty, idx < trimmed.endIndex else { return nil }
        let delim = trimmed[idx]
        guard delim == "." || delim == ")" || delim == "、" else { return nil }
        let afterDelim = trimmed.index(after: idx)
        if delim == "." || delim == ")" {
            guard afterDelim < trimmed.endIndex, trimmed[afterDelim] == " " else { return nil }
        }
        let body = String(trimmed[afterDelim...]).trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty else { return nil }
        return ("\(digits).", indent, body)
    }

    private static func parseUnorderedListItem(_ line: String) -> (Int, String)? {
        let indent = leadingIndentLevel(line)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first,
              (first == "-" || first == "*" || first == "+" || first == "•"),
              trimmed.count >= 2 else { return nil }
        let second = trimmed[trimmed.index(after: trimmed.startIndex)]
        guard second == " " else { return nil }
        let body = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty else { return nil }
        return (indent, body)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") && trimmed.contains("|") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: ")
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    // MARK: - Inline Markdown Tokenizer (CJK Punctuation Safe)

    public static func parseInline(
        _ raw: String,
        fontSize: CGFloat,
        baseBold: Bool = false,
        baseItalic: Bool = false,
        baseStrikethrough: Bool = false
    ) -> AttributedString {
        let chars = Array(raw)
        let n = chars.count
        var result = AttributedString()
        var buffer = ""
        var i = 0

        func styledFont(bold: Bool, italic: Bool) -> Font {
            let base: Font = .system(size: fontSize, weight: bold ? .bold : .regular)
            return italic ? base.italic() : base
        }

        func flushBuffer() {
            guard !buffer.isEmpty else { return }
            var piece = AttributedString(buffer)
            piece.font = styledFont(bold: baseBold, italic: baseItalic)
            if baseStrikethrough {
                piece.strikethroughStyle = .single
            }
            result.append(piece)
            buffer.removeAll(keepingCapacity: true)
        }

        func isIdentChar(_ ch: Character) -> Bool {
            ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_")
        }

        while i < n {
            let ch = chars[i]

            // 1. Backslash escape
            if ch == "\\", i + 1 < n {
                let next = chars[i + 1]
                if "\\`*_{}[]()#+-.!~".contains(next) {
                    buffer.append(next)
                    i += 2
                    continue
                }
            }

            // 2. Inline code `...` or ``...``
            if ch == "`" {
                var tickCount = 0
                while i + tickCount < n && chars[i + tickCount] == "`" {
                    tickCount += 1
                }
                if let closeIdx = findClosingToken(chars, token: Array(repeating: "`", count: tickCount), from: i + tickCount) {
                    let codeText = String(chars[(i + tickCount)..<closeIdx]).trimmingCharacters(in: .whitespaces)
                    if !codeText.isEmpty {
                        flushBuffer()
                        var codeAttr = AttributedString("\u{2009}\(codeText)\u{2009}")
                        codeAttr.font = .system(size: max(10.5, fontSize - 0.5), weight: baseBold ? .semibold : .regular, design: .monospaced)
                        codeAttr.backgroundColor = Color.primary.opacity(0.085)
                        result.append(codeAttr)
                        i = closeIdx + tickCount
                        continue
                    }
                }
            }

            // 3. Markdown Link [label](url)
            if ch == "[", let (label, urlStr, endIdx) = parseLink(chars, from: i) {
                if let url = URL(string: urlStr),
                   let scheme = url.scheme?.lowercased(),
                   (scheme == "https" || scheme == "http" || scheme == "mailto") {
                    flushBuffer()
                    var linkAttr = parseInline(label, fontSize: fontSize, baseBold: baseBold, baseItalic: baseItalic, baseStrikethrough: baseStrikethrough)
                    linkAttr.link = url
                    linkAttr.foregroundColor = MOTheme.sky
                    result.append(linkAttr)
                    i = endIdx
                    continue
                }
            }

            // 4. Bold + Italic ***...***
            if i + 2 < n && chars[i] == "*" && chars[i + 1] == "*" && chars[i + 2] == "*" {
                if let closeIdx = findClosingToken(chars, token: ["*", "*", "*"], from: i + 3), closeIdx > i + 3 {
                    flushBuffer()
                    let inner = String(chars[(i + 3)..<closeIdx])
                    result.append(parseInline(inner, fontSize: fontSize, baseBold: true, baseItalic: true, baseStrikethrough: baseStrikethrough))
                    i = closeIdx + 3
                    continue
                }
            }

            // 5. Bold **...** (CJK punctuation safe)
            if i + 1 < n && chars[i] == "*" && chars[i + 1] == "*" {
                if let closeIdx = findClosingToken(chars, token: ["*", "*"], from: i + 2), closeIdx > i + 2 {
                    let inner = String(chars[(i + 2)..<closeIdx])
                    if !inner.trimmingCharacters(in: .whitespaces).isEmpty {
                        flushBuffer()
                        result.append(parseInline(inner, fontSize: fontSize, baseBold: true, baseItalic: baseItalic, baseStrikethrough: baseStrikethrough))
                        i = closeIdx + 2
                        continue
                    }
                }
            }

            // 6. Bold __...__ (identifier-boundary protected)
            if i + 1 < n && chars[i] == "_" && chars[i + 1] == "_",
               (i == 0 || !isIdentChar(chars[i - 1])) {
                if let closeIdx = findClosingToken(chars, token: ["_", "_"], from: i + 2),
                   closeIdx > i + 2,
                   (closeIdx + 2 >= n || !isIdentChar(chars[closeIdx + 2])) {
                    let inner = String(chars[(i + 2)..<closeIdx])
                    if !inner.trimmingCharacters(in: .whitespaces).isEmpty {
                        flushBuffer()
                        result.append(parseInline(inner, fontSize: fontSize, baseBold: true, baseItalic: baseItalic, baseStrikethrough: baseStrikethrough))
                        i = closeIdx + 2
                        continue
                    }
                }
            }

            // 7. Strikethrough ~~...~~
            if i + 1 < n && chars[i] == "~" && chars[i + 1] == "~" {
                if let closeIdx = findClosingToken(chars, token: ["~", "~"], from: i + 2), closeIdx > i + 2 {
                    flushBuffer()
                    let inner = String(chars[(i + 2)..<closeIdx])
                    result.append(parseInline(inner, fontSize: fontSize, baseBold: baseBold, baseItalic: baseItalic, baseStrikethrough: true))
                    i = closeIdx + 2
                    continue
                }
            }

            // 8. Italic *...* (must not open on space or double **)
            if ch == "*", i + 1 < n, chars[i + 1] != " ", chars[i + 1] != "*" {
                if let closeIdx = findSingleClosingDelimiter(chars, delim: "*", from: i + 1), closeIdx > i + 1 {
                    flushBuffer()
                    let inner = String(chars[(i + 1)..<closeIdx])
                    result.append(parseInline(inner, fontSize: fontSize, baseBold: baseBold, baseItalic: true, baseStrikethrough: baseStrikethrough))
                    i = closeIdx + 1
                    continue
                }
            }

            // 9. Italic _..._ (identifier-boundary protected so snake_case symbols stay untouched)
            if ch == "_", i + 1 < n, chars[i + 1] != " ", chars[i + 1] != "_",
               (i == 0 || !isIdentChar(chars[i - 1])) {
                if let closeIdx = findSingleClosingDelimiter(chars, delim: "_", from: i + 1),
                   closeIdx > i + 1,
                   (closeIdx + 1 >= n || !isIdentChar(chars[closeIdx + 1])) {
                    flushBuffer()
                    let inner = String(chars[(i + 1)..<closeIdx])
                    result.append(parseInline(inner, fontSize: fontSize, baseBold: baseBold, baseItalic: true, baseStrikethrough: baseStrikethrough))
                    i = closeIdx + 1
                    continue
                }
            }

            buffer.append(ch)
            i += 1
        }

        flushBuffer()
        return result
    }

    private static func findClosingToken(_ chars: [Character], token: [Character], from start: Int) -> Int? {
        let m = token.count
        guard start + m <= chars.count else { return nil }
        let skipBackticks = (token.first != "`")
        var j = start
        while j + m <= chars.count {
            if chars[j] == "\\" {
                j += 2
                continue
            }
            if skipBackticks && chars[j] == "`" {
                var ticks = 0
                while j + ticks < chars.count && chars[j + ticks] == "`" {
                    ticks += 1
                }
                if let endCode = findClosingToken(chars, token: Array(repeating: "`", count: ticks), from: j + ticks) {
                    j = endCode + ticks
                    continue
                }
            }
            var matched = true
            for k in 0..<m {
                if chars[j + k] != token[k] {
                    matched = false
                    break
                }
            }
            if matched { return j }
            j += 1
        }
        return nil
    }

    private static func findSingleClosingDelimiter(_ chars: [Character], delim: Character, from start: Int) -> Int? {
        var j = start
        while j < chars.count {
            if chars[j] == "\\" {
                j += 2
                continue
            }
            if chars[j] == "`" {
                // Skip over inline code spans
                if let endCode = findClosingToken(chars, token: ["`"], from: j + 1) {
                    j = endCode + 1
                    continue
                }
            }
            if chars[j] == delim {
                // Avoid matching part of ** or __
                let isDouble = (j + 1 < chars.count && chars[j + 1] == delim)
                if !isDouble && chars[j - 1] != " " {
                    return j
                }
                if isDouble {
                    j += 2
                    continue
                }
            }
            j += 1
        }
        return nil
    }

    private static func parseLink(_ chars: [Character], from start: Int) -> (String, String, Int)? {
        guard start < chars.count, chars[start] == "[" else { return nil }
        var j = start + 1
        var depth = 1
        while j < chars.count && depth > 0 {
            if chars[j] == "\\" { j += 2; continue }
            if chars[j] == "[" { depth += 1 }
            else if chars[j] == "]" { depth -= 1 }
            if depth > 0 { j += 1 }
        }
        guard depth == 0, j + 1 < chars.count, chars[j + 1] == "(" else { return nil }
        let label = String(chars[(start + 1)..<j])
        var k = j + 2
        var parenDepth = 1
        while k < chars.count && parenDepth > 0 {
            if chars[k] == "(" { parenDepth += 1 }
            else if chars[k] == ")" { parenDepth -= 1 }
            if parenDepth > 0 { k += 1 }
        }
        guard parenDepth == 0 else { return nil }
        let urlStr = String(chars[(j + 2)..<k]).trimmingCharacters(in: .whitespaces)
        guard !label.isEmpty && !urlStr.isEmpty else { return nil }
        return (label, urlStr, k + 1)
    }
}
