import SwiftUI
import UIKit
import SwiftData
import PhotosUI

// MARK: - ツールバーのアイコンボタン

struct CancelToolbarButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "xmark") }
            .accessibilityLabel("閉じる")
    }
}

/// 青背景の ✓ ボタン
struct ConfirmToolbarButton: View {
    var systemImage = "checkmark"
    var label = "保存"
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: systemImage).fontWeight(.bold) }
            .modifier(ProminentToolbarStyle())
            .accessibilityLabel(label)
    }
}

private struct ProminentToolbarStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent).tint(.blue)
        } else {
            content.buttonStyle(.borderedProminent).buttonBorderShape(.circle).tint(.blue)
        }
    }
}

// MARK: - カーソル位置に〔do〕などを入れる入力欄

struct InsertRequest: Equatable {
    let id = UUID()
    let token: String
    let target: WordEditView.Field
}

enum TokenInsert {
    static func insert(_ token: String, into text: String, at range: Range<String.Index>?, spaced: Bool) -> (text: String, cursor: String.Index) {
        let r = range ?? (text.endIndex..<text.endIndex)
        let before = String(text[..<r.lowerBound])
        let after = String(text[r.upperBound...])
        var ins = Tokens.wrap(token)
        if spaced {
            if let c = before.last, c != " " { ins = " " + ins }
            if let c = after.first {
                if c != " " { ins += " " }
            } else {
                ins += " "
            }
        }
        let newText = before + ins + after
        let cursor = newText.index(newText.startIndex, offsetBy: before.count + ins.count)
        return (newText, cursor)
    }
}

struct TokenTextField: View {
    let placeholder: String
    @Binding var text: String
    var prompt: Text? = nil
    let field: WordEditView.Field
    /// 英語ならまわりにスペースを入れる
    var spaced = true
    @Binding var request: InsertRequest?

    var body: some View {
        if #available(iOS 18.0, *) {
            SelectableTokenField(placeholder: placeholder, text: $text, prompt: prompt, field: field, spaced: spaced, request: $request)
        } else {
            TextField(placeholder, text: $text, prompt: prompt)
                .onChange(of: request) { _, r in
                    guard let r, r.target == field else { return }
                    text = TokenInsert.insert(r.token, into: text, at: nil, spaced: spaced).text
                    request = nil
                }
        }
    }
}

@available(iOS 18.0, *)
private struct SelectableTokenField: View {
    let placeholder: String
    @Binding var text: String
    let prompt: Text?
    let field: WordEditView.Field
    let spaced: Bool
    @Binding var request: InsertRequest?

    @State private var selection: TextSelection?

    var body: some View {
        TextField(placeholder, text: $text, selection: $selection, prompt: prompt)
            .onChange(of: request) { _, r in
                guard let r, r.target == field else { return }
                var range: Range<String.Index>?
                if let sel = selection, case .selection(let rr) = sel.indices,
                   let lo = String.Index(rr.lowerBound, within: text),
                   let hi = String.Index(rr.upperBound, within: text),
                   lo <= hi {
                    range = lo..<hi
                }
                let result = TokenInsert.insert(r.token, into: text, at: range, spaced: spaced)
                text = result.text
                selection = TextSelection(insertionPoint: result.cursor)
                request = nil
            }
    }
}

// MARK: - フォルダの作成・編集

struct DeckEditView: View {
    let deck: Deck?
    let onCreate: (Deck) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var colorIndex = Int.random(in: 0..<Palette.colors.count)
    @State private var hasTestDate = false
    @State private var testDate = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @FocusState private var nameFocused: Bool

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "folder.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Palette.color(colorIndex).gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        TextField("フォルダ名（例：Lesson 3）", text: $name)
                            .font(.title3.weight(.semibold))
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { if canSave { save() } }
                    }
                    .padding(.vertical, 4)

                    HStack(spacing: 0) {
                        ForEach(Palette.colors.indices, id: \.self) { i in
                            Button {
                                withAnimation(.snappy) { colorIndex = i }
                            } label: {
                                Circle()
                                    .fill(Palette.color(i).gradient)
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        if colorIndex == i {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.heavy))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("色 \(i + 1)")
                        }
                    }
                    .padding(.vertical, 4)
                    .sensoryFeedback(.selection, trigger: colorIndex)
                }

                Section {
                    Toggle(isOn: $hasTestDate.animation()) {
                        Label("テスト日", systemImage: "calendar.circle.fill")
                    }
                    if hasTestDate {
                        DatePicker(selection: $testDate, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date) {
                            Label("日付", systemImage: "calendar.badge.clock")
                        }
                        .environment(\.locale, Locale(identifier: "ja_JP"))
                        if let d = SRS.daysUntil(testDate) {
                            Label(d == 0 ? "今日" : "あと\(d)日", systemImage: "hourglass.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("テスト日を入れると、残りの日数から1日に覚える単語の数を自動で決めます。前日は総復習の日になります。")
                }
            }
            .navigationTitle(deck == nil ? "新しいフォルダ" : "フォルダの設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton(label: deck == nil ? "作成" : "保存") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                if let deck {
                    name = deck.name
                    colorIndex = deck.colorIndex
                    if let d = deck.testDate {
                        hasTestDate = true
                        testDate = d
                    }
                } else {
                    nameFocused = true
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let date = hasTestDate ? testDate : nil
        if let deck {
            deck.name = trimmed
            deck.colorIndex = colorIndex
            deck.testDate = date
            dismiss()
        } else {
            let d = Deck(name: trimmed, testDate: date, colorIndex: colorIndex)
            context.insert(d)
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onCreate(d) }
        }
    }
}

// MARK: - 単語の追加・編集

struct WordEditView: View {
    let word: Word?
    let deck: Deck

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(Pref.customTokens) private var customTokens = ""
    @State private var english = ""
    @State private var meaning = ""
    @State private var suggestion = ""
    @State private var partOfSpeech = ""
    @State private var example = ""
    @State private var memo = ""
    @State private var flagged = false
    @State private var customToken = ""
    @State private var addedCount = 0
    @State private var savedTick = 0
    @State private var confirmDelete = false
    @State private var insertRequest: InsertRequest?
    @State private var lastTokenField: Field = .english
    @FocusState private var focus: Field?

    enum Field: Hashable { case english, meaning, custom, example, memo }

    static let posOptions = ["名", "動", "形", "副", "前", "接", "熟"]

    private var tokenOptions: [String] { TokenPresets.all(customTokens) }

    private var duplicate: Bool {
        let e = TextUtils.normalizeEnglish(english)
        guard !e.isEmpty else { return false }
        return deck.words.contains { $0.uid != word?.uid && TextUtils.normalizeEnglish($0.english) == e }
    }

    /// 意味が空なら翻訳の候補を使う
    private var effectiveMeaning: String {
        let m = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty ? suggestion : m
    }

    private var spokenEnglish: String { Tokens.inline(english, asciiOnly: true) }

    private var canSave: Bool {
        !Tokens.strip(english).trimmingCharacters(in: .whitespaces).isEmpty && !effectiveMeaning.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 10) {
                        TokenTextField(placeholder: "英単語・熟語", text: $english, field: .english, spaced: true, request: $insertRequest)
                            .font(.system(.title2, design: .rounded).weight(.semibold))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .focused($focus, equals: .english)
                            .submitLabel(.next)
                            .onSubmit(englishSubmitted)
                        if AutoTranslate.isTranslatable(spokenEnglish) {
                            DictionaryButton(term: Tokens.strip(english))
                            SpeakButton(text: spokenEnglish)
                        }
                    }
                    if Tokens.contains(english) {
                        TokenText(english)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        TokenTextField(placeholder: "", text: $meaning, prompt: Text(suggestion.isEmpty ? "意味" : suggestion), field: .meaning, spaced: false, request: $insertRequest)
                            .focused($focus, equals: .meaning)
                            .submitLabel(word == nil ? .next : .done)
                            .onSubmit(meaningSubmitted)
                        if meaning.isEmpty && !suggestion.isEmpty {
                            Button {
                                meaning = suggestion
                            } label: {
                                Image(systemName: "return")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(6)
                                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("翻訳を使う")
                        }
                    }
                    if Tokens.contains(meaning) {
                        TokenText(meaning)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if duplicate {
                        Label("このフォルダに同じ単語があります", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } footer: {
                    if AutoTranslate.isAvailable {
                        Label("意味が空のときは自動翻訳を薄く表示します。Enterでそのまま使えます", systemImage: "character.book.closed.fill")
                    }
                }

                Section {
                    FlowLayout(spacing: 8, alignment: .leading) {
                        ForEach(tokenOptions, id: \.self) { t in
                            BarChip(text: t, selected: false) { insertToken(t) }
                                .contextMenu {
                                    if TokenPresets.custom(customTokens).contains(t) {
                                        Button(role: .destructive) { removeCustomToken(t) } label: {
                                            Label("削除", systemImage: "trash.fill")
                                        }
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        TextField("自分で追加（例：時間）", text: $customToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .custom)
                            .onSubmit(addCustomToken)
                        Button(action: addCustomToken) {
                            Image(systemName: "plus.circle.fill").font(.title3)
                        }
                        .disabled(customToken.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("追加")
                    }
                } header: {
                    Label("文中に入れる語", systemImage: "text.insert")
                } footer: {
                    Text("カーソルの位置に入ります。例：have to 〔do〕／〔do〕しなければならない。書き取りと並び替えでは、この語は書かなくてOKです。自分で追加した語は長押しで消せます。")
                }

                Section {
                    HStack(spacing: 8) {
                        ForEach(Self.posOptions, id: \.self) { p in
                            BarChip(text: p, selected: partOfSpeech == p, tint: .indigo) {
                                partOfSpeech = partOfSpeech == p ? "" : p
                            }
                        }
                    }
                } header: {
                    Label("品詞", systemImage: "tag.fill")
                }

                Section {
                    TextField("例文", text: $example, axis: .vertical)
                        .textInputAutocapitalization(.sentences)
                        .focused($focus, equals: .example)
                    TextField("メモ（覚え方、教科書のページなど）", text: $memo, axis: .vertical)
                        .focused($focus, equals: .memo)
                    Toggle(isOn: $flagged) {
                        Label("苦手マーク", systemImage: "flag.fill")
                    }
                    .tint(.orange)
                } header: {
                    Label("例文・メモ", systemImage: "quote.bubble.fill")
                }

                if let word, word.studied {
                    Section {
                        LabeledContent { Text("\(word.correctCount) / \(word.wrongCount)") } label: { Label("正解 / 不正解", systemImage: "checkmark.circle.fill") }
                        LabeledContent { Text("\(word.hesitantCount)") } label: { Label("迷った", systemImage: "clock.fill") }
                        LabeledContent { Text("\(word.nearMissCount)") } label: { Label("スペル惜しい", systemImage: "exclamationmark.circle.fill") }
                        LabeledContent { Text(word.nextDue.shortJP) } label: { Label("次の復習", systemImage: "calendar.circle.fill") }
                        Button {
                            word.level = 0
                            word.studied = false
                            word.firstStudiedAt = nil
                            word.correctCount = 0
                            word.wrongCount = 0
                            word.hesitantCount = 0
                            word.nearMissCount = 0
                            word.nextDue = Date()
                        } label: {
                            Label("学習記録をリセット", systemImage: "arrow.counterclockwise.circle.fill")
                        }
                    } header: {
                        Label("学習記録", systemImage: "chart.bar.fill")
                    }
                }

                if word != nil {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("この単語を削除", systemImage: "trash.fill")
                        }
                    }
                }
            }
            .navigationTitle(word == nil ? (addedCount > 0 ? "\(addedCount)語追加" : "単語を追加") : "単語を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
                if word == nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button { save(close: false) } label: { Image(systemName: "text.badge.plus") }
                            .disabled(!canSave)
                            .accessibilityLabel("保存して次へ")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton { save(close: true) }
                        .disabled(!canSave)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if focus != nil {
                    KeyboardAccessoryBar(onDismiss: { focus = nil }) {
                        ForEach(tokenOptions, id: \.self) { t in
                            BarChip(text: t, selected: false) { insertToken(t) }
                        }
                        Divider().frame(height: 22).padding(.horizontal, 2)
                        ForEach(Self.posOptions, id: \.self) { p in
                            BarChip(text: p, selected: partOfSpeech == p, tint: .indigo) {
                                partOfSpeech = partOfSpeech == p ? "" : p
                            }
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: focus == nil)
            .onChange(of: focus) { _, new in
                if new == .english || new == .meaning, let new { lastTokenField = new }
            }
            .background {
                if #available(iOS 18.0, *) {
                    SingleTranslator(text: spokenEnglish, result: $suggestion)
                }
            }
            .sensoryFeedback(.success, trigger: savedTick)
            .confirmationDialog("削除しますか？", isPresented: $confirmDelete) {
                Button("削除", role: .destructive) {
                    if let word { ConfusionStore.delete(word, in: context) }
                    dismiss()
                }
            }
            .onAppear {
                if let word {
                    english = word.english
                    meaning = word.meaning
                    partOfSpeech = word.partOfSpeech
                    example = word.example
                    memo = word.memo
                    flagged = word.flagged
                } else {
                    focus = .english
                }
            }
        }
    }

    /// 選んでいる欄のカーソル位置に語を入れる
    private func insertToken(_ t: String) {
        switch focus {
        case .example:
            example = example.isEmpty || example.hasSuffix(" ") ? example + t : example + " " + t
        case .memo:
            memo += t
        case .english, .meaning:
            if let f = focus { insertRequest = InsertRequest(token: t, target: f) }
        default:
            insertRequest = InsertRequest(token: t, target: lastTokenField)
        }
    }

    private func addCustomToken() {
        let t = customToken.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        if !tokenOptions.contains(t) {
            customTokens = (TokenPresets.custom(customTokens) + [t]).joined(separator: "\n")
        }
        customToken = ""
        insertRequest = InsertRequest(token: t, target: lastTokenField)
    }

    private func removeCustomToken(_ t: String) {
        customTokens = TokenPresets.custom(customTokens).filter { $0 != t }.joined(separator: "\n")
    }

    /// 英語でEnter → 翻訳の候補を意味に入れて意味の欄へ
    private func englishSubmitted() {
        if meaning.trimmingCharacters(in: .whitespaces).isEmpty && !suggestion.isEmpty {
            meaning = suggestion
        }
        focus = .meaning
    }

    /// 意味でEnter → 候補を確定。新規なら保存して次の単語へ
    private func meaningSubmitted() {
        if meaning.trimmingCharacters(in: .whitespaces).isEmpty && !suggestion.isEmpty {
            meaning = suggestion
            if word != nil { return }
        }
        if word == nil {
            if canSave { save(close: false) } else { focus = .meaning }
        } else {
            focus = nil
        }
    }

    private func save(close: Bool) {
        guard canSave else { return }
        let e = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = effectiveMeaning
        if let word {
            word.english = e
            word.meaning = m
            word.partOfSpeech = partOfSpeech
            word.example = example.trimmingCharacters(in: .whitespacesAndNewlines)
            word.memo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
            word.flagged = flagged
        } else {
            let w = Word(english: e, meaning: m, partOfSpeech: partOfSpeech,
                         example: example.trimmingCharacters(in: .whitespacesAndNewlines),
                         memo: memo.trimmingCharacters(in: .whitespacesAndNewlines))
            w.flagged = flagged
            context.insert(w)
            w.deck = deck
            addedCount += 1
        }
        savedTick += 1
        if close {
            dismiss()
        } else {
            english = ""; meaning = ""; suggestion = ""; partOfSpeech = ""; example = ""; memo = ""; flagged = false
            focus = .english
        }
    }
}

// MARK: - まとめ登録

struct BulkAddView: View {
    enum StartSource { case none, camera, photos }

    let deck: Deck
    var startSource: StartSource = .none

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var recognizing = false
    @State private var ocrLines: OCRResult?
    @State private var text = ""
    @State private var skipDuplicates = true
    @State private var translated: [String: String] = [:]
    @FocusState private var editorFocused: Bool

    private var rawLines: [TextUtils.ParsedLine] { TextUtils.parseBulk(text) }

    private var parsed: [TextUtils.ParsedLine] {
        rawLines.map { line in
            var l = line
            if l.meaning.isEmpty, let t = translated[l.english], !t.isEmpty {
                l.meaning = t
            }
            return l
        }
    }

    /// 意味がなく翻訳が必要な英語
    private var needsTranslation: [String] {
        Array(Set(rawLines.filter { $0.meaning.isEmpty && AutoTranslate.isTranslatable($0.english) }.map(\.english))).sorted()
    }

    private var existing: Set<String> {
        Set(deck.words.map { TextUtils.normalizeEnglish($0.english) })
    }

    private var toAdd: [TextUtils.ParsedLine] {
        var seen = existing
        return parsed.filter { line in
            guard line.isValid else { return false }
            let key = TextUtils.normalizeEnglish(line.english)
            if skipDuplicates {
                if seen.contains(key) { return false }
                seen.insert(key)
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 170)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($editorFocused)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("apple りんご\nりんご apple\nbook, 本\n3. decide 決める\nlook forward to")
                                    .font(.body.monospaced())
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                    HStack(spacing: 18) {
                        Button {
                            if let s = UIPasteboard.general.string {
                                text = text.isEmpty ? s : text + "\n" + s
                            }
                        } label: {
                            Image(systemName: "doc.on.clipboard.fill").font(.title3)
                        }
                        .accessibilityLabel("貼り付け")
                        if CameraPicker.isAvailable {
                            Button { showCamera = true } label: {
                                Image(systemName: "camera.fill").font(.title3)
                            }
                            .accessibilityLabel("カメラで読み取る")
                        }
                        Button { showPhotos = true } label: {
                            Image(systemName: "photo.fill").font(.title3)
                        }
                        .accessibilityLabel("写真から読み取る")
                        if recognizing {
                            ProgressView()
                        }
                        Spacer()
                        if !text.isEmpty {
                            Button(role: .destructive) { text = "" } label: {
                                Image(systemName: "trash.fill").font(.title3)
                            }
                            .accessibilityLabel("クリア")
                        }
                    }
                    .buttonStyle(.borderless)
                } footer: {
                    Text("1行に1語。英語と意味はどちらが先でもOK。間はスペース・カンマ・タブのどれでも読み取ります。行頭の番号は無視します。" + (AutoTranslate.isAvailable ? "意味がない行は自動翻訳で補います。" : ""))
                }

                Section {
                    Toggle(isOn: $skipDuplicates) {
                        Label("重複はスキップ", systemImage: "square.fill.on.square.fill")
                    }
                }

                if !parsed.isEmpty {
                    Section {
                        ForEach(parsed) { line in
                            let dup = existing.contains(TextUtils.normalizeEnglish(line.english))
                            let auto = translated[line.english] != nil && translated[line.english] == line.meaning
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(line.english.isEmpty ? "（英語なし）" : line.english)
                                        .font(.headline)
                                    HStack(spacing: 4) {
                                        if auto {
                                            Image(systemName: "character.book.closed.fill").font(.caption2)
                                        }
                                        Text(line.meaning.isEmpty ? (needsTranslation.contains(line.english) && AutoTranslate.isAvailable ? "翻訳中…" : "意味が読み取れません") : line.meaning)
                                    }
                                    .font(.subheadline)
                                    .foregroundStyle(line.meaning.isEmpty ? Color.red : Color.secondary)
                                }
                                Spacer()
                                if !line.isValid {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                                } else if dup {
                                    Image(systemName: "square.fill.on.square.fill").foregroundStyle(.orange)
                                } else {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                            }
                            .opacity(line.isValid && !(dup && skipDuplicates) ? 1 : 0.5)
                        }
                    } header: {
                        Label("\(toAdd.count)語を追加", systemImage: "eye.fill")
                    }
                }
            }
            .navigationTitle("まとめ登録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton(label: "\(toAdd.count)語を追加") { add() }
                        .disabled(toAdd.isEmpty)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if editorFocused {
                    KeyboardAccessoryBar(onDismiss: { editorFocused = false }) {
                        ForEach([",", "、", "~", "(", ")", "/"], id: \.self) { sym in
                            BarChip(text: sym, selected: false) { text += sym }
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: editorFocused)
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
            .sheet(item: $ocrLines) { r in
                OCRSelectView(lines: r.lines) { picked in
                    let joined = picked.joined(separator: "\n")
                    text = text.isEmpty ? joined : text + "\n" + joined
                }
            }
            .onAppear {
                switch startSource {
                case .camera:
                    if CameraPicker.isAvailable { showCamera = true } else { showPhotos = true }
                case .photos: showPhotos = true
                case .none: break
                }
            }
            .background {
                if #available(iOS 18.0, *) {
                    BatchTranslator(texts: needsTranslation) { result in
                        translated.merge(result) { _, new in new }
                    }
                }
            }
        }
    }

    struct OCRResult: Identifiable {
        let id = UUID()
        let lines: [String]
    }

    private func recognize(_ image: UIImage) {
        recognizing = true
        Task {
            let lines = await TextRecognizer.recognize(image)
            recognizing = false
            ocrLines = OCRResult(lines: lines)
        }
    }

    private func add() {
        let base = Date()
        for (i, line) in toAdd.enumerated() {
            let w = Word(english: line.english, meaning: line.meaning)
            // 並び順を保つため少しずつずらす
            w.createdAt = base.addingTimeInterval(Double(i) * 0.001)
            context.insert(w)
            w.deck = deck
        }
        dismiss()
    }
}
