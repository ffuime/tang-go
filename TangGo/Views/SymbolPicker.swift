import SwiftUI
import UIKit

/// フォルダのアイコンを SF Symbols から選ぶ
struct SymbolPickerView: View {
    @Binding var selection: String
    let color: Color

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    static let groups: [(title: String, symbols: [String])] = [
        ("おすすめ", ["folder.fill", "book.fill", "book.closed.fill", "text.book.closed.fill", "character.book.closed.fill", "books.vertical.fill", "graduationcap.fill", "pencil", "pencil.and.scribble", "highlighter", "doc.text.fill", "note.text", "bookmark.fill", "tag.fill", "paperclip", "list.bullet.rectangle.fill"]),
        ("学校", ["backpack.fill", "studentdesk", "building.columns.fill", "calendar", "clock.fill", "alarm.fill", "timer", "checkmark.seal.fill", "star.fill", "flag.fill", "trophy.fill", "medal.fill", "rosette", "target", "lightbulb.fill", "brain.head.profile"]),
        ("ことば", ["textformat", "textformat.abc", "character", "a.circle.fill", "quote.bubble.fill", "bubble.left.and.bubble.right.fill", "message.fill", "ear.fill", "mouth.fill", "speaker.wave.2.fill", "globe", "globe.americas.fill", "globe.europe.africa.fill", "globe.asia.australia.fill", "translate", "abc"]),
        ("テーマ", ["sun.max.fill", "moon.fill", "cloud.fill", "bolt.fill", "snowflake", "flame.fill", "leaf.fill", "tree.fill", "pawprint.fill", "fish.fill", "bird.fill", "hare.fill", "heart.fill", "sparkles", "music.note", "paintpalette.fill"]),
        ("くらし", ["house.fill", "cart.fill", "fork.knife", "cup.and.saucer.fill", "car.fill", "tram.fill", "airplane", "bicycle", "figure.run", "sportscourt.fill", "soccerball", "basketball.fill", "gamecontroller.fill", "camera.fill", "film.fill", "gift.fill"]),
        ("記号", ["1.circle.fill", "2.circle.fill", "3.circle.fill", "4.circle.fill", "5.circle.fill", "6.circle.fill", "7.circle.fill", "8.circle.fill", "9.circle.fill", "10.circle.fill", "a.square.fill", "b.square.fill", "c.square.fill", "exclamationmark.triangle.fill", "questionmark.circle.fill", "circle.hexagongrid.fill"])
    ]

    private var allSymbols: [String] { Self.groups.flatMap(\.symbols) }

    /// 検索語がそのまま SF Symbols の名前なら使えるようにする
    private var customSymbol: String? {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty, !allSymbols.contains(q), UIImage(systemName: q) != nil else { return nil }
        return q
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let custom = customSymbol {
                        section("名前で指定", [custom])
                    }
                    ForEach(Self.groups, id: \.title) { g in
                        let filtered = search.isEmpty ? g.symbols : g.symbols.filter { $0.contains(search.lowercased()) }
                        if !filtered.isEmpty {
                            section(g.title, filtered)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "英語で検索（SF Symbolsの名前も可）")
            .navigationTitle("アイコン")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton(label: "完了") { dismiss() }
                }
            }
        }
    }

    private func section(_ title: String, _ symbols: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(symbols.filter { UIImage(systemName: $0) != nil }, id: \.self) { name in
                    Button {
                        selection = name
                    } label: {
                        Image(systemName: name)
                            .font(.title3)
                            .foregroundStyle(selection == name ? Color.white : color)
                            .frame(maxWidth: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selection == name ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}
