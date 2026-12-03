import SwiftUI
import UIKit
import SwiftData
import PhotosUI
import NaturalLanguage

/// 教科書の本文などから、知らない単語や覚えたい文をタップして登録する
struct PassageView: View {
    let deck: Deck

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private enum Stage { case input, pick, confirm }

    private struct Chunk: Identifiable {
        let id: Int
        let text: String      // 表示する文字（記号つき）
        let word: String      // 単語の部分
        let lemma: String     // 原形
    }

    private struct Sentence: Identifiable {
        let id: Int
        let text: String
        let chunks: [Chunk]
    }

    struct Candidate: Identifiable {
        let id = UUID()
        var original: String
        var lemma: String
        var useLemma: Bool
        var meaning = ""
        var example: String
        var isSentence: Bool

        var english: String { isSentence ? original : (useLemma ? lemma : original) }
    }

    @State private var stage: Stage = .input
    @State private var text = ""
    @State private var sentences: [Sentence] = []
    @State private var pickedWords: Set<Int> = []
    @State private var pickedSentences: Set<Int> = []
    @State private var candidates: [Candidate] = []
    @State private var translated: [String: String] = [:]
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var recognizing = false
    @State private var tick = 0
    @FocusState private var editorFocused: Bool

    private var existing: Set<String> { Set(deck.words.map { TextUtils.normalizeEnglish($0.english) }) }
    private var pickedCount: Int { pickedWords.count + pickedSentences.count }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .input: inputStage
                case .pick: pickStage
                case .confirm: confirmStage
                }
            }
            .animation(.snappy, value: stage)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(stage == .input ? "本文から拾う" : stage == .pick ? "単語や文をタップ" : "\(candidates.count)件を追加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .sensoryFeedback(.selection, trigger: tick)
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in recognize(image) }
                    .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        recognize(image)
                    }
                    photoItem = nil
                }
            }
            .background {
                if #available(iOS 18.0, *) {
                    if stage == .confirm {
                        BatchTranslator(texts: candidates.map(\.english).filter { translated[$0] == nil }) { result in
                            translated.merge(result) { _, new in new }
                        }
                    }
                }
            }
        }
    }

    // MARK: ツールバー

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if stage == .input {
                CancelToolbarButton { dismiss() }
            } else {
                Button {
                    withAnimation { stage = stage == .confirm ? .pick : .input }
                } label: { Image(systemName: "chevron.backward") }
                .accessibilityLabel("戻る")
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            switch stage {
            case .input:
                ConfirmToolbarButton(systemImage: "arrow.right", label: "次へ") { analyze() }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            case .pick:
                ConfirmToolbarButton(systemImage: "arrow.right", label: "次へ") { makeCandidates() }
                    .disabled(pickedCount == 0)
            case .confirm:
                ConfirmToolbarButton(label: "追加") { save() }
                    .disabled(candidates.isEmpty)
            }
        }
    }

    // MARK: 1. 本文を入れる

    private var inputStage: some View {
        ScrollView {
            VStack(spacing: 14) {
                TextEditor(text: $text)
                    .font(.body)
                    .frame(minHeight: 260)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .surface(18)
                    .focused($editorFocused)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("教科書の本文やプリントの英文を貼り付けるか、撮影して読み取ります。")
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 18)
                                .allowsHitTesting(false)
                        }
                    }
                HStack(spacing: 10) {
                    Button {
                        if let s = UIPasteboard.general.string { text = text.isEmpty ? s : text + "\n" + s }
                    } label: {
                        Label("貼り付け", systemImage: "doc.on.clipboard.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    if CameraPicker.isAvailable {
                        Button { showCamera = true } label: {
                            Label("撮影", systemImage: "camera.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                    }
                    Button { showPhotos = true } label: {
                        Label("写真", systemImage: "photo.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                }
                .secondaryButton()
                if recognizing {
                    ProgressView("文字を読み取っています…")
                }
                Text("次の画面で、知らない単語をタップすると単語として、文の左のボタンを押すと文として登録できます。単語は原形・訳・例文（その文）が自動で入ります。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: 2. 単語・文を選ぶ

    private var pickStage: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(sentences) { s in
                    let on = pickedSentences.contains(s.id)
                    HStack(alignment: .top, spacing: 10) {
                        Button {
                            toggleSentence(s.id)
                        } label: {
                            Image(systemName: on ? "text.alignleft" : "text.alignleft")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(on ? Color.white : Color.purple)
                                .frame(width: 30, height: 30)
                                .background(on ? AnyShapeStyle(Color.purple.gradient) : AnyShapeStyle(Color.purple.opacity(0.12)), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(on ? "文の選択を外す" : "文として登録")

                        FlowLayout(spacing: 4, lineSpacing: 6, alignment: .leading) {
                            ForEach(s.chunks) { c in
                                chunkView(c)
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(on ? Color.purple.opacity(0.08) : Color(.secondarySystemGroupedBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(on ? Color.purple.opacity(0.5) : .clear, lineWidth: 1.5)
                    )
                }
            }
            .padding(16)
            .padding(.bottom, 60)
        }
        .safeAreaInset(edge: .bottom) {
            if pickedCount > 0 {
                HStack(spacing: 14) {
                    Label("\(pickedWords.count)語", systemImage: "character.cursor.ibeam")
                    Label("\(pickedSentences.count)文", systemImage: "text.alignleft")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassCapsule()
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: pickedCount)
    }

    @ViewBuilder
    private func chunkView(_ c: Chunk) -> some View {
        if c.word.isEmpty {
            Text(c.text).foregroundStyle(.secondary)
        } else {
            let on = pickedWords.contains(c.id)
            let known = existing.contains(TextUtils.normalizeEnglish(c.lemma)) || existing.contains(TextUtils.normalizeEnglish(c.word))
            Text(c.text)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(on ? Color.appAccent : known ? Color.green.opacity(0.15) : Color.clear)
                )
                .foregroundStyle(on ? Color.white : Color.primary)
                .overlay(alignment: .bottom) {
                    if known && !on {
                        Rectangle().fill(Color.green).frame(height: 1.5).padding(.horizontal, 4)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if on { pickedWords.remove(c.id) } else { pickedWords.insert(c.id) }
                    tick += 1
                }
        }
    }

    private func toggleSentence(_ id: Int) {
        if pickedSentences.contains(id) { pickedSentences.remove(id) } else { pickedSentences.insert(id) }
        tick += 1
    }

    // MARK: 3. 確認

    private var confirmStage: some View {
        List {
            Section {
                ForEach($candidates) { $c in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            if c.isSentence {
                                Text("文")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.purple)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                            }
                            Text(c.english)
                                .font(c.isSentence ? .subheadline.weight(.semibold) : .headline)
                            Spacer(minLength: 0)
                            if !c.isSentence && c.lemma != c.original {
                                Button {
                                    c.useLemma.toggle()
                                } label: {
                                    Label(c.useLemma ? "原形" : "そのまま", systemImage: "arrow.triangle.2.circlepath")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            if existing.contains(TextUtils.normalizeEnglish(c.english)) {
                                Image(systemName: "square.fill.on.square.fill")
                                    .foregroundStyle(.orange)
                                    .accessibilityLabel("登録済み")
                            }
                        }
                        TextField("", text: $c.meaning, prompt: Text(translated[c.english] ?? (AutoTranslate.isAvailable ? "翻訳中…" : "意味")), axis: .vertical)
                            .font(.subheadline)
                        if !c.isSentence {
                            Text(c.example)
                                .font(.caption)
                                .italic()
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { candidates.remove(atOffsets: $0) }
            } footer: {
                Text("意味が空のものは、薄く出ている訳で登録します。登録済みのものは追加しません。")
            }
        }
    }

    // MARK: 処理

    private func recognize(_ image: UIImage) {
        recognizing = true
        Task {
            let lines = await TextRecognizer.recognize(image)
            recognizing = false
            // 行の途中で切れた文をつなげる
            var joined = ""
            for line in lines {
                if joined.hasSuffix("-") {
                    joined.removeLast()
                    joined += line
                } else {
                    joined += joined.isEmpty ? line : " " + line
                }
            }
            text = text.isEmpty ? joined : text + "\n" + joined
        }
    }

    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
    }

    private func analyze() {
        editorFocused = false
        let body = Self.clean(text)
        var result: [Sentence] = []
        var chunkID = 0
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = body
        tokenizer.enumerateTokens(in: body.startIndex..<body.endIndex) { range, _ in
            let sentence = body[range].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sentence.isEmpty else { return true }
            // 原形を調べる
            var lemmas: [String: String] = [:]
            let tagger = NLTagger(tagSchemes: [.lemma])
            tagger.string = sentence
            tagger.enumerateTags(in: sentence.startIndex..<sentence.endIndex, unit: .word, scheme: .lemma, options: [.omitPunctuation, .omitWhitespace]) { tag, r in
                if let lemma = tag?.rawValue, !lemma.isEmpty {
                    lemmas[sentence[r].lowercased()] = lemma.lowercased()
                }
                return true
            }
            let punctuation = CharacterSet.punctuationCharacters.union(.symbols).subtracting(CharacterSet(charactersIn: "'-"))
            var chunks: [Chunk] = []
            for part in sentence.split(whereSeparator: { $0.isWhitespace }) {
                let raw = String(part)
                var w = raw.trimmingCharacters(in: punctuation)
                w = w.trimmingCharacters(in: CharacterSet(charactersIn: "'-"))
                let hasLetter = w.contains(where: \.isLetter)
                let lemma = lemmas[w.lowercased()] ?? w.lowercased()
                chunks.append(Chunk(id: chunkID, text: raw, word: hasLetter ? w : "", lemma: lemma))
                chunkID += 1
            }
            result.append(Sentence(id: result.count, text: sentence, chunks: chunks))
            return true
        }
        sentences = result
        pickedWords = []
        pickedSentences = []
        withAnimation { stage = .pick }
    }

    private func makeCandidates() {
        var list: [Candidate] = []
        var seen = Set<String>()
        for s in sentences {
            if pickedSentences.contains(s.id) {
                list.append(Candidate(original: s.text, lemma: s.text, useLemma: false, example: s.text, isSentence: true))
            }
            for c in s.chunks where pickedWords.contains(c.id) {
                // 文の先頭で大文字になっているだけなら小文字にする
                var original = c.word
                if c.id == s.chunks.first?.id, original.count > 1, original.dropFirst().allSatisfy({ !$0.isUppercase }) {
                    original = original.lowercased()
                }
                let key = original.lowercased()
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                let lemma = c.lemma.isEmpty ? original : c.lemma
                list.append(Candidate(original: original, lemma: lemma, useLemma: lemma != original.lowercased(), example: s.text, isSentence: false))
            }
        }
        candidates = list
        withAnimation { stage = .confirm }
    }

    private func save() {
        var known = existing
        let base = Date()
        var added = 0
        for c in candidates {
            let key = TextUtils.normalizeEnglish(c.english)
            guard !key.isEmpty, !known.contains(key) else { continue }
            let typed = c.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
            let meaning = typed.isEmpty ? (translated[c.english] ?? "") : typed
            guard !meaning.isEmpty else { continue }
            known.insert(key)
            let w = Word(english: c.english, meaning: meaning,
                         partOfSpeech: c.isSentence ? "" : DictionaryLookup.guessPartOfSpeech(c.english),
                         example: c.isSentence ? "" : c.example)
            w.isSentence = c.isSentence
            w.createdAt = base.addingTimeInterval(Double(added) * 0.001)
            context.insert(w)
            w.deck = deck
            added += 1
        }
        dismiss()
    }
}
