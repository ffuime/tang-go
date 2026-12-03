import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @AppStorage(Pref.newPerDay) private var newPerDay = 10

    @State private var showNewDeck = false
    @State private var showSettings = false
    @State private var studyRequest: StudySetupRequest?
    @State private var path = NavigationPath()

    private var plans: [(Deck, DailyPlan)] {
        decks.map { ($0, DailyPlan.make(for: $0, defaultNewPerDay: newPerDay)) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if decks.isEmpty {
                    ContentUnavailableView {
                        Label("単語帳がありません", systemImage: "book.closed")
                    } description: {
                        Text("「Lesson 3」のように、テスト範囲ごとに単語帳を作りましょう。")
                    } actions: {
                        Button("単語帳を作る") { showNewDeck = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        TodayCard(plans: plans) { words in
                            studyRequest = StudySetupRequest(
                                title: "今日の分",
                                sources: [StudySource(name: "今日の分", words: words)]
                            )
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    Section("単語帳") {
                        ForEach(decks) { deck in
                            NavigationLink(value: deck) {
                                DeckRow(deck: deck, plan: DailyPlan.make(for: deck, defaultNewPerDay: newPerDay))
                            }
                        }
                        .onDelete { offsets in
                            for i in offsets {
                                let deck = decks[i]
                                for w in deck.words { ConfusionStore.removeAll(for: w, in: context) }
                                context.delete(deck)
                            }
                        }
                    }

                    Section {
                        NavigationLink {
                            ConfusionListView()
                        } label: {
                            Label("混同ペア", systemImage: "arrow.left.arrow.right")
                        }
                    }
                }
            }
            .navigationTitle("タンゴ")
            .navigationDestination(for: Deck.self) { deck in
                DeckDetailView(deck: deck)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNewDeck = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showNewDeck) {
                DeckEditView(deck: nil) { newDeck in
                    path.append(newDeck)
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .studyFlow(request: $studyRequest)
        }
    }
}

private struct TodayCard: View {
    let plans: [(Deck, DailyPlan)]
    let onStart: ([Word]) -> Void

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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("今日の分")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Spacer()
                if let test = nearestTest {
                    let deck = test.0
                    let days = test.1
                    Text(days == 0 ? "\(deck.name) 今日テスト" : "\(deck.name) まであと\(days)日")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(days <= 3 ? Color.orange.opacity(0.18) : Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(days <= 3 ? Color.orange : Color.accentColor)
                }
            }

            if total == 0 {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(.green)
                    VStack(alignment: .leading) {
                        Text("今日の分は完了").font(.title3.bold())
                        Text("単語を追加するか、単語帳から自由に復習できます")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(total)")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("語").font(.title3.bold())
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("復習 \(dueCount)")
                        Text("新しく \(newCount)")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Button {
                    onStart(plans.flatMap { $0.1.words })
                } label: {
                    Text("はじめる")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct DeckRow: View {
    let deck: Deck
    let plan: DailyPlan

    var body: some View {
        let total = deck.words.count
        let mastered = deck.words.filter(\.isMastered).count
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(deck.name).font(.headline)
                Spacer()
                if plan.count > 0 {
                    Text("今日 \(plan.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            HStack(spacing: 8) {
                Text("\(total)語")
                if let d = SRS.daysUntil(deck.testDate) {
                    Text(d > 0 ? "テストまで\(d)日" : d == 0 ? "今日テスト" : "テスト終了")
                        .foregroundStyle(d >= 0 && d <= 3 ? Color.orange : Color.secondary)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ProgressView(value: total == 0 ? 0 : Double(mastered), total: Double(max(total, 1)))
                .tint(.green)
        }
        .padding(.vertical, 4)
    }
}
