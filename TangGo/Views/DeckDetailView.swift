import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// 赤シートで隠すもの
enum RedSheet: Int, CaseIterable, Identifiable {
    case off, meaning, english
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .off: return "赤シートなし"
        case .meaning: return "意味を隠す"
        case .english: return "英語を隠す"
        }
    }
}

struct DeckDetailView: View {
    @Bindable var deck: Deck
    @Environment(\.modelContext) private var context
    @AppStorage(Pref.newPerDay) private var newPerDay = 10

    enum SortKey: String, CaseIterable, Identifiable {
        case added = "登録順"
        case alphabet = "ABC順"
        case weak = "苦手順"
        case due = "復習が近い順"
        case stale = "見ていない順"
        var id: String { rawValue }
    }

    enum Filter: String, CaseIterable, Identifiable {
        case all = "すべて"
        case notMastered = "まだ覚えていない"
        case flagged = "苦手マーク"
        case missed = "間違えたことがある"
        case stale = "しばらく見ていない"
        case unseen = "未学習"
        case suspended = "覚えたにした"
        case sentences = "文だけ"
        case wordsOnly = "単語だけ"
        var id: String { rawValue }
    }

    @State private var search = ""
    @State private var sortKey: SortKey = .added
    @State private var filter: Filter = .all
    @State private var posFilter = ""
    @State private var editingWord: Word?
    @State private var showAdd = false
    @State private var bulkMode: BulkStart?
    @State private var showEditDeck = false
    @State private var showPassage = false
    @State private var studyRequest: StudySetupRequest?
    @State private var redSheet: RedSheet = .off
    @State private var revealed: Set<UUID> = []
    @State private var editMode: EditMode = .inactive
    @State private var selection: Set<PersistentIdentifier> = []
    @State private var transfer: TransferRequest?
    @State private var confirmDeleteSelected = false
    @State private var showImporter = false
    @State private var importMessage: String?

    struct BulkStart: Identifiable {
        let id = UUID()
        var source: BulkAddView.StartSource = .none
    }

    struct TransferRequest: Identifiable {
        let id = UUID()
        let words: [Word]
        let copy: Bool
    }

    private var color: Color { Palette.color(deck.colorIndex) }
    private var plan: DailyPlan { DailyPlan.make(for: deck, defaultNewPerDay: newPerDay) }
    private var isEditing: Bool { editMode.isEditing }
    private var canReorder: Bool { sortKey == .added && filter == .all && posFilter.isEmpty && search.isEmpty }
    private var isFiltered: Bool { filter != .all || !posFilter.isEmpty || !search.isEmpty }

    /// 登録順（学習の「上から下」もこの順）
    private var orderedWords: [Word] {
        deck.words.sorted { $0.createdAt < $1.createdAt }
    }

    private var shownWords: [Word] {
        var list = orderedWords
        switch filter {
        case .all: break
        case .notMastered: list = list.filter { !$0.isMastered }
        case .flagged: list = list.filter(\.flagged)
        case .missed: list = list.filter { $0.wrongCount > 0 || $0.nearMissCount > 0 }
        case .stale: list = list.filter(StaleWords.isStale)
        case .unseen: list = list.filter { !$0.studied }
        case .suspended: list = list.filter(\.suspended)
        case .sentences: list = list.filter(\.isSentence)
        case .wordsOnly: list = list.filter { !$0.isSentence }
        }
        if !posFilter.isEmpty {
            list = list.filter { $0.partOfSpeech == posFilter }
        }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            list = list.filter { $0.english.lowercased().contains(q) || $0.meaning.lowercased().contains(q) }
        }
        switch sortKey {
        case .added: break
        case .alphabet: list.sort { $0.answerEnglish.lowercased() < $1.answerEnglish.lowercased() }
        case .weak: list.sort { weakness($0) > weakness($1) }
        case .due: list.sort { ($0.studied ? $0.nextDue : .distantFuture) < ($1.studied ? $1.nextDue : .distantFuture) }
        case .stale: list.sort { ($0.lastReviewed ?? .distantFuture) < ($1.lastReviewed ?? .distantFuture) }
        }
        return list
    }

    private var selectedWords: [Word] {
        orderedWords.filter { selection.contains($0.persistentModelID) }
    }

    private func weakness(_ w: Word) -> Double {
        var s = Double(w.wrongCount) * 2 + Double(w.hesitantCount) + Double(w.nearMissCount)
        if w.flagged { s += 5 }
        s -= Double(w.level)
        return s
    }

    var body: some View {
        List(selection: $selection) {
            if !isEditing {
                Section {
                    summary
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    if !deck.rangeNote.isEmpty {
                        RangeNoteCard(note: deck.rangeNote)
                            .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }
            }

            if deck.words.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "text.badge.plus")
                            .font(.system(size: 40))
                            .foregroundStyle(color.gradient)
                        Text("単語がありません").font(.headline)
                        Text("右下の ＋ で1語ずつ、長押しでまとめて登録できます。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        HStack {
                            Button {
                                bulkMode = BulkStart()
                            } label: {
                                Label("まとめ登録", systemImage: "list.bullet.clipboard.fill")
                            }
                            Button {
                                bulkMode = BulkStart(source: .camera)
                            } label: {
                                Label("カメラ", systemImage: "camera.fill")
                            }
                            if Subject.isEnglish(deck.subject) {
                                Button {
                                    showPassage = true
                                } label: {
                                    Label("本文", systemImage: "doc.text.magnifyingglass")
                                }
                            }
                        }
                        .secondaryButton()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    if shownWords.isEmpty {
                        Text("該当する単語はありません")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(shownWords) { w in
                        WordRow(word: w, redSheet: redSheet, revealed: revealed.contains(w.uid), accent: color)
                            .modifier(TapIf(enabled: !isEditing) { rowTapped(w) })
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    ConfusionStore.delete(w, in: context)
                                } label: { Label("削除", systemImage: "trash.fill") }
                                Button {
                                    transfer = TransferRequest(words: [w], copy: false)
                                } label: { Label("移動", systemImage: "folder.fill") }
                                .tint(.indigo)
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    w.flagged.toggle()
                                } label: {
                                    Label(w.flagged ? "苦手解除" : "苦手", systemImage: w.flagged ? "flag.slash.fill" : "flag.fill")
                                }
                                .tint(.orange)
                                Button {
                                    withAnimation { w.suspended.toggle() }
                                } label: {
                                    Label(w.suspended ? "出題に戻す" : "覚えた", systemImage: w.suspended ? "arrow.uturn.backward.circle.fill" : "checkmark.seal.fill")
                                }
                                .tint(.teal)
                                if redSheet != .off {
                                    Button {
                                        editingWord = w
                                    } label: { Label("編集", systemImage: "pencil.circle.fill") }
                                    .tint(.gray)
                                }
                            }
                    }
                    .onMove(perform: canReorder ? move : nil)
                } header: {
                    header
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $editMode)
        .contentMargins(.bottom, isEditing ? 20 : 100, for: .scrollContent)
        .navigationTitle(isEditing ? "\(selection.count)語を選択" : deck.name)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "英語・意味で検索")
        .toolbar { toolbarContent }
        .overlay(alignment: .bottomLeading) {
            if !deck.words.isEmpty && !isEditing {
                FloatingActionButton(
                    systemImage: "play.fill",
                    tint: .green,
                    label: "学習をはじめる（長押しで前回の設定）",
                    onLongPress: {
                        studyRequest = StudySetupRequest(title: deck.name, sources: studySources, quickStart: true)
                    }
                ) {
                    studyRequest = StudySetupRequest(title: deck.name, sources: studySources)
                }
                .padding(.leading, 20)
                .padding(.bottom, 12)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !isEditing {
                FloatingActionButton(
                    systemImage: "plus",
                    tint: color,
                    label: "単語を追加（長押しでまとめ登録）",
                    onLongPress: { bulkMode = BulkStart() }
                ) {
                    showAdd = true
                }
                .padding(.trailing, 20)
                .padding(.bottom, 12)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: isEditing)
        .sheet(isPresented: $showAdd) { WordEditView(word: nil, deck: deck) }
        .sheet(item: $editingWord) { w in WordEditView(word: w, deck: deck) }
        .sheet(item: $bulkMode) { m in BulkAddView(deck: deck, startSource: m.source) }
        .sheet(isPresented: $showEditDeck) { DeckEditView(deck: deck) { _ in } }
        .sheet(isPresented: $showPassage) { PassageView(deck: deck) }
        .sheet(item: $transfer) { t in
            FolderPickerView(title: t.copy ? "コピー先" : "移動先", exclude: deck) { target in
                perform(t, to: target)
            }
        }
        .confirmationDialog("\(selection.count)語を削除しますか？", isPresented: $confirmDeleteSelected, titleVisibility: .visible) {
            Button("削除", role: .destructive) {
                for w in selectedWords { ConfusionStore.delete(w, in: context) }
                selection = []
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            importCSV(result)
        }
        .alert(importMessage ?? "", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("OK") { importMessage = nil }
        }
        .onChange(of: redSheet) { _, _ in revealed = [] }
        .studyFlow(request: $studyRequest)
    }

    // MARK: ツールバー

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isEditing {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    if selection.count == shownWords.count {
                        selection = []
                    } else {
                        selection = Set(shownWords.map(\.persistentModelID))
                    }
                } label: {
                    Image(systemName: selection.count == shownWords.count && !shownWords.isEmpty ? "checklist.unchecked" : "checklist.checked")
                }
                .accessibilityLabel("すべて選択")
            }
            ToolbarItem(placement: .confirmationAction) {
                ConfirmToolbarButton(label: "完了") {
                    editMode = .inactive
                    selection = []
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    transfer = TransferRequest(words: selectedWords, copy: false)
                } label: { Image(systemName: "folder.fill") }
                    .accessibilityLabel("移動")
                Button {
                    transfer = TransferRequest(words: selectedWords, copy: true)
                } label: { Image(systemName: "doc.on.doc.fill") }
                    .accessibilityLabel("コピー")
                Button {
                    let all = selectedWords.allSatisfy(\.flagged)
                    for w in selectedWords { w.flagged = !all }
                } label: { Image(systemName: "flag.fill") }
                    .accessibilityLabel("苦手マーク")
                Button {
                    let all = selectedWords.allSatisfy(\.suspended)
                    for w in selectedWords { w.suspended = !all }
                } label: { Image(systemName: "checkmark.seal.fill") }
                    .accessibilityLabel("覚えた（出題しない）")
                Spacer()
                Button(role: .destructive) {
                    confirmDeleteSelected = true
                } label: { Image(systemName: "trash.fill") }
                    .tint(.red)
                    .accessibilityLabel("削除")
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("絞り込み", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("品詞", selection: $posFilter) {
                        Text("\(Subject.tagTitle(deck.subject))：すべて").tag("")
                        ForEach(Subject.tags(deck.subject), id: \.self) { Text("\(Subject.tagTitle(deck.subject))：\($0)").tag($0) }
                    }
                    Picker("並べ替え", selection: $sortKey) {
                        ForEach(SortKey.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: filter == .all && posFilter.isEmpty && sortKey == .added ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("絞り込み・並べ替え")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section {
                        Button { bulkMode = BulkStart() } label: { Label("まとめ登録", systemImage: "list.bullet.clipboard") }
                        Button { bulkMode = BulkStart(source: .camera) } label: { Label("カメラで登録", systemImage: "camera") }
                        Button { bulkMode = BulkStart(source: .photos) } label: { Label("写真から登録", systemImage: "photo") }
                        if Subject.isEnglish(deck.subject) {
                            Button { showPassage = true } label: { Label("本文から拾う", systemImage: "doc.text.magnifyingglass") }
                        }
                    }
                    Section {
                        Button {
                            editMode = .active
                        } label: { Label("選択して移動・コピー", systemImage: "checkmark.circle") }
                        .disabled(deck.words.isEmpty)
                    }
                    Section {
                        ShareLink(item: CSVFile(name: deck.name, text: CSV.export(orderedWords)), preview: SharePreview("\(deck.name).csv")) {
                            Label("CSVで書き出す", systemImage: "square.and.arrow.up")
                        }
                        .disabled(deck.words.isEmpty)
                        Button { showImporter = true } label: { Label("CSVを読み込む", systemImage: "square.and.arrow.down") }
                    }
                    Section {
                        Button { showEditDeck = true } label: { Label("フォルダの設定", systemImage: "slider.horizontal.3") }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("その他")
            }
        }
    }

    // MARK: 一覧の見出し

    private var header: some View {
        HStack(spacing: 6) {
            Text("\(shownWords.count)語")
            if filter != .all {
                Text("・\(filter.rawValue)")
            }
            if !posFilter.isEmpty {
                Text("・\(posFilter)")
            }
            Spacer()
            if !isEditing {
                Menu {
                    Picker("赤シート", selection: $redSheet.animation()) {
                        ForEach(RedSheet.allCases) { r in
                            Text(r.title).tag(r)
                        }
                    }
                } label: {
                    Label(redSheet == .off ? "赤シート" : redSheet.title, systemImage: redSheet == .off ? "rectangle.fill" : "rectangle.inset.filled")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.red)
                }
                .textCase(nil)
            }
        }
    }

    private func rowTapped(_ w: Word) {
        if redSheet != .off {
            withAnimation(.easeOut(duration: 0.2)) {
                if revealed.contains(w.uid) { revealed.remove(w.uid) } else { revealed.insert(w.uid) }
            }
        } else {
            editingWord = w
        }
    }

    // MARK: 並べ替え・移動・コピー

    private func move(from source: IndexSet, to destination: Int) {
        var list = orderedWords
        list.move(fromOffsets: source, toOffset: destination)
        let base = list.map(\.createdAt).min() ?? Date()
        for (i, w) in list.enumerated() {
            w.createdAt = base.addingTimeInterval(Double(i) * 0.001)
        }
    }

    private func perform(_ t: TransferRequest, to target: Deck) {
        let base = Date()
        for (i, w) in t.words.enumerated() {
            if t.copy {
                let c = Word(english: w.english, meaning: w.meaning, partOfSpeech: w.partOfSpeech, example: w.example, memo: w.memo)
                c.flagged = w.flagged
                c.createdAt = base.addingTimeInterval(Double(i) * 0.001)
                context.insert(c)
                c.deck = target
            } else {
                w.createdAt = base.addingTimeInterval(Double(i) * 0.001)
                w.deck = target
            }
        }
        selection = []
        editMode = .inactive
    }

    // MARK: CSV

    private func importCSV(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            importMessage = "ファイルを開けませんでした"
            return
        }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .shiftJIS) ?? ""
        let rows = CSV.words(from: text)
        var existing = Set(deck.words.map { TextUtils.normalizeEnglish($0.english) })
        let base = Date()
        var added = 0
        for row in rows {
            let key = TextUtils.normalizeEnglish(row.english)
            guard !key.isEmpty, !row.meaning.isEmpty, !existing.contains(key) else { continue }
            existing.insert(key)
            let pair = Subject.isEnglish(deck.subject) ? Tokens.autoWrap(english: row.english, meaning: row.meaning) : (english: row.english, meaning: row.meaning)
            let w = Word(english: pair.english, meaning: pair.meaning, partOfSpeech: row.partOfSpeech, example: row.example, memo: row.memo)
            w.flagged = row.flagged
            w.createdAt = base.addingTimeInterval(Double(added) * 0.001)
            context.insert(w)
            w.deck = deck
            added += 1
        }
        importMessage = added > 0 ? "\(added)語を読み込みました" : "追加できる単語がありませんでした"
    }

    // MARK: 上のまとめ

    private var summary: some View {
        let total = deck.words.count
        let mastered = deck.words.filter(\.isMastered).count
        let stale = deck.words.filter(StaleWords.isStale).count
        let p = plan
        return HStack(spacing: 16) {
            ZStack {
                ProgressRing(value: total == 0 ? 0 : Double(mastered) / Double(total), color: .green, lineWidth: 8)
                VStack(spacing: 0) {
                    Text("\(mastered)")
                        .font(.title3.bold().monospacedDigit())
                    Text("/\(total)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 70, height: 70)

            VStack(alignment: .leading, spacing: 6) {
                if let d = SRS.daysUntil(deck.testDate), let date = deck.testDate {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(d > 0 ? "テストまで\(d)日" : d == 0 ? "今日がテスト" : "テスト終了")
                            .font(.headline)
                            .foregroundStyle(d >= 0 && d <= 3 ? Color.orange : Color.primary)
                        Text(date.shortJP).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Button {
                        showEditDeck = true
                    } label: {
                        Label("テスト日を設定", systemImage: "calendar.badge.plus")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(color)
                }
                Text(p.count > 0 ? "今日の分 \(p.count)語（復習\(p.due.count)・新しく\(p.new.count)）" : "今日の分は完了")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if stale > 0 {
                    Button {
                        withAnimation { filter = .stale; sortKey = .stale }
                    } label: {
                        Label("しばらく見ていない単語 \(stale)", systemImage: "clock.arrow.circlepath")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.orange)
                } else if deck.testDate != nil && total > 0 {
                    Text("1日の新しい単語 \(p.newQuota)語・前日は総復習")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .surface()
    }

    private var studySources: [StudySource] {
        let extra = isFiltered ? StudySource(name: "いま表示中の単語", words: shownWords) : nil
        return StudySources.make(for: deck, newPerDay: newPerDay, extra: extra)
    }
}

/// 編集中でないときだけタップを受ける
struct TapIf: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .contentShape(Rectangle())
                .onTapGesture(perform: action)
        } else {
            content
        }
    }
}

/// しばらく見ていない単語
enum StaleWords {
    static let days = 7

    static func isStale(_ w: Word) -> Bool {
        guard w.studied, let last = w.lastReviewed else { return false }
        guard let limit = Calendar.current.date(byAdding: .day, value: -days, to: Date()) else { return false }
        return last < limit
    }
}

// MARK: - 単語の行

struct WordRow: View {
    let word: Word
    var redSheet: RedSheet = .off
    var revealed = false
    var accent: Color = .appAccent

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                TokenText(word.english, tint: accent)
                    .font(.system(.headline, design: .rounded))
                    .modifier(RedSheetCover(active: redSheet == .english && !revealed))
                HStack(spacing: 6) {
                    if word.isSentence {
                        Text("文")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                    }
                    if !word.partOfSpeech.isEmpty {
                        Text(word.partOfSpeech)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                    }
                    TokenText(word.meaning, tint: accent)
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                        .lineLimit(2)
                        .modifier(RedSheetCover(active: redSheet == .meaning && !revealed))
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 4) {
                    if word.suspended {
                        Image(systemName: "checkmark.seal.fill").font(.caption).foregroundStyle(.teal)
                    }
                    if word.flagged {
                        Image(systemName: "flag.fill").font(.caption).foregroundStyle(.orange)
                    }
                }
                LevelDots(level: word.level, studied: word.studied)
            }
        }
        .padding(.vertical, 3)
        .opacity(word.suspended ? 0.55 : 1)
    }
}

/// 赤シート（タップでめくる）
struct RedSheetCover: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .opacity(active ? 0 : 1)
            .overlay(alignment: .leading) {
                if active {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.red.opacity(0.78).gradient)
                        .frame(minWidth: 60)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .leading)))
                }
            }
    }
}

struct LevelDots: View {
    let level: Int
    let studied: Bool
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Capsule()
                    .fill(i < level ? (level >= SRS.masteredLevel ? Color.green : Color.appAccent) : Color(.tertiarySystemFill))
                    .frame(width: 8, height: 4)
            }
        }
        .opacity(studied ? 1 : 0.5)
        .accessibilityLabel("習熟度 \(level)")
    }
}

// MARK: - フォルダを選ぶ（移動・コピー先）

struct FolderPickerView: View {
    let title: String
    let exclude: Deck?
    let onPick: (Deck) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(decks.filter { $0.persistentModelID != exclude?.persistentModelID }) { d in
                        Button {
                            onPick(d)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "folder.fill")
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Palette.color(d.colorIndex).gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(d.name).foregroundStyle(.primary)
                                Spacer()
                                Text("\(d.words.count)語").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        TextField("新しいフォルダ", text: $newName)
                            .onSubmit(create)
                        Button(action: create) {
                            Image(systemName: "folder.fill.badge.plus").font(.title3)
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("作って選ぶ")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let d = Deck(name: name, colorIndex: Int.random(in: 0..<Palette.colors.count))
        context.insert(d)
        onPick(d)
        dismiss()
    }
}

// MARK: - CSV

struct CSVFile: Transferable {
    let name: String
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let safe = file.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe.isEmpty ? "Tang-go" : safe).csv")
            // Excel でも文字化けしないように BOM を付ける
            try ("\u{FEFF}" + file.text).data(using: .utf8)?.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

enum CSV {
    struct Row {
        var english = ""
        var meaning = ""
        var partOfSpeech = ""
        var example = ""
        var memo = ""
        var flagged = false
    }

    static let header = ["english", "meaning", "partOfSpeech", "example", "memo", "flagged"]

    static func export(_ words: [Word]) -> String {
        var lines = [header.joined(separator: ",")]
        for w in words {
            lines.append([w.english, w.meaning, w.partOfSpeech, w.example, w.memo, w.flagged ? "1" : ""].map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    static func escape(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") || s.contains("\r") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    /// 引用符つきの項目にも対応して読み込む
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text)
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",", "\t":
                    row.append(field); field = ""
                case "\n", "\r\n", "\r":
                    row.append(field); field = ""
                    if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
                    row = []
                default:
                    field.append(c)
                }
            }
            i += 1
        }
        row.append(field)
        if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
        return rows
    }

    static func words(from text: String) -> [Row] {
        var rows = parse(text)
        guard !rows.isEmpty else { return [] }
        // 見出し行があれば列の位置をそこから決める
        var index: [String: Int] = ["english": 0, "meaning": 1, "partOfSpeech": 2, "example": 3, "memo": 4, "flagged": 5]
        let first = rows[0].map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        // 見出しの言葉から列を決める（「英熟語」「和訳」のような書き方にも対応）
        let keywords: [(key: String, words: [String])] = [
            ("example", ["example", "例文"]),
            ("partOfSpeech", ["partofspeech", "品詞", "pos", "分類"]),
            ("memo", ["memo", "メモ", "note", "備考"]),
            ("flagged", ["flagged", "苦手"]),
            ("meaning", ["meaning", "意味", "訳", "日本語", "definition", "back", "裏", "答"]),
            ("english", ["english", "英", "単語", "熟語", "語句", "用語", "word", "term", "phrase", "front", "表", "問"])
        ]
        func key(for header: String) -> String? {
            keywords.first { k in k.words.contains { header.contains($0) } }?.key
        }
        if first.contains(where: { key(for: $0) != nil }) {
            index = [:]
            for (i, h) in first.enumerated() {
                if let k = key(for: h), index[k] == nil { index[k] = i }
            }
            // 英語・意味の列が見つからなければ、残っている左の列から順に当てる
            let used = Set(index.values)
            var free = first.indices.filter { !used.contains($0) }
            if index["english"] == nil, !free.isEmpty { index["english"] = free.removeFirst() }
            if index["meaning"] == nil, !free.isEmpty { index["meaning"] = free.removeFirst() }
            rows.removeFirst()
        }
        func cell(_ r: [String], _ key: String) -> String {
            guard let i = index[key], i >= 0, i < r.count else { return "" }
            return r[i].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return rows.map { r in
            var row = Row(english: cell(r, "english"), meaning: cell(r, "meaning"), partOfSpeech: cell(r, "partOfSpeech"), example: cell(r, "example"), memo: cell(r, "memo"))
            let f = cell(r, "flagged").lowercased()
            row.flagged = ["1", "true", "yes", "○", "◯"].contains(f)
            // 英語と意味が逆なら入れ替える
            if row.english.contains(where: { !$0.isASCII }) && row.meaning.allSatisfy(\.isASCII) && !row.meaning.isEmpty {
                swap(&row.english, &row.meaning)
            }
            return row
        }
    }
}
