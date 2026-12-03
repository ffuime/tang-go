import SwiftUI
import SwiftData

struct ConfusionListView: View {
    @Query(sort: \Confusion.count, order: .reverse) private var confusions: [Confusion]
    @Query private var words: [Word]
    @State private var studyRequest: StudySetupRequest?
    @Environment(\.modelContext) private var context

    private struct Pair: Identifiable {
        let id: PersistentIdentifier
        let a: Word
        let b: Word
        let count: Int
        let confusion: Confusion
    }

    private var pairs: [Pair] {
        let byID = Dictionary(words.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        return confusions.compactMap { c in
            guard let a = byID[c.aID], let b = byID[c.bID] else { return nil }
            return Pair(id: c.persistentModelID, a: a, b: b, count: c.count, confusion: c)
        }
    }

    var body: some View {
        List {
            if pairs.isEmpty {
                ContentUnavailableView(
                    "混同ペアはまだありません",
                    systemImage: "arrow.left.arrow.right.circle.fill",
                    description: Text("4択で間違えた選択肢や、書き取りで別の単語を書いたときに自動で記録されます。")
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    Button {
                        var list: [Word] = []
                        for p in pairs { list.append(p.a); list.append(p.b) }
                        studyRequest = StudySetupRequest(
                            title: "混同ペア",
                            sources: [StudySource(name: "混同ペアの単語すべて", words: list)],
                            preferredMode: .choice
                        )
                    } label: {
                        Label("まとめて練習する", systemImage: "play.fill")
                    }
                } footer: {
                    Text("練習中の4択には、混同した相手が選択肢として優先的に出ます。")
                }

                Section("よく間違える組み合わせ") {
                    ForEach(pairs) { p in
                        Button {
                            studyRequest = StudySetupRequest(
                                title: "\(p.a.answerEnglish) / \(p.b.answerEnglish)",
                                sources: [StudySource(name: "このペア", words: [p.a, p.b])],
                                preferredMode: .choice
                            )
                        } label: {
                            HStack(spacing: 12) {
                                side(p.a)
                                Image(systemName: "arrow.left.arrow.right.circle.fill")
                                    .foregroundStyle(.orange)
                                side(p.b)
                                Text("\(p.count)回")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) {
                                context.delete(p.confusion)
                            } label: { Label("削除", systemImage: "trash.fill") }
                        }
                    }
                }
            }
        }
        .navigationTitle("混同ペア")
        .studyFlow(request: $studyRequest)
    }

    private func side(_ w: Word) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TokenText(w.english).font(.headline)
            TokenText(w.meaning).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
