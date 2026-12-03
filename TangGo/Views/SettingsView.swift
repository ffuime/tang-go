import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Pref.appearance) private var appearance = 0
    @AppStorage(Pref.newPerDay) private var newPerDay = 10
    @AppStorage(Pref.hesitation) private var hesitation = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @Query private var words: [Word]

    var body: some View {
        NavigationStack {
            Form {
                Section("見た目") {
                    Picker("テーマ", selection: $appearance) {
                        Text("端末に合わせる").tag(0)
                        Text("ライト").tag(1)
                        Text("ダーク").tag(2)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Stepper("1日の新しい単語：\(newPerDay)語", value: $newPerDay, in: 3...50)
                } header: {
                    Text("学習")
                } footer: {
                    Text("テスト日を設定していないフォルダで使います。テスト日があるフォルダは残り日数から自動で決まります。")
                }

                Section {
                    Toggle("迷い判定", isOn: $hesitation)
                } footer: {
                    Text("正解しても答えるまでに時間がかかった単語は「あやしい」として、翌日にもう一度出します。")
                }

                Section {
                    Toggle("英語を自動で読み上げ", isOn: $autoSpeak)
                }

                Section("記録") {
                    LabeledContent("登録した単語", value: "\(words.count)語")
                    LabeledContent("覚えた単語", value: "\(words.filter(\.isMastered).count)語")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
        }
    }
}
