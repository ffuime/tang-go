import SwiftUI
import SpriteKit
import Observation

// MARK: - Endless×Infinite の画面（SwiftUI 側）

@Observable
final class EndlessModel: EndlessSceneHost {
    enum Phase { case title, playing, paused, over }

    static let shared = EndlessModel()

    var phase: Phase = .title
    var menuOpen = false
    var result = EndlessResult()
    var newBest = false
    var best: Int
    /// 0 オフ・1 弱・2 強
    var hapticsLevel: Int

    @ObservationIgnored let scene: EndlessScene

    private init() {
        let d = UserDefaults.standard
        best = d.integer(forKey: "endless.best")
        hapticsLevel = d.object(forKey: "endless.haptics") as? Int ?? 2
        let s = EndlessScene(size: CGSize(width: 390, height: 844))
        s.scaleMode = .resizeFill
        scene = s
        s.host = self
        s.best = best
        applyHaptics()
    }

    func setHaptics(_ level: Int) {
        hapticsLevel = level
        UserDefaults.standard.set(level, forKey: "endless.haptics")
        applyHaptics()
        scene.haptics.pop()
    }

    private func applyHaptics() {
        scene.haptics.level = hapticsLevel == 0 ? 0 : hapticsLevel == 1 ? 0.55 : 1
    }

    func start() {
        menuOpen = false
        scene.held = false
        scene.best = best
        scene.startRun()
        phase = .playing
    }

    func openMenu() {
        if phase == .playing {
            scene.held = true
            phase = .paused
        }
        menuOpen = true
    }

    func closeMenu() {
        menuOpen = false
        if phase == .paused {
            scene.held = false
            phase = .playing
        }
    }

    /// 別のアプリに切り替わったら止める
    func suspend() {
        if phase == .playing { openMenu() }
    }

    func sceneDidEnd(_ r: EndlessResult) {
        result = r
        newBest = r.distance > best
        if newBest {
            best = r.distance
            UserDefaults.standard.set(best, forKey: "endless.best")
        }
        phase = .over
    }
}

struct EndlessView: View {
    /// いま表示されていて、サイドバーも閉じている
    let active: Bool

    @Environment(\.openSidebar) private var openSidebar
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = EndlessModel.shared
    @State private var launched = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                if launched {
                    SpriteView(scene: model.scene, isPaused: !active,
                               preferredFramesPerSecond: 120, options: [.ignoresSiblingOrder])
                        .ignoresSafeArea()
                }
                overlay
            }
            .onAppear { applyInsets(geo.safeAreaInsets) }
            .onChange(of: geo.safeAreaInsets) { _, new in applyInsets(new) }
        }
        .statusBarHidden(active && model.phase == .playing)
        .persistentSystemOverlays(active && model.phase == .playing ? .hidden : .automatic)
        .onAppear { if active { launched = true } }
        .onChange(of: active) { _, now in
            if now {
                launched = true
                model.scene.haptics.wake()
            } else {
                model.suspend()
            }
        }
        .onChange(of: scenePhase) { _, now in
            if now != .active { model.suspend() } else { model.scene.haptics.wake() }
        }
    }

    private func applyInsets(_ e: EdgeInsets) {
        model.scene.safeTop = e.top
        model.scene.safeBottom = e.bottom
    }

    // MARK: 上に重ねる画面

    @ViewBuilder
    private var overlay: some View {
        ZStack {
            switch model.phase {
            case .title:
                EndlessTitle(best: model.best) { model.start() }
                    .transition(.opacity)
            case .over:
                EndlessGameOver(result: model.result, best: model.best, newBest: model.newBest) {
                    model.start()
                }
                .transition(.opacity.combined(with: .scale(scale: 1.1)))
            case .playing, .paused:
                EmptyView()
            }

            if model.menuOpen {
                EndlessMenu(model: model, openSidebar: openSidebar)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if !model.menuOpen {
                Button { model.openMenu() } label: {
                    Image(systemName: model.phase == .playing ? "pause.fill" : "line.3.horizontal")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial.opacity(0.9), in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                }
                .accessibilityLabel("メニュー")
                .padding(.trailing, 14)
                .padding(.top, 6)
            }
        }
        .animation(.spring(duration: 0.35), value: model.phase)
        .animation(.easeOut(duration: 0.2), value: model.menuOpen)
    }
}

// MARK: - ロゴ

private struct EndlessLogo: View {
    var size: CGFloat = 46
    @State private var glow = false

    var body: some View {
        VStack(spacing: -size * 0.18) {
            Text("ENDLESS")
                .font(.system(size: size, weight: .black, design: .rounded).italic())
            HStack(spacing: 6) {
                Text("×")
                    .font(.system(size: size * 0.8, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("INFINITE")
                    .font(.system(size: size, weight: .black, design: .rounded).italic())
            }
        }
        .foregroundStyle(
            LinearGradient(colors: [Color(red: 1, green: 0.35, blue: 0.75), Color(red: 0.35, green: 0.9, blue: 1)],
                           startPoint: .leading, endPoint: .trailing)
        )
        .shadow(color: Color(red: 1, green: 0.3, blue: 0.8).opacity(glow ? 0.9 : 0.4), radius: glow ? 18 : 8)
        .shadow(color: .black.opacity(0.6), radius: 2, y: 3)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

// MARK: - タイトル

private struct EndlessTitle: View {
    let best: Int
    let start: () -> Void
    @State private var pulse = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.65)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                EndlessLogo()
                    .rotationEffect(.degrees(-4))
                if best > 0 {
                    Label("BEST \(best.formatted()) m", systemImage: "trophy.fill")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.3))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.45), in: Capsule())
                }
                Spacer()
                VStack(spacing: 10) {
                    Text("TAP TO START")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .cyan.opacity(0.8), radius: pulse ? 14 : 4)
                        .scaleEffect(pulse ? 1.08 : 0.96)
                    Text("左右になぞって軍団を動かす・門と樽で兵を増やす")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.bottom, 70)
            }
            .padding(.horizontal, 24)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: start)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

// MARK: - ゲームオーバー

private struct EndlessGameOver: View {
    let result: EndlessResult
    let best: Int
    let newBest: Bool
    let retry: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 20) {
                Text("GAME OVER")
                    .font(.system(size: 44, weight: .black, design: .rounded).italic())
                    .foregroundStyle(
                        LinearGradient(colors: [Color(red: 1, green: 0.45, blue: 0.4), Color(red: 1, green: 0.2, blue: 0.5)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: .red.opacity(0.7), radius: 14)

                VStack(spacing: 2) {
                    Text("\(result.distance.formatted())")
                        .font(.system(size: 64, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text("m")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .scaleEffect(shown ? 1 : 0.4)

                if newBest {
                    Text("NEW BEST!")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.25))
                        .shadow(color: .yellow.opacity(0.8), radius: 10)
                        .scaleEffect(shown ? 1.1 : 0.6)
                } else {
                    Text("BEST \(best.formatted()) m")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }

                HStack(spacing: 10) {
                    stat("撃破", result.kills, "bolt.fill")
                    stat("最大兵数", result.maxArmy, "person.3.fill")
                    stat("ボス", result.bosses, "crown.fill")
                }

                Button(action: retry) {
                    Label("もう一度", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: 280)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(colors: [Color(red: 1, green: 0.35, blue: 0.7), Color(red: 0.4, green: 0.5, blue: 1)],
                                           startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .shadow(color: .pink.opacity(0.6), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(24)
        }
        .onAppear {
            withAnimation(.spring(duration: 0.5, bounce: 0.5).delay(0.1)) { shown = true }
        }
        .sensoryFeedback(.success, trigger: shown) { _, now in now && newBest }
    }

    private func stat(_ title: String, _ value: Int, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
            Text(EndlessScene.short(value))
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - メニュー

private struct EndlessMenu: View {
    let model: EndlessModel
    let openSidebar: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { model.closeMenu() }

            VStack(spacing: 14) {
                EndlessLogo(size: 26)
                    .padding(.bottom, 4)

                if model.phase == .paused {
                    menuButton("再開", "play.fill", tint: Color(red: 0.3, green: 0.8, blue: 1)) { model.closeMenu() }
                    menuButton("やり直す", "arrow.counterclockwise", tint: Color(red: 1, green: 0.4, blue: 0.7)) {
                        model.start()
                    }
                } else {
                    menuButton("閉じる", "xmark", tint: Color(red: 0.3, green: 0.8, blue: 1)) { model.closeMenu() }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("ハプティクス", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white.opacity(0.8))
                    Picker("ハプティクス", selection: Binding(get: { model.hapticsLevel }, set: { model.setHaptics($0) })) {
                        Text("オフ").tag(0)
                        Text("弱").tag(1)
                        Text("強").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(14)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                // 戻る：サイドバーを開いて別のアプリを選ぶ
                menuButton("アプリ一覧に戻る", "sidebar.left", tint: .white.opacity(0.18)) {
                    openSidebar()
                }
            }
            .padding(20)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.07, blue: 0.16).opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [.pink.opacity(0.8), .cyan.opacity(0.8)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.5
                    )
            )
            .shadow(color: .pink.opacity(0.35), radius: 24)
            .padding(24)
            .environment(\.colorScheme, .dark)
        }
    }

    private func menuButton(_ title: String, _ icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                Text(title)
                Spacer(minLength: 0)
            }
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(tint.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
