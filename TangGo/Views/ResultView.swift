import SwiftUI

struct ResultView: View {
    let session: StudySession
    let onRetry: ([Word]) -> Void
    let onClose: () -> Void

    var body: some View {
        List {
            Section {
                HStack(spacing: 0) {
                    stat("わかる", session.count(.know), .green)
                    stat("あやしい", session.count(.unsure), .orange)
                    stat("わからない", session.count(.forgot), .red)
                }
                .padding(.vertical, 8)
                let near = session.results.filter(\.nearMiss).count
                let hes = session.results.filter(\.hesitated).count
                if near > 0 || hes > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        if near > 0 { Label("スペルが惜しかった単語 \(near)", systemImage: "character.cursor.ibeam") }
                        if hes > 0 { Label("正解したけど迷った単語 \(hes)", systemImage: "clock") }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }

            let missed = session.results.filter { $0.grade != .know }
            if !missed.isEmpty {
                Section("見直す単語") {
                    ForEach(missed) { r in
                        HStack {
                            Circle()
                                .fill(r.grade == .forgot ? Color.red : Color.orange)
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(r.word.english).font(.headline)
                                    if r.nearMiss {
                                        Text("惜しい").font(.caption2.bold()).foregroundStyle(.orange)
                                    } else if r.hesitated {
                                        Text("迷い").font(.caption2.bold()).foregroundStyle(.orange)
                                    }
                                }
                                Text(r.word.meaning).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            FlagToggle(word: r.word)
                                .labelStyle(.iconOnly)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                let missedWords = session.missedWords
                if !missedWords.isEmpty {
                    Button {
                        onRetry(missedWords)
                    } label: {
                        Text("見直す単語をもう一度（\(missedWords.count)）")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button {
                    onClose()
                } label: {
                    Text("終わる").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .background(.bar)
        }
    }

    private func stat(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
