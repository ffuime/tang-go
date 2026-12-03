import UIKit
import Photos

// MARK: - スキャン画像の保管（アプリ内の Documents/Scame）

struct ScanItem: Identifiable, Hashable {
    let url: URL
    var id: String { url.lastPathComponent }
}

enum ScameStore {
    private static var folder: URL {
        let url = URL.documentsDirectory.appending(path: "Scame", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 新しい順。ファイル名が作成日時になっている
    static func items() -> [ScanItem] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls
            .filter { $0.pathExtension == "jpg" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .map { ScanItem(url: $0) }
    }

    @discardableResult
    static func add(_ image: UIImage) -> Bool {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return false }
        let millis = Int(Date().timeIntervalSince1970 * 1000)
        let url = folder.appending(path: "\(millis).jpg")
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    static func delete(_ item: ScanItem) {
        try? FileManager.default.removeItem(at: item.url)
    }

    static func thumbnail(_ item: ScanItem) -> UIImage? {
        guard let image = UIImage(contentsOfFile: item.url.path) else { return nil }
        // 縦横比を保ったまま小さくする
        let ratio = min(1, 400 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        return image.preparingThumbnail(of: size) ?? image
    }

    /// 順番どおりに縦につなげた1枚にする
    static func joined(_ images: [UIImage]) -> UIImage? {
        guard !images.isEmpty else { return nil }
        var width = min(1600, images.map { $0.size.width }.max() ?? 1600)
        func total(_ w: CGFloat) -> CGFloat {
            images.reduce(0) { $0 + $1.size.height * w / max(1, $1.size.width) }
        }
        // 長くなりすぎるときは全体を縮める
        let height = total(width)
        if height > 16000 { width *= 16000 / height }
        let gap: CGFloat = 12
        let size = CGSize(width: width.rounded(), height: (total(width) + gap * CGFloat(images.count - 1)).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.systemGray4.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            var y: CGFloat = 0
            for image in images {
                let h = image.size.height * size.width / max(1, image.size.width)
                image.draw(in: CGRect(x: 0, y: y, width: size.width, height: h))
                y += h + gap
            }
        }
    }

    static func saveToPhotos(_ image: UIImage) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                _ = PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            return true
        } catch {
            return false
        }
    }
}
