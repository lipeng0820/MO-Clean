import SwiftUI
import AVFoundation
import AppKit
import Observation

/// Native AVPlayerLayer surface with seamless obsidian backdrop (zero decode flash),
/// adaptive aspect-fill/fit scaling, audio playback, and clean static final-frame freeze.
private struct NativeVideoLayerView: NSViewRepresentable {
    let player: AVPlayer
    let useAspectFit: Bool

    func makeNSView(context: Context) -> PlayerContainerNSView {
        let view = PlayerContainerNSView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = useAspectFit ? .resizeAspect : .resizeAspectFill
        return view
    }

    func updateNSView(_ nsView: PlayerContainerNSView, context: Context) {
        if nsView.playerLayer.player !== player {
            nsView.playerLayer.player = player
        }
        let targetGravity: AVLayerVideoGravity = useAspectFit ? .resizeAspect : .resizeAspectFill
        if nsView.playerLayer.videoGravity != targetGravity {
            nsView.playerLayer.videoGravity = targetGravity
        }
    }

    final class PlayerContainerNSView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            let obsidian = CGColor(red: 0.055, green: 0.075, blue: 0.115, alpha: 1.0)
            layer?.backgroundColor = obsidian
            playerLayer.backgroundColor = obsidian
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            CATransaction.commit()
        }
    }
}

/// Deterministic playback controller managing AVPlayer, frame-accurate CTA reveal timing,
/// audio state, replay, and leak-free observer teardown.
@MainActor
@Observable
private final class IntroPlaybackController {
    var player: AVPlayer?
    var progress: Double = 0.0
    var showCTA: Bool = false
    var videoEnded: Bool = false
    var isMuted: Bool = false
    var hasVideo: Bool = false

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private let ctaRevealTimeSeconds: Double = 7.75
    private var expectedDuration: Double = 10.08

    func start(with url: URL?) {
        teardown()
        progress = 0.0
        showCTA = false
        videoEnded = false

        guard let url else {
            hasVideo = false
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1200))
                guard let self, !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.65, dampingFraction: 0.82)) {
                    self.showCTA = true
                    self.progress = 1.0
                }
            }
            return
        }

        hasVideo = true
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.actionAtItemEnd = .pause
        avPlayer.isMuted = isMuted
        self.player = avPlayer

        Task { [weak self] in
            if let cmDur = try? await asset.load(.duration) {
                let sec = CMTimeGetSeconds(cmDur)
                if sec.isFinite && sec > 1.0 {
                    self?.expectedDuration = sec
                }
            }
        }

        let interval = CMTime(seconds: 0.05, preferredTimescale: 600)
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let current = CMTimeGetSeconds(time)
            Task { @MainActor [weak self] in
                guard let self, current.isFinite else { return }
                self.progress = min(1.0, max(0.0, current / max(self.expectedDuration, 0.1)))
                if !self.showCTA && current >= self.ctaRevealTimeSeconds {
                    withAnimation(.spring(response: 0.72, dampingFraction: 0.84)) {
                        self.showCTA = true
                    }
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                withAnimation(.spring(response: 0.65, dampingFraction: 0.84)) {
                    self.progress = 1.0
                    self.videoEnded = true
                    self.showCTA = true
                }
            }
        }

        avPlayer.play()
    }

    func replay() {
        guard let player else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            showCTA = false
            videoEnded = false
            progress = 0.0
        }
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.player?.play()
            }
        }
    }

    func toggleMute() {
        isMuted.toggle()
        player?.isMuted = isMuted
    }

    func stop() {
        player?.pause()
    }

    func teardown() {
        if let obs = timeObserver, let p = player {
            p.removeTimeObserver(obs)
        }
        timeObserver = nil
        if let end = endObserver {
            NotificationCenter.default.removeObserver(end)
        }
        endObserver = nil
        player?.pause()
        player = nil
    }
}

/// Full-window CleanMyMac-caliber 10-second Intro Stage featuring the bundled Seedance 2.5 Pro
/// liquid-glass reveal animation (`MO_Intro_10s.mp4`), synchronized audio, static final-frame hold,
/// and seamless floating glass "Get Started" CTA positioned inside the lower-third obsidian safe zone.
public struct IntroVideoStageView: View {
    @Environment(LocalizationManager.self) private var l10n
    public let onFinish: () -> Void
    public let onSkipToAllSettings: () -> Void

    @State private var controller = IntroPlaybackController()
    @State private var ctaHover: Bool = false
    @State private var skipHover: Bool = false
    @State private var pulseOrbit: Bool = false

    private static let obsidianColor = Color(red: 0.055, green: 0.075, blue: 0.115)
    private let videoURL: URL? = IntroVideoStageView.resolveIntroVideoURL()

    public init(onFinish: @escaping () -> Void, onSkipToAllSettings: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onSkipToAllSettings = onSkipToAllSettings
    }

    /// Resolves custom user override first (`~/Library/Application Support/MO/Media/MO_Intro_10s.*`),
    /// then falls back to the bundled `MO_Intro_10s.mp4` embedded inside `MO.app`.
    public static func resolveIntroVideoURL() -> URL? {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        for ext in ["mp4", "mov"] {
            if let custom = appSup?.appendingPathComponent("MO/Media/MO_Intro_10s.\(ext)"),
               FileManager.default.fileExists(atPath: custom.path) {
                return custom
            }
            if let bundled = Bundle.main.url(forResource: "MO_Intro_10s", withExtension: ext) {
                return bundled
            }
            if let bundledSub = Bundle.main.url(forResource: "MO_Intro_10s", withExtension: ext, subdirectory: "Media") {
                return bundledSub
            }
        }
        return nil
    }

    public var body: some View {
        GeometryReader { geo in
            let aspect = geo.size.width / max(geo.size.height, 1)
            // Keep full-bleed aspect-fill on all normal Mac windows (16:10..16:9);
            // switch to aspect-fit only on ultrawide stretches (>1.92) so "MO" never clips vertically.
            let useAspectFit = aspect > 1.92
            let ctaBottomPadding = max(30, min(58, geo.size.height * 0.062))

            ZStack {
                Self.obsidianColor
                    .ignoresSafeArea(.all)

                // Layer 1: Native 10s Intro Video OR Procedural Fallback
                if let player = controller.player {
                    NativeVideoLayerView(player: player, useAspectFit: useAspectFit)
                        .ignoresSafeArea(.all)
                } else if !controller.hasVideo {
                    proceduralStage
                }

                // Feather-soft lower-edge scrim only in bottom 22% so floating glass CTA reads crisply
                // without dimming the luminous MO emblem or "MO" wordmark above it.
                VStack(spacing: 0) {
                    Spacer()
                    LinearGradient(
                        colors: [Color.clear, Self.obsidianColor.opacity(0.42)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: max(120, geo.size.height * 0.22))
                }
                .ignoresSafeArea(.all)
                .allowsHitTesting(false)

                // Layer 2: Top-Right Discreet Utility Controls (top-left kept completely clear for traffic lights)
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Spacer()

                        if controller.hasVideo && controller.videoEnded {
                            Button {
                                controller.replay()
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .frame(width: 30, height: 30)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 0.75))
                            }
                            .buttonStyle(.plain)
                            .help(l10n.t("重播开场动画", "Replay Intro"))
                            .transition(.opacity.combined(with: .scale(scale: 0.85)))
                        }

                        if controller.hasVideo {
                            Button {
                                controller.toggleMute()
                            } label: {
                                Image(systemName: controller.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .frame(width: 30, height: 30)
                                    .background(.ultraThinMaterial, in: Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 0.75))
                            }
                            .buttonStyle(.plain)
                            .help(controller.isMuted ? l10n.t("取消静音", "Unmute") : l10n.t("静音", "Mute"))
                        }

                        Button {
                            controller.stop()
                            onSkipToAllSettings()
                        } label: {
                            HStack(spacing: 5) {
                                Text(l10n.t("跳过动画", "Skip"))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(skipHover ? 0.96 : 0.76))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(skipHover ? 0.28 : 0.14), lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                        .onHover { skipHover = $0 }
                    }
                    .padding(.top, 14)
                    .padding(.trailing, 20)

                    Spacer()

                    // Layer 3: Seamless Floating Liquid-Glass CTA inside the lower-third obsidian safe zone
                    VStack(spacing: 12) {
                        if controller.showCTA {
                            Button {
                                controller.stop()
                                onFinish()
                            } label: {
                                HStack(spacing: 10) {
                                    Text(l10n.s(.onboardingStartBtn))
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .tracking(0.3)
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .offset(x: ctaHover ? 2 : 0)
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 34)
                                .padding(.vertical, 13)
                                .background {
                                    ZStack {
                                        Capsule().fill(.ultraThinMaterial)
                                        Capsule().fill(
                                            LinearGradient(
                                                colors: [
                                                    MOTheme.emerald.opacity(ctaHover ? 0.88 : 0.74),
                                                    MOTheme.sky.opacity(ctaHover ? 0.86 : 0.70)
                                                ],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                    }
                                }
                                .overlay {
                                    Capsule()
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [.white.opacity(0.55), .white.opacity(0.14)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 1.0
                                        )
                                }
                                .shadow(color: MOTheme.emerald.opacity(ctaHover ? 0.52 : 0.34), radius: ctaHover ? 24 : 16, y: 6)
                                .scaleEffect(ctaHover ? 1.03 : 1.0)
                                .animation(.spring(response: 0.3, dampingFraction: 0.72), value: ctaHover)
                            }
                            .buttonStyle(.plain)
                            .onHover { ctaHover = $0 }
                            .transition(.opacity.combined(with: .offset(y: 12)).combined(with: .scale(scale: 0.95)))

                            Button {
                                controller.stop()
                                onSkipToAllSettings()
                            } label: {
                                Text(l10n.t("或跳过 3 步引导，直接进入全部设置", "Or skip 3-step guide & open all settings"))
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.58))
                            }
                            .buttonStyle(.plain)
                            .transition(.opacity)
                        }
                    }
                    .frame(minHeight: 74)
                    .padding(.bottom, ctaBottomPadding)
                }

                // Ultra-refined 2pt ambient hairline progress along the very bottom edge during playback
                if controller.hasVideo && !controller.showCTA {
                    VStack {
                        Spacer()
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Rectangle()
                                    .fill(.white.opacity(0.06))
                                Rectangle()
                                    .fill(MOTheme.accentGradient)
                                    .opacity(0.55)
                                    .frame(width: max(0, barGeo.size.width * controller.progress))
                                    .animation(.linear(duration: 0.08), value: controller.progress)
                            }
                        }
                        .frame(height: 2)
                    }
                    .ignoresSafeArea(.all)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            pulseOrbit = true
            controller.start(with: videoURL)
        }
        .onDisappear {
            controller.teardown()
        }
    }

    private var proceduralStage: some View {
        ZStack {
            LiquidGlassBackground()

            Circle()
                .fill(
                    RadialGradient(
                        colors: [MOTheme.emerald.opacity(0.28), MOTheme.sky.opacity(0.14), Color.clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 260
                    )
                )
                .frame(width: 480, height: 480)
                .scaleEffect(pulseOrbit ? 1.08 : 0.94)
                .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true), value: pulseOrbit)
                .offset(y: -36)

            VStack(spacing: 18) {
                MOEmblem(size: 96, interactive: true)
                    .scaleEffect(pulseOrbit ? 1.02 : 0.98)
                    .animation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: pulseOrbit)

                VStack(spacing: 6) {
                    Text("MO")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .tracking(2)
                    Text(l10n.t("以克制与透明，守护你的 Mac 宁静体验", "Calm forensic health & safe care for your Mac"))
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .offset(y: -48)
        }
    }
}
