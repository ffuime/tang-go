import SwiftUI
import UIKit

/// フォルダのアイコンを SF Symbols から選ぶ
struct SymbolPickerView: View {
    @Binding var selection: String
    let color: Color

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    static let groups: [(title: String, symbols: [String])] = [
        ("おすすめ", ["folder.fill", "book.fill", "book.closed.fill", "text.book.closed.fill", "character.book.closed.fill", "books.vertical.fill", "graduationcap.fill", "pencil", "pencil.and.scribble", "highlighter", "doc.text.fill", "note.text", "bookmark.fill", "tag.fill", "paperclip", "list.bullet.rectangle.fill", "rectangle.stack.fill", "square.stack.3d.up.fill", "archivebox.fill", "tray.full.fill", "magazine.fill", "newspaper.fill", "menucard.fill", "scroll.fill"]),
        ("学校", ["backpack.fill", "studentdesk", "building.columns.fill", "calendar", "calendar.badge.clock", "clock.fill", "alarm.fill", "timer", "hourglass", "checkmark.seal.fill", "checklist", "star.fill", "flag.fill", "flag.checkered", "trophy.fill", "medal.fill", "rosette", "crown.fill", "target", "scope", "lightbulb.fill", "brain.head.profile", "brain", "person.2.fill", "person.3.fill", "figure.wave", "hand.raised.fill", "hand.thumbsup.fill", "bell.fill", "megaphone.fill"]),
        ("ことば", ["textformat", "textformat.abc", "textformat.size", "character", "a.circle.fill", "quote.bubble.fill", "bubble.left.and.bubble.right.fill", "message.fill", "text.bubble.fill", "ellipsis.bubble.fill", "ear.fill", "mouth.fill", "speaker.wave.2.fill", "waveform", "mic.fill", "globe", "globe.americas.fill", "globe.europe.africa.fill", "globe.asia.australia.fill", "translate", "abc", "signature", "text.quote", "text.alignleft", "character.cursor.ibeam", "keyboard.fill"]),
        ("理科・数学", ["atom", "flask.fill", "testtube.2", "pills.fill", "cross.case.fill", "stethoscope", "heart.text.square.fill", "lungs.fill", "allergens", "microbe.fill", "leaf.arrow.triangle.circlepath", "drop.fill", "thermometer.medium", "bolt.fill", "magnet", "gyroscope", "function", "sum", "percent", "plus.forwardslash.minus", "x.squareroot", "divide", "equal", "number", "chart.bar.fill", "chart.line.uptrend.xyaxis", "chart.pie.fill", "ruler.fill", "triangle.fill", "square.fill", "circle.fill", "hexagon.fill", "cube.fill", "cone.fill", "pyramid.fill", "cylinder.fill"]),
        ("社会・世界", ["map.fill", "mappin.and.ellipse", "location.fill", "signpost.right.fill", "building.2.fill", "house.fill", "building.columns", "crown", "shield.fill", "scale.3d", "banknote.fill", "yensign.circle.fill", "dollarsign.circle.fill", "chart.xyaxis.line", "flag.2.crossed.fill", "mountain.2.fill", "water.waves", "sun.haze.fill", "tornado", "hurricane", "fossil.shell.fill", "lizard.fill", "tortoise.fill", "ant.fill", "ladybug.fill"]),
        ("テーマ", ["sun.max.fill", "moon.fill", "moon.stars.fill", "cloud.fill", "cloud.rain.fill", "snowflake", "flame.fill", "sparkles", "star.circle.fill", "rainbow", "leaf.fill", "tree.fill", "camera.macro", "pawprint.fill", "fish.fill", "bird.fill", "hare.fill", "cat.fill", "dog.fill", "heart.fill", "suit.heart.fill", "suit.club.fill", "suit.spade.fill", "suit.diamond.fill", "music.note", "music.mic", "guitars.fill", "pianokeys", "paintpalette.fill", "paintbrush.fill", "theatermasks.fill", "wand.and.stars"]),
        ("くらし", ["cart.fill", "bag.fill", "fork.knife", "cup.and.saucer.fill", "birthday.cake.fill", "carrot.fill", "takeoutbag.and.cup.and.straw.fill", "car.fill", "bus.fill", "tram.fill", "airplane", "ferry.fill", "bicycle", "figure.run", "figure.walk", "sportscourt.fill", "soccerball", "baseball.fill", "basketball.fill", "tennis.racket", "volleyball.fill", "figure.pool.swim", "gamecontroller.fill", "dice.fill", "puzzlepiece.fill", "camera.fill", "photo.fill", "film.fill", "tv.fill", "headphones", "iphone", "laptopcomputer", "gift.fill", "balloon.2.fill", "party.popper.fill", "bed.double.fill", "tshirt.fill", "key.fill", "lock.fill", "envelope.fill", "phone.fill", "paperplane.fill"]),
        ("記号", ["1.circle.fill", "2.circle.fill", "3.circle.fill", "4.circle.fill", "5.circle.fill", "6.circle.fill", "7.circle.fill", "8.circle.fill", "9.circle.fill", "10.circle.fill", "11.circle.fill", "12.circle.fill", "a.square.fill", "b.square.fill", "c.square.fill", "d.square.fill", "e.square.fill", "s.square.fill", "exclamationmark.triangle.fill", "questionmark.circle.fill", "info.circle.fill", "checkmark.circle.fill", "xmark.circle.fill", "circle.hexagongrid.fill", "seal.fill", "diamond.fill", "staroflife.fill", "infinity", "arrow.triangle.2.circlepath", "repeat", "bolt.heart.fill", "sparkle"])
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
                    let on = selection == name
                    Button {
                        selection = name
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(on ? AnyShapeStyle(color.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)))
                            Image(systemName: name)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(on ? Color.white : color)
                        }
                        .frame(height: 48)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}
