import SwiftUI
import UIKit

// MARK: - 色

enum Palette {
    static let colors: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .green, .teal]

    static func color(_ index: Int) -> Color {
        let n = colors.count
        return colors[((index % n) + n) % n]
    }
}

// MARK: - Liquid Glass（iOS 26）と、それ以前の代わり

extension View {
    /// 丸いガラス。tint を指定すると色付き
    @ViewBuilder
    func glassCircle(tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .circle)
            } else {
                self.glassEffect(.regular.interactive(), in: .circle)
            }
        } else {
            if let tint {
                self.background(tint.gradient, in: Circle())
                    .shadow(color: tint.opacity(0.35), radius: 12, y: 6)
            } else {
                self.background(.regularMaterial, in: Circle())
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            }
        }
    }

    /// カプセル型のガラス
    @ViewBuilder
    func glassCapsule(tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular.interactive(), in: .capsule)
            }
        } else {
            if let tint {
                self.background(tint.gradient, in: Capsule())
                    .shadow(color: tint.opacity(0.3), radius: 10, y: 5)
            } else {
                self.background(.regularMaterial, in: Capsule())
            }
        }
    }

    /// 角丸のガラス
    @ViewBuilder
    func glassRounded(_ radius: CGFloat = 22, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: radius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: radius))
            }
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }

    @ViewBuilder
    func primaryButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func secondaryButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    /// 普通のカード面
    func surface(_ radius: CGFloat = 22) -> some View {
        self.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - 右下・左下の大きいボタン

struct FloatingActionButton: View {
    let systemImage: String
    let tint: Color
    let label: String
    /// 長押ししたときの動作（任意）
    var onLongPress: (() -> Void)? = nil
    let action: () -> Void

    @State private var tapped = 0
    @State private var longPressed = 0
    @State private var pressing = false

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 26, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 66, height: 66)
            .contentShape(Circle())
            .glassCircle(tint: tint)
            .scaleEffect(pressing ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressing)
            .onTapGesture {
                tapped += 1
                action()
            }
            .onLongPressGesture(minimumDuration: 0.45, perform: {
                guard let onLongPress else { return }
                longPressed += 1
                onLongPress()
            }, onPressingChanged: { pressing = $0 })
            .sensoryFeedback(.impact(weight: .medium), trigger: tapped)
            .sensoryFeedback(.impact(weight: .heavy), trigger: longPressed)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }
}

// MARK: - キーボードの上のツールバー（メモアプリ風）

struct KeyboardAccessoryBar<Chips: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder var chips: () -> Chips

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chips()
                }
                .padding(.horizontal, 10)
            }
            .frame(height: 46)
            .glassCapsule()

            Button(action: onDismiss) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 46, height: 46)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassCircle()
            .accessibilityLabel("キーボードを閉じる")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

struct BarChip: View {
    let text: String
    let selected: Bool
    var tint: Color = .appAccent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .italic(text.allSatisfy(\.isASCII))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? AnyShapeStyle(tint) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

// MARK: - 文中に入れる語

enum TokenPresets {
    static let english: [String] = ["do", "doing", "to do", "done", "one's", "oneself", "〜", "人", "物", "A", "B", "S", "V", "名詞", "形容詞", "副詞", "that節"]

    /// 教科ごとの「文中に入れる語」
    static func builtIn(for subject: String?) -> [String] {
        switch subject ?? "英語" {
        case "英語": return english
        case "古文": return ["〜", "未然形", "連用形", "終止形", "連体形", "已然形", "命令形", "体言", "人", "こと"]
        case "漢文": return ["〜", "A", "B", "ヲ", "ニ", "ト", "ヨリ", "ノ", "コト"]
        case "国語": return ["〜", "（　）", "人", "こと", "もの", "様子"]
        case "社会": return ["〜", "（　）", "年", "人物", "国", "A", "B"]
        case "理科": return ["〜", "（　）", "A", "B", "x", "数値", "単位"]
        case "数学": return ["〜", "（　）", "a", "b", "x", "n"]
        default: return ["〜", "（　）", "A", "B"]
        }
    }

    /// 自分で追加した語（改行区切りで保存）
    static func custom(_ stored: String) -> [String] {
        stored.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    static func all(_ stored: String, subject: String? = "英語") -> [String] {
        let base = builtIn(for: subject)
        return base + custom(stored).filter { !base.contains($0) }
    }
}

/// 〔do〕などを角丸・点線枠・イタリックのチップにして文中に並べるテキスト
struct TokenText: View {
    let text: String
    var tint: Color = .appAccent
    var alignment: HorizontalAlignment = .leading

    init(_ text: String, tint: Color = .appAccent, alignment: HorizontalAlignment = .leading) {
        self.text = text
        self.tint = tint
        self.alignment = alignment
    }

    private struct Piece: Identifiable {
        let id: Int
        let text: String
        let isToken: Bool
    }

    /// 英語は単語ごと、日本語はまとまりごとに分けて折り返せるようにする
    private var pieces: [Piece] {
        var result: [Piece] = []
        var n = 0
        for seg in Tokens.segments(text) {
            if seg.isToken {
                result.append(Piece(id: n, text: seg.text, isToken: true)); n += 1
            } else {
                for part in seg.text.split(separator: " ", omittingEmptySubsequences: true) {
                    result.append(Piece(id: n, text: String(part), isToken: false)); n += 1
                }
            }
        }
        return result
    }

    var body: some View {
        if Tokens.contains(text) {
            FlowLayout(spacing: 5, lineSpacing: 4, alignment: alignment) {
                ForEach(pieces) { p in
                    if p.isToken {
                        TokenChip(text: p.text, tint: tint)
                    } else {
                        Text(p.text)
                    }
                }
            }
        } else {
            Text(text)
        }
    }
}

/// 文中の語のチップ（従来の見た目）
struct TokenChip: View {
    let text: String
    var tint: Color = .appAccent

    var body: some View {
        Text(text)
            .italic(text.allSatisfy(\.isASCII))
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(tint.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            )
    }
}

// MARK: - 折り返して並べるレイアウト

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat? = nil
    var alignment: HorizontalAlignment = .center

    private var rowGap: CGFloat { lineSpacing ?? spacing }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = arrange(subviews: subviews, maxWidth: maxWidth)
        let height = rows.reduce(0) { $0 + $1.height } + rowGap * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews: subviews, maxWidth: bounds.width)
        var y = bounds.minY
        for row in rows {
            var x: CGFloat
            switch alignment {
            case .leading: x = bounds.minX
            case .trailing: x = bounds.maxX - row.width
            default: x = bounds.minX + (bounds.width - row.width) / 2
            }
            for (k, i) in row.indices.enumerated() {
                let size = row.sizes[k]
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + rowGap
        }
    }

    private struct Row {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for i in subviews.indices {
            var size = subviews[i].sizeThatFits(.unspecified)
            if size.width > maxWidth {
                // 1つで幅を超えるものは折り返して収める
                size = subviews[i].sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            }
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > maxWidth && !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
            current.sizes.append(size)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - 進み具合の輪

struct ProgressRing: View {
    let value: Double
    var color: Color = .green
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: - Apple Music のようなカードの拡大遷移（iOS 18 以上）

struct ZoomSource<ID: Hashable>: ViewModifier {
    let id: ID
    let ns: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.matchedTransitionSource(id: id, in: ns) { source in
                source.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        } else {
            content
        }
    }
}

struct ZoomDestination<ID: Hashable>: ViewModifier {
    let id: ID
    let ns: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.navigationTransition(.zoom(sourceID: id, in: ns))
        } else {
            content
        }
    }
}

// MARK: - 1日の目標リング

struct GoalRing: View {
    let done: Int
    let goal: Int

    private var progress: Double { Double(done) / Double(max(goal, 1)) }

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: 9)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
            if progress > 1 {
                // 2周目
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                if done >= goal {
                    Image(systemName: "checkmark")
                        .font(.headline.weight(.heavy))
                } else {
                    Text("\(done)")
                        .font(.system(.headline, design: .rounded).weight(.heavy).monospacedDigit())
                }
                Text("/\(goal)問")
                    .font(.system(size: 10, weight: .semibold))
                    .opacity(0.85)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今日の目標 \(goal)問のうち \(done)問")
    }
}

// MARK: - ネイティブのページコントロール（なぞって素早く切り替えられる）

struct PageControl: UIViewRepresentable {
    let count: Int
    @Binding var current: Int
    var tint: Color = .appAccent

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIPageControl {
        let p = UIPageControl()
        p.allowsContinuousInteraction = true
        p.backgroundStyle = .prominent
        p.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return p
    }

    func updateUIView(_ p: UIPageControl, context: Context) {
        context.coordinator.parent = self
        p.numberOfPages = count
        if p.currentPage != current { p.currentPage = current }
        p.currentPageIndicatorTintColor = UIColor(tint)
        p.pageIndicatorTintColor = UIColor.tertiaryLabel
    }

    final class Coordinator: NSObject {
        var parent: PageControl
        init(_ parent: PageControl) { self.parent = parent }

        @objc func changed(_ p: UIPageControl) {
            parent.current = p.currentPage
        }
    }
}

// MARK: - カーソル位置に文字を入れられる入力欄（答えの入力用）

struct TextInsert: Equatable {
    let id = UUID()
    let text: String
}

struct CursorTextField: View {
    let placeholder: String
    @Binding var text: String
    @Binding var insert: TextInsert?
    var spaced = true

    var body: some View {
        if #available(iOS 18.0, *) {
            CursorTextField18(placeholder: placeholder, text: $text, insert: $insert, spaced: spaced)
        } else {
            TextField(placeholder, text: $text)
                .onChange(of: insert) { _, r in
                    guard let r else { return }
                    text = TokenInsert.insert(r.text, into: text, at: nil, spaced: spaced, wrapped: false).text
                    insert = nil
                }
        }
    }
}

@available(iOS 18.0, *)
private struct CursorTextField18: View {
    let placeholder: String
    @Binding var text: String
    @Binding var insert: TextInsert?
    let spaced: Bool
    @State private var selection: TextSelection?

    var body: some View {
        TextField(placeholder, text: $text, selection: $selection)
            .onChange(of: insert) { _, r in
                guard let r else { return }
                var range: Range<String.Index>?
                if let sel = selection, case .selection(let rr) = sel.indices,
                   let lo = String.Index(rr.lowerBound, within: text),
                   let hi = String.Index(rr.upperBound, within: text),
                   lo <= hi {
                    range = lo..<hi
                }
                let result = TokenInsert.insert(r.text, into: text, at: range, spaced: spaced, wrapped: false)
                text = result.text
                selection = TextSelection(insertionPoint: result.cursor)
                insert = nil
            }
    }
}

/// 答えの入力欄の下に出す「do」「one's」などのチップ
struct AnswerTokenBar: View {
    let tokens: [String]
    let onTap: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tokens, id: \.self) { t in
                    Button { onTap(t) } label: {
                        TokenChip(text: t)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    /// その単語の〔 〕の語を先に、よく使う語をあとに
    static func tokens(for answer: String, subject: String?) -> [String] {
        let own = Tokens.segments(answer).filter(\.isToken).map(\.text)
        let common = Subject.isEnglish(subject) ? ["do", "doing", "to do", "one's", "oneself", "A", "B"] : TokenPresets.builtIn(for: subject)
        var seen = Set<String>()
        return (own + common).filter { seen.insert($0).inserted }
    }
}

// MARK: - クイズの操作ボタン（ガラスにしない）

extension View {
    func quizPrimary() -> some View {
        self.buttonStyle(.borderedProminent)
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: 14))
    }

    func quizSecondary() -> some View {
        self.buttonStyle(.bordered)
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: 14))
    }
}
