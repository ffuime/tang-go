import SwiftUI
import UIKit
import Vision
import PhotosUI

// MARK: - 写真から文字を読み取る

enum TextRecognizer {
    /// 上から順に行ごとの文字を返す
    static func recognize(_ image: UIImage) async -> [String] {
        guard let cg = image.cgImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["ja-JP", "en-US"]
                let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
                try? handler.perform([request])
                let obs = request.results ?? []
                let lines = obs
                    .sorted { a, b in
                        // 同じ高さなら左から
                        if abs(a.boundingBox.midY - b.boundingBox.midY) < 0.01 {
                            return a.boundingBox.minX < b.boundingBox.minX
                        }
                        return a.boundingBox.midY > b.boundingBox.midY
                    }
                    .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                cont.resume(returning: lines)
            }
        }
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

// MARK: - カメラ

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - 読み取った行を選ぶ

struct OCRSelectView: View {
    let lines: [String]
    let onAdd: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<Int> = []

    var body: some View {
        NavigationStack {
            List {
                if lines.isEmpty {
                    ContentUnavailableView("文字が見つかりませんでした", systemImage: "text.viewfinder", description: Text("明るい場所で、文字が大きく写るように撮ってみてください。"))
                } else {
                    Section {
                        ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                            Button {
                                if selected.contains(i) { selected.remove(i) } else { selected.insert(i) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selected.contains(i) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(selected.contains(i) ? Color.accentColor : Color.secondary)
                                    Text(line)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    } header: {
                        Text("登録したい行を選んでください")
                    } footer: {
                        Text("「apple りんご」のように英語と意味が同じ行にあると、そのまま単語になります。追加したあとで文字を直せます。")
                    }
                }
            }
            .navigationTitle("読み取り結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        selected = selected.count == lines.count ? [] : Set(lines.indices)
                    } label: {
                        Image(systemName: selected.count == lines.count && !lines.isEmpty ? "checklist.unchecked" : "checklist.checked")
                    }
                    .accessibilityLabel("すべて選択")
                    .disabled(lines.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton(label: "追加") {
                        onAdd(lines.indices.filter { selected.contains($0) }.map { lines[$0] })
                        dismiss()
                    }
                    .disabled(selected.isEmpty)
                }
            }
            .onAppear {
                // 英字を含む行を最初から選んでおく
                selected = Set(lines.indices.filter { lines[$0].contains(where: { $0.isASCII && $0.isLetter }) })
            }
        }
    }
}

// MARK: - 内蔵辞書

struct DictionaryView: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }

    func updateUIViewController(_ uiViewController: UIReferenceLibraryViewController, context: Context) {}
}

struct DictionaryTerm: Identifiable {
    let id = UUID()
    let term: String
}

struct DictionaryButton: View {
    let term: String
    var size: CGFloat = 38
    @State private var shown: DictionaryTerm?

    var body: some View {
        Button {
            shown = DictionaryTerm(term: term)
        } label: {
            Image(systemName: "book.fill")
                .font(.headline)
                .foregroundStyle(Color.accentColor)
                .frame(width: size, height: size)
                .glassCircle()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("辞書で調べる")
        .sheet(item: $shown) { t in
            DictionaryView(term: t.term)
                .ignoresSafeArea()
        }
    }
}
