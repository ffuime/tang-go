import Foundation

/// 教科ごとの呼び方と項目
enum Subject {
    static let all = ["英語", "古文", "漢文", "国語", "社会", "理科", "数学", "その他"]

    static func isEnglish(_ s: String?) -> Bool {
        guard let s, !s.isEmpty else { return true }
        return s == "英語"
    }

    /// 表と裏の呼び方
    static func labels(_ s: String?) -> (front: String, back: String) {
        switch s ?? "英語" {
        case "英語": return ("英語", "意味")
        case "古文": return ("古語", "意味")
        case "漢文": return ("語句", "意味")
        case "国語": return ("語句", "意味・読み")
        case "社会": return ("用語", "説明")
        case "理科": return ("用語", "説明")
        case "数学": return ("問い", "答え")
        default: return ("表", "裏")
        }
    }

    /// 品詞の代わりに付ける項目
    static func tags(_ s: String?) -> [String] {
        switch s ?? "英語" {
        case "英語": return ["名", "動", "形", "副", "前", "接", "熟"]
        case "古文": return ["名", "動", "形", "形動", "副", "助動", "助", "連体"]
        case "漢文": return ["句法", "再読", "語", "故事"]
        case "国語": return ["漢字", "語句", "慣用句", "四字熟語", "文学史"]
        case "社会": return ["人物", "出来事", "年代", "用語", "地名"]
        case "理科": return ["用語", "公式", "単位", "実験", "物質"]
        case "数学": return ["公式", "定理", "用語", "解法"]
        default: return ["A", "B", "C"]
        }
    }

    static func tagTitle(_ s: String?) -> String {
        isEnglish(s) || s == "古文" ? "品詞" : "分類"
    }

    static func defaultIcon(_ s: String) -> String {
        switch s {
        case "英語": return "character.book.closed.fill"
        case "古文", "漢文": return "scroll.fill"
        case "国語": return "book.closed.fill"
        case "社会": return "globe.asia.australia.fill"
        case "理科": return "atom"
        case "数学": return "function"
        default: return "folder.fill"
        }
    }

    /// テスト範囲ノートの教科名から合いそうな教科を選ぶ
    static func guess(from name: String) -> String {
        if name.contains("英") { return "英語" }
        if name.contains("古") { return "古文" }
        if name.contains("漢文") { return "漢文" }
        if name.contains("国") || name.contains("現") { return "国語" }
        if ["社会", "歴史", "地理", "公民", "日本史", "世界史", "政治"].contains(where: { name.contains($0) }) { return "社会" }
        if ["理科", "物理", "化学", "生物", "地学"].contains(where: { name.contains($0) }) { return "理科" }
        if name.contains("数") { return "数学" }
        return "その他"
    }

    static func directionTitle(_ d: Direction, subject: String?) -> String {
        if isEnglish(subject) { return d.title }
        let l = labels(subject)
        return d == .enToJa ? "\(l.front) → \(l.back)" : "\(l.back) → \(l.front)"
    }
}

extension Word {
    var subject: String { deck?.subject ?? "英語" }
    var isEnglish: Bool { Subject.isEnglish(deck?.subject) }
}
