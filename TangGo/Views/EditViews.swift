import SwiftUI
import UIKit
import SwiftData

// MARK: - ツールバーのアイコンボタン

struct CancelToolbarButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "xmark") }
            .accessibilityLabel("閉じる")
    }
}

struct ConfirmToolbarButton: View {
    var systemImage = "checkmark"
    var label = "保存"
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: systemImage).fontWeight(.semibold) }
            .accessibilityLabel(label)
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
                        Label("テスト日", systemImage: "calendar")
                    }
                    if hasTestDate {
                        DatePicker(selection: $testDate, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date) {
                            Label("日付", systemImage: "calendar.badge.clock")
                        }
                        .environment(\.locale, Locale(identifier: "ja_JP"))
                        if let d = SRS.daysUntil(testDate) {
                            Label(d == 0 ? "今日" : "あと\(d)日", systemImage: "hourglass")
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
    @State private var english = ""
    @State private var meaning = ""
    @State private var suggestion = ""
    @State private var partOfSpeech = ""
    @State private var example = ""
    @State private var memo = ""
    @State private var flagged = false
    @State private var followers: [String] = []
    @State private var customFollower = ""
    @State private var addedCount = 0
    @State private var savedTick = 0
    @State private var confirmDelete = false
    @FocusState private var focus: Field?

    enum Field: Hashable { case english, meaning, follower, example, memo }

    static let posOptions = ["名", "動", "形", "副", "前", "接", "熟"]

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

    private var canSave: Bool {
        !english.trimmingCharacters(in: .whitespaces).isEmpty && !effectiveMeaning.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 10) {
                        TextField("英単語・熟語", text: $english)
                            .font(.system(.title2, design: .rounded).weight(.semibold))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .focused($focus, equals: .english)
                            .submitLabel(.next)
                            .onSubmit(englishSubmitted)
                        if AutoTranslate.isTranslatable(english) {
                            SpeakButton(text: english)
                        }
                    }
                    if !followers.isEmpty {
                        HStack(spacing: 8) {
                            Text(english.isEmpty ? "〜" : english)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            FollowerChips(followers: followers, size: .caption)
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("", text: $meaning, prompt: Text(suggestion.isEmpty ? "意味" : suggestion))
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
                    if duplicate {
                        Label("このフォルダに同じ単語があります", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } footer: {
                    if AutoTranslate.isAvailable {
                        Label("意味が空のときは自動翻訳を薄く表示します。Enterでそのまま使えます", systemImage: "translate")
                    }
                }

                Section {
                    FlowLayout(spacing: 8, alignment: .leading) {
                        ForEach(allFollowerOptions, id: \.self) { f in
                            BarChip(text: f, selected: followers.contains(f)) { toggleFollower(f) }
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        TextField("自分で入力（例：one's）", text: $customFollower)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .follower)
                            .onSubmit(addCustomFollower)
                        Button(action: addCustomFollower) {
                            Image(systemName: "plus.circle.fill").font(.title3)
                        }
                        .disabled(customFollower.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("追加")
                    }
                } header: {
                    Label("後ろに続く語", systemImage: "arrow.right.to.line")
                } footer: {
                    Text("例：have to ＋ do。書き取りと並び替えでは、この部分は書かなくてOKです。")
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
                    Label("品詞", systemImage: "tag")
                }

                Section {
                    TextField("例文", text: $example, axis: .vertical)
                        .textInputAutocapitalization(.sentences)
                        .focused($focus, equals: .example)
                    TextField("メモ（覚え方、教科書のページなど）", text: $memo, axis: .vertical)
                        .focused($focus, equals: .memo)
                    Toggle(isOn: $flagged) {
                        Label("苦手マーク", systemImage: flagged ? "flag.fill" : "flag")
                    }
                    .tint(.orange)
                } header: {
                    Label("例文・メモ", systemImage: "text.quote")
                }

                if let word, word.studied {
                    Section {
                        LabeledContent { Text("\(word.correctCount) / \(word.wrongCount)") } label: { Label("正解 / 不正解", systemImage: "checkmark.circle") }
                        LabeledContent { Text("\(word.hesitantCount)") } label: { Label("迷った", systemImage: "clock") }
                        LabeledContent { Text("\(word.nearMissCount)") } label: { Label("スペル惜しい", systemImage: "character.cursor.ibeam") }
                        LabeledContent { Text(word.nextDue.shortJP) } label: { Label("次の復習", systemImage: "calendar") }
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
                            Label("学習記録をリセット", systemImage: "arrow.counterclockwise")
                        }
                    } header: {
                        Label("学習記録", systemImage: "chart.bar")
                    }
                }

                if word != nil {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("この単語を削除", systemImage: "trash")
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
                    ToolbarItem(placement: .confirmationAction) {
                        ConfirmToolbarButton(systemImage: "text.badge.plus", label: "保存して次へ") { save(close: false) }
                            .disabled(!canSave)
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
                        ForEach(allFollowerOptions, id: \.self) { f in
                            BarChip(text: f, selected: followers.contains(f)) { toggleFollower(f) }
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
            .background {
                if #available(iOS 18.0, *) {
                    SingleTranslator(text: english, result: $suggestion)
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
                    followers = word.followers
                } else {
                    focus = .english
                }
            }
        }
    }

    private var allFollowerOptions: [String] {
        Followers.presets + followers.filter { !Followers.presets.contains($0) }
    }

    private func toggleFollower(_ f: String) {
        withAnimation(.snappy(duration: 0.2)) {
            if followers.contains(f) {
                followers.removeAll { $0 == f }
            } else {
                followers.append(f)
            }
        }
    }

    private func addCustomFollower() {
        let f = customFollower.trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return }
        if !followers.contains(f) { followers.append(f) }
        customFollower = ""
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
            word.followers = followers
        } else {
            let w = Word(english: e, meaning: m, partOfSpeech: partOfSpeech,
                         example: example.trimmingCharacters(in: .whitespacesAndNewlines),
                         memo: memo.trimmingCharacters(in: .whitespacesAndNewlines))
            w.flagged = flagged
            w.followers = followers
            context.insert(w)
            w.deck = deck
            addedCount += 1
        }
        savedTick += 1
        if close {
            dismiss()
        } else {
            english = ""; meaning = ""; suggestion = ""; partOfSpeech = ""; example = ""; memo = ""; flagged = false; followers = []
            focus = .english
        }
    }
}

// MARK: - まとめ登録

struct BulkAddView: View {
    let deck: Deck

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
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
                            Image(systemName: "doc.on.clipboard").font(.title3)
                        }
                        .accessibilityLabel("貼り付け")
                        Spacer()
                        if !text.isEmpty {
                            Button(role: .destructive) { text = "" } label: {
                                Image(systemName: "trash").font(.title3)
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
                        Label("重複はスキップ", systemImage: "square.on.square")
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
                                            Image(systemName: "translate").font(.caption2)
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
                                    Image(systemName: "square.on.square").foregroundStyle(.orange)
                                } else {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                            }
                            .opacity(line.isValid && !(dup && skipDuplicates) ? 1 : 0.5)
                        }
                    } header: {
                        Label("\(toAdd.count)語を追加", systemImage: "eye")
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
            .background {
                if #available(iOS 18.0, *) {
                    BatchTranslator(texts: needsTranslation) { result in
                        translated.merge(result) { _, new in new }
                    }
                }
            }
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
