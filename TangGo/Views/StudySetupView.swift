import SwiftUI
import SwiftData

struct StudySource: Identifiable {
    let id = UUID()
    let name: String
    let words: [Word]
}

struct StudySetupRequest: Identifiable {
    let id = UUID()
    let title: String
    let sources: [StudySource]
    var preferredMode: StudyMode? = nil
}

final class SessionBox: Identifiable {
    let id = UUID()
    let session: StudySession
    init(_ session: StudySession) { self.session = session }
}

/// 設定シート → 学習画面（全画面）の流れ
private struct StudyFlowModifier: ViewModifier {
    @Binding var request: StudySetupRequest?
    @State private var pending: SessionBox?
    @State private var active: SessionBox?

    func body(content: Content) -> some View {
        content
            .sheet(item: $request, onDismiss: {
                if let p = pending {
                    pending = nil
                    active = p
                }
            }) { req in
                StudySetupView(request: req) { box in
                    pending = box
                    request = nil
                }
            }
            .fullScreenCover(item: $active) { box in
                StudySessionView(session: box.session)
            }
    }
}

extension View {
    func studyFlow(request: Binding<StudySetupRequest?>) -> some View {
        modifier(StudyFlowModifier(request: request))
    }
}

struct StudySetupView: View {
    let request: StudySetupRequest
    let onStart: (SessionBox) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query private var allWords: [Word]
    @AppStorage(Pref.lastMode) private var modeRaw = StudyMode.card.rawValue
    @AppStorage(Pref.lastDirection) private var directionRaw = Direction.enToJa.rawValue
    @AppStorage(Pref.lastOrder) private var orderRaw = QuestionOrder.shuffle.rawValue
    @State private var pagedMode: Int?
    @State private var sourceIndex = 0
    @State private var countText = ""
    @FocusState private var countFocused: Bool

    private var mode: StudyMode { StudyMode(rawValue: modeRaw) ?? .card }
    private var direction: Direction { Direction(rawValue: directionRaw) ?? .enToJa }
    private var order: QuestionOrder { QuestionOrder(rawValue: orderRaw) ?? .shuffle }

    private var sourceWords: [Word] {
        guard request.sources.indices.contains(sourceIndex) else { return [] }
        return request.sources[sourceIndex].words
    }

    private var questionCount: Int {
        let total = sourceWords.count
        guard total > 0 else { return 0 }
        guard let n = Int(countText), n > 0 else { return total }
        return min(n, total)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    modePager
                    settings
                }
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(request.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完了") { countFocused = false }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: start) {
                    HStack {
                        Image(systemName: "play.fill")
                        Text(sourceWords.isEmpty ? "単語がありません" : "\(questionCount)問ではじめる")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .primaryButton()
                .tint(mode.tint)
                .disabled(sourceWords.isEmpty || (mode == .choice && allWords.count < 2))
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            .onAppear {
                if let m = request.preferredMode { modeRaw = m.rawValue }
                pagedMode = modeRaw
            }
            .onChange(of: pagedMode) { _, new in
                if let new, new != modeRaw {
                    modeRaw = new
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: 出題形式（横スクロール）

    private var modePager: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(StudyMode.allCases) { m in
                        ModeCard(mode: m, selected: m == mode)
                            .containerRelativeFrame(.horizontal) { w, _ in w * 0.72 }
                            .id(m.rawValue)
                            .onTapGesture {
                                withAnimation(.snappy) { pagedMode = m.rawValue }
                            }
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                    .opacity(phase.isIdentity ? 1 : 0.6)
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 50, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pagedMode, anchor: .center)
            .frame(height: 200)

            HStack(spacing: 7) {
                ForEach(StudyMode.allCases) { m in
                    Capsule()
                        .fill(m == mode ? m.tint : Color(.tertiarySystemFill))
                        .frame(width: m == mode ? 20 : 7, height: 7)
                }
            }
            .animation(.snappy, value: modeRaw)
        }
        .padding(.top, 10)
    }

    // MARK: 設定リスト

    private var settings: some View {
        VStack(spacing: 0) {
            if request.sources.count > 1 {
                row(icon: "tray.full", title: "範囲") {
                    Menu {
                        Picker("範囲", selection: $sourceIndex) {
                            ForEach(Array(request.sources.enumerated()), id: \.offset) { i, s in
                                Text("\(s.name)（\(s.words.count)）").tag(i)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(request.sources[sourceIndex].name)
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                Divider().padding(.leading, 52)
            }

            row(icon: "number", title: "出題数") {
                HStack(spacing: 6) {
                    TextField("\(sourceWords.count)", text: $countText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(.body.weight(.semibold).monospacedDigit())
                        .frame(width: 64)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                        .focused($countFocused)
                        .onChange(of: countText) { _, new in
                            let digits = new.filter(\.isNumber)
                            if digits != new { countText = digits }
                        }
                    Text("/ \(sourceWords.count)問")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Divider().padding(.leading, 52)

            row(icon: "arrow.left.arrow.right", title: "テスト対象") {
                Picker("テスト対象", selection: $directionRaw) {
                    ForEach(Direction.allCases) { d in
                        Text(d.title).tag(d.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
                .disabled(!mode.supportsDirection)
            }
            if !mode.supportsDirection {
                Text("並び替えは「あ → A」で出題します")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            Divider().padding(.leading, 52)

            row(icon: "arrow.up.arrow.down", title: "出題順") {
                Picker("出題順", selection: $orderRaw) {
                    ForEach(QuestionOrder.allCases) { o in
                        Text(o.title).tag(o.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
        }
        .surface()
        .padding(.horizontal, 16)
    }

    private func row<Content: View>(icon: String, title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(mode.tint)
                .frame(width: 26)
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 8)
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func start() {
        let ordered = order.apply(sourceWords)
        let words = Array(ordered.prefix(questionCount))
        let session = StudySession(words: words, mode: mode, direction: direction, pool: allWords)
        onStart(SessionBox(session))
    }
}

private struct ModeCard: View {
    let mode: StudyMode
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: mode.icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Spacer(minLength: 0)
            Text(mode.title)
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text(mode.summary)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(colors: [mode.tint, mode.tint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(selected ? 0.6 : 0), lineWidth: 2)
        )
        .shadow(color: mode.tint.opacity(selected ? 0.35 : 0), radius: 14, y: 6)
    }
}
