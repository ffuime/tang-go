import SwiftUI
import SwiftData
import AVFoundation

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Pref.appearance) private var appearance = 0
    @AppStorage(Pref.newPerDay) private var newPerDay = 10
    @AppStorage(Pref.dailyGoal) private var dailyGoal = 30
    @AppStorage(Pref.hesitation) private var hesitation = true
    @AppStorage(Pref.autoSpeak) private var autoSpeak = false
    @AppStorage(Pref.studyDays) private var studyDays = ""
    @AppStorage(Pref.speechRate) private var speechRate = 0.45
    @AppStorage(Pref.voiceID) private var voiceID = ""
    @Bindable private var theme = Theme.shared
    @Query private var words: [Word]

    private var voices: [AVSpeechSynthesisVoice] { Speaker.englishVoices }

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

                    VStack(alignment: .leading, spacing: 10) {
                        Label("アクセントカラー", systemImage: "paintpalette.fill")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(Theme.accentChoices.indices, id: \.self) { i in
                                    Button {
                                        withAnimation(.snappy) { theme.accentIndex = i }
                                    } label: {
                                        Circle()
                                            .fill(Theme.accentChoices[i].color.gradient)
                                            .frame(width: 32, height: 32)
                                            .overlay {
                                                if theme.accentIndex == i {
                                                    Image(systemName: "checkmark")
                                                        .font(.caption.weight(.heavy))
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                            .padding(3)
                                            .overlay(Circle().strokeBorder(theme.accentIndex == i ? Theme.accentChoices[i].color : .clear, lineWidth: 2))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(Theme.accentChoices[i].name)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .sensoryFeedback(.selection, trigger: theme.accentIndex)

                    VStack(alignment: .leading, spacing: 10) {
                        Label("文字の大きさ", systemImage: "textformat.size")
                        Picker("文字の大きさ", selection: $theme.textSizeIndex) {
                            ForEach(Theme.textSizes.indices, id: \.self) { i in
                                Text(Theme.textSizes[i].name).tag(i)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section {
                    Stepper(value: $dailyGoal, in: 5...300, step: 5) {
                        Label("1日の目標 \(dailyGoal)問", systemImage: "target")
                    }
                    Stepper(value: $newPerDay, in: 3...50) { Label("1日の新しい単語 \(newPerDay)語", systemImage: "sparkles") }
                } header: {
                    Text("学習")
                } footer: {
                    Text("目標はトップのリングで確認できます。新しい単語の数は、テスト日を設定していないフォルダで使います。")
                }

                Section {
                    Toggle(isOn: $hesitation) { Label("迷い判定", systemImage: "clock.badge.questionmark.fill") }
                } footer: {
                    Text("正解しても答えるまでに時間がかかった単語は「あやしい」として、翌日にもう一度出します。")
                }

                Section {
                    Picker(selection: $voiceID) {
                        Text("標準（アメリカ）").tag("")
                        ForEach(voices, id: \.identifier) { v in
                            Text("\(v.name)（\(Speaker.regionName(v.language))）\(v.quality == .enhanced || v.quality == .premium ? " ★" : "")")
                                .tag(v.identifier)
                        }
                    } label: {
                        Label("声", systemImage: "person.wave.2.fill")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("速さ", systemImage: "gauge.with.dots.needle.50percent")
                            Spacer()
                            Text(rateLabel)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "tortoise.fill").foregroundStyle(.secondary)
                            Slider(value: $speechRate, in: 0.1...0.6, step: 0.05)
                            Image(systemName: "hare.fill").foregroundStyle(.secondary)
                        }
                    }
                    Button {
                        Speaker.shared.speak("This is how your words will sound.")
                    } label: {
                        Label("試しに聞く", systemImage: "play.circle.fill")
                    }
                    Toggle(isOn: $autoSpeak) { Label("英語を自動で読み上げ", systemImage: "speaker.wave.2.fill") }
                } header: {
                    Text("読み上げ")
                } footer: {
                    Text("読み上げボタンを長押しすると、さらにゆっくり読みます。★は高音質の声です。声を増やすには、iPhoneの「設定」→「アクセシビリティ」→「読み上げコンテンツ」→「声」から英語の声をダウンロードしてください。")
                }

                Section {
                    PasteImportButton()
                } header: {
                    Text("連携")
                } footer: {
                    Text("テスト範囲ノートの「Tang-goに送る」を押すと、そのまま開いて取り込めます。開けないときは、そこでコピーしてからこのボタンを押してください。")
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
        .tint(theme.accent)
        .dynamicTypeSize(theme.dynamicType)
    }

    private var rateLabel: String {
        switch speechRate {
        case ..<0.25: return "かなりゆっくり"
        case ..<0.38: return "ゆっくり"
        case ..<0.5: return "ふつう"
        default: return "速い"
        }
    }
}
