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

    func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = 0.45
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
}

extension Date {
    var shortJP: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d(E)"
        return f.string(from: self)
    }
}
