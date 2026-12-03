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
                ResultHero(session: session)
                    .listRowInsets(EdgeInsets(top: 20, leading: 12, bottom: 16, trailing: 12))
                let near = session.results.filter(\.nearMiss).count
                let hes = session.results.filter(\.hesitated).count
                if near > 0 || hes > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        if near > 0 { Label("スペルが惜しかった \(near)", systemImage: "character.cursor.ibeam") }
                        if hes > 0 { Label("正解したけど迷った \(hes)", systemImage: "clock.fill") }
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

/// 結果の上部：正答率のリングと数字が伸びていく演出
struct ResultHero: View {
    let session: StudySession

    @State private var shown = false
    @State private var celebrate = 0

    private var total: Int { max(session.results.count, 1) }
    private var rate: Double { Double(session.count(.know)) / Double(total) }
    private var percent: Int { Int((rate * 100).rounded()) }

    private var message: (String, String) {
        switch percent {
        case 100: return ("パーフェクト！", "party.popper.fill")
        case 80...: return ("すばらしい！", "star.fill")
        case 60...: return ("いい調子", "hand.thumbsup.fill")
        case 40...: return ("あと少し", "flame.fill")
        default: return ("ここから伸びる", "leaf.fill")
        }
    }

    private var color: Color {
        percent >= 80 ? .green : percent >= 50 ? .orange : .red
    }

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().stroke(color.opacity(0.15), lineWidth: 16)
                Circle()
                    .trim(from: 0, to: shown ? rate : 0)
                    .stroke(color.gradient, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text("\(shown ? percent : 0)")
                        .font(.system(size: 52, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: Double(shown ? percent : 0)))
                    Text("% 正解")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 170, height: 170)
            .scaleEffect(shown ? 1 : 0.6)

            Label(message.0, systemImage: message.1)
                .font(.title2.bold())
                .foregroundStyle(color)
                .symbolEffect(.bounce, value: celebrate)
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 12)

            HStack(spacing: 10) {
                pill("わかる", session.count(.know), .green, delay: 0.25)
                pill("あやしい", session.count(.unsure), .orange, delay: 0.35)
                pill("わからない", session.count(.forgot), .red, delay: 0.45)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay {
            if percent == 100 && shown {
                ConfettiView()
                    .allowsHitTesting(false)
            }
        }
        .sensoryFeedback(percent >= 80 ? .success : .impact(weight: .medium), trigger: celebrate)
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(0.15)) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { celebrate += 1 }
        }
    }

    private func pill(_ title: String, _ value: Int, _ c: Color, delay: Double) -> some View {
        VStack(spacing: 2) {
            Text("\(shown ? value : 0)")
                .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(c)
                .contentTransition(.numericText(value: Double(shown ? value : 0)))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(c.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 16)
        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(delay), value: shown)
    }
}

/// 全問正解のときの紙吹雪
struct ConfettiView: View {
    private struct Piece {
        let x: Double, speed: Double, spin: Double, size: Double, hue: Double, delay: Double
    }

    @State private var start = Date()
    private let pieces: [Piece] = (0..<70).map { _ in
        Piece(x: .random(in: 0...1), speed: .random(in: 0.35...0.7), spin: .random(in: -6...6),
              size: .random(in: 5...10), hue: .random(in: 0...1), delay: .random(in: 0...0.5))
    }

    var body: some View {
        TimelineView(.animation) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSince(start)
                for p in pieces {
                    let tt = t - p.delay
                    guard tt > 0, tt < 3 else { continue }
                    let y = -20 + tt * p.speed * size.height * 0.9
                    let x = p.x * size.width + sin(tt * 3 + p.x * 10) * 18
                    var ctxCopy = g
                    ctxCopy.translateBy(x: x, y: y)
                    ctxCopy.rotate(by: .radians(tt * p.spin))
                    ctxCopy.opacity = max(0, 1 - tt / 3)
                    ctxCopy.fill(Path(CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2)),
                                 with: .color(Color(hue: p.hue, saturation: 0.8, brightness: 0.95)))
                }
            }
        }
        .frame(height: 360)
    }
}
