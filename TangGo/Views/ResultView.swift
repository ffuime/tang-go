import SwiftUI

struct ResultView: View {
    let session: StudySession
    let onRetry: ([Word]) -> Void
    let onClose: () -> Void

    var body: some View {
        List {
            if let time = session.matchTime {
                Section {
                    let best = UserDefaults.standard.double(forKey: "matchBest-\(session.total)")
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "timer")
                            .foregroundStyle(.indigo)
                        Text(String(format: "%.1f秒", time))
                            .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                        Spacer()
                        if best > 0 {
                            VStack(alignment: .trailing, spacing: 2) {
                                if abs(best - time) < 0.05 {
                                    Label("ベスト更新！", systemImage: "trophy.fill")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.orange)
                                } else {
                                    Text(String(format: "ベスト %.1f秒", best))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Text("\(session.total)問").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }

            Section {
                if session.count(.forgot) == 0 && session.count(.unsure) == 0 && !session.results.isEmpty {
                    Label("パーフェクト！", systemImage: "party.popper.fill")
                        .font(.title2.bold())
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .symbolEffect(.bounce, value: session.results.count)
                }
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
                        if hes > 0 { Label("正解したけど迷った単語 \(hes)", systemImage: "clock.fill") }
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
                                    TokenText(r.word.english).font(.headline)
                                    if r.nearMiss {
                                        Text("惜しい").font(.caption2.bold()).foregroundStyle(.orange)
                                    } else if r.hesitated {
                                        Text("迷い").font(.caption2.bold()).foregroundStyle(.orange)
                                    }
                                }
                                TokenText(r.word.meaning).font(.subheadline).foregroundStyle(.secondary)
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
                        Label("もう一度 \(missedWords.count)語", systemImage: "arrow.counterclockwise.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .primaryButton()
                }
                Button {
                    onClose()
                } label: {
                    Label("終わる", systemImage: "checkmark").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .secondaryButton()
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
