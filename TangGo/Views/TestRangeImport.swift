import SwiftUI
import SwiftData
import UIKit

/// テスト範囲ノートから送られてくるデータ
struct TestRangePayload: Identifiable, Decodable {
    struct Item: Decodable {
        let text: String
        let done: Bool?
        let star: Bool?
    }
    struct SubjectEntry: Decodable, Identifiable {
        var id: String { name }
        let name: String
        let date: String?
        let note: String?
        let items: [Item]?
    }
    struct Test: Decodable {
        let name: String
        let date: String?
        let subjects: [SubjectEntry]
    }

    var id: String { test.name + (test.date ?? "") }
    let type: String?
    let test: Test

    /// 「tanggo://import?data=…」のURLか、「TANGGO:…」を含む文から読み取る
    static func parse(url: URL) -> TestRangePayload? {
        guard url.scheme == "tanggo",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let data = comps.queryItems?.first(where: { $0.name == "data" })?.value else { return nil }
        return decode(base64: data)
    }

    static func parse(text: String) -> TestRangePayload? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: t), let p = parse(url: url) { return p }
        guard let r = t.range(of: "TANGGO:") else { return nil }
        let rest = t[r.upperBound...].prefix { !$0.isWhitespace }
        return decode(base64: String(rest))
    }

    private static func decode(base64: String) -> TestRangePayload? {
        var b = base64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let data = Data(base64Encoded: b) else { return nil }
        return try? JSONDecoder().decode(TestRangePayload.self, from: data)
    }

    static func date(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
}

/// 取り込む教科を選んでフォルダを作る
struct TestImportView: View {
    let payload: TestRangePayload

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var decks: [Deck]
    @State private var selected: Set<String> = []
    @State private var subjects: [String: String] = [:]

    private func folderName(_ s: TestRangePayload.SubjectEntry) -> String {
        "\(s.name)・\(payload.test.name)"
    }

    private func existingDeck(_ s: TestRangePayload.SubjectEntry) -> Deck? {
        decks.first { $0.name == folderName(s) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "calendar.badge.checkmark")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Color.appAccent.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(payload.test.name).font(.headline)
                            if let d = TestRangePayload.date(payload.test.date) {
                                Text(d.shortJP + (SRS.daysUntil(d).map { $0 >= 0 ? "（あと\($0)日）" : "" } ?? ""))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(payload.test.subjects) { s in
                        let on = selected.contains(s.name)
                        let exists = existingDeck(s) != nil
                        Button {
                            if on { selected.remove(s.name) } else { selected.insert(s.name) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(on ? Color.appAccent : Color.secondary)
                                Image(systemName: Subject.defaultIcon(subjects[s.name] ?? "その他"))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Color.appAccent.opacity(0.8).gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.headline).foregroundStyle(.primary)
                                    Text(detail(s, exists: exists))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Menu {
                                    Picker("教科", selection: Binding(get: { subjects[s.name] ?? "その他" }, set: { subjects[s.name] = $0 })) {
                                        ForEach(Subject.all, id: \.self) { Text($0).tag($0) }
                                    }
                                } label: {
                                    Text(subjects[s.name] ?? "その他")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color(.tertiarySystemFill), in: Capsule())
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("フォルダを作る教科")
                } footer: {
                    Text("教科ごとに「教科名・テスト名」のフォルダを作り、テスト日と範囲を入れます。同じ名前のフォルダがあれば、テスト日と範囲だけ更新します。")
                }
            }
            .navigationTitle("テスト範囲ノートから")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton(label: "取り込む") { apply() }
                        .disabled(selected.isEmpty)
                }
            }
            .onAppear {
                for s in payload.test.subjects {
                    subjects[s.name] = Subject.guess(from: s.name)
                }
                // 英語の教科を最初から選んでおく（なければすべて）
                let english = payload.test.subjects.filter { Subject.guess(from: $0.name) == "英語" }.map(\.name)
                selected = Set(english.isEmpty ? payload.test.subjects.map(\.name) : english)
            }
        }
    }

    private func detail(_ s: TestRangePayload.SubjectEntry, exists: Bool) -> String {
        var parts: [String] = []
        if let d = TestRangePayload.date(s.date ?? payload.test.date) { parts.append(d.shortJP) }
        parts.append("範囲\(s.items?.count ?? 0)件")
        if exists { parts.append("既存のフォルダを更新") }
        return parts.joined(separator: "・")
    }

    private func apply() {
        let maxIndex = decks.map(\.sortIndex).max() ?? 0
        var n = 0
        for s in payload.test.subjects where selected.contains(s.name) {
            let date = TestRangePayload.date(s.date) ?? TestRangePayload.date(payload.test.date)
            var lines: [String] = []
            for item in s.items ?? [] {
                let mark: String = item.done == true ? "☑ " : "☐ "
                let star: String = item.star == true ? "★" : ""
                lines.append(mark + star + item.text)
            }
            if let note = s.note, !note.isEmpty { lines.insert("※ " + note.replacingOccurrences(of: "\n", with: " "), at: 0) }
            let range = lines.joined(separator: "\n")
            if let d = existingDeck(s) {
                d.testDate = date
                d.rangeNote = range
                d.archived = false
            } else {
                let subject = subjects[s.name] ?? Subject.guess(from: s.name)
                let d = Deck(name: folderName(s), testDate: date, colorIndex: Int.random(in: 0..<Palette.colors.count))
                d.subject = subject
                d.iconName = Subject.defaultIcon(subject)
                d.rangeNote = range
                n += 1
                d.sortIndex = maxIndex + Double(n)
                context.insert(d)
            }
        }
        dismiss()
    }
}

/// フォルダに表示するテスト範囲
struct RangeNoteCard: View {
    let note: String
    @State private var expanded = false

    private var lines: [String] { note.split(separator: "\n").map(String.init) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack {
                    Label("テスト範囲", systemImage: "list.clipboard.fill")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    let done = lines.filter { $0.hasPrefix("☑") }.count
                    let total = lines.filter { $0.hasPrefix("☑") || $0.hasPrefix("☐") }.count
                    Text("\(done)/\(total)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            if line.hasPrefix("☑") {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                Text(String(line.dropFirst(2))).strikethrough().foregroundStyle(.secondary)
                            } else if line.hasPrefix("☐") {
                                Image(systemName: "circle").foregroundStyle(.secondary)
                                Text(String(line.dropFirst(2)))
                            } else {
                                Text(line).foregroundStyle(.secondary)
                            }
                        }
                        .font(.subheadline)
                    }
                    Text("テスト範囲ノートで更新したら、もう一度送ると反映されます。")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .surface()
    }
}

/// クリップボードから取り込むボタン（設定などで使う）
struct PasteImportButton: View {
    @State private var payload: TestRangePayload?
    @State private var failed = false

    var body: some View {
        Button {
            if let s = UIPasteboard.general.string, let p = TestRangePayload.parse(text: s) {
                payload = p
            } else {
                failed = true
            }
        } label: {
            Label("テスト範囲ノートから取り込む", systemImage: "square.and.arrow.down.on.square.fill")
        }
        .sheet(item: $payload) { p in TestImportView(payload: p) }
        .alert("読み取れませんでした", isPresented: $failed) {
            Button("OK") {}
        } message: {
            Text("テスト範囲ノートの「Tang-goに送る」でコピーしてから、もう一度押してください。")
        }
    }
}
