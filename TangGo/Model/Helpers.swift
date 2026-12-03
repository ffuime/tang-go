import Foundation
import SwiftData
import AVFoundation

enum ConfusionStore {
    /// 混同を記録（向きは問わない）
    static func record(_ a: Word, _ b: Word, in context: ModelContext) {
        guard a.uid != b.uid else { return }
        let (x, y) = a.uid.uuidString < b.uid.uuidString ? (a.uid, b.uid) : (b.uid, a.uid)
        let descriptor = FetchDescriptor<Confusion>(predicate: #Predicate { $0.aID == x && $0.bID == y })
        let existing = (try? context.fetch(descriptor))?.first
        let c = existing ?? {
            let n = Confusion(aID: x, bID: y)
            context.insert(n)
            return n
        }()
        c.count += 1
        c.lastAt = Date()
    }

    /// ある単語と混同したことのある単語のID
    static func partners(of word: Word, in context: ModelContext) -> [UUID] {
        let id = word.uid
        let descriptor = FetchDescriptor<Confusion>(
            predicate: #Predicate { $0.aID == id || $0.bID == id },
            sortBy: [SortDescriptor(\.count, order: .reverse)]
        )
        let list = (try? context.fetch(descriptor)) ?? []
        return list.map { $0.aID == id ? $0.bID : $0.aID }
    }

    /// 単語を消したときに関係する混同ペアも消す
    static func removeAll(for word: Word, in context: ModelContext) {
        let id = word.uid
        let descriptor = FetchDescriptor<Confusion>(predicate: #Predicate { $0.aID == id || $0.bID == id })
        for c in (try? context.fetch(descriptor)) ?? [] {
            context.delete(c)
        }
    }

    static func delete(_ word: Word, in context: ModelContext) {
        removeAll(for: word, in: context)
        context.delete(word)
    }
}

/// 発音（端末の読み上げ）
final class Speaker {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()

    func speak(_ text: String, rate: Float = 0.45) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = rate
        synth.speak(u)
    }
}

/// 設定キー
enum Pref {
    static let appearance = "appearance"        // 0:端末 1:ライト 2:ダーク
    static let newPerDay = "newPerDay"          // テスト日なしの1日の新出数
    static let hesitation = "hesitation"        // 迷い判定
    static let autoSpeak = "autoSpeak"          // 英語を自動で読み上げ
    static let lastMode = "lastMode"
    static let lastDirection = "lastDirection"
    static let lastOrder = "lastOrder"
    static let lastCount = "lastCount"
    static let lastSource = "lastSource"
    static let studyDays = "studyDays"
    static let customTokens = "customTokens"
    static let dailyStats = "dailyStats"
}

extension Date {
    var shortJP: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d(E)"
        return f.string(from: self)
    }
}

/// 連続学習日数
enum Streak {
    private static var formatter: DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    static func markToday() {
        let d = UserDefaults.standard
        var days = (d.string(forKey: Pref.studyDays) ?? "").split(separator: ",").map(String.init)
        let today = formatter.string(from: Date())
        guard days.last != today else { return }
        days.append(today)
        if days.count > 400 { days.removeFirst(days.count - 400) }
        d.set(days.joined(separator: ","), forKey: Pref.studyDays)
    }

    /// 今日（まだなら昨日）から数えた連続日数
    static func current(from stored: String) -> Int {
        let set = Set(stored.split(separator: ",").map(String.init))
        guard !set.isEmpty else { return 0 }
        let cal = Calendar.current
        var day = Date()
        if !set.contains(formatter.string(from: day)) {
            guard let y = cal.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = y
        }
        var count = 0
        while set.contains(formatter.string(from: day)) {
            count += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }

    static func studiedToday(_ stored: String) -> Bool {
        stored.split(separator: ",").last.map(String.init) == formatter.string(from: Date())
    }
}

/// 古いデータの変換
enum Migration {
    /// 「後ろに続く語」（followers）を英語の文中の〔 〕に移す
    static func run(_ context: ModelContext) {
        let words = (try? context.fetch(FetchDescriptor<Word>())) ?? []
        for w in words where !w.followers.isEmpty {
            w.english = ([w.english] + w.followers.map(Tokens.wrap)).joined(separator: " ")
            w.followers = []
        }
    }
}

/// 日ごとの学習記録（カレンダー・グラフ用）
struct DayStat: Codable {
    var answered = 0
    var correct = 0
}

enum StudyStats {
    static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func load(_ stored: String? = nil) -> [String: DayStat] {
        let raw = stored ?? UserDefaults.standard.string(forKey: Pref.dailyStats) ?? ""
        guard let data = raw.data(using: .utf8),
              let dict = try? JSONDecoder().decode([String: DayStat].self, from: data) else { return [:] }
        return dict
    }

    static func record(correct: Bool, on date: Date = Date()) {
        var dict = load()
        let key = dayKey(date)
        var stat = dict[key] ?? DayStat()
        stat.answered += 1
        if correct { stat.correct += 1 }
        dict[key] = stat
        if let data = try? JSONEncoder().encode(dict), let s = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: Pref.dailyStats)
        }
    }

    /// これまでの最長連続日数
    static func bestStreak(_ dict: [String: DayStat]) -> Int {
        let cal = Calendar.current
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        let days = dict.filter { $0.value.answered > 0 }.keys.compactMap { f.date(from: $0) }.sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in days {
            if let p = prev, let next = cal.date(byAdding: .day, value: 1, to: p), cal.isDate(next, inSameDayAs: d) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            prev = d
        }
        return best
    }
}

/// 例文の穴埋め
enum Cloze {
    struct Blank {
        let before: String
        let answer: String
        let after: String
    }

    /// 例文の中から単語（活用形も）を探して空欄にする
    static func make(for word: Word) -> Blank? {
        let example = word.example
        guard !example.isEmpty else { return nil }
        let target = word.answerEnglish.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty else { return nil }

        // そのまま含まれている
        if let r = example.range(of: target, options: [.caseInsensitive, .diacriticInsensitive]) {
            return Blank(before: String(example[..<r.lowerBound]), answer: String(example[r]), after: String(example[r.upperBound...]))
        }
        // 1語なら活用形（decide → decided, study → studies）を探す
        guard !target.contains(" ") else { return nil }
        let lower = target.lowercased()
        var stem = lower
        if stem.hasSuffix("e") || stem.hasSuffix("y") { stem.removeLast() }
        guard stem.count >= 3 else { return nil }
        var result: Blank?
        example.enumerateSubstrings(in: example.startIndex..<example.endIndex, options: .byWords) { sub, range, _, stop in
            guard let sub else { return }
            let w = sub.lowercased()
            if w.hasPrefix(stem) && w.count <= lower.count + 4 {
                result = Blank(before: String(example[..<range.lowerBound]), answer: sub, after: String(example[range.upperBound...]))
                stop = true
            }
        }
        return result
    }
}
