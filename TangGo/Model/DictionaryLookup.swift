import Foundation
import NaturalLanguage

/// 品詞と例文の候補を探す
/// 品詞は端末内の言語解析、例文は無料の英英辞書（dictionaryapi.dev、通信が必要）から
enum DictionaryLookup {
    struct Result: Equatable {
        var partOfSpeech: String = ""
        var example: String = ""
    }

    private static var cache: [String: Result] = [:]

    /// 端末内だけで品詞を推定する
    static func guessPartOfSpeech(_ term: String) -> String {
        let t = term.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return "" }
        if t.split(separator: " ").count > 1 { return "熟" }
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = t
        let (tag, _) = tagger.tag(at: t.startIndex, unit: .word, scheme: .lexicalClass)
        switch tag {
        case .noun?, .pronoun?: return "名"
        case .verb?: return "動"
        case .adjective?: return "形"
        case .adverb?: return "副"
        case .preposition?: return "前"
        case .conjunction?: return "接"
        default: return ""
        }
    }

    private static func japanesePOS(_ english: String) -> String {
        switch english.lowercased() {
        case "noun", "pronoun": return "名"
        case "verb": return "動"
        case "adjective": return "形"
        case "adverb": return "副"
        case "preposition": return "前"
        case "conjunction": return "接"
        default: return ""
        }
    }

    private struct Entry: Decodable {
        struct Meaning: Decodable {
            struct Definition: Decodable {
                let example: String?
            }
            let partOfSpeech: String?
            let definitions: [Definition]?
        }
        let meanings: [Meaning]?
    }

    /// 品詞と例文の候補。通信できなければ品詞だけ
    static func lookup(_ term: String) async -> Result {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !t.isEmpty else { return Result() }
        if let c = cache[t] { return c }

        var result = Result(partOfSpeech: guessPartOfSpeech(t), example: "")
        if let q = t.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let url = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(q)") {
            var request = URLRequest(url: url)
            request.timeoutInterval = 6
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200,
               let entries = try? JSONDecoder().decode([Entry].self, from: data) {
                let meanings = entries.flatMap { $0.meanings ?? [] }
                if !t.contains(" "), let pos = meanings.first?.partOfSpeech {
                    let jp = japanesePOS(pos)
                    if !jp.isEmpty { result.partOfSpeech = jp }
                }
                // 短めで、その単語が入っている例文を優先
                let examples = meanings.flatMap { $0.definitions ?? [] }.compactMap(\.example).filter { !$0.isEmpty }
                let best = examples
                    .filter { $0.lowercased().contains(String(t.prefix(max(3, t.count - 2)))) }
                    .min { $0.count < $1.count } ?? examples.first
                if let best {
                    var e = best.trimmingCharacters(in: .whitespaces)
                    if let first = e.first, first.isLowercase { e = first.uppercased() + e.dropFirst() }
                    if let last = e.last, !".!?".contains(last) { e += "." }
                    result.example = e
                }
            }
        }
        cache[t] = result
        return result
    }
}
