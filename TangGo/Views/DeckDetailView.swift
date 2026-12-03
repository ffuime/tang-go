import SwiftUI
import SwiftData

struct DeckDetailView: View {
    @Bindable var deck: Deck
    @Environment(\.modelContext) private var context
    @AppStorage(Pref.newPerDay) private var newPerDay = 10

    enum SortKey: String, CaseIterable, Identifiable {
        case added = "登録順"
        case alphabet = "ABC順"
        case weak = "苦手順"
        case due = "復習が近い順"
        var id: String { rawValue }
    }

    enum Filter: String, CaseIterable, Identifiable {
        case all = "すべて"
        case notMastered = "まだ覚えていない"
        case flagged = "苦手マーク"
        case missed = "間違えたことがある"
        case unseen = "未学習"
        var id: String { rawValue }
    }

    @State private var search = ""
    @State private var sortKey: SortKey = .added
    @State private var filter: Filter = .all
    @State private var editingWord: Word?
    @State private var showAdd = false
    @State private var showBulk = false
    @State private var showEditDeck = false
    @State private var studyRequest: StudySetupRequest?
    @State private var showMeaning = true

    private var plan: DailyPlan { DailyPlan.make(for: deck, defaultNewPerDay: newPerDay) }

    private var shownWords: [Word] {
        var list = deck.words
        switch filter {
        case .all: break
        case .notMastered: list = list.filter { !$0.isMastered }
        case .flagged: list = list.filter(\.flagged)
        case .missed: list = list.filter { $0.wrongCount > 0 || $0.nearMissCount > 0 }
        case .unseen: list = list.filter { !$0.studied }
        }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            list = list.filter { $0.english.lowercased().contains(q) || $0.meaning.lowercased().contains(q) }
        }
        switch sortKey {
        case .added: list.sort { $0.createdAt < $1.createdAt }
        case .alphabet: list.sort { $0.english.lowercased() < $1.english.lowercased() }
        case .weak: list.sort { weakness($0) > weakness($1) }
        case .due: list.sort { ($0.studied ? $0.nextDue : .distantFuture) < ($1.studied ? $1.nextDue : .distantFuture) }
        }
        return list
    }

    private func weakness(_ w: Word) -> Double {
        var s = Double(w.wrongCount) * 2 + Double(w.hesitantCount) + Double(w.nearMissCount)
        if w.flagged { s += 5 }
        s -= Double(w.level)
        return s
    }

    var body: some View {
        List {
            Section {
                summary
            }

            Section {
                if deck.words.isEmpty {
                    ContentUnavailableView {
                        Label("単語がありません", systemImage: "text.badge.plus")
                    } description: {
                        Text("1語ずつ追加するか、まとめて貼り付けて登録できます。")
                    } actions: {
                        HStack {
                            Button("1語追加") { showAdd = true }.buttonStyle(.bordered)
                            Button("まとめ登録") { showBulk = true }.buttonStyle(.borderedProminent)
                        }
                    }
                } else if shownWords.isEmpty {
                    Text("該当する単語はありません")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(shownWords) { w in
                        WordRow(word: w, showMeaning: showMeaning)
                            .contentShape(Rectangle())
                            .onTapGesture { editingWord = w }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    ConfusionStore.delete(w, in: context)
                                } label: { Label("削除", systemImage: "trash") }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    w.flagged.toggle()
                                } label: {
                                    Label(w.flagged ? "苦手解除" : "苦手", systemImage: w.flagged ? "flag.slash" : "flag")
                                }
                                .tint(.orange)
                            }
                    }
                }
            } header: {
                if !deck.words.isEmpty {
                    HStack {
                        Text("\(shownWords.count)語")
                        Spacer()
                        Button(showMeaning ? "意味を隠す" : "意味を表示") { showMeaning.toggle() }
                            .font(.caption)
                            .textCase(nil)
                    }
                }
            }
        }
        .navigationTitle(deck.name)
        .searchable(text: $search, prompt: "英語・意味で検索")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("絞り込み", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("並べ替え", selection: $sortKey) {
                        ForEach(SortKey.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showAdd = true } label: { Label("1語追加", systemImage: "plus") }
                    Button { showBulk = true } label: { Label("まとめ登録", systemImage: "list.bullet.clipboard") }
                    Divider()
                    Button { showEditDeck = true } label: { Label("単語帳の設定", systemImage: "pencil") }
                } label: {
                    Image(systemName: "plus.circle")
                }
            }
        }
        .sheet(isPresented: $showAdd) { WordEditView(word: nil, deck: deck) }
        .sheet(item: $editingWord) { w in WordEditView(word: w, deck: deck) }
        .sheet(isPresented: $showBulk) { BulkAddView(deck: deck) }
        .sheet(isPresented: $showEditDeck) { DeckEditView(deck: deck) { _ in } }
        .studyFlow(request: $studyRequest)
    }

    private var summary: some View {
        let total = deck.words.count
        let mastered = deck.words.filter(\.isMastered).count
        let p = plan
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                if let d = SRS.daysUntil(deck.testDate), let date = deck.testDate {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d > 0 ? "テストまで あと\(d)日" : d == 0 ? "今日がテスト" : "テスト終了")
                            .font(.headline)
                            .foregroundStyle(d >= 0 && d <= 3 ? Color.orange : Color.primary)
                        Text(date.shortJP).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Button("テスト日を設定") { showEditDeck = true }
                        .font(.subheadline)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(mastered)/\(total)")
                        .font(.headline.monospacedDigit())
                    Text("覚えた").font(.caption).foregroundStyle(.secondary)
                }
            }
            ProgressView(value: Double(mastered), total: Double(max(total, 1)))
                .tint(.green)

            if deck.testDate != nil && total > 0 {
                Text("1日の新しい単語：\(p.newQuota)語（テスト前日は総復習）")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                studyRequest = StudySetupRequest(title: deck.name, sources: sources(plan: p))
            } label: {
                Text(p.count > 0 ? "学習する（今日の分 \(p.count)語）" : "学習する")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .disabled(total == 0)
        }
        .padding(.vertical, 4)
    }

    private func sources(plan: DailyPlan) -> [StudySource] {
        var list: [StudySource] = []
        if plan.count > 0 { list.append(StudySource(name: "今日の分", words: plan.words)) }
        list.append(StudySource(name: "すべて", words: deck.words))
        let notMastered = deck.words.filter { !$0.isMastered }
        if !notMastered.isEmpty { list.append(StudySource(name: "まだ覚えていない", words: notMastered)) }
        let flagged = deck.words.filter(\.flagged)
        if !flagged.isEmpty { list.append(StudySource(name: "苦手マーク", words: flagged)) }
        let missed = deck.words.filter { $0.wrongCount > 0 || $0.nearMissCount > 0 || $0.hesitantCount > 0 }
        if !missed.isEmpty { list.append(StudySource(name: "間違えた・迷った", words: missed)) }
        return list
    }
}

struct WordRow: View {
    let word: Word
    var showMeaning = true

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(word.english).font(.headline)
                    if !word.partOfSpeech.isEmpty {
                        Text(word.partOfSpeech).font(.caption2).foregroundStyle(.secondary)
                    }
                    if word.flagged {
                        Image(systemName: "flag.fill").font(.caption2).foregroundStyle(.orange)
                    }
                }
                Text(showMeaning ? word.meaning : "・・・")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            LevelDots(level: word.level, studied: word.studied)
        }
    }
}

struct LevelDots: View {
    let level: Int
    let studied: Bool
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Circle()
                    .fill(i < level ? (level >= SRS.masteredLevel ? Color.green : Color.accentColor) : Color(.tertiarySystemFill))
                    .frame(width: 6, height: 6)
            }
        }
        .opacity(studied ? 1 : 0.5)
        .accessibilityLabel("習熟度 \(level)")
    }
}
