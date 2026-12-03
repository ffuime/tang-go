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

// MARK: - 左端スワイプで出るサイドバー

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

/// 画面の左端からの右スワイプを、指に追従する形で受け取る
private struct EdgeSwipe: UIViewRepresentable {
    let canBegin: () -> Bool
    let onChange: (CGFloat) -> Void
    /// 移動量と速さ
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

    final class Anchor: UIView {
        let recognizer: UIScreenEdgePanGestureRecognizer = {
            let r = UIScreenEdgePanGestureRecognizer()
            r.edges = .left
            return r
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: EdgeSwipe
        init(_ parent: EdgeSwipe) { self.parent = parent }

        @objc func pan(_ r: UIScreenEdgePanGestureRecognizer) {
            let x = r.translation(in: r.view).x
            switch r.state {
            case .changed: parent.onChange(x)
            case .ended: parent.onEnd(x, r.velocity(in: r.view).x)
            case .cancelled, .failed: parent.onEnd(0, 0)
            default: break
            }
        }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            // シートや全画面表示が出ている間は反応しない
            if (g.view as? UIWindow)?.rootViewController?.presentedViewController != nil { return false }
            return parent.canBegin()
        }

        /// 行の横スワイプやスクロールより優先する
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

struct AppContainer: View {
    @AppStorage("scame.currentApp") private var current = MiniApp.tango.rawValue
    @State private var open = false
    @State private var drag: CGFloat = 0

    private let width: CGFloat = 300
    private var app: MiniApp { MiniApp(rawValue: current) ?? .tango }
    private var offset: CGFloat { min(max((open ? width : 0) + drag, 0), width) }

    var body: some View {
        ZStack(alignment: .leading) {
            drawer
                .offset(x: (offset - width) * 0.3)
                .opacity(offset > 0 ? 1 : 0)
                .accessibilityHidden(!open)

            content
                .overlay {
                    // 開いている間は右側を暗くして、タップか左スワイプで閉じる
                    Color.black
                        .opacity(0.25 * offset / width)
                        .ignoresSafeArea()
                        .allowsHitTesting(open)
                        .onTapGesture { setOpen(false) }
                        .gesture(closeDrag)
                }
                .offset(x: offset)
        }
        .background {
            EdgeSwipe(
                canBegin: { !open && SidebarRoots.shared.isAtRoot(app) },
                onChange: { drag = $0 },
                onEnd: { x, velocity in
                    setOpen(velocity > 300 || (velocity > -300 && x > width / 2))
                }
            )
        }
        .environment(\.openSidebar, { setOpen(true) })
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

    private var closeDrag: some Gesture {
        DragGesture(coordinateSpace: .global)
            .onChanged { drag = min(0, $0.translation.width) }
            .onEnded { value in
                setOpen(value.predictedEndTranslation.width > -width / 2)
            }
    }

    private func setOpen(_ value: Bool) {
        withAnimation(.snappy(duration: 0.28)) {
            open = value
            drag = 0
        }
    }

    private var drawer: some View {
        List {
            Section("アプリ") {
                ForEach(MiniApp.allCases) { item in
                    Button {
                        current = item.rawValue
                        setOpen(false)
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
                }
            }
        }
        .frame(width: width)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}
