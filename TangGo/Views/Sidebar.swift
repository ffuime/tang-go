import SwiftUI

// MARK: - 左のサイドバー（アプリ一覧）

enum MiniApp: String, CaseIterable, Identifiable {
    case tango, scame
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tango: return "Tang-go"
        case .scame: return "Scame"
        }
    }

    var icon: String {
        switch self {
        case .tango: return "character.book.closed.fill"
        case .scame: return "doc.viewfinder.fill"
        }
    }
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
                isAtRoot: { SidebarRoots.shared.isAtRoot(app) },
                onBegin: grab,
                onChange: { x in position = min(max(dragBase + x, 0), width) },
                onEnd: release
            )
        }
        .accessibilityAction(.escape) { settle(open: false) }
        .environment(\.openSidebar, { settle(open: true) })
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

    private var drawer: some View {
        List {
            Section("アプリ") {
                ForEach(MiniApp.allCases) { item in
                    Button {
                        current = item.rawValue
                        settle(open: false)
                    } label: {
                        HStack {
                            Label(item.title, systemImage: item.icon)
                                .font(.headline)
                            Spacer()
                            if item == app {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.appAccent)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                    .listRowBackground(item == app ? Color.appAccent.opacity(0.12) : Color.clear)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .frame(width: width)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
