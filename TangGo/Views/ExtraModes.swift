import SwiftUI
import SwiftData

// MARK: - 例文の穴埋め

struct ClozeQuestion: View {
    let word: Word
    let session: StudySession

    private enum Outcome {
        case correct(slow: Bool)
        case nearMiss
        case wrong(confusedWith: Word?)
    }

    @Environment(\.modelContext) private var context
    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var text = ""
    @State private var outcome: Outcome?
    @State private var start = Date()
    @State private var showHint = false
    @FocusState private var focused: Bool

    private var blank: Cloze.Blank? { Cloze.make(for: word) }
    private var tint: Color { session.mode.tint }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let b = blank {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(word.isSentence ? "文" : "例文", systemImage: word.isSentence ? "text.alignleft" : "text.quote")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        sentence(b)
                            .font(.system(.title3, design: .serif))
                            .lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Image(systemName: "character.book.closed.fill")
                                .foregroundStyle(tint)
                            TokenText(word.meaning, tint: tint)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if showHint && outcome == nil {
                            Text("\(String(b.answer.prefix(1)))\(String(repeating: "＿", count: max(0, b.answer.count - 1)))（\(b.answer.count)文字）")
                                .font(.callout.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .surface(28)
                    .padding(.horizontal)
                    .padding(.top, 16)

                    TextField("空欄に入る語", text: $text)
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(word.isEnglish ? .asciiCapable : .default)
                        .submitLabel(.done)
                        .padding(.vertical, 16)
                        .padding(.horizontal)
                        .surface(18)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(focused ? tint : .clear, lineWidth: 2)
                        )
                        .focused($focused)
                        .disabled(outcome != nil)
                        .onSubmit { submit(b) }
                        .padding(.horizontal)

                    if let outcome {
                        feedback(outcome, b)
                            .padding(.horizontal)
                            .transition(.opacity)
                    } else {
                        HStack(spacing: 10) {
                            Button {
                                withAnimation { outcome = .wrong(confusedWith: nil) }
                                session.showMark(false, visible: false)
                            } label: {
                                Text("わからない").frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .secondaryButton()
                            Button {
                                showHint = true
                            } label: {
                                Image(systemName: "lightbulb.fill").frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .secondaryButton()
                            .disabled(showHint)
                            .accessibilityLabel("ヒント")
                            Button { submit(b) } label: {
                                Text("答える").frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .primaryButton()
                            .tint(tint)
                            .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding(.horizontal)
                    }
                } else {
                    // 例文から空欄が作れなかった（念のため）
                    VStack(spacing: 14) {
                        AnswerDetail(word: word)
                        NextButton { session.skip() }
                    }
                    .padding()
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear {
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
    }

    private func sentence(_ b: Cloze.Blank) -> Text {
        let answered = outcome != nil
        let middle: Text
        if answered {
            middle = Text(b.answer).bold().foregroundColor(tint).underline(true, color: tint)
        } else {
            middle = Text(" " + String(repeating: "＿", count: max(3, min(8, b.answer.count / 2 + 2))) + " ").foregroundColor(tint).bold()
        }
        return Text(b.before) + middle + Text(b.after)
    }

    private func submit(_ b: Cloze.Blank) {
        guard outcome == nil else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let t = TextUtils.normalizeEnglish(typed)
        let elapsed = Date().timeIntervalSince(start)
        withAnimation(.easeOut(duration: 0.15)) {
            if t == TextUtils.normalizeEnglish(b.answer) {
                let slow = (hesitationOn && elapsed > Hesitation.limit(mode: .cloze, answer: b.answer)) || showHint
                outcome = .correct(slow: slow)
            } else if TextUtils.isNearMiss(typed: typed, answer: b.answer) || t == TextUtils.normalizeEnglish(word.answerEnglish) {
                outcome = .nearMiss
            } else {
                let other = session.pool.first { $0.uid != word.uid && TextUtils.normalizeEnglish($0.english) == t }
                if let other { ConfusionStore.record(word, other, in: context) }
                outcome = .wrong(confusedWith: other)
            }
        }
        if case .correct? = outcome { session.showMark(true) } else { session.showMark(false) }
        if case .correct(let slow)? = outcome {
            if autoSpeak { Speaker.shared.speak(word.isSentence ? word.spokenEnglish : word.example) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (slow ? 1.2 : 0.9)) {
                session.answer(slow ? .unsure : .know, hesitated: slow)
            }
        }
    }

    @ViewBuilder
    private func feedback(_ o: Outcome, _ b: Cloze.Blank) -> some View {
        VStack(spacing: 14) {
            switch o {
            case .correct(let slow):
                Label(slow ? "正解（迷い・ヒントあり）" : "正解！", systemImage: "checkmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(slow ? Color.orange : Color.green)
            case .nearMiss:
                Label("惜しい！", systemImage: "exclamationmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.orange)
                if TextUtils.normalizeEnglish(text) == TextUtils.normalizeEnglish(word.answerEnglish) {
                    Text("この文では「\(b.answer)」の形になります")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                MarkedSpelling(typed: text, answer: b.answer)
                AnswerDetail(word: word)
                FlagToggle(word: word)
                NextButton { session.answer(.unsure, nearMiss: true, requeue: true) }
            case .wrong(let other):
                Label("不正解", systemImage: "xmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.red)
                if let other {
                    Text("「\(other.answerEnglish)」と混同しています")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                if !text.isEmpty { MarkedSpelling(typed: text, answer: b.answer) }
                AnswerDetail(word: word)
                FlagToggle(word: word)
                NextButton { session.answer(.forgot) }
            }
        }
    }
}

// MARK: - マッチ（タイムアタック）

struct MatchGameView: View {
    let session: StudySession

    private struct Tile: Identifiable, Equatable {
        let id: String
        let wordID: UUID
        let text: String
        let isEnglish: Bool
    }

    @Environment(\.modelContext) private var context
    @State private var rounds: [[Word]] = []
    @State private var roundIndex = 0
    @State private var tiles: [Tile] = []
    @State private var cleared: Set<UUID> = []
    @State private var selected: String?
    @State private var wrong: Set<String> = []
    @State private var mistakes: [UUID: Int] = [:]
    @State private var startDate = Date()
    @State private var penalty: TimeInterval = 0
    @State private var successTick = 0
    @State private var errorTick = 0

    private let pairsPerRound = 6
    private var tint: Color { session.mode.tint }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                TimelineView(.periodic(from: startDate, by: 0.1)) { ctx in
                    Text(String(format: "%.1f", ctx.date.timeIntervalSince(startDate) + penalty))
                        .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                }
                Text("秒").font(.headline).foregroundStyle(.secondary)
                Spacer()
                if penalty > 0 {
                    Label("+\(Int(penalty))", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.red)
                }
                Text("\(roundIndex + 1)/\(max(rounds.count, 1))")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .glassCapsule()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(tiles) { t in
                        tileView(t)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }

            Text("英語と意味のペアをタップ。間違えると +1秒")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 8)
        }
        .sensoryFeedback(.success, trigger: successTick)
        .sensoryFeedback(.error, trigger: errorTick)
        .onAppear(perform: setup)
    }

    private func tileView(_ t: Tile) -> some View {
        let isSelected = selected == t.id
        let isWrong = wrong.contains(t.id)
        let isCleared = cleared.contains(t.wordID)
        return Button {
            tap(t)
        } label: {
            TokenText(t.text, tint: tint, alignment: .center)
                .font(t.isEnglish ? .system(.headline, design: .rounded) : .subheadline.weight(.medium))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .lineLimit(3)
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 78)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(isWrong ? Color.red.opacity(0.18) : isSelected ? tint.opacity(0.18) : Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isWrong ? Color.red : isSelected ? tint : Color.primary.opacity(0.06), lineWidth: isSelected || isWrong ? 2 : 1)
                )
                .overlay(alignment: .topLeading) {
                    Image(systemName: t.isEnglish ? "a.circle.fill" : "character.book.closed.fill")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(8)
                }
                .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .opacity(isCleared ? 0 : 1)
        .scaleEffect(isCleared ? 0.8 : isSelected ? 1.03 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isCleared)
        .animation(.snappy(duration: 0.15), value: isSelected)
        .disabled(isCleared)
    }

    private func setup() {
        guard rounds.isEmpty else { return }
        let words = session.initialWords
        rounds = stride(from: 0, to: words.count, by: pairsPerRound).map { Array(words[$0..<min($0 + pairsPerRound, words.count)]) }
        loadRound(0)
        startDate = Date()
    }

    private func loadRound(_ i: Int) {
        guard rounds.indices.contains(i) else { return }
        roundIndex = i
        cleared = []
        selected = nil
        tiles = rounds[i].flatMap { w in
            [Tile(id: "e-\(w.uid)", wordID: w.uid, text: w.english, isEnglish: true),
             Tile(id: "m-\(w.uid)", wordID: w.uid, text: w.meaning, isEnglish: false)]
        }.shuffled()
    }

    private func tap(_ t: Tile) {
        guard !cleared.contains(t.wordID) else { return }
        guard let selID = selected, let sel = tiles.first(where: { $0.id == selID }) else {
            selected = t.id
            return
        }
        if sel.id == t.id {
            selected = nil
            return
        }
        if sel.isEnglish == t.isEnglish {
            selected = t.id
            return
        }
        if sel.wordID == t.wordID {
            selected = nil
            cleared.insert(t.wordID)
            successTick += 1
            if cleared.count == rounds[roundIndex].count {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { nextRound() }
            }
        } else {
            mistakes[sel.wordID, default: 0] += 1
            mistakes[t.wordID, default: 0] += 1
            penalty += 1
            errorTick += 1
            let pair: Set<String> = [sel.id, t.id]
            wrong = pair
            selected = nil
            let words = rounds[roundIndex]
            if let a = words.first(where: { $0.uid == sel.wordID }), let b = words.first(where: { $0.uid == t.wordID }) {
                ConfusionStore.record(a, b, in: context)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if wrong == pair { wrong = [] }
            }
        }
    }

    private func nextRound() {
        if roundIndex + 1 < rounds.count {
            withAnimation(.snappy) { loadRound(roundIndex + 1) }
        } else {
            finish()
        }
    }

    private func finish() {
        let time = Date().timeIntervalSince(startDate) + penalty
        session.matchTime = time
        let key = "matchBest-\(session.total)"
        let best = UserDefaults.standard.double(forKey: key)
        if best == 0 || time < best {
            UserDefaults.standard.set(time, forKey: key)
        }
        let grades: [(Word, Grade)] = session.initialWords.map { w in
            let m = mistakes[w.uid, default: 0]
            return (w, m == 0 ? .know : m == 1 ? .unsure : .forgot)
        }
        withAnimation { session.finishAll(grades) }
    }
}
