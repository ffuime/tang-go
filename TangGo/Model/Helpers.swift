import Foundation
import SwiftData
import AVFoundation
import SwiftUI
import Observation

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

    /// 設定の速さ（0.1〜0.6）
    static var normalRate: Float {
        let v = UserDefaults.standard.object(forKey: Pref.speechRate) as? Double ?? 0.45
        return Float(v)
    }

    /// ゆっくり（設定の速さの6割）
    static var slowRate: Float { max(0.08, normalRate * 0.6) }

    static var voice: AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: Pref.voiceID), !id.isEmpty,
           let v = AVSpeechSynthesisVoice(identifier: id) {
            return v
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    /// 選べる英語の声
    static var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.language, $0.name) < ($1.language, $1.name) }
    }

    static func regionName(_ language: String) -> String {
        switch language {
        case "en-US": return "アメリカ"
        case "en-GB": return "イギリス"
        case "en-AU": return "オーストラリア"
        case "en-IE": return "アイルランド"
        case "en-IN": return "インド"
        case "en-ZA": return "南アフリカ"
        case "en-CA": return "カナダ"
        case "en-NZ": return "ニュージーランド"
        case "en-SG": return "シンガポール"
        default: return language
        }
    }

    func speak(_ text: String, rate: Float? = nil, voice: AVSpeechSynthesisVoice? = nil) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        // 日本語が入っていれば日本語の声で読む（英語以外の教科）
        let isJapanese = text.contains { !$0.isASCII && ($0.isLetter || $0.isNumber) }
        u.voice = isJapanese ? AVSpeechSynthesisVoice(language: "ja-JP") : (voice ?? Self.voice)
        u.rate = rate ?? Self.normalRate
        synth.speak(u)
    }

    func speakSlow(_ text: String) {
        speak(text, rate: Self.slowRate)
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
    static let dailyGoal = "dailyGoal"
    static let speechRate = "speechRate"
    static let voiceID = "voiceID"
    static let accentIndex = "accentIndex"
    static let textSize = "textSize"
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

    /// 1問戻したときに記録を取り消す
    static func unrecord(correct: Bool, on date: Date = Date()) {
        var dict = load()
        let key = dayKey(date)
        guard var stat = dict[key], stat.answered > 0 else { return }
        stat.answered -= 1
        if correct { stat.correct = max(0, stat.correct - 1) }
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
        // 文として覚えるものは、文そのものの1語を空欄にする
        if word.isSentence {
            let sentence = word.answerEnglish
            var ranges: [Range<String.Index>] = []
            sentence.enumerateSubstrings(in: sentence.startIndex..<sentence.endIndex, options: .byWords) { sub, range, _, _ in
                if let sub, sub.count >= 4 { ranges.append(range) }
            }
            if ranges.isEmpty {
                sentence.enumerateSubstrings(in: sentence.startIndex..<sentence.endIndex, options: .byWords) { _, range, _, _ in
                    ranges.append(range)
                }
            }
            guard !ranges.isEmpty else { return nil }
            let seed = word.uid.uuidString.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
            let r = ranges[seed % ranges.count]
            return Blank(before: String(sentence[..<r.lowerBound]), answer: String(sentence[r]), after: String(sentence[r.upperBound...]))
        }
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

/// アクセントカラーと文字サイズ
@Observable
final class Theme {
    static let shared = Theme()

    static let accentChoices: [(name: String, color: Color)] = [
        ("ブルー", Color("AccentColor")), ("インディゴ", .indigo), ("パープル", .purple), ("ピンク", .pink),
        ("レッド", .red), ("オレンジ", .orange), ("グリーン", .green), ("ミント", .mint), ("ティール", .teal), ("ブラウン", .brown)
    ]

    static let textSizes: [(name: String, size: DynamicTypeSize)] = [
        ("小", .medium), ("標準", .large), ("大", .xLarge), ("特大", .xxLarge)
    ]

    var accentIndex: Int {
        didSet { UserDefaults.standard.set(accentIndex, forKey: Pref.accentIndex) }
    }
    var textSizeIndex: Int {
        didSet { UserDefaults.standard.set(textSizeIndex, forKey: Pref.textSize) }
    }

    private init() {
        accentIndex = UserDefaults.standard.integer(forKey: Pref.accentIndex)
        textSizeIndex = UserDefaults.standard.object(forKey: Pref.textSize) as? Int ?? 1
    }

    var accent: Color {
        Theme.accentChoices.indices.contains(accentIndex) ? Theme.accentChoices[accentIndex].color : Theme.accentChoices[0].color
    }

    var dynamicType: DynamicTypeSize {
        Theme.textSizes.indices.contains(textSizeIndex) ? Theme.textSizes[textSizeIndex].size : .large
    }
}

extension Color {
    /// 設定で選んだアクセントカラー
    static var appAccent: Color { Theme.shared.accent }
}

/// 関連語（派生語・類義語・反意語・関連）
enum RelationKind: String, CaseIterable, Identifiable {
    case derived, synonym, antonym, related
    var id: String { rawValue }
    var short: String {
        switch self {
        case .derived: return "派"
        case .synonym: return "類"
        case .antonym: return "反"
        case .related: return "関"
        }
    }
    var title: String {
        switch self {
        case .derived: return "派生語"
        case .synonym: return "類義語"
        case .antonym: return "反意語"
        case .related: return "関連語"
        }
    }
    var color: Color {
        switch self {
        case .derived: return .indigo
        case .synonym: return .green
        case .antonym: return .red
        case .related: return .gray
        }
    }
}

enum Relations {
    static func entries(_ w: Word) -> [(RelationKind, UUID)] {
        w.relations.compactMap { s in
            let parts = s.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2, let k = RelationKind(rawValue: parts[0]), let id = UUID(uuidString: parts[1]) else { return nil }
            return (k, id)
        }
    }

    /// 両方の単語に関連をつける
    static func link(_ a: Word, _ b: Word, kind: RelationKind) {
        guard a.uid != b.uid else { return }
        unlink(a, b)
        a.relations.append("\(kind.rawValue)|\(b.uid.uuidString)")
        b.relations.append("\(kind.rawValue)|\(a.uid.uuidString)")
    }

    static func unlink(_ a: Word, _ b: Word) {
        a.relations.removeAll { $0.hasSuffix(b.uid.uuidString) }
        b.relations.removeAll { $0.hasSuffix(a.uid.uuidString) }
    }

    static func resolve(_ w: Word, in context: ModelContext) -> [(RelationKind, Word)] {
        let list = entries(w)
        guard !list.isEmpty else { return [] }
        let ids = list.map { $0.1 }
        let descriptor = FetchDescriptor<Word>(predicate: #Predicate { ids.contains($0.uid) })
        let words = (try? context.fetch(descriptor)) ?? []
        let byID = Dictionary(words.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
        return list.compactMap { k, id in byID[id].map { (k, $0) } }
    }
}
