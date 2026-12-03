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

    private var color: Color { Palette.color(deck.colorIndex) }
    private var plan: DailyPlan { DailyPlan.make(for: deck, defaultNewPerDay: newPerDay) }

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
        case .unseen: list = list.filter { !$0.studied }
        }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            list = list.filter { $0.english.lowercased().contains(q) || $0.meaning.lowercased().contains(q) }
        }
        switch sortKey {
        case .added: break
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
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if deck.words.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "text.badge.plus")
                            .font(.system(size: 40))
                            .foregroundStyle(color.gradient)
                        Text("単語がありません").font(.headline)
                        Text("右下の ＋ で1語ずつ、または貼り付けてまとめて登録できます。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            showBulk = true
                        } label: {
                            Label("まとめ登録", systemImage: "list.bullet.clipboard")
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
                        WordRow(word: w, showMeaning: showMeaning, accent: color)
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
                } header: {
                    HStack {
                        Text("\(shownWords.count)語")
                        if filter != .all {
                            Text("・\(filter.rawValue)")
                        }
                        Spacer()
                        Button {
                            withAnimation { showMeaning.toggle() }
                        } label: {
                            Label(showMeaning ? "意味を隠す" : "意味を表示", systemImage: showMeaning ? "eye.slash" : "eye")
                                .font(.caption.weight(.semibold))
                        }
                        .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.bottom, 100, for: .scrollContent)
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
                    Image(systemName: filter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showBulk = true } label: { Label("まとめ登録", systemImage: "list.bullet.clipboard") }
                    Button { showEditDeck = true } label: { Label("フォルダの設定", systemImage: "pencil") }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            if !deck.words.isEmpty {
                FloatingActionButton(systemImage: "play.fill", tint: .green, label: "学習をはじめる") {
                    studyRequest = StudySetupRequest(title: deck.name, sources: sources(plan: plan))
                }
                .padding(.leading, 20)
                .padding(.bottom, 12)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            FloatingActionButton(systemImage: "plus", tint: color, label: "単語を追加") {
                showAdd = true
            }
            .padding(.trailing, 20)
            .padding(.bottom, 12)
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
                if deck.testDate != nil && total > 0 {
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

    private func sources(plan: DailyPlan) -> [StudySource] {
        let all = orderedWords
        var list: [StudySource] = []
        list.append(StudySource(name: "すべて", words: all))
        if plan.count > 0 { list.append(StudySource(name: "今日の分", words: plan.words)) }
        let notMastered = all.filter { !$0.isMastered }
        if !notMastered.isEmpty && notMastered.count != all.count {
            list.append(StudySource(name: "まだ覚えていない", words: notMastered))
        }
        let flagged = all.filter(\.flagged)
        if !flagged.isEmpty { list.append(StudySource(name: "苦手マーク", words: flagged)) }
        let missed = all.filter { $0.wrongCount > 0 || $0.nearMissCount > 0 || $0.hesitantCount > 0 }
        if !missed.isEmpty { list.append(StudySource(name: "間違えた・迷った", words: missed)) }
        if !search.isEmpty || filter != .all {
            list.append(StudySource(name: "いま表示中の単語", words: shownWords))
        }
        return list
    }
}

struct WordRow: View {
    let word: Word
    var showMeaning = true
    var accent: Color = .accentColor

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(word.english)
                        .font(.system(.headline, design: .rounded))
                    if !word.followers.isEmpty {
                        FollowerChips(followers: word.followers, size: .caption2)
                    }
                }
                HStack(spacing: 6) {
                    if !word.partOfSpeech.isEmpty {
                        Text(word.partOfSpeech)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                    }
                    Text(showMeaning ? word.meaning : "タップで確認")
                        .font(.subheadline)
                        .foregroundStyle(showMeaning ? .secondary : .tertiary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 6) {
                if word.flagged {
                    Image(systemName: "flag.fill").font(.caption).foregroundStyle(.orange)
                }
                LevelDots(level: word.level, studied: word.studied)
            }
        }
        .padding(.vertical, 3)
    }
}

struct LevelDots: View {
    let level: Int
    let studied: Bool
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Capsule()
                    .fill(i < level ? (level >= SRS.masteredLevel ? Color.green : Color.accentColor) : Color(.tertiarySystemFill))
                    .frame(width: 8, height: 4)
            }
        }
        .opacity(studied ? 1 : 0.5)
        .accessibilityLabel("習熟度 \(level)")
    }
}
