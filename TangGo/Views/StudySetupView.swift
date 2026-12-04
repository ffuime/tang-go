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
    /// true なら設定シートを出さず、前回の設定ですぐ始める
    var quickStart = false
}

/// フォルダから出題範囲の候補を作る
enum StudySources {
    static func make(for deck: Deck, newPerDay: Int, extra: StudySource? = nil) -> [StudySource] {
        let sorted = deck.words.sorted { $0.createdAt < $1.createdAt }
        let all = sorted.filter { !$0.suspended }
        let suspended = sorted.filter(\.suspended)
        let plan = DailyPlan.make(for: deck, defaultNewPerDay: newPerDay)
        var list: [StudySource] = [StudySource(name: "すべて", words: all)]
        if plan.count > 0 { list.append(StudySource(name: "今日の分", words: plan.words)) }
        let notMastered = all.filter { !$0.isMastered }
        if !notMastered.isEmpty && notMastered.count != all.count {
            list.append(StudySource(name: "まだ覚えていない", words: notMastered))
        }
        let flagged = all.filter(\.flagged)
        if !flagged.isEmpty { list.append(StudySource(name: "苦手マーク", words: flagged)) }
        let missed = all.filter { $0.wrongCount > 0 || $0.nearMissCount > 0 || $0.hesitantCount > 0 }
        if !missed.isEmpty { list.append(StudySource(name: "間違えた・迷った", words: missed)) }
        let stale = all.filter(StaleWords.isStale).sorted { ($0.lastReviewed ?? .distantPast) < ($1.lastReviewed ?? .distantPast) }
        if !stale.isEmpty { list.append(StudySource(name: "しばらく見ていない", words: stale)) }
        let sentences = all.filter(\.isSentence)
        if !sentences.isEmpty && sentences.count != all.count {
            list.append(StudySource(name: "文だけ", words: sentences))
            list.append(StudySource(name: "単語だけ", words: all.filter { !$0.isSentence }))
        }
        if !suspended.isEmpty { list.append(StudySource(name: "覚えたにした単語", words: suspended)) }
        if let extra { list.append(extra) }
        return list
    }
}

/// 設定から学習を組み立てる
enum StudyLauncher {
    static func count(from text: String, total: Int) -> Int {
        guard total > 0 else { return 0 }
        guard let n = Int(text), n > 0 else { return total }
        return min(n, total)
    }

    /// その形式で出題できる単語だけ（穴埋めは例文があるものだけ）
    static func usable(_ words: [Word], for mode: StudyMode) -> [Word] {
        mode == .cloze ? words.filter { Cloze.make(for: $0) != nil } : words
    }

    static func makeSession(words: [Word], mode: StudyMode, direction: Direction, order: QuestionOrder, countText: String, pool: [Word]) -> StudySession {
        let usableWords = usable(words, for: mode)
        let picked = Array(order.apply(usableWords).prefix(count(from: countText, total: usableWords.count)))
        return StudySession(words: picked, mode: mode, direction: direction, pool: pool)
    }

    /// 前回の設定で始める
    static func lastSettingsSession(sources: [StudySource], pool: [Word]) -> StudySession? {
        let d = UserDefaults.standard
        var mode = StudyMode(rawValue: d.integer(forKey: Pref.lastMode)) ?? .card
        if mode == .choice && pool.count < 2 { mode = .card }
        let subj = sources.first(where: { !$0.words.isEmpty })?.words.first?.deck?.subject
        if mode == .listening && !Subject.isEnglish(subj) { mode = .card }
        if mode == .cloze && !sources.contains(where: { !usable($0.words, for: .cloze).isEmpty }) { mode = .card }
        let direction = Direction(rawValue: d.integer(forKey: Pref.lastDirection)) ?? .enToJa
        let order = QuestionOrder(rawValue: d.integer(forKey: Pref.lastOrder)) ?? .shuffle
        let countText = d.string(forKey: Pref.lastCount) ?? ""
        let name = d.string(forKey: Pref.lastSource)
        guard let source = sources.first(where: { $0.name == name && !usable($0.words, for: mode).isEmpty })
                ?? sources.first(where: { !usable($0.words, for: mode).isEmpty }) else {
            return nil
        }
        let session = makeSession(words: source.words, mode: mode, direction: direction, order: order, countText: countText, pool: pool)
        session.showToast("前回の設定：\(mode.title)・\(source.name)・\(session.total)問")
        if session.total == 0 { return nil }
        return session
    }
}

final class SessionBox: Identifiable {
    let id = UUID()
    let session: StudySession
    init(_ session: StudySession) { self.session = session }
}

/// 設定シート → 学習画面（全画面）の流れ
private struct StudyFlowModifier: ViewModifier {
    @Binding var request: StudySetupRequest?
    @Environment(\.modelContext) private var context
    @State private var pending: SessionBox?
    @State private var active: SessionBox?

    private var sheetRequest: Binding<StudySetupRequest?> {
        Binding(
            get: { request?.quickStart == true ? nil : request },
            set: { request = $0 }
        )
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: request?.id) { _, _ in
                guard let req = request, req.quickStart else { return }
                request = nil
                let pool = (try? context.fetch(FetchDescriptor<Word>())) ?? []
                if let session = StudyLauncher.lastSettingsSession(sources: req.sources, pool: pool) {
                    active = SessionBox(session)
                }
            }
            .sheet(item: sheetRequest, onDismiss: {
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
    @AppStorage(Pref.lastCount) private var countText = ""
    @AppStorage(Pref.lastSource) private var lastSource = ""
    @State private var pagedMode: Int?
    @State private var sourceIndex = 0
    @FocusState private var countFocused: Bool

    private var mode: StudyMode { StudyMode(rawValue: modeRaw) ?? .card }
    private var subject: String { request.sources.first(where: { !$0.words.isEmpty })?.words.first?.deck?.subject ?? "英語" }
    /// 英語以外では聞き取りを出さない
    private var modes: [StudyMode] {
        Subject.isEnglish(subject) ? StudyMode.allCases : StudyMode.allCases.filter { $0 != .listening }
    }
    private var direction: Direction { Direction(rawValue: directionRaw) ?? .enToJa }
    private var order: QuestionOrder { QuestionOrder(rawValue: orderRaw) ?? .shuffle }

    private var sourceWords: [Word] {
        guard request.sources.indices.contains(sourceIndex) else { return [] }
        return StudyLauncher.usable(request.sources[sourceIndex].words, for: mode)
    }

    private var canStart: Bool {
        !sourceWords.isEmpty && !(mode == .choice && allWords.count < 2) && !(mode == .match && sourceWords.count < 2)
    }

    private var questionCount: Int {
        StudyLauncher.count(from: countText, total: sourceWords.count)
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
                    Button { countText = "" } label: { Text("全部") }
                    ForEach([10, 20, 30, 50], id: \.self) { n in
                        Button("\(n)") { countText = "\(n)" }
                    }
                    Spacer()
                    Button { countFocused = false } label: { Image(systemName: "chevron.down") }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: start) {
                    HStack {
                        Image(systemName: "play.fill")
                        Text(sourceWords.isEmpty ? (mode == .cloze ? "例文がある単語がありません" : "単語がありません") : "\(questionCount)問ではじめる")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .primaryButton()
                .tint(mode.tint)
                .disabled(!canStart)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            .onAppear {
                if let m = request.preferredMode { modeRaw = m.rawValue }
                if !modes.contains(mode) { modeRaw = StudyMode.card.rawValue }
                pagedMode = modeRaw
                if let i = request.sources.firstIndex(where: { $0.name == lastSource }) {
                    sourceIndex = i
                }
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
                    ForEach(modes) { m in
                        ModeCard(mode: m, selected: m == mode, startable: !sourceWords.isEmpty)
                            .containerRelativeFrame(.horizontal)
                            .id(m.rawValue)
                            .onTapGesture {
                                // カードをタップするとその形式ですぐ始める
                                modeRaw = m.rawValue
                                pagedMode = m.rawValue
                                if canStart { start() }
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
            .safeAreaPadding(.horizontal, 56)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $pagedMode, anchor: .center)
            .frame(height: 200)

            PageControl(
                count: modes.count,
                current: Binding(
                    get: { modes.firstIndex(of: mode) ?? 0 },
                    set: { i in
                        guard modes.indices.contains(i) else { return }
                        withAnimation(.snappy) { pagedMode = modes[i].rawValue }
                    }
                ),
                tint: mode.tint
            )
            .frame(height: 28)
            .fixedSize()
        }
        .padding(.top, 10)
    }

    // MARK: 設定リスト

    private var settings: some View {
        VStack(spacing: 0) {
            if request.sources.count > 1 {
                row(icon: "tray.full.fill", title: "範囲") {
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

            row(icon: "number.circle.fill", title: "出題数") {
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

            row(icon: "arrow.left.arrow.right.circle.fill", title: "テスト対象") {
                if let note = mode.fixedDirectionNote {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                } else {
                    Picker("テスト対象", selection: $directionRaw) {
                        ForEach(Direction.allCases) { d in
                            Text(Subject.directionTitle(d, subject: subject)).tag(d.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }
            }
            Divider().padding(.leading, 52)

            row(icon: "arrow.up.arrow.down.circle.fill", title: "出題順") {
                Picker("出題順", selection: $orderRaw) {
                    ForEach(QuestionOrder.allCases) { o in
                        Image(systemName: o.icon)
                            .accessibilityLabel(o.title)
                            .tag(o.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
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
        .frame(height: 56)
    }

    private func start() {
        if request.sources.indices.contains(sourceIndex) {
            lastSource = request.sources[sourceIndex].name
        }
        let session = StudyLauncher.makeSession(words: sourceWords, mode: mode, direction: direction, order: order, countText: countText, pool: allWords)
        onStart(SessionBox(session))
    }
}

private struct ModeCard: View {
    let mode: StudyMode
    let selected: Bool
    var startable = true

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
            HStack(alignment: .bottom) {
                Text(mode.summary)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if startable {
                    Image(systemName: "play.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(mode.tint)
                        .frame(width: 34, height: 34)
                        .background(.white, in: Circle())
                        .opacity(selected ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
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
