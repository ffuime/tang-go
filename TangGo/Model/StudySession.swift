import Foundation
import SwiftData
import Observation
import SwiftUI

enum StudyMode: Int, CaseIterable, Identifiable {
    case card = 0
    case choice = 1
    case spelling = 2
    case arrange = 3
    case listening = 4
    case match = 5
    case cloze = 6

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .card: return "フラッシュカード"
        case .choice: return "選択問題"
        case .spelling: return "書き取り"
        case .arrange: return "並び替え"
        case .listening: return "聞き取り"
        case .match: return "マッチ"
        case .cloze: return "例文穴埋め"
        }
    }
    var shortTitle: String {
        switch self {
        case .card: return "カード"
        case .choice: return "選択"
        case .spelling: return "書き取り"
        case .arrange: return "並び替え"
        case .listening: return "聞き取り"
        case .match: return "マッチ"
        case .cloze: return "穴埋め"
        }
    }
    var icon: String {
        switch self {
        case .card: return "rectangle.portrait.on.rectangle.portrait.angled.fill"
        case .choice: return "square.grid.2x2.fill"
        case .spelling: return "pencil.and.scribble"
        case .arrange: return "textformat.abc"
        case .listening: return "ear.fill"
        case .match: return "timer"
        case .cloze: return "text.badge.minus"
        }
    }
    var summary: String {
        switch self {
        case .card: return "タップでめくって、右スワイプで覚えた、左でまだ、上でスキップ"
        case .choice: return "4つの中から選ぶ。混同しやすい単語が選択肢に混ざります"
        case .spelling: return "つづりを入力。1〜2文字違いは「惜しい」として区別"
        case .arrange: return "バラバラの文字（熟語は単語）をタップして並べる"
        case .listening: return "音声だけを聞いて、つづりを書く"
        case .match: return "英語と意味のペアをタイムアタックで消していく"
        case .cloze: return "例文や文の空欄に入る語を書く（例文がある単語と文だけ）"
        }
    }
    var tint: Color {
        switch self {
        case .card: return .blue
        case .choice: return .purple
        case .spelling: return .orange
        case .arrange: return .teal
        case .listening: return .pink
        case .match: return .indigo
        case .cloze: return .green
        }
    }
    /// 向きを選べるか
    var supportsDirection: Bool { self == .card || self == .choice || self == .spelling }

    var fixedDirectionNote: String? {
        switch self {
        case .arrange: return "並び替えは「あ → A」で出題します"
        case .listening: return "聞き取りは音声からつづりを書きます"
        case .match: return "マッチは英語と意味を両方並べます"
        case .cloze: return "穴埋めは例文や文の空欄に書きます"
        default: return nil
        }
    }
}

enum Direction: Int, CaseIterable, Identifiable {
    case enToJa = 0
    case jaToEn = 1

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .enToJa: return "A → あ"
        case .jaToEn: return "あ → A"
        }
    }
}

enum QuestionOrder: Int, CaseIterable, Identifiable {
    case shuffle = 0
    case topDown = 1
    case bottomUp = 2

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .shuffle: return "シャッフル"
        case .topDown: return "上から下"
        case .bottomUp: return "下から上"
        }
    }

    var icon: String {
        switch self {
        case .shuffle: return "shuffle"
        case .topDown: return "arrow.down"
        case .bottomUp: return "arrow.up"
        }
    }

    func apply(_ words: [Word]) -> [Word] {
        switch self {
        case .shuffle: return words.shuffled()
        case .topDown: return words
        case .bottomUp: return words.reversed()
        }
    }
}

struct AnswerRecord: Identifiable {
    let id = UUID()
    let word: Word
    let grade: Grade
    let nearMiss: Bool
    let hesitated: Bool
}

@Observable
final class StudySession {
    let mode: StudyMode
    let direction: Direction
    /// 4択の選択肢に使う全単語
    let pool: [Word]

    private(set) var queue: [Word]
    private(set) var index = 0
    private(set) var results: [AnswerRecord] = []
    private var answeredIDs: Set<UUID> = []
    private var requeueCount: [UUID: Int] = [:]
    let total: Int

    /// 一時的に出すメッセージ
    var toast: String?

    private var skipCount: [UUID: Int] = [:]

    // MARK: 1問戻す

    private struct WordState {
        let level: Int
        let studied: Bool
        let firstStudiedAt: Date?
        let nextDue: Date
        let lastReviewed: Date?
        let correctCount: Int
        let wrongCount: Int
        let hesitantCount: Int
        let nearMissCount: Int

        init(_ w: Word) {
            level = w.level; studied = w.studied; firstStudiedAt = w.firstStudiedAt
            nextDue = w.nextDue; lastReviewed = w.lastReviewed
            correctCount = w.correctCount; wrongCount = w.wrongCount
            hesitantCount = w.hesitantCount; nearMissCount = w.nearMissCount
        }

        func restore(_ w: Word) {
            w.level = level; w.studied = studied; w.firstStudiedAt = firstStudiedAt
            w.nextDue = nextDue; w.lastReviewed = lastReviewed
            w.correctCount = correctCount; w.wrongCount = wrongCount
            w.hesitantCount = hesitantCount; w.nearMissCount = nearMissCount
        }
    }

    private struct Snapshot {
        let queue: [Word]
        let index: Int
        let results: [AnswerRecord]
        let answeredIDs: Set<UUID>
        let requeueCount: [UUID: Int]
        let skipCount: [UUID: Int]
        let word: Word?
        let wordState: WordState?
        let statCorrect: Bool?
    }

    private var history: [Snapshot] = []
    var canUndo: Bool { !history.isEmpty && !isFinished }

    private func pushSnapshot(word: Word?, statCorrect: Bool?) {
        history.append(Snapshot(
            queue: queue, index: index, results: results, answeredIDs: answeredIDs,
            requeueCount: requeueCount, skipCount: skipCount,
            word: word, wordState: word.map(WordState.init), statCorrect: statCorrect
        ))
        if history.count > 50 { history.removeFirst() }
    }

    /// 直前の答えを取り消して1問戻る
    func undo() {
        guard let s = history.popLast() else { return }
        queue = s.queue
        index = s.index
        results = s.results
        answeredIDs = s.answeredIDs
        requeueCount = s.requeueCount
        skipCount = s.skipCount
        if let w = s.word, let st = s.wordState { st.restore(w) }
        if let c = s.statCorrect { StudyStats.unrecord(correct: c) }
        showToast("1問戻しました")
    }

    // MARK: ○×の演出

    struct Mark: Equatable {
        let id = UUID()
        let correct: Bool
        let visible: Bool
    }

    var mark: Mark?

    /// 正解・不正解の ○× と振動
    func showMark(_ correct: Bool, visible: Bool = true) {
        let m = Mark(correct: correct, visible: visible)
        mark = m
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
            if self?.mark == m { self?.mark = nil }
        }
    }

    init(words: [Word], mode: StudyMode, direction: Direction, pool: [Word]) {
        self.mode = mode
        self.direction = mode.supportsDirection ? direction : .jaToEn
        self.pool = pool
        var unique: [Word] = []
        var seen = Set<UUID>()
        for w in words where !seen.contains(w.uid) {
            seen.insert(w.uid)
            unique.append(w)
        }
        self.queue = unique
        self.total = unique.count
    }

    /// 最初に渡された単語（マッチで使う）
    var initialWords: [Word] { Array(queue.prefix(total)) }

    var current: Word? { index < queue.count ? queue[index] : nil }
    var isFinished: Bool { index >= queue.count }
    var answeredCount: Int { answeredIDs.count }

    /// 答えを記録して次へ
    func answer(_ grade: Grade, nearMiss: Bool = false, hesitated: Bool = false, requeue: Bool? = nil) {
        guard let w = current else { return }

        let first = !answeredIDs.contains(w.uid)
        pushSnapshot(word: first ? w : nil, statCorrect: first ? (grade == .know) : nil)

        if first {
            answeredIDs.insert(w.uid)
            Streak.markToday()
            StudyStats.record(correct: grade == .know)
            checkGoal()
            SRS.apply(grade, to: w)
            if nearMiss { w.nearMissCount += 1 }
            results.append(AnswerRecord(word: w, grade: grade, nearMiss: nearMiss, hesitated: hesitated))
        }

        let shouldRequeue = requeue ?? (grade == .forgot)
        if shouldRequeue {
            let n = requeueCount[w.uid, default: 0]
            if n < 2 {
                requeueCount[w.uid] = n + 1
                let pos = min(index + 4, queue.count)
                queue.insert(w, at: pos)
            }
        }
        index += 1
    }

    /// まとめて記録して終わる（マッチ用）
    func finishAll(_ grades: [(Word, Grade)]) {
        for (w, g) in grades where !answeredIDs.contains(w.uid) {
            answeredIDs.insert(w.uid)
            Streak.markToday()
            StudyStats.record(correct: g == .know)
            SRS.apply(g, to: w)
            results.append(AnswerRecord(word: w, grade: g, nearMiss: false, hesitated: false))
        }
        index = queue.count
    }

    /// マッチのタイム（秒）
    var matchTime: TimeInterval?

    /// 記録せずに後回し（1回だけ最後に回す）
    func skip() {
        guard let w = current else { return }
        pushSnapshot(word: nil, statCorrect: nil)
        if skipCount[w.uid, default: 0] < 1 {
            skipCount[w.uid] = 1
            queue.append(w)
        }
        index += 1
    }

    private func checkGoal() {
        let goal = UserDefaults.standard.object(forKey: Pref.dailyGoal) as? Int ?? 30
        let today = StudyStats.load()[StudyStats.dayKey(Date())]?.answered ?? 0
        if goal > 0 && today == goal {
            showToast("今日の目標 \(goal)問 達成！")
        }
    }

    func showToast(_ text: String) {
        toast = text
        let current = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            if self?.toast == current { self?.toast = nil }
        }
    }

    var missedWords: [Word] {
        results.filter { $0.grade != .know }.map(\.word)
    }

    func count(_ grade: Grade) -> Int {
        results.filter { $0.grade == grade }.count
    }
}

/// 迷い判定のしきい値（秒）
enum Hesitation {
    static func limit(mode: StudyMode, answer: String) -> TimeInterval {
        switch mode {
        case .card: return 6
        case .choice: return 7
        case .spelling: return 5 + 0.7 * Double(answer.count)
        case .arrange: return 6 + 0.8 * Double(answer.count)
        case .listening: return 6 + 0.7 * Double(answer.count)
        case .cloze: return 6 + 0.7 * Double(answer.count)
        case .match: return 999
        }
    }
}
