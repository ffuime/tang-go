import Foundation

enum TextUtils {
    /// 英語の答え合わせ用に整える
    static func normalizeEnglish(_ s: String) -> String {
        var t = Tokens.strip(s).lowercased()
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
        var t = Tokens.strip(s).trimmingCharacters(in: .whitespacesAndNewlines)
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
        // 〔do〕しなければならない → 「doしなければならない」と書いても正解
        if Tokens.contains(meaning) {
            let inlined = normalizeMeaning(Tokens.inline(meaning, asciiOnly: false))
            if !inlined.isEmpty { result.append(inlined) }
        }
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

            var p1 = ""
            var p2 = ""
            if let r = line.range(of: "\t") {
                p1 = String(line[..<r.lowerBound])
                p2 = String(line[r.upperBound...])
            } else if let first = line.first, !first.isASCII {
                // 日本語が先（例：りんご apple）→ 後ろの英語部分を切り出す
                if let idx = englishSuffixStart(line) {
                    p1 = String(line[..<idx])
                    p2 = String(line[idx...])
                } else {
                    p1 = line
                }
            } else if let idx = line.firstIndex(where: { !$0.isASCII }) {
                p1 = String(line[..<idx])
                p2 = String(line[idx...])
            } else if let r = line.range(of: ",") {
                p1 = String(line[..<r.lowerBound])
                p2 = String(line[r.upperBound...])
            } else {
                p1 = line
            }
            let trimSet = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",:：-–—=＝、，"))
            p1 = p1.trimmingCharacters(in: trimSet)
            p2 = p2.trimmingCharacters(in: trimSet)

            // どちらが英語か判定（日本語が含まれている方を意味にする）
            var en = p1
            var ja = p2
            if hasNonASCII(p1) && !hasNonASCII(p2) {
                en = p2
                ja = p1
            } else if p2.isEmpty && hasNonASCII(p1) {
                en = ""
                ja = p1
            }
            return ParsedLine(english: en, meaning: ja, raw: rawLine)
        }
    }

    private static func hasNonASCII(_ s: String) -> Bool {
        s.contains { !$0.isASCII }
    }

    /// 末尾に続く英語（ASCII）部分の開始位置。英字を含まなければ nil
    private static func englishSuffixStart(_ line: String) -> String.Index? {
        var idx = line.endIndex
        while idx > line.startIndex {
            let prev = line.index(before: idx)
            if line[prev].isASCII { idx = prev } else { break }
        }
        guard idx < line.endIndex else { return nil }
        // 先頭の区切り記号や空白は飛ばす
        var start = idx
        while start < line.endIndex, !(line[start].isLetter) {
            start = line.index(after: start)
        }
        guard start < line.endIndex else { return nil }
        return idx
    }

    /// 書き取りで正解にするつづり（〔 〕の語は書いても書かなくてもよい）
    static func acceptableSpellings(for word: Word) -> Set<String> {
        var set: Set<String> = [normalizeEnglish(word.english)]
        if Tokens.contains(word.english) {
            set.insert(normalizeEnglish(Tokens.inline(word.english, asciiOnly: true)))
        }
        // 「~」「…」で書かれていても許す
        let base = normalizeEnglish(word.english)
        set.insert(normalizeEnglish(base.replacingOccurrences(of: "~", with: "").replacingOccurrences(of: "…", with: "")))
        return set
    }

    /// 並び替え用のパーツ（熟語なら単語、1語なら文字）
    static func arrangeTokens(_ english: String) -> (tokens: [String], separator: String) {
        let trimmed = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if words.count > 1 {
            return (words, " ")
        }
        return (trimmed.map { String($0) }, "")
    }

    /// 英語以外：「表<区切り>裏」を読み取る（タブ → コロン → ダッシュ → 最初の空白）
    static func parseBulkGeneric(_ text: String) -> [ParsedLine] {
        text.components(separatedBy: .newlines).compactMap { rawLine in
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { return nil }
            line = stripNumbering(line)
            var front = line
            var back = ""
            for sep in ["\t", "：", ":", " - ", "－", "=", "＝", "…"] {
                if let r = line.range(of: sep) {
                    front = String(line[..<r.lowerBound])
                    back = String(line[r.upperBound...])
                    break
                }
            }
            if back.isEmpty, let r = line.rangeOfCharacter(from: CharacterSet(charactersIn: " 　,，")) {
                front = String(line[..<r.lowerBound])
                back = String(line[r.upperBound...])
            }
            let trimSet = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "　,，、"))
            return ParsedLine(english: front.trimmingCharacters(in: trimSet), meaning: back.trimmingCharacters(in: trimSet), raw: rawLine)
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

/// 単語や意味の中に入れる語（例：have to 〔do〕、〔do〕しなければならない）
enum Tokens {
    static let open: Character = "〔"
    static let close: Character = "〕"

    static func wrap(_ t: String) -> String { "〔\(t)〕" }

    static func contains(_ s: String) -> Bool {
        s.contains(open) && s.contains(close)
    }

    struct Segment {
        let text: String
        let isToken: Bool
    }

    static func segments(_ s: String) -> [Segment] {
        var result: [Segment] = []
        var buffer = ""
        var inToken = false
        for c in s {
            if c == open && !inToken {
                if !buffer.isEmpty { result.append(Segment(text: buffer, isToken: false)) }
                buffer = ""
                inToken = true
            } else if c == close && inToken {
                result.append(Segment(text: buffer, isToken: true))
                buffer = ""
                inToken = false
            } else {
                buffer.append(c)
            }
        }
        if !buffer.isEmpty {
            result.append(Segment(text: inToken ? String(open) + buffer : buffer, isToken: false))
        }
        return result
    }

    /// 〔 〕の部分を消す（答え合わせ用）
    static func strip(_ s: String) -> String {
        guard contains(s) else { return s }
        let plain = segments(s).filter { !$0.isToken }.map(\.text).joined()
        return plain.split(whereSeparator: { $0 == " " }).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// 〔 〕を外して中身をそのまま入れる（読み上げ・翻訳用）
    static func inline(_ s: String, asciiOnly: Bool) -> String {
        guard contains(s) else { return s }
        let joined = segments(s).map { seg -> String in
            if seg.isToken && asciiOnly && !seg.text.allSatisfy(\.isASCII) { return "" }
            return seg.text
        }.joined()
        return joined.split(whereSeparator: { $0 == " " }).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

extension Tokens {
    private static let doFamily: Set<String> = ["do", "doing", "done"]

    private static func regexReplace(_ s: String, _ pattern: String, _ template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        return re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }

    private static func matches(_ s: String, _ pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
            Range(m.range(at: 1), in: s).map { String(s[$0]) }
        }
    }

    /// 「cannot but do」「rob 人 of 物」「doせざるを得ない」の do・〜・人・物・A・B・S・V などを〔 〕にする（one's はそのまま）
    /// 書き取りや並び替えでは〔 〕の語を書かなくてよくなる
    static func autoWrap(english: String, meaning: String) -> (english: String, meaning: String) {
        guard !contains(english), !contains(meaning) else { return (english, meaning) }
        var en = english
        var wrapped = Set<String>()

        // 〜（~）
        if en.range(of: "[~〜～]", options: .regularExpression) != nil {
            en = regexReplace(en, "[~〜～]", "〔〜〕")
            wrapped.insert("〜")
        }

        // 英語の置き換え語。do / doing / done は先頭にあるとき（do away with など）は本物の動詞なのでそのまま
        // do / doing / done は最後の語か、後ろが〜・人・物・A・B のときだけ（have nothing to do with などは本物の動詞）
        let asciiPattern = "(?<![A-Za-z'’])(do|doing|done|S|V|A|B)(?![A-Za-z'’])"
        let placeholders: Set<String> = ["〔〜〕", "人", "物", "A", "B"]
        let words = en.split(separator: " ").map(String.init)
        var rebuilt: [String] = []
        for (i, w) in words.enumerated() {
            let found = matches(w, asciiPattern)
            let isLast = i == words.count - 1
            let nextIsPlaceholder = i + 1 < words.count && placeholders.contains(words[i + 1])
            let doOK = i > 0 && (isLast || nextIsPlaceholder)
            if let t = found.first, !doFamily.contains(t) || doOK {
                rebuilt.append(regexReplace(w, asciiPattern, "〔$1〕"))
                wrapped.insert(t)
            } else {
                rebuilt.append(w)
            }
        }
        en = rebuilt.joined(separator: " ")

        // 日本語の置き換え語（単独で書かれているときだけ）
        for t in ["人", "物", "名詞", "形容詞", "副詞", "動詞", "数字"] {
            let pattern = "(^|\\s)\(t)(?=\\s|$)"
            if en.range(of: pattern, options: .regularExpression) != nil {
                en = regexReplace(en, pattern, "$1〔\(t)〕")
                wrapped.insert(t)
            }
        }

        // 意味の側は、英語で〔 〕にした語だけ
        var ja = meaning
        if wrapped.contains("〜") {
            ja = regexReplace(ja, "[~〜～]", "〔〜〕")
        }
        let asciiTargets = wrapped.filter { $0.allSatisfy(\.isASCII) }
        let jaAscii = asciiTargets.contains(where: { doFamily.contains($0) }) ? asciiTargets.union(doFamily) : asciiTargets
        if !jaAscii.isEmpty {
            let alt = jaAscii.sorted { $0.count > $1.count }.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
            ja = regexReplace(ja, "(?<![A-Za-z'’])(\(alt))(?![A-Za-z'’])", "〔$1〕")
        }
        for t in ["人", "物"] where wrapped.contains(t) {
            if let r = ja.range(of: t) {
                ja.replaceSubrange(r, with: "〔\(t)〕")
            }
        }
        return (en, ja)
    }
}

extension Word {
    /// 答えるときの英語（〔 〕なし）
    var answerEnglish: String { Tokens.strip(english) }
    /// 読み上げ用の英語
    var spokenEnglish: String { Tokens.inline(english, asciiOnly: true) }
}
