import Foundation

enum TextUtils {
    /// 英語の答え合わせ用に整える
    static func normalizeEnglish(_ s: String) -> String {
        var t = s.lowercased()
        t = t.replacingOccurrences(of: "’", with: "'")
        t = t.replacingOccurrences(of: "‘", with: "'")
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        // 末尾のピリオドは無視
        while t.hasSuffix(".") { t.removeLast() }
        return t
    }

    /// 日本語の意味の答え合わせ用に整える
    static func normalizeMeaning(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? t
        let remove: Set<Character> = [" ", "　", "～", "~", "〜", "。", "．"]
        t.removeAll { remove.contains($0) }
        return t.lowercased()
    }

    /// 意味を「、」「,」「/」「;」で分けた候補
    static func meaningVariants(_ meaning: String) -> [String] {
        let seps: Set<Character> = ["、", ",", "，", "/", "／", ";", "；", "・"]
        // （動）などのカッコ書きは外す
        var base = meaning
        for (open, close) in [("(", ")"), ("（", "）"), ("[", "]"), ("【", "】")] {
            while let r1 = base.range(of: open), let r2 = base.range(of: close, range: r1.upperBound..<base.endIndex) {
                base.removeSubrange(r1.lowerBound..<r2.upperBound)
            }
        }
        let parts = base.split(whereSeparator: { seps.contains($0) }).map { normalizeMeaning(String($0)) }
        var result = parts.filter { !$0.isEmpty }
        let whole = normalizeMeaning(meaning)
        if !whole.isEmpty { result.append(whole) }
        let stripped = normalizeMeaning(base)
        if !stripped.isEmpty { result.append(stripped) }
        return result
    }

    /// 隣同士の入れ替えも1回と数える編集距離
    static func editDistance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        let n = x.count, m = y.count
        if n == 0 { return m }
        if m == 0 { return n }
        var d = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { d[i][0] = i }
        for j in 0...m { d[0][j] = j }
        for i in 1...n {
            for j in 1...m {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if i > 1, j > 1, x[i - 1] == y[j - 2], x[i - 2] == y[j - 1] {
                    d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1)
                }
            }
        }
        return d[n][m]
    }

    /// スペルの「惜しい」判定
    static func isNearMiss(typed: String, answer: String) -> Bool {
        let t = normalizeEnglish(typed), a = normalizeEnglish(answer)
        guard !t.isEmpty, t != a else { return false }
        let dist = editDistance(t, a)
        let limit = a.count <= 5 ? 1 : 2
        return dist <= limit
    }

    struct Marked: Identifiable {
        let id: Int
        let char: Character
        let ok: Bool
    }

    /// 正解のつづりのうち、間違えた文字に印をつける
    static func markAnswer(typed: String, answer: String) -> [Marked] {
        let x = Array(normalizeEnglish(typed))
        let yRaw = Array(answer.trimmingCharacters(in: .whitespacesAndNewlines))
        let y = yRaw.map { Character($0.lowercased()) }
        let n = x.count, m = y.count
        var d = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { d[i][0] = i }
        for j in 0...m { d[0][j] = j }
        if n > 0 && m > 0 {
            for i in 1...n {
                for j in 1...m {
                    let cost = x[i - 1] == y[j - 1] ? 0 : 1
                    d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                }
            }
        }
        // 後ろからたどって、正解側の各文字が一致したか調べる
        var ok = Array(repeating: false, count: m)
        var i = n, j = m
        while i > 0 || j > 0 {
            if i > 0, j > 0, x[i - 1] == y[j - 1], d[i][j] == d[i - 1][j - 1] {
                ok[j - 1] = true
                i -= 1; j -= 1
            } else if i > 0, j > 0, d[i][j] == d[i - 1][j - 1] + 1 {
                i -= 1; j -= 1
            } else if j > 0, d[i][j] == d[i][j - 1] + 1 {
                j -= 1
            } else {
                i -= 1
            }
        }
        return yRaw.enumerated().map { Marked(id: $0.offset, char: $0.element, ok: ok[$0.offset] || $0.element == " ") }
    }

    // MARK: まとめ登録

    struct ParsedLine: Identifiable {
        let id = UUID()
        var english: String
        var meaning: String
        var raw: String
        var isValid: Bool { !english.isEmpty && !meaning.isEmpty }
    }

    /// 「apple りんご」「apple, りんご」「apple<Tab>りんご」などを読み取る
    static func parseBulk(_ text: String) -> [ParsedLine] {
        text.components(separatedBy: .newlines).compactMap { rawLine in
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { return nil }
            line = stripNumbering(line)

            var en = ""
            var ja = ""
            if let r = line.range(of: "\t") {
                en = String(line[..<r.lowerBound])
                ja = String(line[r.upperBound...])
            } else if let idx = line.firstIndex(where: { !$0.isASCII }) {
                en = String(line[..<idx])
                ja = String(line[idx...])
            } else if let r = line.range(of: ",") {
                en = String(line[..<r.lowerBound])
                ja = String(line[r.upperBound...])
            } else {
                en = line
            }
            let trimSet = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",:：-–—=＝、"))
            en = en.trimmingCharacters(in: trimSet)
            ja = ja.trimmingCharacters(in: trimSet)
            return ParsedLine(english: en, meaning: ja, raw: rawLine)
        }
    }

    /// 行頭の「1.」「12)」「③」などを外す
    private static func stripNumbering(_ line: String) -> String {
        var s = Substring(line)
        let circled = "①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳"
        if let f = s.first, circled.contains(f) {
            s = s.dropFirst()
            return s.trimmingCharacters(in: .whitespaces)
        }
        var digits = 0
        for c in s { if c.isNumber && c.isASCII { digits += 1 } else { break } }
        guard digits > 0 else { return line }
        let rest = s.dropFirst(digits)
        if let f = rest.first, [".", ")", "．", "）", " ", "\t", "、"].contains(f) {
            return rest.dropFirst().trimmingCharacters(in: .whitespaces)
        }
        return line
    }
}
