import SwiftUI
import SwiftData

@main
struct TangGoApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [Deck.self, Word.self, Confusion.self])
    }
}

struct RootView: View {
    @AppStorage(Pref.appearance) private var appearance = 0
    @State private var importPayload: TestRangePayload?

    var body: some View {
        AppContainer()
            .tint(Theme.shared.accent)
            .dynamicTypeSize(Theme.shared.dynamicType)
            .preferredColorScheme(appearance == 1 ? .light : appearance == 2 ? .dark : nil)
            // テスト範囲ノートの「Tang-goに送る」から開かれたとき
            .onOpenURL { url in
                importPayload = TestRangePayload.parse(url: url)
            }
            .sheet(item: $importPayload) { p in
                TestImportView(payload: p)
                    .tint(Theme.shared.accent)
            }
    }
}
