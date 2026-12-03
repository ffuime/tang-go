import Foundation
import SwiftData

enum Grade: Int, Codable {
    case forgot = 0
    case unsure = 1
    case know = 2

    var label: String {
        switch self {
        case .forgot: return "わからない"
        case .unsure: return "あやしい"
        case .know: return "わかる"
        }
    }
}

/// 復習間隔の計算
enum SRS {
    /// level ごとの次回までの日数
    static let intervals = [0, 1, 2, 4, 7, 15]
    static let masteredLevel = 3

    static var calendar: Calendar { Calendar.current }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func endOfToday(_ now: Date = Date()) -> Date {
        calendar.date(byAdding: .day, value: 1, to: startOfDay(now)) ?? now
    }

    static func apply(_ grade: Grade, to word: Word, now: Date = Date()) {
        if !word.studied {
            word.studied = true
            word.firstStudiedAt = now
        }
        word.lastReviewed = now

        let days: Int
        switch grade {
        case .know:
            word.level = min(word.level + 1, intervals.count - 1)
            word.correctCount += 1
            days = intervals[word.level]
        case .unsure:
            word.hesitantCount += 1
            word.level = max(word.level - 1, 0)
            days = 1
        case .forgot:
            word.wrongCount += 1
            word.level = 0
            days = 0
        }

        var due = days == 0 ? now : (calendar.date(byAdding: .day, value: days, to: startOfDay(now)) ?? now)

        // テスト前日までには必ずもう一度出す
        if let test = word.deck?.testDate {
            let testDay = startOfDay(test)
            if let dayBefore = calendar.date(byAdding: .day, value: -1, to: testDay),
               dayBefore > startOfDay(now), due > dayBefore {
                due = dayBefore
            }
        }
        word.nextDue = due
    }

    /// テスト日までの日数（今日が0）。テスト日なしなら nil
    static func daysUntil(_ date: Date?, now: Date = Date()) -> Int? {
        guard let date else { return nil }
        return calendar.dateComponents([.day], from: startOfDay(now), to: startOfDay(date)).day
    }
}

/// 「今日の分」の計算（逆算ノルマ）
struct DailyPlan {
    var due: [Word]
    var new: [Word]
    var newQuota: Int
    var introducedToday: Int

    var words: [Word] { due + new }
    var count: Int { due.count + new.count }

    static func make(for deck: Deck, defaultNewPerDay: Int, now: Date = Date()) -> DailyPlan {
        // アーカイブしたフォルダと「覚えた」にした単語は出さない
        let active = deck.archived ? [] : deck.words.filter { !$0.suspended }
        let end = SRS.endOfToday(now)
        let today = SRS.startOfDay(now)

        let due = active
            .filter { $0.studied && $0.nextDue < end }
            .sorted { $0.nextDue < $1.nextDue }

        let unseen = active
            .filter { !$0.studied }
            .sorted { $0.createdAt < $1.createdAt }

        let introducedToday = active.filter {
            guard let f = $0.firstStudiedAt else { return false }
            return f >= today
        }.count

        let quota: Int
        if let days = SRS.daysUntil(deck.testDate, now: now) {
            // 今日の時点で残っている新出（今日すでに始めた分も含める）
            let pool = unseen.count + introducedToday
            if days <= 1 {
                // 前日・当日・過ぎている → 全部
                quota = pool
            } else {
                // テスト前日は総復習に使うので、それまでの日数で割る
                let studyDays = days - 1
                quota = Int((Double(pool) / Double(studyDays)).rounded(.up))
            }
        } else {
            quota = defaultNewPerDay
        }

        let remaining = max(0, quota - introducedToday)
        return DailyPlan(due: due, new: Array(unseen.prefix(remaining)), newQuota: quota, introducedToday: introducedToday)
    }
}
