import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @Query private var confusions: [Confusion]
    @AppStorage(Pref.newPerDay) private var newPerDay = 10

    @State private var showNewDeck = false
    @State private var showSettings = false
    @State private var editingDeck: Deck?
    @State private var deletingDeck: Deck?
    @State private var studyRequest: StudySetupRequest?
    @State private var path = NavigationPath()

    private var plans: [(Deck, DailyPlan)] {
        decks.map { ($0, DailyPlan.make(for: $0, defaultNewPerDay: newPerDay)) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if decks.isEmpty {
                    emptyState
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    TodayHero(plans: plans) { words in
                        studyRequest = StudySetupRequest(
                            title: "今日の分",
                            sources: [StudySource(name: "今日の分", words: words)]
                        )
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 14, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    Section {
                        ForEach(decks) { deck in
                            Button {
                                path.append(deck)
                            } label: {
                                FolderCard(deck: deck, plan: DailyPlan.make(for: deck, defaultNewPerDay: newPerDay))
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    studyRequest = StudySetupRequest(
                                        title: deck.name,
                                        sources: StudySources.make(for: deck, newPerDay: newPerDay)
                                    )
                                } label: {
                                    Label("学習", systemImage: "play.fill")
                                }
                                .tint(.green)
                                .disabled(deck.words.isEmpty)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button {
                                    deletingDeck = deck
                                } label: {
                                    Label("削除", systemImage: "trash.fill")
                                }
                                .tint(.red)
                                Button {
                                    editingDeck = deck
                                } label: {
                                    Label("設定", systemImage: "slider.horizontal.3")
                                }
                                .tint(.gray)
                            }
                            .contextMenu {
                                Button { editingDeck = deck } label: { Label("フォルダの設定", systemImage: "slider.horizontal.3") }
                                Button(role: .destructive) { deletingDeck = deck } label: { Label("削除", systemImage: "trash.fill") }
                            }
                        }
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

                    NavigationLink {
                        ConfusionListView()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "arrow.left.arrow.right.circle.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.orange.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("混同ペア").font(.headline)
                                Text(confusions.isEmpty ? "間違えた組み合わせがここにたまります" : "\(confusions.count)組")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(14)
                    .surface()
                    .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 5, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.bottom, 100, for: .scrollContent)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tang-go")
            .navigationDestination(for: Deck.self) { deck in
                DeckDetailView(deck: deck)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        StatsView()
                    } label: {
                        Image(systemName: "chart.bar.fill")
                    }
                    .accessibilityLabel("学習記録")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill") }
                        .accessibilityLabel("設定")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                FloatingActionButton(systemImage: "folder.fill.badge.plus", tint: .accentColor, label: "フォルダを追加") {
                    showNewDeck = true
                }
                .padding(.trailing, 20)
                .padding(.bottom, 12)
            }
            .sheet(isPresented: $showNewDeck) {
                DeckEditView(deck: nil) { newDeck in
                    path.append(newDeck)
                }
            }
            .sheet(item: $editingDeck) { deck in
                DeckEditView(deck: deck) { _ in }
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
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder.fill.badge.plus")
                .font(.system(size: 54, weight: .semibold))
                .foregroundStyle(Color.accentColor.gradient)
                .padding(.top, 60)
            Text("フォルダを作りましょう")
                .font(.title2.bold())
            Text("「Lesson 3」「2学期期末」のように、テスト範囲ごとにフォルダを作って単語を集めます。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("右下の ＋ から追加できます")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.accentColor)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
    }
}

// MARK: - 今日の分

private struct TodayHero: View {
    let plans: [(Deck, DailyPlan)]
    let onStart: ([Word]) -> Void

    @AppStorage(Pref.studyDays) private var studyDays = ""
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
                .foregroundStyle(.white)
            } else {
                HStack(alignment: .lastTextBaseline) {
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("\(total)")
                            .font(.system(size: 56, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("語").font(.title3.bold())
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Label("復習 \(dueCount)", systemImage: "arrow.clockwise.circle.fill")
                        Label("新しく \(newCount)", systemImage: "sparkles")
                    }
                    .font(.subheadline.weight(.medium))
                    .opacity(0.9)
                }
                .foregroundStyle(.white)

                Button {
                    onStart(plans.flatMap { $0.1.words })
                } label: {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("はじめる")
                    }
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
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
                colors: [Color.accentColor, Color.accentColor.opacity(0.75), Color.purple.opacity(0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .shadow(color: Color.accentColor.opacity(0.3), radius: 18, y: 8)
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
            Image(systemName: "folder.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(deck.name)
                    .font(.headline)
                    .lineLimit(1)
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
