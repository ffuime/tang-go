import UIKit
import Vision

// MARK: - ピクセル画像（RGBA）

struct PixelImage {
    let width: Int
    let height: Int
    var data: [UInt8]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        self.data = [UInt8](repeating: 255, count: width * height * 4)
    }

    init?(_ image: UIImage) {
        guard let cg = image.cgImage else { return nil }
        self.init(width: cg.width, height: cg.height)
        let w = width
        let h = height
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        if !ok { return nil }
    }

    func uiImage() -> UIImage? {
        guard let provider = CGDataProvider(data: Data(data) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true,
                               intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

extension UIImage {
    /// 向きを直し、長辺を maxSide 以下にする
    func normalized(maxSide: CGFloat) -> UIImage {
        let w = size.width * scale
        let h = size.height * scale
        let ratio = min(1, maxSide / max(w, h))
        let target = CGSize(width: max(1, (w * ratio).rounded()), height: max(1, (h * ratio).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

// MARK: - 紙の形

/// 座標はすべて画像に対する 0〜1（左上が原点）
struct PageShape: Equatable {
    /// 左上・右上・右下・左下
    var corners: [CGPoint]
    /// 辺の中央のずれ（上・右・下・左）。0 ならまっすぐ
    var bends: [CGSize] = Array(repeating: .zero, count: 4)

    static let full = PageShape(corners: [
        CGPoint(x: 0.06, y: 0.06), CGPoint(x: 0.94, y: 0.06),
        CGPoint(x: 0.94, y: 0.94), CGPoint(x: 0.06, y: 0.94)
    ])

    /// 単位正方形の (u, v) が画像のどこにあたるか
    func mapper() -> PageMapper { PageMapper(self) }
}

struct PageMapper {
    private let a, b, c, d, e, f, g, h: Double
    private let bends: [CGSize]

    init(_ shape: PageShape) {
        let x0 = Double(shape.corners[0].x), y0 = Double(shape.corners[0].y)
        let x1 = Double(shape.corners[1].x), y1 = Double(shape.corners[1].y)
        let x2 = Double(shape.corners[2].x), y2 = Double(shape.corners[2].y)
        let x3 = Double(shape.corners[3].x), y3 = Double(shape.corners[3].y)
        let dx1 = x1 - x2
        let dx2 = x3 - x2
        let dx3 = x0 - x1 + x2 - x3
        let dy1 = y1 - y2
        let dy2 = y3 - y2
        let dy3 = y0 - y1 + y2 - y3
        var pg = 0.0
        var ph = 0.0
        let den = dx1 * dy2 - dx2 * dy1
        if abs(den) > 1e-9 {
            pg = (dx3 * dy2 - dx2 * dy3) / den
            ph = (dx1 * dy3 - dx3 * dy1) / den
        }
        g = pg
        h = ph
        a = x1 - x0 + pg * x1
        b = x3 - x0 + ph * x3
        c = x0
        d = y1 - y0 + pg * y1
        e = y3 - y0 + ph * y3
        f = y0
        bends = shape.bends
    }

    func point(_ u: Double, _ v: Double) -> (x: Double, y: Double) {
        let w = g * u + h * v + 1
        var x = (a * u + b * v + c) / w
        var y = (d * u + e * v + f) / w
        // 辺の曲がりを内側に向けてなめらかに混ぜる
        let alongU = 4 * u * (1 - u)
        let alongV = 4 * v * (1 - v)
        let top = (1 - v) * alongU
        let right = u * alongV
        let bottom = v * alongU
        let left = (1 - u) * alongV
        x += Double(bends[0].width) * top
        y += Double(bends[0].height) * top
        x += Double(bends[1].width) * right
        y += Double(bends[1].height) * right
        x += Double(bends[2].width) * bottom
        y += Double(bends[2].height) * bottom
        x += Double(bends[3].width) * left
        y += Double(bends[3].height) * left
        return (x, y)
    }
}

enum PageDetector {
    /// 端末内の書類検出で四隅を探す
    static func detect(_ image: UIImage) -> PageShape? {
        guard let cg = image.cgImage else { return nil }
        let request = VNDetectDocumentSegmentationRequest()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        guard let r = request.results?.first else { return nil }
        // Vision は左下が原点
        let points = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft].map { CGPoint(x: $0.x, y: 1 - $0.y) }
        return PageShape(corners: points)
    }
}

// MARK: - 切り抜き

enum PageWarper {
    static func warp(_ source: PixelImage, shape: PageShape, maxSide: Double = 2400) -> PixelImage {
        let sw = Double(source.width)
        let sh = Double(source.height)
        func length(_ i: Int, _ j: Int) -> Double {
            let dx = Double(shape.corners[i].x - shape.corners[j].x) * sw
            let dy = Double(shape.corners[i].y - shape.corners[j].y) * sh
            return (dx * dx + dy * dy).squareRoot()
        }
        var w = max(length(0, 1), length(3, 2))
        var h = max(length(0, 3), length(1, 2))
        let ratio = min(1, maxSide / max(w, h, 1))
        w *= ratio
        h *= ratio
        var out = PixelImage(width: max(16, Int(w)), height: max(16, Int(h)))
        let mapper = shape.mapper()
        let ow = out.width
        let oh = out.height
        let iw = source.width
        let ih = source.height

        source.data.withUnsafeBufferPointer { src in
            out.data.withUnsafeMutableBufferPointer { dst in
                for y in 0..<oh {
                    let v = (Double(y) + 0.5) / Double(oh)
                    for x in 0..<ow {
                        let u = (Double(x) + 0.5) / Double(ow)
                        let p = mapper.point(u, v)
                        let fx = min(max(p.x * sw - 0.5, 0), Double(iw - 1))
                        let fy = min(max(p.y * sh - 0.5, 0), Double(ih - 1))
                        let x0 = Int(fx)
                        let y0 = Int(fy)
                        let x1 = min(x0 + 1, iw - 1)
                        let y1 = min(y0 + 1, ih - 1)
                        let tx = fx - Double(x0)
                        let ty = fy - Double(y0)
                        let o = (y * ow + x) * 4
                        for k in 0..<3 {
                            let p00 = Double(src[(y0 * iw + x0) * 4 + k])
                            let p10 = Double(src[(y0 * iw + x1) * 4 + k])
                            let p01 = Double(src[(y1 * iw + x0) * 4 + k])
                            let p11 = Double(src[(y1 * iw + x1) * 4 + k])
                            let upper = p00 + (p10 - p00) * tx
                            let lower = p01 + (p11 - p01) * tx
                            dst[o + k] = UInt8(upper + (lower - upper) * ty)
                        }
                    }
                }
            }
        }
        return out
    }
}

// MARK: - 仕上げ（影取り・書き込み消し）

struct CleanOptions: Equatable {
    var enhance = true
    var removeRed = false
    var removePencil = false
    /// これより薄い線を鉛筆とみなす（小さいほど強く消える）
    var pencilLimit: Double = 115
}

struct EraserStroke: Equatable {
    /// 画像のピクセル座標
    var points: [CGPoint]
    var radius: CGFloat
}

/// 切り抜いた画像と、そこから推定した紙の明るさ
struct PagePrepared {
    let original: PixelImage
    /// 影を取って紙を白くした画像
    let flat: PixelImage
    private let paper: [Float]
    private let gridW: Int
    private let gridH: Int
    private static let cell = 24

    init(_ image: PixelImage) {
        original = image
        let cell = Self.cell
        let gw = (image.width + cell - 1) / cell
        let gh = (image.height + cell - 1) / cell
        var grid = [Float](repeating: 255, count: gw * gh * 3)

        // 区画ごとに明るい側の値（紙の色）をとる
        for gy in 0..<gh {
            for gx in 0..<gw {
                var hist = [Int](repeating: 0, count: 768)
                var count = 0
                for y in stride(from: gy * cell, to: min((gy + 1) * cell, image.height), by: 2) {
                    for x in stride(from: gx * cell, to: min((gx + 1) * cell, image.width), by: 2) {
                        let o = (y * image.width + x) * 4
                        for k in 0..<3 { hist[k * 256 + Int(image.data[o + k])] += 1 }
                        count += 1
                    }
                }
                for k in 0..<3 {
                    var seen = 0
                    var value = 255
                    while value > 0 {
                        seen += hist[k * 256 + value]
                        if seen * 10 >= count { break }
                        value -= 1
                    }
                    grid[(gy * gw + gx) * 3 + k] = Float(max(value, 40))
                }
            }
        }

        // 太字や図の区画が暗くならないよう、周りの明るい値を使ってからならす
        func filtered(_ input: [Float], useMax: Bool) -> [Float] {
            var out = input
            for gy in 0..<gh {
                for gx in 0..<gw {
                    for k in 0..<3 {
                        var best: Float = 0
                        var sum: Float = 0
                        var n: Float = 0
                        for yy in max(0, gy - 1)...min(gh - 1, gy + 1) {
                            for xx in max(0, gx - 1)...min(gw - 1, gx + 1) {
                                let value = input[(yy * gw + xx) * 3 + k]
                                best = max(best, value)
                                sum += value
                                n += 1
                            }
                        }
                        out[(gy * gw + gx) * 3 + k] = useMax ? best : sum / n
                    }
                }
            }
            return out
        }
        grid = filtered(filtered(grid, useMax: true), useMax: false)

        paper = grid
        gridW = gw
        gridH = gh

        var result = image
        let g = grid
        for y in 0..<image.height {
            for x in 0..<image.width {
                let o = (y * image.width + x) * 4
                let bg = Self.sample(g, gw, gh, x, y)
                let r = Self.level(image.data[o], bg.0)
                let gr = Self.level(image.data[o + 1], bg.1)
                let b = Self.level(image.data[o + 2], bg.2)
                result.data[o] = r
                result.data[o + 1] = gr
                result.data[o + 2] = b
            }
        }
        flat = result
    }

    private static func level(_ value: UInt8, _ background: Float) -> UInt8 {
        let n = Float(value) / background * 255
        // 白に近い所は白、黒に近い所は少し締める
        let stretched = (n - 20) * 255 / 210
        return UInt8(min(max(stretched, 0), 255))
    }

    private static func sample(_ grid: [Float], _ gw: Int, _ gh: Int, _ x: Int, _ y: Int) -> (Float, Float, Float) {
        let fx = min(max((Float(x) + 0.5) / Float(cell) - 0.5, 0), Float(gw - 1))
        let fy = min(max((Float(y) + 0.5) / Float(cell) - 0.5, 0), Float(gh - 1))
        let x0 = Int(fx)
        let y0 = Int(fy)
        let x1 = min(x0 + 1, gw - 1)
        let y1 = min(y0 + 1, gh - 1)
        let tx = fx - Float(x0)
        let ty = fy - Float(y0)
        func value(_ k: Int) -> Float {
            let p00 = grid[(y0 * gw + x0) * 3 + k]
            let p10 = grid[(y0 * gw + x1) * 3 + k]
            let p01 = grid[(y1 * gw + x0) * 3 + k]
            let p11 = grid[(y1 * gw + x1) * 3 + k]
            let upper = p00 + (p10 - p00) * tx
            let lower = p01 + (p11 - p01) * tx
            return upper + (lower - upper) * ty
        }
        return (value(0), value(1), value(2))
    }

    /// 消す場所の印をつけて仕上げる
    func render(options: CleanOptions, strokes: [EraserStroke]) -> PixelImage {
        let w = flat.width
        let h = flat.height
        var erase = [Bool](repeating: false, count: w * h)
        if options.removeRed { markRed(&erase) }
        if options.removePencil { markPencil(&erase, limit: Int(options.pencilLimit)) }
        for stroke in strokes { mark(&erase, stroke) }

        var out = options.enhance ? flat : original
        for y in 0..<h {
            for x in 0..<w where erase[y * w + x] {
                let o = (y * w + x) * 4
                if options.enhance {
                    out.data[o] = 255
                    out.data[o + 1] = 255
                    out.data[o + 2] = 255
                } else {
                    let bg = Self.sample(paper, gridW, gridH, x, y)
                    out.data[o] = UInt8(min(bg.0, 255))
                    out.data[o + 1] = UInt8(min(bg.1, 255))
                    out.data[o + 2] = UInt8(min(bg.2, 255))
                }
            }
        }
        return out
    }

    private func markRed(_ erase: inout [Bool]) {
        let w = flat.width
        let h = flat.height
        var core: [Int] = []
        for i in 0..<(w * h) {
            let r = Int(flat.data[i * 4])
            let g = Int(flat.data[i * 4 + 1])
            let b = Int(flat.data[i * 4 + 2])
            // 赤〜朱色〜ピンク寄りの赤
            if r > 90 && r - g > 45 && r - b > 25 && (g - b) * 2 < r - g {
                erase[i] = true
                core.append(i)
            }
        }
        // 線のふちに残る薄い赤も消す（黒い印刷は残す）
        for i in core {
            let cx = i % w
            let cy = i / w
            for y in max(0, cy - 2)...min(h - 1, cy + 2) {
                for x in max(0, cx - 2)...min(w - 1, cx + 2) {
                    let j = y * w + x
                    let r = Int(flat.data[j * 4])
                    let g = Int(flat.data[j * 4 + 1])
                    if r > 110 && r - g > 12 { erase[j] = true }
                }
            }
        }
    }

    private func markPencil(_ erase: inout [Bool], limit: Int) {
        let w = flat.width
        let h = flat.height
        var gray = [UInt8](repeating: 0, count: w * h)
        var saturation = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let r = Int(flat.data[i * 4])
            let g = Int(flat.data[i * 4 + 1])
            let b = Int(flat.data[i * 4 + 2])
            gray[i] = UInt8((r * 3 + g * 6 + b) / 10)
            saturation[i] = UInt8(max(r, g, b) - min(r, g, b))
        }
        // 濃い印刷とそのすぐ周り（2px）は守る
        var keep = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w where Int(gray[y * w + x]) < limit {
                for yy in max(0, y - 2)...min(h - 1, y + 2) {
                    for xx in max(0, x - 2)...min(w - 1, x + 2) {
                        keep[yy * w + xx] = true
                    }
                }
            }
        }
        // 残りの薄い灰色を消す（色つきの印刷は残す）
        for i in 0..<(w * h) where !keep[i] && gray[i] < 250 && saturation[i] < 45 {
            erase[i] = true
        }
    }

    private func mark(_ erase: inout [Bool], _ stroke: EraserStroke) {
        let w = flat.width
        let h = flat.height
        let r = max(1, Int(stroke.radius))
        func dot(_ cx: Int, _ cy: Int) {
            let top = max(0, cy - r)
            let bottom = min(h - 1, cy + r)
            let left = max(0, cx - r)
            let right = min(w - 1, cx + r)
            if top > bottom || left > right { return }
            for y in top...bottom {
                for x in left...right where (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r {
                    erase[y * w + x] = true
                }
            }
        }
        guard var last = stroke.points.first else { return }
        for p in stroke.points {
            let dx = p.x - last.x
            let dy = p.y - last.y
            let distance = (dx * dx + dy * dy).squareRoot()
            let steps = max(1, Int(distance / max(1, stroke.radius / 3)))
            for s in 0...steps {
                let t = CGFloat(s) / CGFloat(steps)
                dot(Int(last.x + dx * t), Int(last.y + dy * t))
            }
            last = p
        }
    }
}
