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

    var body: some View {
        HomeView()
            .tint(Theme.shared.accent)
            .dynamicTypeSize(Theme.shared.dynamicType)
            .preferredColorScheme(appearance == 1 ? .light : appearance == 2 ? .dark : nil)
    }
}
