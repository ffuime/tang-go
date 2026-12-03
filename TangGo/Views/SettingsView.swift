import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Pref.appearance) private var appearance = 0
    @AppStorage(Pref.newPerDay) private var newPerDay = 10
    @AppStorage(Pref.hesitation) private var hesitation = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @AppStorage(Pref.studyDays) private var studyDays = ""
    @Query private var words: [Word]

    var body: some View {
        NavigationStack {
            Form {
                Section("見た目") {
                    Picker("テーマ", selection: $appearance) {
                        Image(systemName: "circle.lefthalf.filled").tag(0).accessibilityLabel("端末に合わせる")
                        Image(systemName: "sun.max.fill").tag(1).accessibilityLabel("ライト")
                        Image(systemName: "moon.fill").tag(2).accessibilityLabel("ダーク")
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Stepper(value: $newPerDay, in: 3...50) { Label("1日の新しい単語 \(newPerDay)語", systemImage: "sparkles") }
                } header: {
                    Text("学習")
                } footer: {
                    Text("テスト日を設定していないフォルダで使います。テスト日があるフォルダは残り日数から自動で決まります。")
                }

                Section {
                    Toggle(isOn: $hesitation) { Label("迷い判定", systemImage: "clock.badge.questionmark.fill") }
                } footer: {
                    Text("正解しても答えるまでに時間がかかった単語は「あやしい」として、翌日にもう一度出します。")
                }

                Section {
                    Toggle(isOn: $autoSpeak) { Label("英語を自動で読み上げ", systemImage: "speaker.wave.2.fill") }
                }

                Section("記録") {
                    LabeledContent { Text("\(words.count)語") } label: { Label("登録した単語", systemImage: "text.book.closed.fill") }
                    LabeledContent { Text("\(words.filter(\.isMastered).count)語") } label: { Label("覚えた単語", systemImage: "checkmark.seal.fill") }
                    LabeledContent { Text("\(Streak.current(from: studyDays))日") } label: { Label("連続学習", systemImage: "flame.fill") }
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton(label: "完了") { dismiss() }
                }
            }
        }
    }
}
