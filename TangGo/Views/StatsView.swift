import SwiftUI
import SwiftData
import Charts

/// 学習カレンダーとグラフ
struct StatsView: View {
    @Query(sort: \Deck.createdAt) private var decks: [Deck]
    @Query private var words: [Word]
    @AppStorage(Pref.dailyStats) private var storedStats = ""
    @AppStorage(Pref.studyDays) private var studyDays = ""
    @State private var chartDays = 14

    private var stats: [String: DayStat] { StudyStats.load(storedStats) }

    private var totalAnswered: Int { stats.values.reduce(0) { $0 + $1.answered } }
    private var totalCorrect: Int { stats.values.reduce(0) { $0 + $1.correct } }
    private var today: DayStat { stats[StudyStats.dayKey(Date())] ?? DayStat() }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summaryGrid
                heatmapCard
                chartCard
                foldersCard
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("学習記録")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: 数字のまとめ

    private var summaryGrid: some View {
        let mastered = words.filter(\.isMastered).count
        let rate = totalAnswered == 0 ? 0 : Int((Double(totalCorrect) / Double(totalAnswered) * 100).rounded())
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            StatTile(icon: "flame.fill", color: .orange, value: "\(Streak.current(from: studyDays))日", label: "連続学習")
            StatTile(icon: "trophy.fill", color: .yellow, value: "\(StudyStats.bestStreak(stats))日", label: "最長の連続")
            StatTile(icon: "sun.max.fill", color: .pink, value: "\(today.answered)問", label: "今日の回答")
            StatTile(icon: "checkmark.seal.fill", color: .green, value: "\(mastered)/\(words.count)", label: "覚えた単語")
            StatTile(icon: "square.stack.3d.up.fill", color: .blue, value: "\(totalAnswered)問", label: "これまでの回答")
            StatTile(icon: "target", color: .purple, value: "\(rate)%", label: "正答率")
        }
    }

    // MARK: カレンダー（ヒートマップ）

    private var heatmapCard: some View {
        let weeks = 18
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: todayStart) // 1 = 日曜
        let lastSunday = cal.date(byAdding: .day, value: -(weekday - 1), to: todayStart) ?? todayStart
        let firstSunday = cal.date(byAdding: .day, value: -7 * (weeks - 1), to: lastSunday) ?? lastSunday
        let maxCount = max(stats.values.map(\.answered).max() ?? 0, 1)

        return VStack(alignment: .leading, spacing: 12) {
            Label("学習カレンダー", systemImage: "calendar.circle.fill")
                .font(.headline)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 4) {
                        VStack(spacing: 4) {
                            ForEach(["日", "月", "火", "水", "木", "金", "土"], id: \.self) { d in
                                Text(d)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 14, height: 14)
                            }
                        }
                        ForEach(0..<weeks, id: \.self) { w in
                            VStack(spacing: 4) {
                                ForEach(0..<7, id: \.self) { d in
                                    let date = cal.date(byAdding: .day, value: w * 7 + d, to: firstSunday) ?? firstSunday
                                    let count = stats[StudyStats.dayKey(date)]?.answered ?? 0
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(cellColor(count: count, max: maxCount, future: date > todayStart))
                                        .frame(width: 14, height: 14)
                                        .overlay {
                                            if cal.isDate(date, inSameDayAs: todayStart) {
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .strokeBorder(Color.primary.opacity(0.5), lineWidth: 1)
                                            }
                                        }
                                        .accessibilityLabel("\(date.shortJP) \(count)問")
                                }
                            }
                            .id(w)
                        }
                    }
                }
                .onAppear { proxy.scrollTo(weeks - 1, anchor: .trailing) }
            }
            HStack(spacing: 4) {
                Spacer()
                Text("少").font(.caption2).foregroundStyle(.secondary)
                ForEach([0, 1, 2, 3, 4], id: \.self) { lv in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(lv == 0 ? Color(.tertiarySystemFill) : Color.green.opacity(0.25 + Double(lv) * 0.18))
                        .frame(width: 10, height: 10)
                }
                Text("多").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .surface()
    }

    private func cellColor(count: Int, max: Int, future: Bool) -> Color {
        if future { return .clear }
        guard count > 0 else { return Color(.tertiarySystemFill) }
        let ratio = Double(count) / Double(max)
        let level = min(4, Int(ratio * 4) + 1)
        return Color.green.opacity(0.25 + Double(level) * 0.18)
    }

    // MARK: グラフ

    private struct ChartPoint: Identifiable {
        let id = UUID()
        let date: Date
        let kind: String
        let count: Int
    }

    private var chartData: [ChartPoint] {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        return (0..<chartDays).reversed().flatMap { back -> [ChartPoint] in
            let date = cal.date(byAdding: .day, value: -back, to: todayStart) ?? todayStart
            let s = stats[StudyStats.dayKey(date)] ?? DayStat()
            return [
                ChartPoint(date: date, kind: "正解", count: s.correct),
                ChartPoint(date: date, kind: "それ以外", count: max(0, s.answered - s.correct))
            ]
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("回答数", systemImage: "chart.bar.fill")
                    .font(.headline)
                Spacer()
                Picker("期間", selection: $chartDays) {
                    Text("2週間").tag(14)
                    Text("1か月").tag(30)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }
            Chart(chartData) { p in
                BarMark(
                    x: .value("日", p.date, unit: .day),
                    y: .value("回答", p.count)
                )
                .foregroundStyle(by: .value("種類", p.kind))
                .cornerRadius(3)
            }
            .chartForegroundStyleScale(["正解": Color.green, "それ以外": Color.orange.opacity(0.7)])
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: chartDays > 14 ? 7 : 3)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day(), centered: true)
                }
            }
            .frame(height: 180)
        }
        .padding(16)
        .surface()
    }

    // MARK: フォルダごと

    private var foldersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("フォルダごとの習得", systemImage: "folder.fill")
                .font(.headline)
            if decks.isEmpty {
                Text("フォルダがありません").foregroundStyle(.secondary)
            }
            ForEach(decks) { d in
                let total = d.words.count
                let mastered = d.words.filter(\.isMastered).count
                let stale = d.words.filter(StaleWords.isStale).count
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Circle().fill(Palette.color(d.colorIndex)).frame(width: 10, height: 10)
                        Text(d.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        if stale > 0 {
                            Label("\(stale)", systemImage: "clock.arrow.circlepath")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Text("\(mastered)/\(total)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(mastered), total: Double(max(total, 1)))
                        .tint(Palette.color(d.colorIndex))
                }
            }
        }
        .padding(16)
        .surface()
    }
}

private struct StatTile: View {
    let icon: String
    let color: Color
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(.title3, design: .rounded).bold().monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .surface(18)
    }
}
