import Foundation
import SwiftData
import Observation

enum StudyMode: Int, CaseIterable, Identifiable {
    case card = 0
    case choice = 1
    case spelling = 2

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .card: return "カード"
        case .choice: return "4択"
        case .spelling: return "書き取り"
        }
    }
    var icon: String {
        switch self {
        case .card: return "rectangle.on.rectangle.angled"
        case .choice: return "list.bullet.rectangle"
        case .spelling: return "pencil.line"
        }
    }
}

enum Direction: Int, CaseIterable, Identifiable {
    case enToJa = 0
    case jaToEn = 1

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .enToJa: return "英 → 日"
        case .jaToEn: return "日 → 英"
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

    init(words: [Word], mode: StudyMode, direction: Direction, pool: [Word], shuffle: Bool) {
        self.mode = mode
        self.direction = direction
        self.pool = pool
        var unique: [Word] = []
        var seen = Set<UUID>()
        for w in words where !seen.contains(w.uid) {
            seen.insert(w.uid)
            unique.append(w)
        }
        self.queue = shuffle ? unique.shuffled() : unique
        self.total = unique.count
    }

    var current: Word? { index < queue.count ? queue[index] : nil }
    var isFinished: Bool { index >= queue.count }
    var answeredCount: Int { answeredIDs.count }

    /// 答えを記録して次へ
    func answer(_ grade: Grade, nearMiss: Bool = false, hesitated: Bool = false, requeue: Bool? = nil) {
        guard let w = current else { return }

        if !answeredIDs.contains(w.uid) {
            answeredIDs.insert(w.uid)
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
        }
    }
}
