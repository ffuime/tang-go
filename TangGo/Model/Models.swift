import Foundation
import SwiftData

/// 単語帳（例：「教科書 Lesson 3」）
@Model
final class Deck {
    var name: String = ""
    var createdAt: Date = Date()
    /// テスト日（あれば逆算ノルマに使う）
    var testDate: Date?
    /// フォルダの色（Palette の番号）
    var colorIndex: Int = 0
    /// フォルダのアイコン（SF Symbols の名前）
    var iconName: String = "folder.fill"
    /// ピン留め・アーカイブ・並び順
    var pinned: Bool = false
    var archived: Bool = false
    var sortIndex: Double = 0
    /// 教科（英語以外のフォルダも作れる）
    var subject: String = "英語"
    /// テスト範囲ノートから取り込んだ範囲（1行ずつ。先頭が ☑ なら完了）
    var rangeNote: String = ""
    @Relationship(deleteRule: .cascade, inverse: \Word.deck)
    var words: [Word] = []

    init(name: String, testDate: Date? = nil, colorIndex: Int = 0) {
        self.name = name
        self.testDate = testDate
        self.colorIndex = colorIndex
        self.createdAt = Date()
    }
}

/// 1つの単語
@Model
final class Word {
    var uid: UUID = UUID()
    var english: String = ""
    var meaning: String = ""
    var partOfSpeech: String = ""
    var example: String = ""
    var memo: String = ""
    /// 後ろに続く語（例：have to → do）。書き取りでは書かなくてよい
    var followers: [String] = []
    var createdAt: Date = Date()

    /// 苦手マーク
    var flagged: Bool = false
    /// 覚えたので出題しない
    var suspended: Bool = false
    /// 文として覚える（本文・構文など）
    var isSentence: Bool = false
    /// 関連語（"種類|UUID" の形）
    var relations: [String] = []

    // MARK: 学習状況
    /// 0〜5。3以上で「覚えた」
    var level: Int = 0
    /// 1回でも学習したか
    var studied: Bool = false
    /// 初めて学習した日時（その日の新出ノルマ計算用）
    var firstStudiedAt: Date?
    var nextDue: Date = Date()
    var lastReviewed: Date?

    var correctCount: Int = 0
    var wrongCount: Int = 0
    /// 正解したけど迷った・「あやしい」と答えた回数
    var hesitantCount: Int = 0
    /// スペルの惜しいミスの回数
    var nearMissCount: Int = 0

    var deck: Deck?

    init(english: String, meaning: String, partOfSpeech: String = "", example: String = "", memo: String = "", deck: Deck? = nil) {
        self.uid = UUID()
        self.english = english
        self.meaning = meaning
        self.partOfSpeech = partOfSpeech
        self.example = example
        self.memo = memo
        self.createdAt = Date()
        self.deck = deck
    }

    var isMastered: Bool { suspended || level >= SRS.masteredLevel }

    var attempts: Int { correctCount + wrongCount }

    /// 正答率（未挑戦なら nil）
    var accuracy: Double? {
        attempts == 0 ? nil : Double(correctCount) / Double(attempts)
    }
}

/// 混同ペア（間違えて選んだ・書いた組み合わせ）
@Model
final class Confusion {
    var aID: UUID = UUID()
    var bID: UUID = UUID()
    var count: Int = 0
    var lastAt: Date = Date()

    init(aID: UUID, bID: UUID) {
        self.aID = aID
        self.bID = bID
        self.count = 0
        self.lastAt = Date()
    }
}
