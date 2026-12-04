import SpriteKit
import UIKit

// MARK: - Endless×Infinite の絵（素材は使わず、すべてコードで描く）

enum EPal {
    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }
    static let ally = rgb(0.16, 0.46, 1.0)
    static let allyDark = rgb(0.06, 0.2, 0.6)
    static let allyLight = rgb(0.55, 0.78, 1.0)
    static let enemy = rgb(0.88, 0.2, 0.22)
    static let enemyDark = rgb(0.46, 0.06, 0.1)
    static let steel = rgb(0.8, 0.82, 0.88)
    static let steelDark = rgb(0.4, 0.42, 0.5)
    static let wood = rgb(0.68, 0.42, 0.2)
    static let woodLight = rgb(0.84, 0.56, 0.3)
    static let woodDark = rgb(0.36, 0.19, 0.08)
    static let gold = rgb(1.0, 0.82, 0.22)
    static let cyan = rgb(0.35, 0.95, 1.0)
    static let pink = rgb(1.0, 0.32, 0.72)
    static let red = rgb(1.0, 0.32, 0.32)
    static let shadow = UIColor(white: 0, alpha: 0.26)
}

enum EArt {
    private static var cache: [String: SKTexture] = [:]

    static func tex(_ key: String, _ w: CGFloat, _ h: CGFloat, _ draw: (CGContext, CGRect) -> Void) -> SKTexture {
        if let t = cache[key] { return t }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { ctx in
            draw(ctx.cgContext, rect)
        }
        let t = SKTexture(image: image)
        cache[key] = t
        return t
    }

    // MARK: 文字

    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .black) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if let d = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: d, size: size)
        }
        return base
    }

    /// 白抜きの太い数字（黒いふち付き）
    static func text(_ s: String, _ size: CGFloat, _ color: UIColor = .white,
                     stroke: UIColor = .black, width: CGFloat = -5) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [
            .font: font(size),
            .foregroundColor: color,
            .strokeColor: stroke,
            .strokeWidth: width,
        ])
    }

    // MARK: 描画の道具

    static func ellipse(_ c: CGContext, _ r: CGRect, _ color: UIColor) {
        c.setFillColor(color.cgColor)
        c.fillEllipse(in: r)
    }

    static func rounded(_ c: CGContext, _ r: CGRect, _ radius: CGFloat, _ color: UIColor) {
        c.setFillColor(color.cgColor)
        c.addPath(UIBezierPath(roundedRect: r, cornerRadius: radius).cgPath)
        c.fillPath()
    }

    static func gradient(_ c: CGContext, _ path: CGPath, _ colors: [UIColor], in r: CGRect, vertical: Bool = true) {
        c.saveGState()
        c.addPath(path)
        c.clip()
        let cg = colors.map { $0.cgColor } as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cg, locations: nil) {
            let end = vertical ? CGPoint(x: r.minX, y: r.maxY) : CGPoint(x: r.maxX, y: r.minY)
            c.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: end, options: [])
        }
        c.restoreGState()
    }

    static func radial(_ c: CGContext, _ center: CGPoint, _ radius: CGFloat, _ colors: [UIColor], fillOutside: Bool = false) {
        let cg = colors.map { $0.cgColor } as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cg, locations: nil) else { return }
        c.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius,
                             options: fillOutside ? [.drawsAfterEndLocation] : [])
    }

    static func polygon(_ c: CGContext, _ pts: [CGPoint], _ color: UIColor) {
        guard let first = pts.first else { return }
        c.setFillColor(color.cgColor)
        c.beginPath()
        c.move(to: first)
        for p in pts.dropFirst() { c.addLine(to: p) }
        c.closePath()
        c.fillPath()
    }

    static func symbol(_ name: String, in r: CGRect, color: UIColor = .white) {
        let cfg = UIImage.SymbolConfiguration(pointSize: r.height, weight: .heavy)
        guard let img = UIImage(systemName: name, withConfiguration: cfg)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        let s = img.size
        guard s.width > 0, s.height > 0 else { return }
        let k = min(r.width / s.width, r.height / s.height)
        let w = s.width * k, h = s.height * k
        img.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
    }

    // MARK: 兵

    /// 味方のクロスボウ兵（上が前）
    static var ally: SKTexture {
        tex("ally", 22, 22) { c, _ in
            ellipse(c, CGRect(x: 3, y: 12, width: 17, height: 9), EPal.shadow)
            ellipse(c, CGRect(x: 2.5, y: 3, width: 17, height: 17), EPal.allyDark)
            ellipse(c, CGRect(x: 3.5, y: 3.5, width: 15, height: 15), EPal.ally)
            c.setFillColor(EPal.woodDark.cgColor)
            c.fill(CGRect(x: 1.5, y: 3.6, width: 19, height: 2.8))
            c.setFillColor(EPal.wood.cgColor)
            c.fill(CGRect(x: 10, y: 0.5, width: 2, height: 9))
            ellipse(c, CGRect(x: 6.5, y: 7, width: 9, height: 9), EPal.steelDark)
            ellipse(c, CGRect(x: 7, y: 7.2, width: 8, height: 8), EPal.steel)
            ellipse(c, CGRect(x: 8.3, y: 8.2, width: 3, height: 2.4), UIColor(white: 1, alpha: 0.85))
        }
    }

    /// 敵の盾兵（下が前）
    static var enemy: SKTexture {
        tex("enemy", 22, 22) { c, _ in
            ellipse(c, CGRect(x: 3, y: 12, width: 17, height: 9), EPal.shadow)
            ellipse(c, CGRect(x: 3, y: 2, width: 17, height: 17), EPal.enemyDark)
            ellipse(c, CGRect(x: 4, y: 2.5, width: 15, height: 15), EPal.enemy)
            ellipse(c, CGRect(x: 0.5, y: 9.5, width: 11, height: 11), EPal.steelDark)
            ellipse(c, CGRect(x: 1.5, y: 10.5, width: 9, height: 9), EPal.enemy)
            ellipse(c, CGRect(x: 3.5, y: 12.5, width: 5, height: 5), EPal.steel)
            ellipse(c, CGRect(x: 8, y: 5, width: 9, height: 9), EPal.steelDark)
            ellipse(c, CGRect(x: 8.5, y: 5.2, width: 8, height: 8), EPal.steel)
            ellipse(c, CGRect(x: 10, y: 6, width: 3, height: 2.4), UIColor(white: 1, alpha: 0.8))
        }
    }

    /// 猪に乗った重い敵
    static var brute: SKTexture {
        tex("brute", 30, 28) { c, _ in
            ellipse(c, CGRect(x: 3, y: 16, width: 24, height: 11), EPal.shadow)
            ellipse(c, CGRect(x: 3, y: 2, width: 24, height: 22), EPal.rgb(0.32, 0.18, 0.1))
            ellipse(c, CGRect(x: 4.5, y: 3, width: 21, height: 19), EPal.rgb(0.62, 0.38, 0.2))
            ellipse(c, CGRect(x: 8, y: 14, width: 14, height: 11), EPal.rgb(0.42, 0.24, 0.13))
            c.setFillColor(UIColor.white.cgColor)
            c.fill(CGRect(x: 9, y: 21, width: 2.2, height: 5))
            c.fill(CGRect(x: 18.8, y: 21, width: 2.2, height: 5))
            ellipse(c, CGRect(x: 9.5, y: 4, width: 11, height: 11), EPal.enemy)
            ellipse(c, CGRect(x: 11.5, y: 6, width: 7, height: 7), EPal.steel)
            polygon(c, [CGPoint(x: 4, y: 6), CGPoint(x: 9, y: 9), CGPoint(x: 5, y: 12)], EPal.steel)
            polygon(c, [CGPoint(x: 26, y: 6), CGPoint(x: 21, y: 9), CGPoint(x: 25, y: 12)], EPal.steel)
        }
    }

    /// ボス（大きな斧と槌の将軍）
    static var boss: SKTexture {
        tex("boss", 110, 104) { c, _ in
            ellipse(c, CGRect(x: 14, y: 64, width: 82, height: 36), EPal.shadow)
            // 斧
            c.setFillColor(EPal.woodDark.cgColor)
            c.fill(CGRect(x: 10, y: 20, width: 6, height: 70))
            polygon(c, [CGPoint(x: 13, y: 62), CGPoint(x: -2, y: 50), CGPoint(x: 0, y: 84), CGPoint(x: 13, y: 76)], EPal.steel)
            // 槌
            c.setFillColor(EPal.woodDark.cgColor)
            c.fill(CGRect(x: 94, y: 14, width: 6, height: 66))
            rounded(c, CGRect(x: 84, y: 6, width: 26, height: 22), 5, EPal.gold)
            rounded(c, CGRect(x: 86, y: 12, width: 22, height: 6), 2, EPal.rgb(0.5, 0.36, 0.05))
            // 体
            ellipse(c, CGRect(x: 18, y: 14, width: 74, height: 72), EPal.enemyDark)
            ellipse(c, CGRect(x: 21, y: 15, width: 68, height: 66), EPal.enemy)
            // 肩当て
            ellipse(c, CGRect(x: 12, y: 18, width: 34, height: 30), EPal.rgb(0.55, 0.4, 0.05))
            ellipse(c, CGRect(x: 14, y: 18, width: 30, height: 26), EPal.gold)
            ellipse(c, CGRect(x: 64, y: 18, width: 34, height: 30), EPal.rgb(0.55, 0.4, 0.05))
            ellipse(c, CGRect(x: 66, y: 18, width: 30, height: 26), EPal.gold)
            // 胸
            rounded(c, CGRect(x: 40, y: 46, width: 30, height: 26), 8, EPal.rgb(0.18, 0.16, 0.2))
            polygon(c, [CGPoint(x: 55, y: 50), CGPoint(x: 64, y: 60), CGPoint(x: 55, y: 70), CGPoint(x: 46, y: 60)], EPal.gold)
            // かぶと
            ellipse(c, CGRect(x: 38, y: 24, width: 34, height: 32), EPal.steelDark)
            ellipse(c, CGRect(x: 40, y: 24, width: 30, height: 29), EPal.steel)
            polygon(c, [CGPoint(x: 41, y: 30), CGPoint(x: 28, y: 12), CGPoint(x: 46, y: 26)], .white)
            polygon(c, [CGPoint(x: 69, y: 30), CGPoint(x: 82, y: 12), CGPoint(x: 64, y: 26)], .white)
            rounded(c, CGRect(x: 45, y: 40, width: 20, height: 5), 2, EPal.rgb(0.15, 0.1, 0.12))
            ellipse(c, CGRect(x: 46, y: 27, width: 8, height: 5), UIColor(white: 1, alpha: 0.8))
        }
    }

    /// 盾の騎士（主人公その1）
    static var lordKnight: SKTexture {
        tex("lordKnight", 36, 36) { c, _ in
            ellipse(c, CGRect(x: 5, y: 20, width: 27, height: 14), EPal.shadow)
            polygon(c, [CGPoint(x: 6, y: 10), CGPoint(x: 31, y: 10), CGPoint(x: 34, y: 33), CGPoint(x: 3, y: 33)], EPal.ally)
            ellipse(c, CGRect(x: 8, y: 6, width: 21, height: 21), EPal.steelDark)
            ellipse(c, CGRect(x: 9, y: 6.5, width: 19, height: 19), EPal.steel)
            ellipse(c, CGRect(x: 12, y: 9, width: 13, height: 13), EPal.rgb(0.42, 0.26, 0.16))
            rounded(c, CGRect(x: 1, y: 2, width: 15, height: 18), 6, EPal.allyDark)
            rounded(c, CGRect(x: 2.5, y: 3.5, width: 12, height: 15), 5, EPal.ally)
            c.setFillColor(UIColor.white.cgColor)
            c.fill(CGRect(x: 7.5, y: 5.5, width: 2, height: 11))
            c.fill(CGRect(x: 4.5, y: 9, width: 8, height: 2))
            c.setFillColor(EPal.steel.cgColor)
            c.fill(CGRect(x: 28, y: 0, width: 2.4, height: 16))
        }
    }

    /// クロスボウの領主（主人公その2）
    static var lordArcher: SKTexture {
        tex("lordArcher", 36, 36) { c, _ in
            ellipse(c, CGRect(x: 5, y: 20, width: 27, height: 14), EPal.shadow)
            polygon(c, [CGPoint(x: 5, y: 12), CGPoint(x: 31, y: 12), CGPoint(x: 33, y: 34), CGPoint(x: 3, y: 34)], EPal.rgb(0.2, 0.55, 1.0))
            ellipse(c, CGRect(x: 8, y: 8, width: 21, height: 21), EPal.allyLight)
            ellipse(c, CGRect(x: 11, y: 10, width: 15, height: 15), EPal.rgb(0.78, 0.5, 0.3))
            ellipse(c, CGRect(x: 12, y: 10, width: 13, height: 9), EPal.rgb(0.45, 0.25, 0.12))
            c.setFillColor(EPal.woodDark.cgColor)
            c.fill(CGRect(x: 2, y: 4, width: 32, height: 3.4))
            c.setFillColor(EPal.wood.cgColor)
            c.fill(CGRect(x: 17, y: 0, width: 3, height: 14))
            c.setFillColor(EPal.gold.cgColor)
            c.fill(CGRect(x: 17.5, y: 0, width: 2, height: 3))
        }
    }

    // MARK: 矢と光

    static var arrow: SKTexture { arrowTex("arrow", EPal.rgb(1, 0.55, 0.2), 6, 30) }
    static var goldArrow: SKTexture { arrowTex("goldArrow", EPal.gold, 7, 36) }
    static var lordArrow: SKTexture { arrowTex("lordArrow", EPal.cyan, 10, 46) }
    static var rainArrow: SKTexture { arrowTex("rainArrow", EPal.rgb(0.75, 0.9, 1), 5, 34) }

    private static func arrowTex(_ key: String, _ color: UIColor, _ w: CGFloat, _ h: CGFloat) -> SKTexture {
        tex(key, w, h) { c, r in
            let shaft = UIBezierPath(rect: CGRect(x: w * 0.3, y: h * 0.2, width: w * 0.4, height: h * 0.8)).cgPath
            gradient(c, shaft, [UIColor.white, color, color.withAlphaComponent(0)], in: CGRect(x: 0, y: h * 0.2, width: w, height: h * 0.8))
            polygon(c, [CGPoint(x: w / 2, y: 0), CGPoint(x: w, y: h * 0.26), CGPoint(x: 0, y: h * 0.26)], .white)
        }
    }

    static var spark: SKTexture {
        tex("spark", 24, 24) { c, r in
            radial(c, CGPoint(x: 12, y: 12), 12, [UIColor.white, UIColor(white: 1, alpha: 0.5), UIColor(white: 1, alpha: 0)])
        }
    }

    static var glow: SKTexture {
        tex("glow", 96, 96) { c, _ in
            radial(c, CGPoint(x: 48, y: 48), 48, [UIColor(white: 1, alpha: 0.9), UIColor(white: 1, alpha: 0.25), UIColor(white: 1, alpha: 0)])
        }
    }

    static var ring: SKTexture {
        tex("ring", 128, 128) { c, _ in
            c.setStrokeColor(UIColor(white: 1, alpha: 0.35).cgColor)
            c.setLineWidth(12)
            c.strokeEllipse(in: CGRect(x: 8, y: 8, width: 112, height: 112))
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineWidth(4)
            c.strokeEllipse(in: CGRect(x: 8, y: 8, width: 112, height: 112))
        }
    }

    static var shard: SKTexture {
        tex("shard", 10, 6) { c, _ in
            polygon(c, [CGPoint(x: 0, y: 3), CGPoint(x: 6, y: 0), CGPoint(x: 10, y: 3), CGPoint(x: 5, y: 6)], .white)
        }
    }

    static var blood: SKTexture {
        tex("blood", 44, 32) { c, _ in
            let red = EPal.rgb(0.75, 0.05, 0.08, 0.85)
            ellipse(c, CGRect(x: 6, y: 8, width: 30, height: 18), red)
            ellipse(c, CGRect(x: 2, y: 4, width: 14, height: 10), red)
            ellipse(c, CGRect(x: 28, y: 18, width: 14, height: 10), red)
            ellipse(c, CGRect(x: 20, y: 2, width: 9, height: 7), red)
        }
    }

    /// 画面のふちを光らせる
    static var vignette: SKTexture {
        tex("vignette", 90, 160) { c, _ in
            c.saveGState()
            c.scaleBy(x: 1, y: 160.0 / 90.0)
            radial(c, CGPoint(x: 45, y: 45), 64, [UIColor(white: 1, alpha: 0), UIColor(white: 1, alpha: 0), UIColor(white: 1, alpha: 0.85)], fillOutside: true)
            c.restoreGState()
        }
    }

    // MARK: 物

    static var barrel: SKTexture {
        tex("barrel", 60, 58) { c, _ in
            ellipse(c, CGRect(x: 6, y: 46, width: 48, height: 12), EPal.shadow)
            let r = CGRect(x: 4, y: 4, width: 52, height: 48)
            gradient(c, UIBezierPath(roundedRect: r, cornerRadius: 14).cgPath,
                     [EPal.woodDark, EPal.wood, EPal.woodLight, EPal.wood, EPal.woodDark], in: r, vertical: false)
            c.setStrokeColor(EPal.woodDark.withAlphaComponent(0.5).cgColor)
            c.setLineWidth(1)
            for x in stride(from: CGFloat(13), through: 47, by: 8.5) {
                c.move(to: CGPoint(x: x, y: 6))
                c.addLine(to: CGPoint(x: x, y: 50))
            }
            c.strokePath()
            rounded(c, CGRect(x: 4, y: 10, width: 52, height: 5), 2, EPal.rgb(0.24, 0.24, 0.3))
            rounded(c, CGRect(x: 4, y: 41, width: 52, height: 5), 2, EPal.rgb(0.24, 0.24, 0.3))
            rounded(c, CGRect(x: 6, y: 10.5, width: 48, height: 1.5), 1, UIColor(white: 1, alpha: 0.3))
        }
    }

    static var bomb: SKTexture {
        tex("bomb", 52, 54) { c, _ in
            ellipse(c, CGRect(x: 8, y: 42, width: 38, height: 11), EPal.shadow)
            ellipse(c, CGRect(x: 6, y: 10, width: 40, height: 40), EPal.rgb(0.1, 0.1, 0.14))
            ellipse(c, CGRect(x: 8, y: 11, width: 36, height: 36), EPal.rgb(0.22, 0.22, 0.28))
            ellipse(c, CGRect(x: 14, y: 16, width: 10, height: 7), UIColor(white: 1, alpha: 0.5))
            rounded(c, CGRect(x: 22, y: 5, width: 9, height: 8), 2, EPal.steelDark)
            symbol("flame.fill", in: CGRect(x: 26, y: 0, width: 14, height: 12), color: EPal.rgb(1, 0.6, 0.1))
            symbol("exclamationmark", in: CGRect(x: 18, y: 20, width: 16, height: 22), color: EPal.red)
        }
    }

    /// 門（style: 0 青＝増える, 1 赤＝減る, 2 紫＝かけ算, 3 金＝MAX）
    static func gate(_ width: CGFloat, _ style: Int) -> SKTexture {
        let w = max(60, (width / 4).rounded() * 4)
        return tex("gate\(Int(w))_\(style)", w, 58) { c, _ in
            let colors: [UIColor]
            switch style {
            case 1: colors = [EPal.rgb(1, 0.45, 0.45), EPal.rgb(0.72, 0.06, 0.12)]
            case 2: colors = [EPal.rgb(0.86, 0.55, 1), EPal.rgb(0.42, 0.14, 0.86)]
            case 3: colors = [EPal.rgb(1, 0.97, 0.66), EPal.rgb(1, 0.68, 0.08)]
            default: colors = [EPal.rgb(0.4, 0.78, 1), EPal.rgb(0.08, 0.36, 0.92)]
            }
            let panel = CGRect(x: 7, y: 8, width: w - 14, height: 42)
            let path = UIBezierPath(roundedRect: panel, cornerRadius: 9).cgPath
            c.saveGState()
            c.setAlpha(0.88)
            gradient(c, path, colors, in: panel)
            c.restoreGState()
            c.setStrokeColor(UIColor(white: 1, alpha: 0.85).cgColor)
            c.setLineWidth(2.5)
            c.addPath(path)
            c.strokePath()
            rounded(c, CGRect(x: 11, y: 11, width: w - 22, height: 6), 3, UIColor(white: 1, alpha: 0.35))
            let post = colors[1].withAlphaComponent(1)
            rounded(c, CGRect(x: 0, y: 0, width: 12, height: 58), 4, post)
            rounded(c, CGRect(x: w - 12, y: 0, width: 12, height: 58), 4, post)
            rounded(c, CGRect(x: 2, y: 2, width: 4, height: 54), 2, UIColor(white: 1, alpha: 0.4))
            rounded(c, CGRect(x: w - 10, y: 2, width: 4, height: 54), 2, UIColor(white: 1, alpha: 0.4))
        }
    }

    /// ヒーローのカード
    static func card(_ hero: EHero) -> SKTexture {
        tex("card\(hero.rawValue)", 46, 56) { c, _ in
            let r = CGRect(x: 2, y: 2, width: 42, height: 52)
            let path = UIBezierPath(roundedRect: r, cornerRadius: 9).cgPath
            gradient(c, path, [hero.color.withAlphaComponent(1), hero.dark], in: r)
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineWidth(2.5)
            c.addPath(path)
            c.strokePath()
            rounded(c, CGRect(x: 6, y: 5, width: 34, height: 8), 4, UIColor(white: 1, alpha: 0.25))
            symbol(hero.symbol, in: CGRect(x: 8, y: 13, width: 30, height: 30))
        }
    }

    /// 丸いアイコン（強化アイテム）
    static func icon(_ name: String, _ color: UIColor) -> SKTexture {
        tex("icon_\(name)", 42, 42) { c, _ in
            let r = CGRect(x: 2, y: 2, width: 38, height: 38)
            gradient(c, UIBezierPath(ovalIn: r).cgPath, [color.withAlphaComponent(1), color.withAlphaComponent(0.6)], in: r)
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineWidth(2.5)
            c.strokeEllipse(in: r.insetBy(dx: 1.2, dy: 1.2))
            symbol(name, in: r.insetBy(dx: 9, dy: 9))
        }
    }

    // MARK: 景色

    static func tree(_ biome: Int) -> SKTexture {
        tex("tree\(biome)", 46, 62) { c, _ in
            ellipse(c, CGRect(x: 6, y: 52, width: 34, height: 9), EPal.shadow)
            switch biome {
            case 2: // 溶岩：黒曜石のとげ
                polygon(c, [CGPoint(x: 10, y: 56), CGPoint(x: 16, y: 8), CGPoint(x: 24, y: 56)], EPal.rgb(0.12, 0.08, 0.12))
                polygon(c, [CGPoint(x: 20, y: 56), CGPoint(x: 30, y: 20), CGPoint(x: 38, y: 56)], EPal.rgb(0.2, 0.12, 0.16))
                c.setStrokeColor(EPal.rgb(1, 0.45, 0.1).cgColor)
                c.setLineWidth(1.5)
                c.move(to: CGPoint(x: 16, y: 18)); c.addLine(to: CGPoint(x: 18, y: 34)); c.addLine(to: CGPoint(x: 15, y: 48))
                c.move(to: CGPoint(x: 30, y: 30)); c.addLine(to: CGPoint(x: 28, y: 44))
                c.strokePath()
            case 3: // ネオン：光る結晶
                polygon(c, [CGPoint(x: 14, y: 56), CGPoint(x: 18, y: 10), CGPoint(x: 26, y: 4), CGPoint(x: 28, y: 56)], EPal.rgb(0.2, 0.9, 1, 0.85))
                polygon(c, [CGPoint(x: 24, y: 56), CGPoint(x: 32, y: 22), CGPoint(x: 38, y: 30), CGPoint(x: 36, y: 56)], EPal.rgb(1, 0.3, 0.85, 0.85))
                polygon(c, [CGPoint(x: 18, y: 12), CGPoint(x: 22, y: 8), CGPoint(x: 21, y: 50), CGPoint(x: 18, y: 52)], UIColor(white: 1, alpha: 0.6))
            default: // 雪原・砂漠：針葉樹
                let leaf = biome == 1 ? EPal.rgb(0.62, 0.44, 0.24) : EPal.rgb(0.2, 0.36, 0.42)
                let cap = biome == 1 ? EPal.rgb(0.86, 0.68, 0.42) : UIColor.white
                c.setFillColor(EPal.woodDark.cgColor)
                c.fill(CGRect(x: 20.5, y: 44, width: 5, height: 12))
                for i in 0..<3 {
                    let top = CGFloat(4 + i * 13)
                    let half = CGFloat(9 + i * 5)
                    polygon(c, [CGPoint(x: 23, y: top), CGPoint(x: 23 + half, y: top + 22), CGPoint(x: 23 - half, y: top + 22)], leaf)
                    polygon(c, [CGPoint(x: 23, y: top), CGPoint(x: 23 + half * 0.45, y: top + 9), CGPoint(x: 23 - half * 0.45, y: top + 9)], cap)
                }
            }
        }
    }

    static var tuft: SKTexture {
        tex("tuft", 18, 9) { c, _ in
            polygon(c, [CGPoint(x: 1, y: 9), CGPoint(x: 5, y: 1), CGPoint(x: 8, y: 9)], .white)
            polygon(c, [CGPoint(x: 6, y: 9), CGPoint(x: 10, y: 0), CGPoint(x: 13, y: 9)], .white)
            polygon(c, [CGPoint(x: 11, y: 9), CGPoint(x: 15, y: 3), CGPoint(x: 17, y: 9)], .white)
        }
    }
}

// MARK: - ヒーローと強化

enum EHero: Int, CaseIterable {
    case thunder, flame, rain, banner

    var name: String {
        switch self {
        case .thunder: return "雷帝ヴォルト"
        case .flame: return "焔姫フレア"
        case .rain: return "矢雨のシルフ"
        case .banner: return "軍旗のレオン"
        }
    }

    var symbol: String {
        switch self {
        case .thunder: return "cloud.bolt.fill"
        case .flame: return "flame.fill"
        case .rain: return "cloud.heavyrain.fill"
        case .banner: return "flag.fill"
        }
    }

    var color: UIColor {
        switch self {
        case .thunder: return EPal.rgb(0.3, 0.75, 1)
        case .flame: return EPal.rgb(1, 0.42, 0.18)
        case .rain: return EPal.rgb(0.45, 0.95, 0.6)
        case .banner: return EPal.rgb(1, 0.78, 0.2)
        }
    }

    var dark: UIColor {
        switch self {
        case .thunder: return EPal.rgb(0.1, 0.2, 0.6)
        case .flame: return EPal.rgb(0.55, 0.08, 0.1)
        case .rain: return EPal.rgb(0.05, 0.38, 0.3)
        case .banner: return EPal.rgb(0.55, 0.3, 0.02)
        }
    }

    /// スキルの待ち時間（レベルで短くなる）
    func cooldown(_ level: Int) -> CGFloat {
        let base: CGFloat
        switch self {
        case .thunder: base = 6
        case .flame: base = 5.5
        case .rain: base = 8
        case .banner: base = 9
        }
        return max(2.5, base - CGFloat(level - 1) * 0.6)
    }
}

enum EWeapon: CaseIterable {
    case power, rapid, spread

    var symbol: String {
        switch self {
        case .power: return "burst.fill"
        case .rapid: return "hare.fill"
        case .spread: return "rays"
        }
    }

    var color: UIColor {
        switch self {
        case .power: return EPal.rgb(1, 0.35, 0.3)
        case .rapid: return EPal.rgb(0.25, 0.85, 0.45)
        case .spread: return EPal.rgb(0.7, 0.4, 1)
        }
    }

    var title: String {
        switch self {
        case .power: return "攻撃力 UP!"
        case .rapid: return "連射 UP!"
        case .spread: return "拡散 +1!"
        }
    }
}

enum EBiome: Int, CaseIterable {
    case snow, desert, lava, neon

    var name: String {
        switch self {
        case .snow: return "雪原"
        case .desert: return "砂漠"
        case .lava: return "溶岩地帯"
        case .neon: return "ネオンシティ"
        }
    }

    var ground: UIColor {
        switch self {
        case .snow: return EPal.rgb(0.86, 0.91, 0.98)
        case .desert: return EPal.rgb(0.86, 0.7, 0.47)
        case .lava: return EPal.rgb(0.2, 0.11, 0.12)
        case .neon: return EPal.rgb(0.07, 0.05, 0.18)
        }
    }

    var road: UIColor {
        switch self {
        case .snow: return EPal.rgb(0.35, 0.37, 0.5)
        case .desert: return EPal.rgb(0.5, 0.38, 0.32)
        case .lava: return EPal.rgb(0.27, 0.2, 0.22)
        case .neon: return EPal.rgb(0.13, 0.1, 0.27)
        }
    }

    var curb: UIColor {
        switch self {
        case .snow: return EPal.rgb(0.62, 0.68, 0.82)
        case .desert: return EPal.rgb(0.66, 0.5, 0.34)
        case .lava: return EPal.rgb(1, 0.4, 0.12)
        case .neon: return EPal.rgb(1, 0.25, 0.8)
        }
    }

    var line: UIColor {
        switch self {
        case .snow: return EPal.rgb(0.88, 0.92, 1)
        case .desert: return EPal.rgb(0.78, 0.62, 0.42)
        case .lava: return EPal.rgb(1, 0.5, 0.16)
        case .neon: return EPal.rgb(0.25, 0.95, 1)
        }
    }

    var tuft: UIColor {
        switch self {
        case .snow: return EPal.rgb(0.9, 0.94, 1, 0.7)
        case .desert: return EPal.rgb(0.8, 0.62, 0.38, 0.7)
        case .lava: return EPal.rgb(1, 0.45, 0.1, 0.6)
        case .neon: return EPal.rgb(0.4, 0.9, 1, 0.55)
        }
    }
}
