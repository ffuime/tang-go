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
                if session.mode == .match && !session.isFinished {
                    MatchGameView(session: session)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                } else if let word = session.current {
                    VStack(spacing: 0) {
                        progressBar
                        question(for: word)
                            .id("\(word.uid)-\(session.index)")
                            .transition(transition)
                    }
                    .animation(.spring(response: 0.42, dampingFraction: 0.86), value: session.index)
                    .transition(.asymmetric(
                        insertion: .opacity,
                        removal: .scale(scale: 0.92).combined(with: .opacity)
                    ))
                } else {
                    ResultView(session: session) { words in
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                            session = StudySession(words: words.shuffled(), mode: session.mode, direction: session.direction, pool: session.pool)
                        }
                    } onClose: {
                        dismiss()
                    }
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom)
                            .combined(with: .opacity)
                            .combined(with: .modifier(active: BlurEffect(radius: 14), identity: BlurEffect(radius: 0))),
                        removal: .opacity
                    ))
                }
            }
            .animation(.spring(response: 0.55, dampingFraction: 0.86), value: session.isFinished)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(session.isFinished ? "結果" : session.mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !session.isFinished {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                    }
                    if session.mode != .match {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { session.undo() }
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                            }
                            .disabled(!session.canUndo)
                            .accessibilityLabel("1問戻す")
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Text("\(session.answeredCount)/\(session.total)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                    }
                }
            }
            .overlay(alignment: .top) {
                if let t = session.toast {
                    Text(t)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassCapsule()
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: session.toast)
            .overlay {
                if let m = session.mark, m.visible {
                    AnswerMark(correct: m.correct)
                        .id(m.id)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.6), value: session.mark)
            .sensoryFeedback(trigger: session.mark) { _, new in
                guard let new else { return nil }
                return new.correct ? .success : .error
            }
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(session.mode.tint.gradient)
                    .frame(width: geo.size.width * CGFloat(session.answeredCount) / CGFloat(max(session.total, 1)))
            }
        }
        .frame(height: 6)
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .animation(.snappy, value: session.answeredCount)
    }

    private var transition: AnyTransition {
        if session.mode == .card {
            return .asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity)
        }
        return .asymmetric(
            insertion: .move(edge: .trailing)
                .combined(with: .opacity)
                .combined(with: .modifier(active: BlurEffect(radius: 12), identity: BlurEffect(radius: 0))),
            removal: .move(edge: .leading)
                .combined(with: .opacity)
                .combined(with: .scale(scale: 0.9))
                .combined(with: .modifier(active: BlurEffect(radius: 8), identity: BlurEffect(radius: 0)))
        )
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
        case .arrange:
            ArrangeQuestion(word: word, session: session)
        case .listening:
            SpellingQuestion(word: word, session: session)
        case .cloze:
            ClozeQuestion(word: word, session: session)
        case .match:
            EmptyView()
        }
    }
}

// MARK: - 共通パーツ

private struct BlurEffect: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View { content.blur(radius: radius) }
}

/// 画面の真ん中に出る大きな ○ / ×
struct AnswerMark: View {
    let correct: Bool
    @State private var drawn = false

    var body: some View {
        ZStack {
            if correct {
                Circle()
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(Color.green.gradient, style: StrokeStyle(lineWidth: 20, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 170, height: 170)
            } else {
                XShape()
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(Color.red.gradient, style: StrokeStyle(lineWidth: 20, lineCap: .round))
                    .frame(width: 150, height: 150)
            }
        }
        .shadow(color: (correct ? Color.green : Color.red).opacity(0.35), radius: 18)
        .onAppear {
            withAnimation(.easeOut(duration: 0.3)) { drawn = true }
        }
    }
}

private struct XShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

struct PromptView: View {
    let word: Word
    let direction: Direction
    var showSpeaker = true

    var body: some View {
        VStack(spacing: 12) {
            if direction == .enToJa {
                HStack(spacing: 10) {
                    TokenText(word.english, alignment: .center)
                        .font(.system(size: word.isSentence ? 24 : 38, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.5)
                    if showSpeaker { SpeakButton(text: word.spokenEnglish) }
                }
            } else {
                TokenText(word.meaning, alignment: .center)
                    .font(.system(size: word.isSentence ? 22 : 28, weight: .bold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
            }
            HStack(spacing: 8) {
                if !word.partOfSpeech.isEmpty {
                    Text(word.partOfSpeech)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// タップで読み上げ、長押しでゆっくり
struct SpeakButton: View {
    let text: String
    @State private var slowTick = 0

    var body: some View {
        Image(systemName: "speaker.wave.2.fill")
            .font(.headline)
            .foregroundStyle(Color.appAccent)
            .frame(width: 38, height: 38)
            .glassCircle()
            .contentShape(Circle())
            .onTapGesture { Speaker.shared.speak(text) }
            .onLongPressGesture(minimumDuration: 0.35) {
                slowTick += 1
                Speaker.shared.speakSlow(text)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: slowTick)
            .accessibilityElement()
            .accessibilityLabel("読み上げ（長押しでゆっくり）")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { Speaker.shared.speak(text) }
    }
}

struct AnswerDetail: View {
    let word: Word
    @Environment(\.modelContext) private var context

    var body: some View {
        let related = Relations.resolve(word, in: context)
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                TokenText(word.english, alignment: .center)
                    .font(.system(.title, design: .rounded).bold())
                    .multilineTextAlignment(.center)
                SpeakButton(text: word.spokenEnglish)
                DictionaryButton(term: word.answerEnglish)
            }
            TokenText(word.meaning, alignment: .center)
                .font(.title3.weight(.medium))
                .multilineTextAlignment(.center)
            if !word.example.isEmpty {
                Text(word.example)
                    .font(.callout)
                    .italic()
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
            if !related.isEmpty {
                FlowLayout(spacing: 6, alignment: .center) {
                    ForEach(Array(related.enumerated()), id: \.offset) { _, pair in
                        RelationChip(kind: pair.0, word: pair.1)
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}

struct RelationChip: View {
    let kind: RelationKind
    let word: Word

    var body: some View {
        HStack(spacing: 5) {
            Text(kind.short)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(kind.color.gradient, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text(word.answerEnglish)
                .font(.subheadline.weight(.semibold))
            Text(Tokens.strip(word.meaning))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.leading, 4)
        .padding(.trailing, 9)
        .padding(.vertical, 4)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

struct FlagToggle: View {
    @Bindable var word: Word
    var body: some View {
        Button {
            word.flagged.toggle()
        } label: {
            Label(word.flagged ? "苦手" : "苦手にする", systemImage: word.flagged ? "flag.fill" : "flag.fill")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(word.flagged ? Color.orange : Color.secondary)
        }
        .buttonStyle(.plain)
    }
}

struct NextButton: View {
    var title = "次へ"
    var tint: Color = .appAccent
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity)
        }
        .quizPrimary()
        .tint(tint)
    }
}

// MARK: - フラッシュカード

struct CardQuestion: View {
    let word: Word
    let session: StudySession

    private enum SwipeResult { case know, notYet, skip }

    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var flipped = false
    @State private var start = Date()
    @State private var revealSeconds: TimeInterval?
    @State private var drag: CGSize = .zero
    @State private var leaving = false
    @State private var flipCount = 0

    private let cardHeight: CGFloat = 420

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            ZStack {
                ForEach([2, 1], id: \.self) { i in
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                        .frame(height: cardHeight)
                        .scaleEffect(1 - CGFloat(i) * 0.05)
                        .offset(y: CGFloat(i) * 14)
                        .opacity(i == 1 ? 0.7 : 0.4)
                        .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
                }
                card
                    .offset(drag)
                    .rotationEffect(.degrees(Double(drag.width) / 18), anchor: .bottom)
                    .gesture(swipe)
                    .onTapGesture { flip() }
            }
            .padding(.horizontal, 24)

            controls

            Text("タップでめくる・右に覚えた／左にまだ／上にスキップ")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer(minLength: 0)
        }
        .sensoryFeedback(.selection, trigger: flipCount)
        .onAppear {
            start = Date()
            if autoSpeak && session.direction == .enToJa { Speaker.shared.speak(word.spokenEnglish) }
        }
    }

    // カード本体（表・裏）
    private var card: some View {
        ZStack {
            face {
                VStack {
                    HStack {
                        Text(Subject.directionTitle(session.direction, subject: word.subject))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if word.flagged {
                            Image(systemName: "flag.fill").foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    PromptView(word: word, direction: session.direction)
                    Spacer()
                    Label("タップでめくる", systemImage: "hand.tap.fill")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
            .opacity(flipped ? 0 : 1)

            face {
                VStack {
                    HStack {
                        Text("答え")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    Spacer()
                    AnswerDetail(word: word)
                    Spacer()
                    FlagToggle(word: word)
                }
            }
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            .opacity(flipped ? 1 : 0)
        }
        .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .overlay(alignment: .top) { stamp }
    }

    private func face<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(24)
            .frame(maxWidth: .infinity)
            .frame(height: cardHeight)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.14), radius: 22, y: 12)
    }

    // スワイプ中に出るはんこ
    @ViewBuilder
    private var stamp: some View {
        if let r = result(for: drag) {
            let (text, color, angle, align): (String, Color, Double, Alignment) = {
                switch r {
                case .know: return ("覚えた", .green, -12, .topLeading)
                case .notYet: return ("まだ", .red, 12, .topTrailing)
                case .skip: return ("スキップ", .gray, 0, .top)
                }
            }()
            Text(text)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color, lineWidth: 4))
                .rotationEffect(.degrees(angle))
                .opacity(min(1, Double(max(abs(drag.width), abs(drag.height))) / 120))
                .padding(28)
                .frame(maxWidth: .infinity, alignment: align)
        }
    }

    private var controls: some View {
        HStack(spacing: 30) {
            controlButton("xmark", tint: .red, size: 66) { fly(.notYet) }
                .accessibilityLabel("まだ")
            controlButton("arrow.up", tint: nil, size: 52) { fly(.skip) }
                .accessibilityLabel("スキップ")
            controlButton("checkmark", tint: .green, size: 66) { fly(.know) }
                .accessibilityLabel("覚えた")
        }
    }

    private func controlButton(_ icon: String, tint: Color?, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(tint == nil ? Color.secondary : Color.white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCircle(tint: tint)
        .disabled(leaving)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                guard !leaving else { return }
                drag = v.translation
            }
            .onEnded { v in
                guard !leaving else { return }
                let predicted = v.predictedEndTranslation
                if let r = result(for: v.translation) ?? result(for: CGSize(width: predicted.width * 0.5, height: predicted.height * 0.5)) {
                    fly(r)
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { drag = .zero }
                }
            }
    }

    private func result(for t: CGSize) -> SwipeResult? {
        if t.height < -110 && abs(t.width) < abs(t.height) { return .skip }
        if t.width > 110 { return .know }
        if t.width < -110 { return .notYet }
        return nil
    }

    private func flip() {
        guard !leaving else { return }
        if !flipped && revealSeconds == nil {
            revealSeconds = Date().timeIntervalSince(start)
            if autoSpeak && session.direction == .jaToEn { Speaker.shared.speak(word.spokenEnglish) }
        }
        flipCount += 1
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { flipped.toggle() }
    }

    private func fly(_ r: SwipeResult) {
        guard !leaving else { return }
        leaving = true
        let target: CGSize
        switch r {
        case .know: target = CGSize(width: 700, height: drag.height + 40)
        case .notYet: target = CGSize(width: -700, height: drag.height + 40)
        case .skip: target = CGSize(width: drag.width, height: -1000)
        }
        withAnimation(.easeIn(duration: 0.24)) { drag = target }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { commit(r) }
    }

    private func commit(_ r: SwipeResult) {
        if r != .skip { session.showMark(r == .know, visible: false) }
        switch r {
        case .skip:
            session.skip()
        case .notYet:
            session.answer(.forgot)
        case .know:
            let seconds = revealSeconds ?? Date().timeIntervalSince(start)
            if hesitationOn && seconds > Hesitation.limit(mode: .card, answer: word.answerEnglish) {
                session.showToast("思い出すのに時間がかかったので「あやしい」に")
                session.answer(.unsure, hesitated: true)
            } else {
                session.answer(.know)
            }
        }
    }
}

// MARK: - 選択問題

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
        ScrollView {
            VStack(spacing: 22) {
                PromptView(word: word, direction: session.direction)
                    .padding(.horizontal)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .surface(28)
                    .padding(.horizontal)
                    .padding(.top, 16)

                VStack(spacing: 10) {
                    ForEach(Array(options.enumerated()), id: \.element.uid) { i, opt in
                        Button { choose(opt) } label: {
                            HStack(spacing: 12) {
                                Text(["A", "B", "C", "D"][min(i, 3)])
                                    .font(.subheadline.weight(.bold).monospaced())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 28, height: 28)
                                    .background(Color(.tertiarySystemFill), in: Circle())
                                TokenText(label(for: opt))
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if answered && opt.uid == word.uid {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                } else if answered && opt.uid == selected {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                                }
                            }
                            .font(.body.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 14)
                            .background(background(for: opt), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(border(for: opt), lineWidth: 2)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(answered)
                    }
                }
                .padding(.horizontal)

                if answered && !isCorrect {
                    VStack(spacing: 14) {
                        AnswerDetail(word: word)
                        FlagToggle(word: word)
                        NextButton { session.answer(.forgot) }
                    }
                    .padding(.horizontal)
                    .transition(.opacity)
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear {
            start = Date()
            if options.isEmpty { options = makeOptions() }
            if autoSpeak && session.direction == .enToJa { Speaker.shared.speak(word.spokenEnglish) }
        }
    }

    private func label(for w: Word) -> String {
        session.direction == .enToJa ? w.meaning : w.english
    }

    private func background(for opt: Word) -> Color {
        guard answered else { return Color(.secondarySystemGroupedBackground) }
        if opt.uid == word.uid { return Color.green.opacity(0.15) }
        if opt.uid == selected { return Color.red.opacity(0.15) }
        return Color(.secondarySystemGroupedBackground)
    }

    private func border(for opt: Word) -> Color {
        guard answered else { return .clear }
        if opt.uid == word.uid { return .green }
        if opt.uid == selected { return .red }
        return .clear
    }

    private func choose(_ opt: Word) {
        guard !answered else { return }
        let elapsed = Date().timeIntervalSince(start)
        withAnimation(.easeOut(duration: 0.15)) { selected = opt.uid }

        session.showMark(opt.uid == word.uid)
        if opt.uid == word.uid {
            let slow = hesitationOn && elapsed > Hesitation.limit(mode: .choice, answer: word.answerEnglish)
            if slow { session.showToast("正解！でも迷ったので「あやしい」に") }
            if session.direction == .jaToEn && autoSpeak { Speaker.shared.speak(word.spokenEnglish) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (slow ? 1.0 : 0.6)) {
                session.answer(slow ? .unsure : .know, hesitated: slow)
            }
        } else {
            ConfusionStore.record(word, opt, in: context)
        }
    }

    /// 正解＋混同ペア＋つづりが似た単語＋同じフォルダ＋その他から4つ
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
        case selfCheck   // A→あ で自動判定できないとき
    }

    @Environment(\.modelContext) private var context
    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var text = ""
    @State private var insert: TextInsert?
    @State private var outcome: Outcome?
    @State private var start = Date()
    @State private var hintLevel = 0
    @FocusState private var focused: Bool

    private var isListening: Bool { session.mode == .listening }
    private var isJaToEn: Bool { session.direction == .jaToEn || isListening }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 10) {
                    if isListening {
                        HStack(spacing: 24) {
                            Button {
                                Speaker.shared.speak(word.spokenEnglish)
                            } label: {
                                Image(systemName: "speaker.wave.3.fill")
                                    .font(.system(size: 34, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 88, height: 88)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .glassCircle(tint: session.mode.tint)
                            .accessibilityLabel("もう一度聞く")
                            Button {
                                Speaker.shared.speakSlow(word.spokenEnglish)
                            } label: {
                                Image(systemName: "tortoise.fill")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(session.mode.tint)
                                    .frame(width: 58, height: 58)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .glassCircle()
                            .accessibilityLabel("ゆっくり聞く")
                        }
                        Text("聞こえた英語を書こう")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        PromptView(word: word, direction: session.direction)
                    }
                    if isJaToEn && Tokens.contains(word.english) {
                        Text("色の付いた語は書かなくてOK")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if isJaToEn && hintLevel > 0 && outcome == nil {
                        Text(hintText)
                            .font(.title3.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                .surface(28)
                .padding(.horizontal)
                .padding(.top, 16)

                CursorTextField(placeholder: isJaToEn ? (word.isEnglish ? "英語を入力" : "\(Subject.labels(word.subject).front)を入力") : "意味を入力",
                                text: $text, insert: $insert, spaced: isJaToEn && word.isEnglish)
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(isJaToEn && word.isEnglish ? .asciiCapable : .default)
                    .submitLabel(.done)
                    .padding(.vertical, 16)
                    .padding(.horizontal)
                    .surface(18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(focused ? session.mode.tint : .clear, lineWidth: 2)
                    )
                    .focused($focused)
                    .disabled(outcome != nil)
                    .onSubmit { submit() }
                    .padding(.horizontal)

                if outcome == nil {
                    // タップで、カーソルの位置に do・one's などを入れる
                    AnswerTokenBar(tokens: AnswerTokenBar.tokens(for: isJaToEn ? word.english : word.meaning, subject: word.subject)) { t in
                        insert = TextInsert(text: t)
                    }
                    .padding(.horizontal)
                }

                if let outcome {
                    feedback(outcome)
                        .padding(.horizontal)
                        .transition(.opacity)
                } else {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation { outcome = .wrong(confusedWith: nil) }
                            session.showMark(false, visible: false)
                        } label: {
                            Text("わからない").frame(maxWidth: .infinity)
                        }
                        .quizSecondary()
                        if isJaToEn {
                            Button {
                                hintLevel = min(hintLevel + 1, 2)
                            } label: {
                                Image(systemName: "lightbulb.fill")
                                    .frame(width: 28)
                            }
                            .quizSecondary()
                            .disabled(hintLevel >= 2)
                            .accessibilityLabel("ヒント")
                        }
                        Button { submit() } label: {
                            Text("答える").fontWeight(.semibold).frame(maxWidth: .infinity)
                        }
                        .quizPrimary()
                        .tint(session.mode.tint)
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear {
            start = Date()
            if isListening {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Speaker.shared.speak(word.spokenEnglish) }
            } else if autoSpeak && !isJaToEn {
                Speaker.shared.speak(word.spokenEnglish)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
    }

    /// ヒント1：文字数、ヒント2：最初の文字
    private var hintText: String {
        let chars = Array(word.answerEnglish)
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
                let t = TextUtils.normalizeEnglish(typed)
                if TextUtils.acceptableSpellings(for: word).contains(t) {
                    let slow = hesitationOn && elapsed > Hesitation.limit(mode: session.mode, answer: word.answerEnglish)
                    outcome = .correct(slow: slow || hintLevel > 0)
                } else if TextUtils.isNearMiss(typed: typed, answer: word.answerEnglish) {
                    outcome = .nearMiss
                } else {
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

        switch outcome {
        case .correct?: session.showMark(true)
        case .nearMiss?, .wrong?: session.showMark(false)
        default: break
        }
        if case .correct(let slow)? = outcome {
            if isJaToEn && autoSpeak { Speaker.shared.speak(word.spokenEnglish) }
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
                MarkedSpelling(typed: text, answer: word.answerEnglish)
                Text("あなたの答え：\(text)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .strikethrough()
                AnswerDetail(word: word)
                FlagToggle(word: word)
                NextButton { session.answer(.unsure, nearMiss: true, requeue: true) }

            case .wrong(let other):
                Label("不正解", systemImage: "xmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.red)
                if let other {
                    Text("「\(other.answerEnglish)」（\(Tokens.strip(other.meaning))）と混同しています")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }
                if !text.isEmpty && isJaToEn {
                    MarkedSpelling(typed: text, answer: word.answerEnglish)
                }
                AnswerDetail(word: word)
                FlagToggle(word: word)
                NextButton { session.answer(.forgot) }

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
                    NextButton(title: "まちがい", tint: .red) {
                        session.showMark(false)
                        session.answer(.forgot)
                    }
                    NextButton(title: "合ってた", tint: .green) {
                        session.showMark(true)
                        session.answer(.know)
                    }
                }
            }
        }
    }
}

// MARK: - 並び替え

struct ArrangeQuestion: View {
    let word: Word
    let session: StudySession

    private struct Tile: Identifiable, Equatable {
        let id: Int
        let text: String
        var isToken = false
    }

    @AppStorage(Pref.hesitation) private var hesitationOn = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @State private var tiles: [Tile] = []
    @State private var placed: [Int] = []
    @State private var separator = ""
    @State private var result: Bool?
    @State private var start = Date()

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    PromptView(word: word, direction: .jaToEn)
                    if Tokens.contains(word.english) {
                        Text("並び替えでは、色の付いた語も並べます")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                .surface(28)
                .padding(.horizontal)
                .padding(.top, 16)

                // 並べた答え
                FlowLayout(spacing: separator.isEmpty ? 4 : 8) {
                    ForEach(placed, id: \.self) { id in
                        if let t = tiles.first(where: { $0.id == id }) {
                            tileView(t.text, filled: true, isToken: t.isToken)
                                .onTapGesture { remove(id) }
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(answerBorder, style: StrokeStyle(lineWidth: 2, dash: result == nil ? [6, 4] : []))
                )
                .overlay {
                    if placed.isEmpty {
                        Text("下の文字をタップして並べよう")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal)

                if let result {
                    if result {
                        Label("正解！", systemImage: "checkmark.circle.fill")
                            .font(.title3.bold())
                            .foregroundStyle(.green)
                    } else {
                        VStack(spacing: 14) {
                            Label("不正解", systemImage: "xmark.circle.fill")
                                .font(.title3.bold())
                                .foregroundStyle(.red)
                            AnswerDetail(word: word)
                            FlagToggle(word: word)
                            HStack(spacing: 10) {
                                Button {
                                    withAnimation { placed = []; self.result = nil }
                                } label: {
                                    Text("もう一度並べる").frame(maxWidth: .infinity)
                                }
                                .quizSecondary()
                                NextButton { session.answer(.forgot) }
                            }
                        }
                        .padding(.horizontal)
                    }
                } else {
                    // 並べる前の文字
                    FlowLayout(spacing: 8) {
                        ForEach(tiles) { t in
                            let used = placed.contains(t.id)
                            tileView(t.text, filled: false, isToken: t.isToken)
                                .opacity(used ? 0.15 : 1)
                                .onTapGesture { if !used { place(t.id) } }
                        }
                    }
                    .padding(.horizontal)

                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.snappy) { placed = [] }
                        } label: {
                            Label("リセット", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                        }
                        .quizSecondary()
                        .disabled(placed.isEmpty)
                        Button {
                            withAnimation { result = false }
                        } label: {
                            Text("わからない").frame(maxWidth: .infinity)
                        }
                        .quizSecondary()
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 30)
        }
        .sensoryFeedback(.selection, trigger: placed.count)
        .onAppear(perform: setup)
    }

    private var answerBorder: Color {
        switch result {
        case .some(true): return .green
        case .some(false): return .red
        case .none: return session.mode.tint.opacity(0.5)
        }
    }

    private func tileView(_ text: String, filled: Bool, isToken: Bool = false) -> some View {
        Text(text)
            .font(.system(.title3, design: .rounded).weight(.bold))
            .italic(isToken && text.allSatisfy(\.isASCII))
            .frame(minWidth: 26)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .foregroundStyle(filled ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(filled ? AnyShapeStyle(session.mode.tint.gradient) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
            )
            .overlay {
                if isToken {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(filled ? Color.white.opacity(0.7) : Color.appAccent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
            .shadow(color: .black.opacity(filled ? 0 : 0.1), radius: 3, y: 2)
            .contentShape(Rectangle())
    }

    /// 並べる答え（並び替えでは〔 〕の語も含める）
    private var fullAnswer: String { Tokens.inline(word.english, asciiOnly: false) }

    private func setup() {
        guard tiles.isEmpty else { return }
        start = Date()
        var pieces: [(text: String, isToken: Bool)] = []
        let english = word.english.trimmingCharacters(in: .whitespacesAndNewlines)
        if Tokens.contains(english) {
            // 〔 〕の語は1枚のタイルにする
            separator = word.isEnglish ? " " : ""
            for seg in Tokens.segments(english) {
                if seg.isToken {
                    pieces.append((seg.text, true))
                } else if word.isEnglish {
                    for p in seg.text.split(separator: " ") { pieces.append((String(p), false)) }
                } else {
                    for c in seg.text where !c.isWhitespace { pieces.append((String(c), false)) }
                }
            }
        } else {
            let (tokens, sep) = TextUtils.arrangeTokens(english)
            separator = sep
            pieces = tokens.map { ($0, false) }
        }
        var order = Array(pieces.indices)
        if order.count > 1 {
            for _ in 0..<10 {
                order.shuffle()
                if order != Array(pieces.indices) { break }
            }
        }
        tiles = order.map { Tile(id: $0, text: pieces[$0].text, isToken: pieces[$0].isToken) }
    }

    private func place(_ id: Int) {
        guard result == nil else { return }
        withAnimation(.snappy(duration: 0.2)) { placed.append(id) }
        if placed.count == tiles.count { check() }
    }

    private func remove(_ id: Int) {
        guard result == nil else { return }
        withAnimation(.snappy(duration: 0.2)) { placed.removeAll { $0 == id } }
    }

    private func check() {
        let built = placed.compactMap { id in tiles.first { $0.id == id }?.text }.joined(separator: separator)
        let compact: (String) -> String = { TextUtils.normalizeEnglish($0).replacingOccurrences(of: " ", with: "") }
        let ok = word.isEnglish
            ? TextUtils.normalizeEnglish(built) == TextUtils.normalizeEnglish(fullAnswer)
            : compact(built) == compact(fullAnswer)
        let elapsed = Date().timeIntervalSince(start)
        withAnimation(.easeOut(duration: 0.2)) { result = ok }
        session.showMark(ok)
        if ok {
            let slow = hesitationOn && elapsed > Hesitation.limit(mode: .arrange, answer: word.answerEnglish)
            if slow { session.showToast("正解！でも迷ったので「あやしい」に") }
            if autoSpeak { Speaker.shared.speak(word.spokenEnglish) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (slow ? 1.1 : 0.8)) {
                session.answer(slow ? .unsure : .know, hesitated: slow)
            }
        }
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
