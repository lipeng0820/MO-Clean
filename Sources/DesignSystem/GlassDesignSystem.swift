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

public func formatBytes(_ bytes: Int64) -> String {
    if bytes <= 0 { return "0 B" }
    let gb = Double(bytes) / 1e9
    if gb >= 1.0 { return String(format: "%.2f GB", gb) }
    let mb = Double(bytes) / 1e6
    if mb >= 1.0 { return String(format: "%.1f MB", mb) }
    let kb = Double(bytes) / 1e3
    return String(format: "%.0f KB", kb)
}
