import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt) private var allDecks: [Deck]
    @Query private var allWords: [Word]
    @Query private var confusions: [Confusion]
    @AppStorage(Pref.newPerDay) private var newPerDay = 10

    @Namespace private var zoomNS
    @State private var showNewDeck = false
    @State private var showSettings = false
    @State private var editingDeck: Deck?
    @State private var deletingDeck: Deck?
    @State private var editingWord: Word?
    @State private var studyRequest: StudySetupRequest?
    @State private var path = NavigationPath()
    @State private var search = ""
    @State private var editMode: EditMode = .inactive
    @State private var showStats = false

    /// ピン留めが上、あとは並び順
    private var decks: [Deck] {
        allDecks.filter { !$0.archived }.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned }
            if a.sortIndex != b.sortIndex { return a.sortIndex < b.sortIndex }
            return a.createdAt < b.createdAt
        }
    }

    private var archivedDecks: [Deck] { allDecks.filter(\.archived) }

    private var plans: [(Deck, DailyPlan)] {
        decks.map { ($0, DailyPlan.make(for: $0, defaultNewPerDay: newPerDay)) }
    }

    private var searchResults: [Word] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return allWords
            .filter { $0.english.lowercased().contains(q) || $0.meaning.lowercased().contains(q) }
            .sorted { $0.answerEnglish.lowercased() < $1.answerEnglish.lowercased() }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !search.isEmpty {
                    searchSection
                } else if allDecks.isEmpty {
                    emptyState
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    if !editMode.isEditing {
                        TodayHero(plans: plans) { words in
                            studyRequest = StudySetupRequest(
                                title: "今日の分",
                                sources: [StudySource(name: "今日の分", words: words)]
                            )
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 14, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }

                    Section {
                        ForEach(decks) { deck in
                            folderRow(deck)
                        }
                        .onMove(perform: moveDecks)
                    } header: {
                        HStack {
                            Text("フォルダ")
                            Spacer()
                            Text("\(decks.count)")
                                .foregroundStyle(.secondary)
                        }
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                        .textCase(nil)
                        .padding(.horizontal, 4)
                    }

                    if !editMode.isEditing {
                        if !archivedDecks.isEmpty {
                            NavigationLink {
                                ArchivedDecksView(zoomNS: zoomNS, path: $path)
                            } label: {
                                linkRow(icon: "archivebox.fill", color: .gray, title: "アーカイブ", subtitle: "\(archivedDecks.count)フォルダ")
                            }
                            .padding(14)
                            .surface()
                            .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 5, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }

                        NavigationLink {
                            ConfusionListView()
                        } label: {
                            linkRow(icon: "arrow.left.arrow.right.circle.fill", color: .orange, title: "混同ペア",
                                    subtitle: confusions.isEmpty ? "間違えた組み合わせがここにたまります" : "\(confusions.count)組")
                        }
                        .padding(14)
                        .surface()
                        .listRowInsets(EdgeInsets(top: archivedDecks.isEmpty ? 14 : 5, leading: 16, bottom: 5, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, $editMode)
            .contentMargins(.bottom, 100, for: .scrollContent)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tang-go")
            .sidebarRoot(.tango)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "全フォルダの単語を検索")
            .navigationDestination(for: Deck.self) { deck in
                DeckDetailView(deck: deck)
                    .modifier(ZoomDestination(id: deck.persistentModelID, ns: zoomNS))
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SidebarButton()
                }
                if editMode.isEditing {
                    ToolbarItem(placement: .confirmationAction) {
                        ConfirmToolbarButton(label: "完了") { withAnimation { editMode = .inactive } }
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            StatsView()
                        } label: {
                            Image(systemName: "chart.bar")
                        }
                        .accessibilityLabel("学習記録")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("設定")
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !editMode.isEditing && search.isEmpty {
                    FloatingActionButton(systemImage: "folder.fill.badge.plus", tint: .appAccent, label: "フォルダを追加") {
                        showNewDeck = true
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 12)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showNewDeck) {
                DeckEditView(deck: nil) { newDeck in
                    newDeck.sortIndex = (decks.map(\.sortIndex).max() ?? 0) + 1
                    path.append(newDeck)
                }
            }
            .sheet(item: $editingDeck) { deck in
                DeckEditView(deck: deck) { _ in }
            }
            .sheet(item: $editingWord) { w in
                if let d = w.deck { WordEditView(word: w, deck: d) }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .confirmationDialog("「\(deletingDeck?.name ?? "")」を削除しますか？", isPresented: Binding(
                get: { deletingDeck != nil },
                set: { if !$0 { deletingDeck = nil } }
            ), titleVisibility: .visible) {
                Button("フォルダと単語を削除", role: .destructive) {
                    if let deck = deletingDeck {
                        for w in deck.words { ConfusionStore.removeAll(for: w, in: context) }
                        context.delete(deck)
                    }
                    deletingDeck = nil
                }
            }
            .studyFlow(request: $studyRequest)
            .task { Migration.run(context) }
            .navigationDestination(isPresented: $showStats) { StatsView() }
            // サイドバーから開く
            .onChange(of: AppRouter.shared.openDeckID) { _, id in
                guard let id, let deck = allDecks.first(where: { $0.persistentModelID == id }) else { return }
                AppRouter.shared.openDeckID = nil
                search = ""
                path = NavigationPath()
                path.append(deck)
            }
            .onChange(of: AppRouter.shared.openStats) { _, _ in
                path = NavigationPath()
                showStats = true
            }
            .onChange(of: AppRouter.shared.openSettings) { _, _ in
                showSettings = true
            }
        }
    }

    // MARK: フォルダの行

    private func folderRow(_ deck: Deck) -> some View {
        Button {
            path.append(deck)
        } label: {
            FolderCard(deck: deck, plan: DailyPlan.make(for: deck, defaultNewPerDay: newPerDay))
                .modifier(ZoomSource(id: deck.persistentModelID, ns: zoomNS))
        }
        .buttonStyle(.plain)
        .disabled(editMode.isEditing)
        // 行の横スワイプ（学習・削除など）をサイドバーより優先する
        .sidebarSwipeExcluded()
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                studyRequest = StudySetupRequest(title: deck.name, sources: StudySources.make(for: deck, newPerDay: newPerDay))
            } label: {
                Label("学習", systemImage: "play.fill")
            }
            .tint(.green)
            .disabled(deck.words.isEmpty)
            Button {
                editingDeck = deck
            } label: {
                Label("設定", systemImage: "slider.horizontal.3")
            }
            .tint(.gray)
            Button {
                withAnimation { deck.pinned.toggle() }
            } label: {
                Label(deck.pinned ? "ピン解除" : "ピン留め", systemImage: deck.pinned ? "pin.slash.fill" : "pin.fill")
            }
            .tint(.yellow)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                deletingDeck = deck
            } label: {
                Label("削除", systemImage: "trash.fill")
            }
            .tint(.red)
            Button {
                withAnimation { deck.archived = true; deck.pinned = false }
            } label: {
                Label("アーカイブ", systemImage: "archivebox.fill")
            }
            .tint(.indigo)
        }
        .contextMenu {
            Button { withAnimation { deck.pinned.toggle() } } label: {
                Label(deck.pinned ? "ピン留めを外す" : "ピン留め", systemImage: deck.pinned ? "pin.slash" : "pin")
            }
            Button { withAnimation { editMode = .active } } label: { Label("フォルダを並べ替え", systemImage: "arrow.up.arrow.down") }
            Button { editingDeck = deck } label: { Label("フォルダの設定", systemImage: "slider.horizontal.3") }
            Button { withAnimation { deck.archived = true; deck.pinned = false } } label: { Label("アーカイブ", systemImage: "archivebox") }
            Button(role: .destructive) { deletingDeck = deck } label: { Label("削除", systemImage: "trash") }
        }
    }

    private func moveDecks(from source: IndexSet, to destination: Int) {
        var list = decks
        list.move(fromOffsets: source, toOffset: destination)
        for (i, d) in list.enumerated() { d.sortIndex = Double(i) }
    }

    private func linkRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 全フォルダ検索

    @ViewBuilder
    private var searchSection: some View {
        let results = searchResults
        if results.isEmpty {
            ContentUnavailableView.search(text: search)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        } else {
            Section {
                ForEach(results) { w in
                    Button {
                        editingWord = w
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            WordRow(word: w, accent: Palette.color(w.deck?.colorIndex ?? 0))
                            if let d = w.deck {
                                Label(d.name, systemImage: d.iconName)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Palette.color(d.colorIndex))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("\(results.count)語").textCase(nil)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder.fill.badge.plus")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(Color.appAccent.gradient)
                .padding(.top, 60)
            Text("フォルダを作りましょう")
                .font(.title2.bold())
            Text("「Lesson 3」「2学期期末」のように、テスト範囲ごとにフォルダを作って単語を集めます。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("右下の ＋ から追加できます")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.appAccent)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
    }
}

// MARK: - アーカイブ

struct ArchivedDecksView: View {
    let zoomNS: Namespace.ID
    @Binding var path: NavigationPath
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt) private var allDecks: [Deck]
    @AppStorage(Pref.newPerDay) private var newPerDay = 10
    @State private var deletingDeck: Deck?

    private var decks: [Deck] { allDecks.filter(\.archived) }

    var body: some View {
        List {
            if decks.isEmpty {
                ContentUnavailableView("アーカイブは空です", systemImage: "archivebox")
                    .listRowBackground(Color.clear)
            }
            ForEach(decks) { deck in
                Button {
                    path.append(deck)
                } label: {
                    FolderCard(deck: deck, plan: DailyPlan.make(for: deck, defaultNewPerDay: newPerDay))
                        .modifier(ZoomSource(id: deck.persistentModelID, ns: zoomNS))
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .swipeActions(edge: .leading) {
                    Button {
                        withAnimation { deck.archived = false }
                    } label: {
                        Label("戻す", systemImage: "tray.and.arrow.up.fill")
                    }
                    .tint(.blue)
                }
                .swipeActions(edge: .trailing) {
                    Button {
                        deletingDeck = deck
                    } label: {
                        Label("削除", systemImage: "trash.fill")
                    }
                    .tint(.red)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))
        .navigationTitle("アーカイブ")
        .confirmationDialog("「\(deletingDeck?.name ?? "")」を削除しますか？", isPresented: Binding(
            get: { deletingDeck != nil },
            set: { if !$0 { deletingDeck = nil } }
        ), titleVisibility: .visible) {
            Button("フォルダと単語を削除", role: .destructive) {
                if let deck = deletingDeck {
                    for w in deck.words { ConfusionStore.removeAll(for: w, in: context) }
                    context.delete(deck)
                }
                deletingDeck = nil
            }
        }
    }
}

// MARK: - 今日の分

private struct TodayHero: View {
    let plans: [(Deck, DailyPlan)]
    let onStart: ([Word]) -> Void

    @AppStorage(Pref.studyDays) private var studyDays = ""
    @AppStorage(Pref.dailyStats) private var storedStats = ""
    @AppStorage(Pref.dailyGoal) private var dailyGoal = 30
    private var todayAnswered: Int { StudyStats.load(storedStats)[StudyStats.dayKey(Date())]?.answered ?? 0 }
    private var streak: Int { Streak.current(from: studyDays) }
    private var studiedToday: Bool { Streak.studiedToday(studyDays) }

    private var dueCount: Int { plans.reduce(0) { $0 + $1.1.due.count } }
    private var newCount: Int { plans.reduce(0) { $0 + $1.1.new.count } }
    private var total: Int { dueCount + newCount }
    private var nearestTest: (Deck, Int)? {
        plans.compactMap { deck, _ -> (Deck, Int)? in
            guard let d = SRS.daysUntil(deck.testDate), d >= 0 else { return nil }
            return (deck, d)
        }.min { $0.1 < $1.1 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Label("今日の分", systemImage: "sun.max.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                if streak > 0 {
                    Label("\(streak)日連続", systemImage: "flame.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(studiedToday ? 0.9 : 0.45), in: Capsule())
                }
                Spacer()
                if let test = nearestTest {
                    let deck = test.0
                    let days = test.1
                    Text(days == 0 ? "\(deck.name) 今日テスト" : "\(deck.name) まで\(days)日")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.2), in: Capsule())
                }
            }

            HStack(alignment: .center, spacing: 16) {
                if total == 0 {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 40))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("今日の分は完了").font(.title2.bold())
                            Text("フォルダから自由に復習できます")
                                .font(.footnote)
                                .opacity(0.85)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text("\(total)")
                                .font(.system(size: 56, weight: .heavy, design: .rounded))
                                .contentTransition(.numericText())
                            Text("語").font(.title3.bold())
                        }
                        HStack(spacing: 12) {
                            Label("復習 \(dueCount)", systemImage: "arrow.clockwise.circle.fill")
                            Label("新しく \(newCount)", systemImage: "sparkles")
                        }
                        .font(.caption.weight(.semibold))
                        .opacity(0.9)
                    }
                }
                Spacer(minLength: 0)
                GoalRing(done: todayAnswered, goal: max(dailyGoal, 1))
                    .frame(width: 74, height: 74)
            }
            .foregroundStyle(.white)

            if total > 0 {

                Button {
                    onStart(plans.flatMap { $0.1.words })
                } label: {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("はじめる")
                    }
                    .font(.headline)
                    .foregroundStyle(Color.appAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [Color.appAccent, Color.appAccent.opacity(0.75), Color.purple.opacity(0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .shadow(color: Color.appAccent.opacity(0.3), radius: 18, y: 8)
    }
}

// MARK: - フォルダのカード

struct FolderCard: View {
    let deck: Deck
    let plan: DailyPlan

    var body: some View {
        let total = deck.words.count
        let mastered = deck.words.filter(\.isMastered).count
        let color = Palette.color(deck.colorIndex)
        HStack(spacing: 14) {
            Image(systemName: deck.iconName)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if deck.pinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.yellow)
                    }
                    Text(deck.name)
                        .font(.headline)
                        .lineLimit(1)
                }
                HStack(spacing: 8) {
                    Text("\(total)語")
                    if let d = SRS.daysUntil(deck.testDate) {
                        Text(d > 0 ? "テストまで\(d)日" : d == 0 ? "今日テスト" : "テスト終了")
                            .foregroundStyle(d >= 0 && d <= 3 ? Color.orange : Color.secondary)
                    }
                    if plan.count > 0 {
                        Text("今日 \(plan.count)")
                            .fontWeight(.semibold)
                            .foregroundStyle(color)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            ZStack {
                ProgressRing(value: total == 0 ? 0 : Double(mastered) / Double(total), color: .green, lineWidth: 5)
                Text(total == 0 ? "–" : "\(Int((Double(mastered) / Double(total) * 100).rounded()))")
                    .font(.caption2.weight(.bold).monospacedDigit())
            }
            .frame(width: 40, height: 40)
        }
        .padding(14)
        .surface()
        .contentShape(RoundedRectangle(cornerRadius: 22))
    }
}
