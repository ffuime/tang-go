import SwiftUI
import SwiftData
import Observation

// MARK: - 左のサイドバー（アプリ一覧）

enum MiniApp: String, CaseIterable, Identifiable {
    case tango, scame, endless
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tango: return "Tang-go"
        case .scame: return "Scame"
        case .endless: return "Endless×Infinite"
        }
    }

    var icon: String {
        switch self {
        case .tango: return "character.book.closed.fill"
        case .scame: return "doc.viewfinder.fill"
        case .endless: return "infinity"
        }
    }

    var subtitle: String {
        switch self {
        case .tango: return "単語帳"
        case .scame: return "プリントのスキャン"
        case .endless: return "エンドレス無双ゲーム"
        }
    }

    var color: Color {
        switch self {
        case .tango: return .appAccent
        case .scame: return .orange
        case .endless: return .pink
        }
    }
}

/// サイドバーからアプリ内の画面を開くための合図
@Observable
final class AppRouter {
    static let shared = AppRouter()
    /// 開きたいフォルダ
    var openDeckID: PersistentIdentifier?
    /// 開きたい画面
    var openStats = 0
    var openSettings = 0
}

private struct OpenSidebarKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var openSidebar: () -> Void {
        get { self[OpenSidebarKey.self] }
        set { self[OpenSidebarKey.self] = newValue }
    }
}

struct SidebarButton: View {
    @Environment(\.openSidebar) private var openSidebar

    var body: some View {
        Button { openSidebar() } label: { Image(systemName: "sidebar.left") }
            .accessibilityLabel("アプリ一覧")
    }
}

// MARK: - スライド式サイドバー

/// 各アプリの一番上の画面が入っているナビゲーションを覚えておく
private final class SidebarRoots {
    static let shared = SidebarRoots()
    private var views: [MiniApp: Weak] = [:]
    private struct Weak { weak var view: UIView? }

    func set(_ view: UIView, for app: MiniApp) {
        views[app] = Weak(view: view)
    }

    /// 画面を進んでいるときは false（左端スワイプは「戻る」に使う）
    func isAtRoot(_ app: MiniApp) -> Bool {
        var responder: UIResponder? = views[app]?.view
        while let current = responder {
            if let nav = current as? UINavigationController {
                return nav.viewControllers.count <= 1
            }
            responder = current.next
        }
        return true
    }
}

private struct RootMarker: UIViewRepresentable {
    let app: MiniApp

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        SidebarRoots.shared.set(view, for: app)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

extension View {
    func sidebarRoot(_ app: MiniApp) -> some View {
        background(RootMarker(app: app))
    }
}

// MARK: 行の横スワイプがある場所

private final class SwipeExclusions {
    static let shared = SwipeExclusions()
    private let views = NSHashTable<UIView>.weakObjects()

    func add(_ view: UIView) { views.add(view) }

    func contains(_ point: CGPoint, in window: UIWindow) -> Bool {
        views.allObjects.contains { view in
            view.window === window && view.bounds.contains(view.convert(point, from: window))
        }
    }
}

private struct ExclusionMarker: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        SwipeExclusions.shared.add(view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

extension View {
    func sidebarSwipeExcluded() -> some View {
        background(ExclusionMarker())
    }
}

// MARK: 指に追従する横スワイプ

private struct SidebarPan: UIViewRepresentable {
    let isOpen: () -> Bool
    let isAtRoot: () -> Bool
    let onBegin: () -> Void
    let onChange: (CGFloat) -> Void
    /// 移動量と横方向の速さ
    let onEnd: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        view.recognizer.addTarget(context.coordinator, action: #selector(Coordinator.pan(_:)))
        view.recognizer.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: Anchor, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ uiView: Anchor, coordinator: Coordinator) {
        uiView.recognizer.view?.removeGestureRecognizer(uiView.recognizer)
    }

    final class Anchor: UIView {
        let recognizer: UIPanGestureRecognizer = {
            let r = UIPanGestureRecognizer()
            r.maximumNumberOfTouches = 1
            return r
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SidebarPan
        /// 左端とみなす幅
        private let edge: CGFloat = 24

        init(_ parent: SidebarPan) { self.parent = parent }

        @objc func pan(_ r: UIPanGestureRecognizer) {
            let x = r.translation(in: r.view).x
            switch r.state {
            case .began: parent.onBegin()
            case .changed: parent.onChange(x)
            case .ended: parent.onEnd(x, r.velocity(in: r.view).x)
            case .cancelled, .failed: parent.onEnd(0, 0)
            default: break
            }
        }

        /// シートや全画面表示が出ている間は触らない
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            (g.view as? UIWindow)?.rootViewController?.presentedViewController == nil
        }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let r = g as? UIPanGestureRecognizer, let window = r.view as? UIWindow else { return false }
            let velocity = r.velocity(in: window)
            // はっきり横向きのときだけ（縦スクロールを邪魔しない）
            if abs(velocity.x) < abs(velocity.y) * 1.5 { return false }
            if parent.isOpen() { return velocity.x < 0 }
            if velocity.x <= 0 || !parent.isAtRoot() { return false }

            let location = r.location(in: window)
            let moved = r.translation(in: window)
            let start = CGPoint(x: location.x - moved.x, y: location.y - moved.y)
            if start.x <= edge { return true }
            if SwipeExclusions.shared.contains(start, in: window) { return false }

            // 横スクロールの途中や、文字入力・スライダーの上では反応しない
            var view = window.hitTest(start, with: nil)
            while let current = view {
                if current is UISlider || current is UITextField || current is UITextView { return false }
                if let scroll = current as? UIScrollView,
                   scroll.contentSize.width > scroll.bounds.width + 1,
                   scroll.contentOffset.x > -scroll.adjustedContentInset.left {
                    return false
                }
                view = current.superview
            }
            return true
        }

        /// 横スワイプと判定できたら、スクロールより優先する
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}

// MARK: 本体

/// アニメーション中の今の位置を覚えておく（途中でつかめるように）
private final class PositionTracker {
    var value: CGFloat = 0
}

/// サイドバーの開き具合に合わせて、本体画面を動かす
private struct SlidingCard: ViewModifier, Animatable {
    var position: CGFloat
    let width: CGFloat
    let tracker: PositionTracker
    let onClose: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: CGFloat {
        get { position }
        set {
            position = newValue
            tracker.value = newValue
        }
    }

    private var progress: CGFloat { min(max(position / max(width, 1), 0), 1) }

    private var shape: RoundedRectangle {
        // 閉じているときは角を丸めない
        RoundedRectangle(cornerRadius: min(max(position, 0), 48), style: .continuous)
    }

    private var dim: Color {
        colorScheme == .dark ? Color.white.opacity(0.07 * progress) : Color.black.opacity(0.12 * progress)
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                dim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .allowsHitTesting(position > 0.5)
                    .onTapGesture(perform: onClose)
                    .accessibilityLabel("サイドバーを閉じる")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHidden(position < 0.5)
            }
            .mask { shape.ignoresSafeArea() }
            .overlay {
                shape
                    .stroke(Color.primary.opacity(0.1 * progress), lineWidth: 1)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .background {
                shape
                    .fill(Color(.systemGroupedBackground))
                    .shadow(color: .black.opacity(0.18 * progress), radius: 18)
                    .ignoresSafeArea()
            }
            .offset(x: position)
    }
}

struct AppContainer: View {
    @AppStorage("scame.currentApp") private var current = MiniApp.tango.rawValue
    /// 本体画面の位置（0 が閉じた状態）
    @State private var position: CGFloat = 0
    @State private var open = false
    @State private var dragBase: CGFloat = 0
    @State private var screenWidth: CGFloat = 390
    @State private var tracker = PositionTracker()

    private var width: CGFloat { min(screenWidth * 0.8, 320) }
    private var app: MiniApp { MiniApp(rawValue: current) ?? .tango }

    var body: some View {
        ZStack(alignment: .leading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            drawer
                .accessibilityHidden(!open)
                .allowsHitTesting(open)

            content
                .accessibilityHidden(open)
                .modifier(SlidingCard(position: position, width: width, tracker: tracker,
                                      onClose: { settle(open: false) }))
        }
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { screenWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, new in screenWidth = new }
            }
        }
        .background {
            SidebarPan(
                isOpen: { open },
                // ゲーム中は横になぞる操作に使うので、端からのスワイプでは開かない（メニューから開く）
                isAtRoot: { app == .endless ? false : SidebarRoots.shared.isAtRoot(app) },
                onBegin: grab,
                onChange: { x in position = min(max(dragBase + x, 0), width) },
                onEnd: release
            )
        }
        .accessibilityAction(.escape) { settle(open: false) }
        .environment(\.openSidebar, { settle(open: true) })
        .sensoryFeedback(.impact(weight: .light), trigger: open)
    }

    /// 切り替えても画面の状態が残るように両方置いておく
    private var content: some View {
        ZStack {
            HomeView()
                .opacity(app == .tango ? 1 : 0)
                .allowsHitTesting(app == .tango)
                .accessibilityHidden(app != .tango)
            ScameHomeView()
                .opacity(app == .scame ? 1 : 0)
                .allowsHitTesting(app == .scame)
                .accessibilityHidden(app != .scame)
            EndlessView(active: app == .endless && !open)
                .opacity(app == .endless ? 1 : 0)
                .allowsHitTesting(app == .endless)
                .accessibilityHidden(app != .endless)
        }
    }

    /// 指でつかんだ瞬間の位置から動かし始める
    private func grab() {
        hideKeyboard()
        dragBase = tracker.value
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { position = dragBase }
    }

    /// 速いはらいは向きで、ゆっくりなら位置で決める
    private func release(_ translation: CGFloat, _ velocity: CGFloat) {
        let end = min(max(dragBase + translation, 0), width)
        let target: Bool
        if abs(velocity) > 450 {
            target = velocity > 0
        } else {
            target = end + velocity * 0.15 > width / 2
        }
        settle(open: target, velocity: velocity)
    }

    private func settle(open target: Bool, velocity: CGFloat = 0) {
        if target { hideKeyboard() }
        open = target
        let destination: CGFloat = target ? width : 0
        let distance = destination - position
        // 指の速さを引き継ぐ（行き過ぎないように上限をつける）
        let relative = abs(distance) > 1 ? Double(velocity / distance) : 0
        let initial = min(max(relative, 0), 6)
        withAnimation(.interpolatingSpring(duration: 0.32, bounce: 0, initialVelocity: initial)) {
            position = destination
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var drawerProgress: CGFloat { min(max(position / max(width, 1), 0), 1) }

    private var drawer: some View {
        SidebarDrawer(current: app, width: width) { item in
            current = item.rawValue
            settle(open: false)
        } openDeck: { id in
            current = MiniApp.tango.rawValue
            settle(open: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { AppRouter.shared.openDeckID = id }
        } openStats: {
            current = MiniApp.tango.rawValue
            settle(open: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { AppRouter.shared.openStats += 1 }
        } openSettings: {
            current = MiniApp.tango.rawValue
            settle(open: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { AppRouter.shared.openSettings += 1 }
        }
        // 開くにつれて奥から少しずつ出てくる
        .offset(x: -(1 - drawerProgress) * 44)
        .opacity(position < 0.5 ? 0 : 0.35 + 0.65 * drawerProgress)
    }
}

// MARK: - サイドバーの中身

private struct SidebarDrawer: View {
    let current: MiniApp
    let width: CGFloat
    let select: (MiniApp) -> Void
    let openDeck: (PersistentIdentifier) -> Void
    let openStats: () -> Void
    let openSettings: () -> Void

    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @AppStorage(Pref.newPerDay) private var newPerDay = 10
    @AppStorage(Pref.studyDays) private var studyDays = ""

    /// ピン留め → テストが近い順 → 並び順
    private var shownDecks: [Deck] {
        decks.filter { !$0.archived }.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned }
            let da = SRS.daysUntil(a.testDate).flatMap { $0 >= 0 ? $0 : nil } ?? Int.max
            let db = SRS.daysUntil(b.testDate).flatMap { $0 >= 0 ? $0 : nil } ?? Int.max
            if da != db { return da < db }
            return a.sortIndex < b.sortIndex
        }
        .prefix(12)
        .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // アプリ
                    VStack(spacing: 6) {
                        ForEach(MiniApp.allCases) { item in
                            appRow(item)
                        }
                    }

                    // Tang-go のフォルダ
                    if !shownDecks.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("フォルダ")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.bottom, 4)
                            ForEach(shownDecks) { d in
                                deckRow(d)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)

            Divider().padding(.horizontal, 16)

            HStack(spacing: 4) {
                footerButton("chart.bar", "学習記録", action: openStats)
                footerButton("gearshape", "設定", action: openSettings)
                Spacer()
                let streak = Streak.current(from: studyDays)
                if streak > 0 {
                    Label("\(streak)日", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.trailing, 8)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: width)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func appRow(_ item: MiniApp) -> some View {
        let on = item == current
        return Button {
            select(item)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(item.color.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.headline)
                    Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(on ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func deckRow(_ d: Deck) -> some View {
        let plan = DailyPlan.make(for: d, defaultNewPerDay: newPerDay)
        return Button {
            openDeck(d.persistentModelID)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: d.iconName)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.color(d.colorIndex))
                    .frame(width: 22)
                Text(d.name)
                    .font(.subheadline)
                    .lineLimit(1)
                if d.pinned {
                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.yellow)
                }
                Spacer(minLength: 4)
                if let days = SRS.daysUntil(d.testDate), days >= 0, days <= 7 {
                    Text(days == 0 ? "今日" : "\(days)日")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(days <= 3 ? .orange : .secondary)
                } else if plan.count > 0 {
                    Text("\(plan.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func footerButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(label)
    }
}
