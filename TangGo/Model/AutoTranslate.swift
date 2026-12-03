import SwiftUI
import Translation

/// 英語 → 日本語の自動翻訳（iOS 18 以上。端末内の翻訳を使う）
enum AutoTranslate {
    static var isAvailable: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    /// 翻訳にかける価値がある英語か
    static func isTranslatable(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && t.contains(where: \.isLetter) && t.allSatisfy(\.isASCII)
    }

    /// 翻訳結果を単語帳向けに整える（末尾の句点などを外す）
    static func clean(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = t.last, "。.．".contains(last) { t.removeLast() }
        return t
    }
}

/// 1語を翻訳して結果を書き戻す見えないビュー
@available(iOS 18.0, *)
struct SingleTranslator: View {
    let text: String
    @Binding var result: String

    @State private var config: TranslationSession.Configuration?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .translationTask(config) { session in
                let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard AutoTranslate.isTranslatable(source) else { return }
                do {
                    let response = try await session.translate(source)
                    let now = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if now == source {
                        result = AutoTranslate.clean(response.targetText)
                    }
                } catch {
                    // 翻訳できなくても入力はそのまま続けられる
                }
            }
            .task(id: text) {
                guard AutoTranslate.isTranslatable(text) else {
                    result = ""
                    return
                }
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                if config == nil {
                    config = TranslationSession.Configuration(
                        source: Locale.Language(identifier: "en"),
                        target: Locale.Language(identifier: "ja")
                    )
                } else {
                    config?.invalidate()
                }
            }
    }
}

/// 複数の英語をまとめて翻訳する見えないビュー
@available(iOS 18.0, *)
struct BatchTranslator: View {
    let texts: [String]
    let onResult: ([String: String]) -> Void

    @State private var config: TranslationSession.Configuration?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .translationTask(config) { session in
                let sources = texts.filter { AutoTranslate.isTranslatable($0) }
                guard !sources.isEmpty else { return }
                let requests = sources.map { TranslationSession.Request(sourceText: $0, clientIdentifier: $0) }
                do {
                    let responses = try await session.translations(from: requests)
                    var dict: [String: String] = [:]
                    for r in responses {
                        if let id = r.clientIdentifier {
                            dict[id] = AutoTranslate.clean(r.targetText)
                        }
                    }
                    onResult(dict)
                } catch {
                }
            }
            .task(id: texts) {
                guard !texts.isEmpty else { return }
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                if config == nil {
                    config = TranslationSession.Configuration(
                        source: Locale.Language(identifier: "en"),
                        target: Locale.Language(identifier: "ja")
                    )
                } else {
                    config?.invalidate()
                }
            }
    }
}
