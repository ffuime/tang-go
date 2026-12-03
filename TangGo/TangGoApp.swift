import SwiftUI
import SwiftData

@main
struct TangGoApp: App {
    @AppStorage(Pref.appearance) private var appearance = 0

    var body: some Scene {
        WindowGroup {
            HomeView()
                .preferredColorScheme(appearance == 1 ? .light : appearance == 2 ? .dark : nil)
        }
        .modelContainer(for: [Deck.self, Word.self, Confusion.self])
    }
}
