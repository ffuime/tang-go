import SwiftUI
import SwiftData

struct StudySessionView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session: StudySession

    init(session: StudySession) {
        _session = State(initialValue: session)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let word = session.current {
                    VStack(spacing: 0) {
                        ProgressView(value: Double(session.answeredCount), total: Double(max(session.total, 1)))
                            .padding(.horizontal)
                            .padding(.top, 4)
                        question(for: word)
                            .id("\(word.uid)-\(session.index)")
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                    removal: .move(edge: .leading).combined(with: .opacity)))
                    }
                    .animation(.snappy(duration: 0.25), value: session.index)
                } else {
                    ResultView(session: session) { words in
                        session = StudySession(words: words, mode: session.mode, direction: session.direction, pool: session.pool, shuffle: true)
                    } onClose: {
                        dismiss()
                    }
                }
            }
            .navigationTitle(session.isFinished ? "結果" : "\(session.mode.title)・\(session.direction.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !session.isFinished {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Text("\(session.answeredCount)/\(session.total)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .overlay(alignment: .top) {
                if let t = session.toast {
                    Text(t)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: session.toast)
        }
    }

    @ViewBuilder
    private func question(for word: Word) -> some View {
        switch session.mode {
        case .card:
            CardQuestion(word: word, session: session)
        case .choice:
            ChoiceQuestion(word: word, session: session)
        case .spelling:
            SpellingQuestion(word: word, session: session)
        }
    }
}

// MARK: - 共通パーツ

struct PromptView: View {
    let word: Word
    let direction: Direction
    var showSpeaker = true

    var body: some View {
        VStack(spacing: 10) {
            if direction == .enToJa {
                HStack(spacing: 8) {
                    Text(word.english)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.5)
                    if showSpeaker { SpeakButton(text: word.english) }
                }
            } else {
                Text(word.meaning)
                    .font(.system(size: 28, weight: .bold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
            }
            if !word.partOfSpeech.isEmpty {
                Text(word.partOfSpeech)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color(.tertiarySystemFill), in: Capsule())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SpeakButton: View {
    let text: String
    var body: some View {
        Button { Speaker.shared.speak(text) } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)
    }
}

struct AnswerDetail: View {
    let word: Word
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(word.english).font(.title2.bold())
                SpeakButton(text: word.english)
            }
            Text(word.meaning).font(.title3)
            if !word.example.isEmpty {
                Text(word.example)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
            if !word.memo.isEmpty {
                Text(word.memo)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

struct FlagToggle: View {
    @Bindable var word: Word
    var body: some View {
        Button {
            word.flagged.toggle()
        } label: {
            Label(word.flagged ? "苦手" : "苦手にする", systemImage: word.flagged ? "flag.fill" : "flag")
                .font(.subheadline)
                .foregroundStyle(word.flagged ? Color.orange : Color.secondary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - カード

struct CardQuestion: View {
    let word: Word
    let session: StudySession

    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var flipped = false
    @State private var start = Date()
    @State private var revealSeconds: TimeInterval = 0
    @State private var drag: CGSize = .zero

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 8)
            card
                .offset(drag)
                .rotationEffect(.degrees(Double(drag.width) / 20))
                .gesture(swipe)
                .onTapGesture { reveal() }
                .overlay(alignment: .top) { swipeHint }
                .padding(.horizontal)

            if flipped {
                HStack(spacing: 10) {
                    gradeButton(.forgot, color: .red, icon: "xmark")
                    gradeButton(.unsure, color: .orange, icon: "questionmark")
                    gradeButton(.know, color: .green, icon: "checkmark")
                }
                .padding(.horizontal)
            } else {
                Button { reveal() } label: {
                    Text("めくる").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .padding(.horizontal)
            }
            Spacer(minLength: 8)
        }
        .onAppear {
            start = Date()
            if autoSpeak && session.direction == .enToJa { Speaker.shared.speak(word.english) }
        }
    }

    private var card: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            VStack(spacing: 16) {
                if flipped {
                    AnswerDetail(word: word)
                    FlagToggle(word: word)
                } else {
                    PromptView(word: word, direction: session.direction)
                    Text("タップでめくる")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 360)
    }

    @ViewBuilder
    private var swipeHint: some View {
        if flipped && (abs(drag.width) > 30 || drag.height < -30) {
            let g = gradeFor(drag)
            Text(g?.label ?? "")
                .font(.headline)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(color(for: g).opacity(0.9), in: Capsule())
                .foregroundStyle(.white)
                .padding(.top, 14)
        }
    }

    private var swipe: some Gesture {
        DragGesture()
            .onChanged { v in
                guard flipped else { return }
                drag = v.translation
            }
            .onEnded { v in
                guard flipped else { return }
                if let g = gradeFor(v.translation) {
                    answer(g)
                } else {
                    withAnimation(.spring) { drag = .zero }
                }
            }
    }

    private func gradeFor(_ t: CGSize) -> Grade? {
        if t.height < -100 && abs(t.width) < 100 { return .unsure }
        if t.width > 100 { return .know }
        if t.width < -100 { return .forgot }
        return nil
    }

    private func color(for g: Grade?) -> Color {
        guard let g else { return .gray }
        switch g {
        case .know: return .green
        case .unsure: return .orange
        case .forgot: return .red
        }
    }

    private func gradeButton(_ g: Grade, color: Color, icon: String) -> some View {
        Button { answer(g) } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.headline)
                Text(g.label).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(.bordered)
        .tint(color)
    }

    private func reveal() {
        guard !flipped else { return }
        revealSeconds = Date().timeIntervalSince(start)
        withAnimation(.easeInOut(duration: 0.2)) { flipped = true }
        if autoSpeak && session.direction == .jaToEn { Speaker.shared.speak(word.english) }
    }

    private func answer(_ g: Grade) {
        var grade = g
        var hesitated = false
        if hesitationOn, g == .know, revealSeconds > Hesitation.limit(mode: .card, answer: word.english) {
            grade = .unsure
            hesitated = true
            session.showToast("思い出すのに時間がかかったので「あやしい」に")
        }
        session.answer(grade, hesitated: hesitated)
    }
}

// MARK: - 4択

struct ChoiceQuestion: View {
    let word: Word
    let session: StudySession

    @Environment(\.modelContext) private var context
    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var options: [Word] = []
    @State private var selected: UUID?
    @State private var start = Date()

    private var answered: Bool { selected != nil }
    private var isCorrect: Bool { selected == word.uid }

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 8)
            PromptView(word: word, direction: session.direction)
                .padding(.horizontal)
            Spacer(minLength: 8)

            VStack(spacing: 10) {
                ForEach(options, id: \.uid) { opt in
                    Button { choose(opt) } label: {
                        HStack {
                            Text(label(for: opt))
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if answered && opt.uid == word.uid {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            } else if answered && opt.uid == selected {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                            }
                        }
                        .font(.body.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(background(for: opt), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(answered)
                }
            }
            .padding(.horizontal)

            if answered && !isCorrect {
                VStack(spacing: 10) {
                    AnswerDetail(word: word)
                    FlagToggle(word: word)
                    Button {
                        session.answer(.forgot)
                    } label: {
                        Text("次へ").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
                .transition(.opacity)
            }
            Spacer(minLength: 8)
        }
        .onAppear {
            start = Date()
            if options.isEmpty { options = makeOptions() }
            if autoSpeak && session.direction == .enToJa { Speaker.shared.speak(word.english) }
        }
    }

    private func label(for w: Word) -> String {
        session.direction == .enToJa ? w.meaning : w.english
    }

    private func background(for opt: Word) -> Color {
        guard answered else { return Color(.secondarySystemGroupedBackground) }
        if opt.uid == word.uid { return Color.green.opacity(0.18) }
        if opt.uid == selected { return Color.red.opacity(0.18) }
        return Color(.secondarySystemGroupedBackground)
    }

    private func choose(_ opt: Word) {
        guard !answered else { return }
        let elapsed = Date().timeIntervalSince(start)
        withAnimation(.easeOut(duration: 0.15)) { selected = opt.uid }

        if opt.uid == word.uid {
            let slow = hesitationOn && elapsed > Hesitation.limit(mode: .choice, answer: word.english)
            if slow { session.showToast("正解！でも迷ったので「あやしい」に") }
            if session.direction == .jaToEn && autoSpeak { Speaker.shared.speak(word.english) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (slow ? 1.0 : 0.6)) {
                session.answer(slow ? .unsure : .know, hesitated: slow)
            }
        } else {
            ConfusionStore.record(word, opt, in: context)
        }
    }

    /// 正解＋混同ペア＋同じ単語帳＋その他から4つ
    private func makeOptions() -> [Word] {
        var result: [Word] = [word]
        var usedLabels: Set<String> = [label(for: word)]

        func add(_ w: Word) {
            guard result.count < 4, w.uid != word.uid else { return }
            let l = label(for: w)
            guard !l.isEmpty, !usedLabels.contains(l) else { return }
            usedLabels.insert(l)
            result.append(w)
        }

        let byID = Dictionary(session.pool.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        for id in ConfusionStore.partners(of: word, in: context).prefix(2) {
            if let w = byID[id] { add(w) }
        }
        // つづりが似ている単語（日→英のとき効く）
        if session.direction == .jaToEn {
            let target = TextUtils.normalizeEnglish(word.english)
            let similar = session.pool
                .filter { $0.uid != word.uid }
                .map { ($0, TextUtils.editDistance(TextUtils.normalizeEnglish($0.english), target)) }
                .filter { $0.1 <= max(2, target.count / 3) }
                .sorted { $0.1 < $1.1 }
                .prefix(1)
            for (w, _) in similar { add(w) }
        }
        let sameDeck = session.pool.filter { $0.deck?.persistentModelID == word.deck?.persistentModelID }.shuffled()
        for w in sameDeck { add(w) }
        for w in session.pool.shuffled() { add(w) }
        return result.shuffled()
    }
}

// MARK: - 書き取り

struct SpellingQuestion: View {
    let word: Word
    let session: StudySession

    private enum Outcome {
        case correct(slow: Bool)
        case nearMiss
        case wrong(confusedWith: Word?)
        case selfCheck   // 英→日で自動判定できないとき
    }

    @Environment(\.modelContext) private var context
    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var text = ""
    @State private var outcome: Outcome?
    @State private var start = Date()
    @State private var hintLevel = 0
    @FocusState private var focused: Bool

    private var isJaToEn: Bool { session.direction == .jaToEn }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                PromptView(word: word, direction: session.direction, showSpeaker: true)
                    .padding(.top, 30)

                if isJaToEn && hintLevel > 0 && outcome == nil {
                    Text(hintText)
                        .font(.title3.monospaced())
                        .foregroundStyle(.secondary)
                }

                TextField(isJaToEn ? "英単語を入力" : "意味を入力", text: $text)
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(isJaToEn ? .asciiCapable : .default)
                    .submitLabel(.done)
                    .padding(.vertical, 14)
                    .padding(.horizontal)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .focused($focused)
                    .disabled(outcome != nil)
                    .onSubmit { submit() }
                    .padding(.horizontal)

                if let outcome {
                    feedback(outcome)
                        .padding(.horizontal)
                        .transition(.opacity)
                } else {
                    HStack(spacing: 10) {
                        Button {
                            outcome = .wrong(confusedWith: nil)
                        } label: {
                            Text("わからない").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        if isJaToEn {
                            Button {
                                hintLevel = min(hintLevel + 1, 2)
                            } label: {
                                Text("ヒント").frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                            .disabled(hintLevel >= 2)
                        }
                        Button { submit() } label: {
                            Text("答える").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.never)
        .onAppear {
            start = Date()
            if autoSpeak && !isJaToEn { Speaker.shared.speak(word.english) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
    }

    /// ヒント1：文字数、ヒント2：最初の文字
    private var hintText: String {
        let chars = Array(word.english)
        return chars.enumerated().map { i, c in
            if c == " " { return "  " }
            if hintLevel >= 2 && i == 0 { return String(c) }
            return "_"
        }.joined(separator: " ")
    }

    private func submit() {
        guard outcome == nil else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        let elapsed = Date().timeIntervalSince(start)

        withAnimation(.easeOut(duration: 0.15)) {
            if isJaToEn {
                if TextUtils.normalizeEnglish(typed) == TextUtils.normalizeEnglish(word.english) {
                    let slow = hesitationOn && elapsed > Hesitation.limit(mode: .spelling, answer: word.english)
                    outcome = .correct(slow: slow || hintLevel > 0)
                } else if TextUtils.isNearMiss(typed: typed, answer: word.english) {
                    outcome = .nearMiss
                } else {
                    let t = TextUtils.normalizeEnglish(typed)
                    let other = session.pool.first { $0.uid != word.uid && TextUtils.normalizeEnglish($0.english) == t }
                    if let other { ConfusionStore.record(word, other, in: context) }
                    outcome = .wrong(confusedWith: other)
                }
            } else {
                let t = TextUtils.normalizeMeaning(typed)
                if TextUtils.meaningVariants(word.meaning).contains(t) {
                    let slow = hesitationOn && elapsed > Hesitation.limit(mode: .spelling, answer: word.meaning)
                    outcome = .correct(slow: slow)
                } else {
                    outcome = .selfCheck
                }
            }
        }

        if case .correct(let slow)? = outcome {
            if isJaToEn && autoSpeak { Speaker.shared.speak(word.english) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (slow ? 1.1 : 0.7)) {
                session.answer(slow ? .unsure : .know, hesitated: slow)
            }
        }
    }

    @ViewBuilder
    private func feedback(_ o: Outcome) -> some View {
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
                MarkedSpelling(typed: text, answer: word.english)
                Text("あなたの答え：\(text)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .strikethrough()
                AnswerDetail(word: word)
                FlagToggle(word: word)
                nextButton { session.answer(.unsure, nearMiss: true, requeue: true) }

            case .wrong(let other):
                Label("不正解", systemImage: "xmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.red)
                if let other {
                    Text("「\(other.english)」（\(other.meaning)）と混同しています")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }
                if !text.isEmpty && isJaToEn {
                    MarkedSpelling(typed: text, answer: word.english)
                }
                AnswerDetail(word: word)
                FlagToggle(word: word)
                nextButton { session.answer(.forgot) }

            case .selfCheck:
                Text("登録した意味")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                AnswerDetail(word: word)
                Text("あなたの答え：\(text)")
                    .font(.subheadline)
                Text("合っていましたか？")
                    .font(.headline)
                HStack(spacing: 10) {
                    Button {
                        session.answer(.forgot)
                    } label: {
                        Text("まちがい").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    Button {
                        session.answer(.know)
                    } label: {
                        Text("合ってた").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(.green)
                }
            }
        }
    }

    private func nextButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("次へ").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
    }
}

/// 正解のつづりで、間違えた文字を赤く表示
struct MarkedSpelling: View {
    let typed: String
    let answer: String

    var body: some View {
        let marks = TextUtils.markAnswer(typed: typed, answer: answer)
        HStack(spacing: 1) {
            ForEach(marks) { m in
                Text(String(m.char))
                    .font(.system(size: 30, weight: .bold, design: .monospaced))
                    .foregroundStyle(m.ok ? Color.primary : Color.red)
                    .padding(.horizontal, 1)
                    .background(m.ok ? Color.clear : Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .minimumScaleFactor(0.5)
        .lineLimit(1)
    }
}
