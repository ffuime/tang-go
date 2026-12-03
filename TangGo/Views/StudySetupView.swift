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
    @State private var sourceIndex = 0
    @State private var shuffle = true
    @State private var limit = 0  // 0 = すべて

    private var mode: StudyMode { StudyMode(rawValue: modeRaw) ?? .card }
    private var direction: Direction { Direction(rawValue: directionRaw) ?? .enToJa }
    private var words: [Word] {
        guard request.sources.indices.contains(sourceIndex) else { return [] }
        let w = request.sources[sourceIndex].words
        return limit > 0 ? Array(w.prefix(limit)) : w
    }

    var body: some View {
        NavigationStack {
            Form {
                if request.sources.count > 1 {
                    Section("出題する単語") {
                        Picker("範囲", selection: $sourceIndex) {
                            ForEach(Array(request.sources.enumerated()), id: \.offset) { i, s in
                                Text("\(s.name)（\(s.words.count)）").tag(i)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }

                Section("やり方") {
                    HStack(spacing: 10) {
                        ForEach(StudyMode.allCases) { m in
                            ModeButton(mode: m, selected: m == mode) { modeRaw = m.rawValue }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))

                    Picker("向き", selection: $directionRaw) {
                        ForEach(Direction.allCases) { d in
                            Text(d.title).tag(d.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Toggle("順番をシャッフル", isOn: $shuffle)
                    Picker("問題数", selection: $limit) {
                        Text("すべて").tag(0)
                        Text("10問").tag(10)
                        Text("20問").tag(20)
                        Text("30問").tag(30)
                    }
                }
            }
            .navigationTitle(request.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    let session = StudySession(words: words, mode: mode, direction: direction, pool: allWords, shuffle: shuffle)
                    onStart(SessionBox(session))
                } label: {
                    Text(words.isEmpty ? "単語がありません" : "\(words.count)語ではじめる")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .disabled(words.isEmpty || (mode == .choice && allWords.count < 2))
                .padding()
                .background(.bar)
            }
            .onAppear {
                if let m = request.preferredMode { modeRaw = m.rawValue }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var hint: String {
        switch (mode, direction) {
        case (.card, .enToJa): return "英単語を見て意味を思い出し、タップでめくります。右スワイプ＝わかる、上＝あやしい、左＝わからない。"
        case (.card, .jaToEn): return "意味を見て英単語を思い出し、タップでめくります。右スワイプ＝わかる、上＝あやしい、左＝わからない。"
        case (.choice, .enToJa): return "英単語を見て、正しい意味を4つから選びます。混同しやすい単語が選択肢に混ざります。"
        case (.choice, .jaToEn): return "意味を見て、正しい英単語を4つから選びます。混同しやすい単語が選択肢に混ざります。"
        case (.spelling, .jaToEn): return "意味を見て英単語をつづります。1〜2文字違いは「惜しい」として区別します。"
        case (.spelling, .enToJa): return "英単語を見て意味を入力します。登録した意味と違うときは、自分で正誤を決められます。"
        }
    }
}

private struct ModeButton: View {
    let mode: StudyMode
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: mode.icon).font(.title3)
                Text(mode.title).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
