import SwiftUI
import UIKit
import SwiftData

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

    var body: some View {
        NavigationStack {
            Form {
                Section("名前") {
                    TextField("例：Lesson 3、2学期期末", text: $name)
                }
                Section("色") {
                    HStack(spacing: 0) {
                        ForEach(Palette.colors.indices, id: \.self) { i in
                            Button {
                                colorIndex = i
                            } label: {
                                Circle()
                                    .fill(Palette.color(i).gradient)
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if colorIndex == i {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Toggle("テスト日を設定", isOn: $hasTestDate.animation())
                    if hasTestDate {
                        DatePicker("テスト日", selection: $testDate, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "ja_JP"))
                    }
                } footer: {
                    Text("テスト日を入れると、残りの日数から1日に覚える単語の数を自動で決めます。前日は総復習の日になります。")
                }
            }
            .navigationTitle(deck == nil ? "新しいフォルダ" : "フォルダの設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(deck == nil ? "作成" : "保存") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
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
    @State private var partOfSpeech = ""
    @State private var example = ""
    @State private var memo = ""
    @State private var flagged = false
    @State private var followers: [String] = []
    @State private var customFollower = ""
    @State private var addedCount = 0
    @State private var confirmDelete = false
    @FocusState private var focus: Field?

    enum Field { case english, meaning }

    private let posOptions = ["名", "動", "形", "副", "前", "接", "熟"]

    private var duplicate: Bool {
        let e = TextUtils.normalizeEnglish(english)
        guard !e.isEmpty else { return false }
        return deck.words.contains { $0.uid != word?.uid && TextUtils.normalizeEnglish($0.english) == e }
    }

    private var canSave: Bool {
        !english.trimmingCharacters(in: .whitespaces).isEmpty && !meaning.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("英単語・熟語", text: $english)
                            .font(.title3)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .focused($focus, equals: .english)
                            .submitLabel(.next)
                            .onSubmit { focus = .meaning }
                        if !english.isEmpty { SpeakButton(text: english) }
                    }
                    TextField("意味", text: $meaning, axis: .vertical)
                        .focused($focus, equals: .meaning)
                        .submitLabel(.done)
                    if duplicate {
                        Label("このフォルダに同じ単語があります", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    if !followers.isEmpty {
                        HStack(spacing: 8) {
                            Text(english.isEmpty ? "〜" : english)
                                .font(.headline)
                                .lineLimit(1)
                            FollowerChips(followers: followers)
                        }
                    }
                    FlowLayout(spacing: 8, alignment: .leading) {
                        ForEach(Followers.presets + followers.filter { !Followers.presets.contains($0) }, id: \.self) { f in
                            let on = followers.contains(f)
                            Button {
                                if on { followers.removeAll { $0 == f } } else { followers.append(f) }
                            } label: {
                                Text(f)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
                                    .foregroundStyle(on ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        TextField("自分で入力（例：one's）", text: $customFollower)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit(addCustomFollower)
                        Button("追加", action: addCustomFollower)
                            .disabled(customFollower.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("後ろに続く語")
                } footer: {
                    Text("例：have to ＋ do。書き取りと並び替えでは、この部分は書かなくてOKです。")
                }

                Section("品詞") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(posOptions, id: \.self) { p in
                                Button {
                                    partOfSpeech = partOfSpeech == p ? "" : p
                                } label: {
                                    Text(p)
                                        .font(.subheadline.weight(.semibold))
                                        .frame(minWidth: 34)
                                        .padding(.vertical, 6)
                                        .background(partOfSpeech == p ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
                                        .foregroundStyle(partOfSpeech == p ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("例文・メモ（任意）") {
                    TextField("例文", text: $example, axis: .vertical)
                        .textInputAutocapitalization(.sentences)
                    TextField("メモ（覚え方、教科書のページなど）", text: $memo, axis: .vertical)
                }

                Section {
                    Toggle(isOn: $flagged) {
                        Label("苦手マーク", systemImage: "flag")
                    }
                }

                if let word, word.studied {
                    Section("学習記録") {
                        LabeledContent("正解 / 不正解", value: "\(word.correctCount) / \(word.wrongCount)")
                        LabeledContent("迷った回数", value: "\(word.hesitantCount)")
                        LabeledContent("スペル惜しい", value: "\(word.nearMissCount)")
                        LabeledContent("次の復習", value: word.nextDue.shortJP)
                        Button("学習記録をリセット") {
                            word.level = 0
                            word.studied = false
                            word.firstStudiedAt = nil
                            word.correctCount = 0
                            word.wrongCount = 0
                            word.hesitantCount = 0
                            word.nearMissCount = 0
                            word.nextDue = Date()
                        }
                    }
                }

                if word != nil {
                    Section {
                        Button("この単語を削除", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(word == nil ? (addedCount > 0 ? "\(addedCount)語追加しました" : "単語を追加") : "単語を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(word == nil && addedCount > 0 ? "完了" : "キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save(close: true) }.disabled(!canSave)
                }
                if word == nil {
                    ToolbarItem(placement: .bottomBar) {
                        Button {
                            save(close: false)
                        } label: {
                            Label("保存して次へ", systemImage: "arrow.right.circle.fill")
                        }
                        .disabled(!canSave)
                    }
                }
            }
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

    private func addCustomFollower() {
        let f = customFollower.trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return }
        if !followers.contains(f) { followers.append(f) }
        customFollower = ""
    }

    private func save(close: Bool) {
        let e = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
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
        if close {
            dismiss()
        } else {
            english = ""; meaning = ""; partOfSpeech = ""; example = ""; memo = ""; flagged = false; followers = []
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

    private var parsed: [TextUtils.ParsedLine] { TextUtils.parseBulk(text) }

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
                        .frame(minHeight: 160)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("apple りんご\nりんご apple\nbook, 本\n3. decide 決める")
                                    .font(.body.monospaced())
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                    HStack {
                        Button {
                            if let s = UIPasteboard.general.string {
                                text = text.isEmpty ? s : text + "\n" + s
                            }
                        } label: {
                            Label("貼り付け", systemImage: "doc.on.clipboard")
                        }
                        Spacer()
                        if !text.isEmpty {
                            Button("クリア", role: .destructive) { text = "" }
                        }
                    }
                    .buttonStyle(.borderless)
                } footer: {
                    Text("1行に1語。英語と意味はどちらが先でもOK。間はスペース・カンマ・タブのどれでも読み取ります。行頭の番号は無視します。")
                }

                Section {
                    Toggle("重複はスキップ", isOn: $skipDuplicates)
                }

                if !parsed.isEmpty {
                    Section("プレビュー（\(toAdd.count)語を追加）") {
                        ForEach(parsed) { line in
                            let dup = existing.contains(TextUtils.normalizeEnglish(line.english))
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(line.english.isEmpty ? "（英語なし）" : line.english)
                                        .font(.headline)
                                    Text(line.meaning.isEmpty ? "意味が読み取れません" : line.meaning)
                                        .font(.subheadline)
                                        .foregroundStyle(line.meaning.isEmpty ? Color.red : Color.secondary)
                                }
                                Spacer()
                                if !line.isValid {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                                } else if dup {
                                    Text("登録済み").font(.caption).foregroundStyle(.orange)
                                }
                            }
                            .opacity(line.isValid && !(dup && skipDuplicates) ? 1 : 0.5)
                        }
                    }
                }
            }
            .navigationTitle("まとめ登録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("\(toAdd.count)語を追加") { add() }
                        .disabled(toAdd.isEmpty)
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
