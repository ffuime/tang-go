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

struct AppContainer: View {
    @AppStorage("scame.currentApp") private var current = MiniApp.tango.rawValue
    @State private var open = false

    private var app: MiniApp { MiniApp(rawValue: current) ?? .tango }

    var body: some View {
        ZStack(alignment: .leading) {
            // 切り替えても画面の状態が残るように両方置いておく
            HomeView()
                .opacity(app == .tango ? 1 : 0)
                .allowsHitTesting(app == .tango)
                .accessibilityHidden(app != .tango)
            ScameHomeView()
                .opacity(app == .scame ? 1 : 0)
                .allowsHitTesting(app == .scame)
                .accessibilityHidden(app != .scame)

            if open {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .transition(.opacity)
                drawer
                    .transition(.move(edge: .leading))
                    .gesture(DragGesture().onEnded { value in
                        if value.translation.width < -40 { close() }
                    })
                    .zIndex(1)
            }
        }
        .environment(\.openSidebar, { withAnimation(.snappy) { open = true } })
    }

    private func close() {
        withAnimation(.snappy) { open = false }
    }

    private var drawer: some View {
        List {
            Section("アプリ") {
                ForEach(MiniApp.allCases) { item in
                    Button {
                        current = item.rawValue
                        close()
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
        .frame(width: 270)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}
