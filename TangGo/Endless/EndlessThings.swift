import SpriteKit

// MARK: - 道の上に出てくるもの

class EThing {
    let node = SKNode()
    /// 当たり判定の半分の幅・高さ
    var hw: CGFloat = 20
    var hh: CGFloat = 20
    var alive = true
    var isEnemy: Bool { false }

    var x: CGFloat { node.position.x }
    var y: CGFloat { node.position.y }

    func hit(_ dmg: Double, _ s: EndlessScene) {}
    func step(_ dt: CGFloat, _ s: EndlessScene) {}

    func kill() {
        alive = false
        node.removeFromParent()
    }
}

// MARK: 樽（撃って壊すと中身がもらえる）

enum EReward {
    case troops(Int)
    case hero(EHero)
    case weapon(EWeapon)
    case bomb
}

final class EBarrel: EThing {
    var hp: Double
    let reward: EReward
    private let body: SKSpriteNode
    private let label = SKLabelNode()
    private var shown = -1
    private var flash: CGFloat = 0

    init(hp: Double, reward: EReward) {
        self.hp = hp
        self.reward = reward
        if case .bomb = reward {
            body = SKSpriteNode(texture: EArt.bomb)
        } else {
            body = SKSpriteNode(texture: EArt.barrel)
        }
        super.init()
        hw = 30
        hh = 32
        node.addChild(body)
        body.colorBlendFactor = 0
        body.color = .white

        switch reward {
        case .troops(let n):
            let k = min(3, max(1, n / 8 + 1))
            for i in 0..<k {
                let u = SKSpriteNode(texture: EArt.ally)
                u.setScale(1.35)
                u.position = CGPoint(x: (CGFloat(i) - CGFloat(k - 1) / 2) * 15, y: 30 + CGFloat(i % 2) * 3)
                u.zPosition = 1
                node.addChild(u)
                let glow = SKSpriteNode(texture: EArt.glow)
                glow.color = EPal.gold
                glow.colorBlendFactor = 1
                glow.alpha = 0.45
                glow.blendMode = .add
                glow.setScale(0.4)
                glow.position = u.position
                node.addChild(glow)
            }
            let tag = SKLabelNode(attributedText: EArt.text("+\(n)", 16, EPal.cyan))
            tag.position = CGPoint(x: 0, y: 52)
            tag.zPosition = 2
            node.addChild(tag)
        case .hero(let h):
            let card = SKSpriteNode(texture: EArt.card(h))
            card.position = CGPoint(x: 0, y: 50)
            card.zPosition = 2
            node.addChild(card)
            let glow = SKSpriteNode(texture: EArt.glow)
            glow.color = h.color
            glow.colorBlendFactor = 1
            glow.blendMode = .add
            glow.setScale(1.1)
            glow.position = card.position
            node.addChild(glow)
            card.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 5, duration: 0.45),
                .moveBy(x: 0, y: -5, duration: 0.45),
            ])))
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.3, duration: 0.4), .fadeAlpha(to: 0.9, duration: 0.4)])))
        case .weapon(let w):
            let icon = SKSpriteNode(texture: EArt.icon(w.symbol, w.color))
            icon.position = CGPoint(x: 0, y: 48)
            icon.zPosition = 2
            node.addChild(icon)
            let glow = SKSpriteNode(texture: EArt.glow)
            glow.color = w.color
            glow.colorBlendFactor = 1
            glow.blendMode = .add
            glow.position = icon.position
            node.addChild(glow)
            icon.run(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.35), .scale(to: 0.95, duration: 0.35)])))
        case .bomb:
            body.run(.repeatForever(.sequence([.scale(to: 1.08, duration: 0.25), .scale(to: 1, duration: 0.25)])))
        }

        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: -4)
        label.zPosition = 3
        node.addChild(label)
        refresh()
    }

    override func hit(_ dmg: Double, _ s: EndlessScene) {
        guard alive else { return }
        hp -= dmg
        flash = 1
        if hp <= 0 {
            kill()
            s.barrelBroken(self)
        }
    }

    override func step(_ dt: CGFloat, _ s: EndlessScene) {
        if flash > 0 {
            flash = max(0, flash - dt * 8)
            body.colorBlendFactor = flash * 0.7
            body.setScale(1 + flash * 0.06)
        }
        refresh()
    }

    private func refresh() {
        let v = max(1, Int(ceil(hp)))
        guard v != shown else { return }
        shown = v
        if case .bomb = reward {
            label.attributedText = EArt.text(EndlessScene.short(v), 18, EPal.gold)
            label.position = CGPoint(x: 0, y: -22)
        } else {
            label.attributedText = EArt.text(EndlessScene.short(v), 26)
        }
    }
}

// MARK: 門（くぐると兵が増減する）

final class EGate: EThing {
    enum Op { case add, mul, max }
    let op: Op
    var value: Int
    private var acc: Double = 0
    /// 何ダメージで +1 されるか
    private let per: Double
    private let width: CGFloat
    private var checked = false
    private let sprite: SKSpriteNode
    private let label = SKLabelNode()
    private var style = -1
    private var shownText = ""
    private var flash: CGFloat = 0

    init(op: Op, value: Int, width: CGFloat, per: Double) {
        self.op = op
        self.value = value
        self.width = width
        self.per = per
        sprite = SKSpriteNode(texture: EArt.gate(width, 0))
        super.init()
        hw = width / 2
        hh = 24
        sprite.size = CGSize(width: width, height: 58)
        sprite.color = .white
        node.addChild(sprite)
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 2
        node.addChild(label)
        if op == .max {
            let glow = SKSpriteNode(texture: EArt.glow)
            glow.color = EPal.gold
            glow.colorBlendFactor = 1
            glow.blendMode = .add
            glow.size = CGSize(width: width * 1.4, height: 120)
            glow.zPosition = -1
            node.addChild(glow)
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.35, duration: 0.3), .fadeAlpha(to: 1, duration: 0.3)])))
        }
        refresh()
    }

    var text: String {
        switch op {
        case .add: return value >= 0 ? "+\(EndlessScene.short(value))" : "-\(EndlessScene.short(-value))"
        case .mul: return "×\(value)"
        case .max: return "MAX"
        }
    }

    override func hit(_ dmg: Double, _ s: EndlessScene) {
        guard alive else { return }
        flash = 1
        guard op == .add else { return }
        acc += dmg
        if acc >= per {
            let n = Int(acc / per)
            acc -= Double(n) * per
            value += n
        }
    }

    override func step(_ dt: CGFloat, _ s: EndlessScene) {
        if flash > 0 {
            flash = max(0, flash - dt * 9)
            sprite.colorBlendFactor = flash * 0.5
            label.setScale(1 + flash * 0.12)
        }
        refresh()
        if !checked && y <= s.armyY + 4 {
            checked = true
            if abs(s.armyX - x) < hw + 6 {
                s.passGate(self)
                node.run(.sequence([
                    .group([.scaleX(to: 1.25, y: 1.6, duration: 0.18), .fadeOut(withDuration: 0.18)]),
                    .removeFromParent(),
                ]))
                alive = false
            }
        }
    }

    private func refresh() {
        let st: Int
        switch op {
        case .add: st = value >= 0 ? 0 : 1
        case .mul: st = 2
        case .max: st = 3
        }
        if st != style {
            style = st
            sprite.texture = EArt.gate(width, st)
        }
        let t = text
        if t != shownText {
            shownText = t
            let color: UIColor = op == .max ? EPal.rgb(1, 0.95, 0.7) : .white
            label.attributedText = EArt.text(t, op == .max ? 34 : 30, color)
        }
    }
}

// MARK: 敵の集団

final class ESquad: EThing {
    let unitHP: Double
    var hp: Double
    let brute: Bool
    var engaged = false
    private var sprites: [SKSpriteNode] = []
    private let badge = SKLabelNode()
    private var shown = -1
    private var t = CGFloat.random(in: 0...10)
    private let walk: CGFloat

    override var isEnemy: Bool { true }

    var count: Int { max(0, Int(ceil(hp / unitHP - 1e-6))) }

    init(count n: Int, brute: Bool) {
        self.brute = brute
        unitHP = brute ? 3 : 1
        hp = Double(max(1, n)) * unitHP
        walk = brute ? 70 : 40
        super.init()
        let k = min(n, brute ? 18 : 34)
        let c: CGFloat = brute ? 9.5 : 7
        for i in 0..<max(1, k) {
            let sp = SKSpriteNode(texture: brute ? EArt.brute : EArt.enemy)
            let r = c * sqrt(CGFloat(i) + 0.5)
            let a = CGFloat(i) * 2.39996
            sp.position = CGPoint(x: cos(a) * r, y: sin(a) * r * 0.85)
            sp.zPosition = -sp.position.y * 0.01
            node.addChild(sp)
            sprites.append(sp)
        }
        let radius = c * sqrt(CGFloat(max(1, k))) + 10
        hw = radius
        hh = radius * 0.9
        badge.verticalAlignmentMode = .center
        badge.position = CGPoint(x: 0, y: radius + 14)
        badge.zPosition = 5
        node.addChild(badge)
    }

    override func hit(_ dmg: Double, _ s: EndlessScene) {
        guard alive else { return }
        hp -= dmg
    }

    override func step(_ dt: CGFloat, _ s: EndlessScene) {
        t += dt
        if !engaged {
            node.position.y -= walk * dt
            // 近づくと軍団のほうへ寄ってくる
            if y - s.armyY < 380 {
                let dx = s.armyX - x
                node.position.x += max(-1, min(1, dx / 40)) * (brute ? 60 : 42) * dt
            }
        }
        for (i, sp) in sprites.enumerated() {
            sp.zRotation = sin(t * (engaged ? 22 : 11) + CGFloat(i)) * 0.18
        }

        let a = count
        if a != shown {
            if shown > a {
                s.enemiesKilled(shown - a, at: node.position, brute: brute)
            }
            shown = a
            badge.attributedText = EArt.text(EndlessScene.short(max(a, 0)), 18, EPal.rgb(1, 0.42, 0.42))
        }
        let visible = min(a, brute ? 18 : 34)
        while sprites.count > visible, let sp = sprites.popLast() {
            s.corpse(sp, in: node)
            sp.removeFromParent()
        }
        if a <= 0 {
            kill()
            s.squadCleared(self)
        }
    }
}

// MARK: ボス

final class EBoss: EThing {
    var hp: Double
    let maxHP: Double
    let layers = 8
    var engaged = false
    let body = SKSpriteNode(texture: EArt.boss)
    private var t: CGFloat = 0
    private var flash: CGFloat = 0
    private var slamTimer: CGFloat = 4

    override var isEnemy: Bool { true }

    init(hp: Double) {
        self.hp = hp
        maxHP = hp
        super.init()
        hw = 50
        hh = 46
        body.color = .white
        node.addChild(body)
    }

    override func hit(_ dmg: Double, _ s: EndlessScene) {
        guard alive else { return }
        hp -= dmg
        flash = 1
    }

    override func step(_ dt: CGFloat, _ s: EndlessScene) {
        t += dt
        if !engaged {
            node.position.y -= 24 * dt
            let dx = s.armyX - x
            node.position.x += max(-1, min(1, dx / 60)) * 22 * dt
        }
        body.setScale(1 + sin(t * 3.2) * 0.035 + (engaged ? sin(t * 20) * 0.03 : 0))
        if flash > 0 {
            flash = max(0, flash - dt * 10)
            body.colorBlendFactor = flash * 0.45
        }
        slamTimer -= dt
        if slamTimer <= 0 && y < s.size.height - 60 {
            slamTimer = 4.6
            s.bossSlam(self)
        }
        if hp <= 0 {
            kill()
            s.bossDefeated(self)
        }
    }
}
