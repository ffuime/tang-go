import SpriteKit
import UIKit

// MARK: - Endless×Infinite 本体（終わらない一本道を軍団で走り続ける）

struct EndlessResult {
    var distance = 0
    var kills = 0
    var maxArmy = 0
    var bosses = 0
}

protocol EndlessSceneHost: AnyObject {
    func sceneDidEnd(_ result: EndlessResult)
}

private struct EArrow {
    let node: SKSpriteNode
    var vx: CGFloat
    var vy: CGFloat
    var dmg: Double
}

private struct EParticle {
    let node: SKSpriteNode
    var vx: CGFloat
    var vy: CGFloat
    var life: CGFloat
    let maxLife: CGFloat
    let startAlpha: CGFloat
    let drag: CGFloat
    let grow: CGFloat
    let spin: CGFloat
    let scrolls: Bool
    let gravity: CGFloat
}

private final class EHeroSlot {
    let kind: EHero
    var level = 1
    var timer: CGFloat
    let card: SKSpriteNode
    let shade: SKSpriteNode
    let lv = SKLabelNode()

    init(kind: EHero) {
        self.kind = kind
        timer = 1.5
        card = SKSpriteNode(texture: EArt.card(kind))
        shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: CGSize(width: 42, height: 52))
        shade.anchorPoint = CGPoint(x: 0.5, y: 0)
        shade.position = CGPoint(x: 0, y: -26)
        shade.zPosition = 1
        card.addChild(shade)
        lv.position = CGPoint(x: 13, y: -24)
        lv.zPosition = 2
        card.addChild(lv)
    }
}

final class EndlessScene: SKScene {
    enum Mode { case demo, playing, dying, over }

    weak var host: EndlessSceneHost?
    var haptics = EHaptics()
    private(set) var mode: Mode = .demo

    /// メニューで止めている
    var held = false {
        didSet {
            world.isPaused = held
            hud.isPaused = held
            if !held { lastTime = 0 }
        }
    }

    /// 画面の上下の安全領域
    var safeTop: CGFloat = 50 { didSet { layoutHUD() } }
    var safeBottom: CGFloat = 34 { didSet { layoutHUD() } }

    // MARK: 層

    private let cam = SKCameraNode()
    private let world = SKNode()
    private let groundLayer = SKNode()
    private let decoLayer = SKNode()
    private let floorFX = SKNode()
    private let objLayer = SKNode()
    private let armyLayer = SKNode()
    private let arrowLayer = SKNode()
    private let fxLayer = SKNode()
    private let textLayer = SKNode()
    private let hud = SKNode()

    // MARK: 道

    private let ground = SKSpriteNode(color: .white, size: CGSize(width: 10, height: 10))
    private let road = SKSpriteNode(color: .gray, size: CGSize(width: 10, height: 10))
    private let curbL = SKSpriteNode(color: .gray, size: CGSize(width: 6, height: 10))
    private let curbR = SKSpriteNode(color: .gray, size: CGSize(width: 6, height: 10))
    private var dashes: [SKSpriteNode] = []
    private var trees: [SKSpriteNode] = []
    private var tufts: [SKSpriteNode] = []
    private(set) var roadL: CGFloat = 30
    private(set) var roadW: CGFloat = 330
    private var biome: EBiome = .snow

    // MARK: 軍団

    private(set) var armyX: CGFloat = 195
    private(set) var armyY: CGFloat = 170
    private var armyTargetX: CGFloat = 195
    private(set) var count = 6
    private var unitNodes: [SKSpriteNode] = []
    private var slots: [CGPoint] = []
    private let unitCap = 240
    private let lordKnight = SKSpriteNode(texture: EArt.lordKnight)
    private let lordArcher = SKSpriteNode(texture: EArt.lordArcher)
    private let countLabel = SKLabelNode()
    private var shownCount = -1
    private var armyR: CGFloat { 6 * sqrt(CGFloat(min(count, unitCap)) + 4) + 12 }

    // MARK: 進行

    private var lastTime: TimeInterval = 0
    private var timeScale: CGFloat = 1
    private var slowTimer: CGFloat = 0
    private var slowTarget: CGFloat = 1
    private var trauma: CGFloat = 0
    private var clock: CGFloat = 0

    private var scrolled: CGFloat = 0
    private(set) var speedNow: CGFloat = 0
    private var meters: Int { Int(scrolled / 14) }
    private var nextRowAt: CGFloat = 0
    private var rowCount = 0
    private var nextBossM = 500
    private var nextMaxM = 220
    private var bossPending = false
    private var bossWait: CGFloat = 0
    private var boss: EBoss?
    private var deathTimer: CGFloat = 0

    private var dmgMul: Double = 1
    private var rateMul: Double = 1
    private var spread = 0
    private var feverTime: CGFloat = 0
    private var bannerBuff: CGFloat = 0
    private var rainTime: CGFloat = 0
    private var rainLevel = 1
    private var rainTick: CGFloat = 0

    private var kills = 0
    private var maxArmy = 0
    private var bosses = 0
    private var combo = 0
    private var comboTimer: CGFloat = 0
    private var hurtAcc: Double = 0

    private var things: [EThing] = []
    private var arrows: [EArrow] = []
    private var arrowPool: [SKSpriteNode] = []
    private var particles: [EParticle] = []
    private var particlePool: [SKSpriteNode] = []
    private var heroes: [EHeroSlot] = []
    private var shotAcc: Double = 0
    private var lordAcc: Double = 0
    private var hitFX = 0

    // MARK: HUD

    private let distLabel = SKLabelNode()
    private let bestLabel = SKLabelNode()
    private let infoLabel = SKLabelNode()
    private let comboLabel = SKLabelNode()
    private let bossBar = SKNode()
    private let bossBack = SKSpriteNode(color: EPal.rgb(0.35, 0.05, 0.08), size: CGSize(width: 220, height: 18))
    private let bossFill = SKSpriteNode(color: EPal.red, size: CGSize(width: 216, height: 14))
    private let bossLayerLabel = SKLabelNode()
    private let bossHPLabel = SKLabelNode()
    private let buffNode = SKNode()
    private let flashSprite = SKSpriteNode(color: .white, size: CGSize(width: 10, height: 10))
    private let vignette = SKSpriteNode(texture: EArt.vignette)
    private var shownMeters = -1
    private var shownCombo = -1
    private var shownBoss = ""
    var best = 0

    private var built = false
    private var dragStartX: CGFloat = 0
    private var dragArmyStart: CGFloat = 0

    // MARK: - 準備

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        guard !built else { return }
        built = true
        build()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard built else { return }
        layout()
    }

    private func build() {
        backgroundColor = .black
        addChild(cam)
        camera = cam
        addChild(world)
        cam.addChild(hud)
        hud.zPosition = 1000

        let layers: [(SKNode, CGFloat)] = [
            (groundLayer, 0), (decoLayer, 2), (floorFX, 4), (objLayer, 10),
            (armyLayer, 12), (arrowLayer, 20), (fxLayer, 30), (textLayer, 40),
        ]
        for (n, z) in layers {
            n.zPosition = z
            world.addChild(n)
        }

        groundLayer.addChild(ground)
        road.zPosition = 1
        groundLayer.addChild(road)
        curbL.zPosition = 2
        curbR.zPosition = 2
        groundLayer.addChild(curbL)
        groundLayer.addChild(curbR)
        for _ in 0..<8 {
            let d = SKSpriteNode(color: .white, size: CGSize(width: 7, height: 70))
            d.zPosition = 2
            groundLayer.addChild(d)
            dashes.append(d)
        }
        for _ in 0..<12 {
            let t = SKSpriteNode(texture: EArt.tuft)
            t.colorBlendFactor = 1
            t.zPosition = 3
            groundLayer.addChild(t)
            tufts.append(t)
        }
        for _ in 0..<16 {
            let t = SKSpriteNode(texture: EArt.tree(0))
            decoLayer.addChild(t)
            trees.append(t)
        }

        lordKnight.zPosition = 5
        lordArcher.zPosition = 5
        armyLayer.addChild(lordKnight)
        armyLayer.addChild(lordArcher)
        countLabel.verticalAlignmentMode = .center
        countLabel.zPosition = 10
        textLayer.addChild(countLabel)

        for i in 0..<unitCap {
            let r = 6 * sqrt(CGFloat(i) + 4)
            let a = CGFloat(i) * 2.39996 + 0.6
            slots.append(CGPoint(x: cos(a) * r, y: sin(a) * r * 0.8))
        }

        // HUD
        for l in [distLabel, bestLabel, infoLabel, comboLabel, bossLayerLabel, bossHPLabel] {
            l.verticalAlignmentMode = .center
            l.horizontalAlignmentMode = .center
            hud.addChild(l)
        }
        comboLabel.horizontalAlignmentMode = .right
        comboLabel.alpha = 0

        bossBack.addChild(bossFill)
        bossFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossFill.position = CGPoint(x: -108, y: 0)
        bossFill.zPosition = 1
        bossBar.addChild(bossBack)
        let skull = SKSpriteNode(texture: EArt.icon("crown.fill", EPal.enemy))
        skull.position = CGPoint(x: -118, y: 0)
        skull.zPosition = 2
        bossBar.addChild(skull)
        bossLayerLabel.position = CGPoint(x: 86, y: 0)
        bossLayerLabel.zPosition = 3
        bossHPLabel.position = CGPoint(x: 0, y: 22)
        bossLayerLabel.removeFromParent()
        bossHPLabel.removeFromParent()
        bossBar.addChild(bossLayerLabel)
        bossBar.addChild(bossHPLabel)
        bossBar.alpha = 0
        hud.addChild(bossBar)

        hud.addChild(buffNode)

        flashSprite.alpha = 0
        flashSprite.zPosition = 50
        hud.addChild(flashSprite)
        vignette.color = EPal.gold
        vignette.colorBlendFactor = 1
        vignette.blendMode = .add
        vignette.alpha = 0
        vignette.zPosition = 40
        hud.addChild(vignette)

        applyBiome(.snow, animated: false)
        layout()
        resetRun(demo: true)
    }

    private func layout() {
        let w = size.width, h = size.height
        cam.position = CGPoint(x: w / 2, y: h / 2)
        roadW = min(w * 0.84, 470)
        roadL = (w - roadW) / 2
        armyY = max(150, h * 0.2) + safeBottom * 0.3

        ground.size = CGSize(width: w + 80, height: h + 120)
        ground.position = CGPoint(x: w / 2, y: h / 2)
        road.size = CGSize(width: roadW, height: h + 120)
        road.position = CGPoint(x: w / 2, y: h / 2)
        curbL.size = CGSize(width: 7, height: h + 120)
        curbR.size = curbL.size
        curbL.position = CGPoint(x: roadL, y: h / 2)
        curbR.position = CGPoint(x: roadL + roadW, y: h / 2)
        let gap = (h + 200) / CGFloat(dashes.count)
        for (i, d) in dashes.enumerated() {
            d.position = CGPoint(x: w / 2, y: CGFloat(i) * gap)
        }
        for t in tufts { placeTuft(t, y: CGFloat.random(in: 0...h)) }
        for (i, t) in trees.enumerated() {
            placeTree(t, y: CGFloat(i / 2) * (h + 140) / 8, left: i % 2 == 0)
        }
        armyX = min(max(armyX, roadL + 20), roadL + roadW - 20)
        armyTargetX = armyX

        flashSprite.size = CGSize(width: w + 60, height: h + 60)
        vignette.size = CGSize(width: w + 20, height: h + 20)
        layoutHUD()
    }

    private func layoutHUD() {
        guard built else { return }
        let w = size.width, h = size.height
        let top = h / 2 - safeTop
        distLabel.position = CGPoint(x: 0, y: top - 26)
        bestLabel.position = CGPoint(x: 0, y: top - 54)
        infoLabel.position = CGPoint(x: 0, y: top - 76)
        bossBar.position = CGPoint(x: 0, y: top - 84)
        comboLabel.position = CGPoint(x: w / 2 - 16, y: h * 0.12)
        buffNode.position = CGPoint(x: -w / 2 + 26, y: top - 26)
        for (i, s) in heroes.enumerated() {
            s.card.position = CGPoint(x: -w / 2 + 34 + CGFloat(i) * 52, y: -h / 2 + safeBottom + 40)
        }
    }

    // MARK: - 景色

    private func placeTree(_ t: SKSpriteNode, y: CGFloat, left: Bool) {
        let side = max(roadL - 8, 18)
        let x = left ? CGFloat.random(in: -10...side) : size.width - CGFloat.random(in: -10...side)
        t.texture = EArt.tree(biome.rawValue)
        t.position = CGPoint(x: x, y: y)
        t.setScale(CGFloat.random(in: 0.85...1.25))
        t.zPosition = -y * 0.001
    }

    private func placeTuft(_ t: SKSpriteNode, y: CGFloat) {
        t.position = CGPoint(x: CGFloat.random(in: (roadL + 14)...(roadL + roadW - 14)), y: y)
        t.color = biome.tuft
        t.setScale(CGFloat.random(in: 0.7...1.3))
    }

    private func applyBiome(_ b: EBiome, animated: Bool) {
        biome = b
        let pairs: [(SKSpriteNode, UIColor)] = [
            (ground, b.ground), (road, b.road), (curbL, b.curb), (curbR, b.curb),
        ] + dashes.map { ($0, b.line) }
        for (node, color) in pairs {
            if animated {
                node.run(.colorize(with: color, colorBlendFactor: 1, duration: 1.4))
            } else {
                node.color = color
            }
        }
        if !animated { backgroundColor = b.ground }
    }

    private func scrollScenery(_ dt: CGFloat) {
        let dy = speedNow * dt
        let h = size.height
        let gap = (h + 200) / CGFloat(dashes.count)
        for d in dashes {
            d.position.y -= dy
            if d.position.y < -100 { d.position.y += gap * CGFloat(dashes.count) }
        }
        for t in tufts {
            t.position.y -= dy
            if t.position.y < -20 { placeTuft(t, y: h + CGFloat.random(in: 10...200)) }
        }
        for (i, t) in trees.enumerated() {
            t.position.y -= dy
            if t.position.y < -70 { placeTree(t, y: h + CGFloat.random(in: 40...160), left: i % 2 == 0) }
        }
    }

    // MARK: - 始める・終わる

    func startRun() {
        resetRun(demo: false)
        mode = .playing
        banner("GO!!", size: 70, color: EPal.cyan)
        haptics.pop()
    }

    private func resetRun(demo: Bool) {
        for t in things { t.node.removeFromParent() }
        things.removeAll()
        for a in arrows { recycleArrow(a.node) }
        arrows.removeAll()
        for p in particles { recycleParticle(p.node) }
        particles.removeAll()
        for n in unitNodes { n.removeFromParent() }
        unitNodes.removeAll()
        for s in heroes { s.card.removeFromParent() }
        heroes.removeAll()
        textLayer.removeAllChildren()
        textLayer.addChild(countLabel)
        hud.children.filter { $0.name == "banner" }.forEach { $0.removeFromParent() }

        mode = .demo
        count = 6
        maxArmy = 6
        kills = 0
        bosses = 0
        combo = 0
        comboTimer = 0
        scrolled = 0
        speedNow = demo ? 70 : 0
        rowCount = 0
        nextRowAt = 260
        nextBossM = 500
        nextMaxM = 200
        bossPending = false
        boss = nil
        dmgMul = 1
        rateMul = 1
        spread = 0
        feverTime = 0
        bannerBuff = 0
        rainTime = 0
        shotAcc = 0
        lordAcc = 0
        hurtAcc = 0
        timeScale = 1
        slowTimer = 0
        trauma = 0
        armyX = size.width / 2
        armyTargetX = armyX
        lordKnight.alpha = 1
        lordArcher.alpha = 1
        lordKnight.colorBlendFactor = 0
        lordArcher.colorBlendFactor = 0
        if biome != .snow { applyBiome(.snow, animated: true) }
        shownMeters = -1
        shownCount = -1
        shownBoss = ""
        bossBar.alpha = 0
        vignette.alpha = 0
        comboLabel.alpha = 0
        distLabel.alpha = demo ? 0 : 1
        bestLabel.alpha = demo ? 0 : 1
        infoLabel.alpha = demo ? 0 : 1
        countLabel.alpha = 1
        refreshBuffs()
        syncUnits(from: nil)
        for (i, n) in unitNodes.enumerated() {
            n.position = CGPoint(x: armyX + slots[i].x, y: armyY + slots[i].y)
        }
    }

    private func die() {
        guard mode == .playing else { return }
        mode = .dying
        deathTimer = 1.5
        slowmo(0.25, 1.3)
        flash(EPal.red, 0.6)
        shake(1)
        haptics.gameOver()
        for l in [lordKnight, lordArcher] {
            l.color = .gray
            l.run(.group([.colorize(withColorBlendFactor: 0.9, duration: 0.4), .fadeAlpha(to: 0.35, duration: 0.8)]))
        }
        burst(at: CGPoint(x: armyX, y: armyY), color: EPal.ally, n: 30, speed: 260, size: 1.4, life: 0.9)
        countLabel.alpha = 0
    }

    // MARK: - 指の操作

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let v = view else { return }
        dragStartX = t.location(in: v).x
        dragArmyStart = armyTargetX
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard mode == .playing, !held, let t = touches.first, let v = view else { return }
        let x = t.location(in: v).x
        armyTargetX = clampX(dragArmyStart + (x - dragStartX) * 1.3)
    }

    private func clampX(_ x: CGFloat) -> CGFloat {
        min(max(x, roadL + 18), roadL + roadW - 18)
    }

    // MARK: - 毎フレーム

    override func update(_ currentTime: TimeInterval) {
        guard built else { return }
        let raw = lastTime == 0 ? 1.0 / 60 : min(currentTime - lastTime, 1.0 / 30)
        lastTime = currentTime
        guard !held else { return }
        let real = CGFloat(raw)

        // スローモーション
        if slowTimer > 0 {
            slowTimer -= real
            timeScale += (slowTarget - timeScale) * min(1, real * 14)
        } else {
            timeScale += (1 - timeScale) * min(1, real * 5)
        }
        let dt = real * timeScale
        clock += dt

        switch mode {
        case .demo:
            speedNow += (70 - speedNow) * min(1, dt * 2)
            scrollScenery(dt)
            armyTargetX = size.width / 2 + sin(clock * 0.8) * roadW * 0.18
            moveArmy(dt)
        case .playing:
            play(dt)
        case .dying, .over:
            speedNow += (0 - speedNow) * min(1, dt * 2)
            scrollScenery(dt)
            stepThings(dt)
            updateArrows(dt)
            if mode == .dying {
                deathTimer -= real
                if deathTimer <= 0 {
                    mode = .over
                    host?.sceneDidEnd(EndlessResult(distance: meters, kills: kills, maxArmy: maxArmy, bosses: bosses))
                }
            }
        }
        updateParticles(dt)
        updateShake(real)
    }

    private func play(_ dt: CGFloat) {
        // 速さ（戦闘中はほぼ止まる）
        let engagedAny = things.contains { ($0 as? ESquad)?.engaged == true }
        var target: CGFloat = 165 + min(CGFloat(meters) * 0.025, 90)
        if engagedAny { target = 0 }
        if boss != nil { target = 18 }
        speedNow += (target - speedNow) * min(1, dt * (target < speedNow ? 6 : 1.6))
        scrolled += speedNow * dt

        direct(dt)
        scrollScenery(dt)
        moveArmy(dt)
        fire(dt)
        stepThings(dt)
        updateArrows(dt)
        contacts(dt)
        updateHeroes(dt)

        if feverTime > 0 {
            feverTime -= dt
            vignette.alpha = 0.45 + sin(clock * 14) * 0.2
            if feverTime <= 0 { vignette.run(.fadeOut(withDuration: 0.3)) }
        }
        if bannerBuff > 0 { bannerBuff -= dt }
        if comboTimer > 0 {
            comboTimer -= dt
            if comboTimer <= 0 {
                combo = 0
                comboLabel.run(.fadeOut(withDuration: 0.3), withKey: "fade")
            }
        }
        maxArmy = max(maxArmy, count)
        updateHUD()
    }

    // MARK: 軍団の移動

    private func moveArmy(_ dt: CGFloat) {
        armyX += (armyTargetX - armyX) * min(1, dt * 14)
        let k = min(1, dt * 11)
        for (i, n) in unitNodes.enumerated() {
            let s = slots[i]
            let tx = armyX + s.x
            let ty = armyY + s.y + sin(clock * 9 + CGFloat(i)) * 1.2
            n.position.x += (tx - n.position.x) * k
            n.position.y += (ty - n.position.y) * k
            n.zPosition = -n.position.y * 0.001
        }
        let bob = sin(clock * 9) * 1.5
        lordKnight.position = CGPoint(x: armyX - 11, y: armyY + 2 + bob)
        lordArcher.position = CGPoint(x: armyX + 11, y: armyY - 1 - bob)

        if count != shownCount {
            shownCount = count
            countLabel.attributedText = EArt.text(EndlessScene.short(count), 24, .white, stroke: EPal.allyDark, width: -6)
            countLabel.removeAction(forKey: "pop")
            countLabel.setScale(1.25)
            countLabel.run(.scale(to: 1, duration: 0.15), withKey: "pop")
        }
        countLabel.position = CGPoint(x: armyX, y: armyY + armyR + 18)
    }

    /// 兵の数に合わせて見える兵を増減する
    private func syncUnits(from origin: CGPoint?) {
        let want = min(count, unitCap)
        if unitNodes.count < want {
            let tex = EArt.ally
            while unitNodes.count < want {
                let n = SKSpriteNode(texture: tex)
                let o = origin ?? CGPoint(x: armyX, y: armyY)
                n.position = CGPoint(x: o.x + CGFloat.random(in: -20...20), y: o.y + CGFloat.random(in: -10...10))
                n.setScale(0.2)
                n.run(.sequence([.scale(to: 1.35, duration: 0.14), .scale(to: 1, duration: 0.1)]))
                armyLayer.addChild(n)
                unitNodes.append(n)
            }
        }
        var removed = 0
        while unitNodes.count > want, let n = unitNodes.popLast() {
            if removed < 14 {
                corpse(n, in: armyLayer)
                burst(at: n.position, color: EPal.ally, n: 3, speed: 120, size: 0.6, life: 0.4)
            }
            removed += 1
            n.removeFromParent()
        }
    }

    private func addTroops(_ n: Int, from origin: CGPoint?) {
        guard n != 0 else { return }
        count = max(0, count + n)
        syncUnits(from: origin)
        if count <= 0 { die() }
    }

    // MARK: 射撃

    private var dmgScale: Double { dmgMul }

    private func fire(_ dt: CGFloat) {
        let fever = feverTime > 0
        var rate = Double(count) * 0.85 * rateMul
        if fever { rate *= 2.6 }
        if bannerBuff > 0 { rate *= 1.3 }
        let ways = 1 + spread
        let cap = (fever ? 150.0 : 95.0) / (1 + Double(spread) * 0.6)
        let visible = min(rate, cap)
        let perArrow = visible > 0 ? rate / visible : 1
        shotAcc += visible * Double(dt)
        var guardCount = 0
        while shotAcc >= 1 && guardCount < 12 {
            shotAcc -= 1
            guardCount += 1
            let origin: CGPoint
            if let n = unitNodes.randomElement() {
                origin = CGPoint(x: n.position.x, y: n.position.y + 6)
            } else {
                origin = CGPoint(x: armyX, y: armyY + 10)
            }
            for k in 0..<ways {
                let angle = (CGFloat(k) - CGFloat(ways - 1) / 2) * 0.13
                spawnArrow(origin, angle: angle, dmg: dmgScale * perArrow,
                           tex: fever ? EArt.goldArrow : EArt.arrow)
            }
        }
        if guardCount >= 12 { shotAcc = 0 }

        lordAcc += 2.6 * rateMul * Double(dt) * (fever ? 2 : 1)
        while lordAcc >= 1 {
            lordAcc -= 1
            let o = CGPoint(x: lordArcher.position.x, y: lordArcher.position.y + 16)
            for k in 0..<ways {
                let angle = (CGFloat(k) - CGFloat(ways - 1) / 2) * 0.1
                spawnArrow(o, angle: angle, dmg: dmgScale * (6 + Double(meters) / 60), tex: EArt.lordArrow)
            }
        }
    }

    private func spawnArrow(_ p: CGPoint, angle: CGFloat, dmg: Double, tex: SKTexture) {
        let node = arrowPool.popLast() ?? {
            let n = SKSpriteNode(texture: tex)
            n.blendMode = .add
            return n
        }()
        node.texture = tex
        node.size = tex.size()
        node.position = p
        node.zRotation = -angle
        node.alpha = 1
        if node.parent == nil { arrowLayer.addChild(node) }
        let speed: CGFloat = 1150
        arrows.append(EArrow(node: node, vx: sin(angle) * speed, vy: cos(angle) * speed, dmg: dmg))
    }

    private func recycleArrow(_ n: SKSpriteNode) {
        n.removeFromParent()
        if arrowPool.count < 400 { arrowPool.append(n) }
    }

    private func updateArrows(_ dt: CGFloat) {
        let top = size.height + 40
        var i = 0
        while i < arrows.count {
            var a = arrows[i]
            a.node.position.x += a.vx * dt
            a.node.position.y += a.vy * dt
            let p = a.node.position
            var hitSomething = false
            if p.y > top || p.x < -20 || p.x > size.width + 20 {
                hitSomething = true
            } else {
                for t in things where t.alive {
                    if abs(p.x - t.x) < t.hw && abs(p.y - t.y) < t.hh {
                        t.hit(a.dmg, self)
                        hitFX += 1
                        if hitFX % 3 == 0 {
                            particle(EArt.spark, at: p, color: t.isEnemy ? EPal.rgb(1, 0.7, 0.3) : .white,
                                     vx: CGFloat.random(in: -60...60), vy: CGFloat.random(in: -40...60),
                                     life: 0.18, scale: 0.7, grow: -2, add: true)
                        }
                        hitSomething = true
                        break
                    }
                }
            }
            if hitSomething {
                recycleArrow(a.node)
                arrows.swapAt(i, arrows.count - 1)
                arrows.removeLast()
            } else {
                arrows[i] = a
                i += 1
            }
        }
    }

    // MARK: 物の更新

    private func stepThings(_ dt: CGFloat) {
        let dy = speedNow * dt
        for t in things where t.alive {
            t.node.position.y -= dy
            t.step(dt, self)
            if t.alive && t.y < -120 { t.kill() }
            if t.alive { t.node.zPosition = -t.y * 0.001 }
        }
        things.removeAll { !$0.alive }
    }

    /// 接敵：数と数のぶつかり合い
    private func contacts(_ dt: CGFloat) {
        guard mode == .playing else { return }
        let r = armyR
        for t in things where t.alive {
            if let sq = t as? ESquad {
                let close = abs(sq.y - armyY) < sq.hh + r * 0.75 && abs(sq.x - armyX) < sq.hw + r * 0.7
                if close {
                    sq.engaged = true
                    let rate = max(22, Double(min(count, sq.count)) * 1.4)
                    hurtAcc += rate * Double(dt)
                    let n = min(Int(hurtAcc), sq.count, count)
                    if n > 0 {
                        hurtAcc -= Double(n)
                        sq.hp -= Double(n) * sq.unitHP
                        addTroops(-n, from: nil)
                        haptics.hurt()
                        shake(0.12)
                        let mid = CGPoint(x: (sq.x + armyX) / 2, y: (sq.y + armyY) / 2 + 10)
                        burst(at: mid, color: EPal.rgb(1, 0.85, 0.5), n: 3, speed: 160, size: 0.6, life: 0.3)
                        if Bool.random() { blood(at: mid) }
                    }
                } else {
                    sq.engaged = false
                }
            } else if let b = t as? EBoss {
                if b.y - armyY < b.hh + r * 0.6 && abs(b.x - armyX) < b.hw + r * 0.7 {
                    b.engaged = true
                    let rate = (5 + Double(meters) * 0.01) * growth
                    hurtAcc += rate * Double(dt)
                    let n = min(Int(hurtAcc), count)
                    if n > 0 {
                        hurtAcc -= Double(n)
                        addTroops(-n, from: nil)
                        haptics.hurt()
                        shake(0.2)
                        blood(at: CGPoint(x: armyX + CGFloat.random(in: -20...20), y: armyY + 20))
                    }
                } else {
                    b.engaged = false
                }
            }
        }
    }

    // MARK: - 出現の組み立て

    private var growth: Double { pow(1.0011, Double(meters)) }

    private func laneX(_ i: Int) -> CGFloat { roadL + roadW * (i == 0 ? 0.25 : 0.75) }
    private var laneW: CGFloat { roadW / 2 }
    private var spawnY: CGFloat { size.height + 70 }

    private func squadSize() -> Int {
        Int((5 + Double(meters) * 0.035) * growth * Double.random(in: 0.8...1.2)) + 1
    }

    private func barrelHP() -> Double {
        (7 + Double(meters) * 0.03) * growth * Double.random(in: 0.8...1.3)
    }

    private func direct(_ dt: CGFloat) {
        if boss != nil { return }
        if bossPending {
            bossWait -= dt
            let enemiesLeft = things.contains { $0.isEnemy }
            if bossWait <= 0 && (!enemiesLeft || bossWait < -4) {
                bossPending = false
                spawnBoss()
            }
            return
        }
        if meters >= nextBossM {
            bossPending = true
            bossWait = 1.6
            warning()
            return
        }
        if scrolled >= nextRowAt {
            spawnRow()
            nextRowAt = scrolled + 290 + CGFloat.random(in: 0...90)
        }
    }

    private func add(_ t: EThing, x: CGFloat, y: CGFloat? = nil) {
        t.node.position = CGPoint(x: x, y: y ?? spawnY)
        objLayer.addChild(t.node)
        things.append(t)
    }

    private func spawnRow() {
        rowCount += 1
        let m = meters
        if m >= nextMaxM {
            nextMaxM = m + Int.random(in: 380...560)
            rowMax()
            return
        }
        if m < 50 {
            rowCount % 2 == 1 ? rowBarrels() : rowGates()
            return
        }
        let r = Double.random(in: 0..<1)
        switch r {
        case ..<0.34: rowSquads()
        case ..<0.58: rowBarrels()
        case ..<0.8: rowGates()
        default: rowMix()
        }
    }

    private func randomReward(_ hp: Double) -> EReward {
        let r = Double.random(in: 0..<1)
        switch r {
        case ..<0.62: return .troops(Int(hp * 0.6) + 3)
        case ..<0.76: return .weapon(EWeapon.allCases.randomElement() ?? .power)
        case ..<0.88: return .hero(EHero.allCases.randomElement() ?? .thunder)
        default: return .bomb
        }
    }

    private func rowBarrels() {
        let spots: [CGFloat] = [0.14, 0.38, 0.62, 0.86]
        let n = Int.random(in: 2...3)
        for f in spots.shuffled().prefix(n) {
            let hp = barrelHP()
            add(EBarrel(hp: hp, reward: randomReward(hp)), x: roadL + roadW * f, y: spawnY + CGFloat.random(in: -30...30))
        }
    }

    private func gateOption(good: Bool) -> (EGate.Op, Int) {
        let g = growth
        let up = Int((6 + Double(meters) * 0.03) * g * Double.random(in: 0.8...1.25)) + 1
        let down = -Int((8 + Double(meters) * 0.04) * g * Double.random(in: 0.8...1.25)) - 1
        if good {
            if Double.random(in: 0..<1) < 0.4 {
                return (.mul, meters > 400 && Double.random(in: 0..<1) < 0.25 ? 3 : 2)
            }
            return (.add, up)
        }
        return Double.random(in: 0..<1) < 0.65 ? (.add, down) : (.add, max(1, up / 3))
    }

    private func rowGates() {
        let goodSide = Int.random(in: 0...1)
        let per = max(1, 1.3 * growth)
        for lane in 0...1 {
            let (op, v) = gateOption(good: lane == goodSide)
            add(EGate(op: op, value: v, width: laneW - 14, per: per), x: laneX(lane))
        }
    }

    private func rowSquads() {
        let both = Double.random(in: 0..<1) < 0.35
        let lanes = both ? [0, 1] : [Int.random(in: 0...1)]
        for lane in lanes {
            let brute = meters > 150 && Double.random(in: 0..<1) < 0.25
            let n = brute ? max(1, squadSize() / 3) : squadSize()
            add(ESquad(count: n, brute: brute), x: laneX(lane) + CGFloat.random(in: -20...20))
        }
        if !both && Double.random(in: 0..<1) < 0.5 {
            let other = lanes[0] == 0 ? 1 : 0
            let hp = barrelHP() * 0.5
            add(EBarrel(hp: hp, reward: .bomb), x: laneX(other), y: spawnY - 40)
        }
    }

    private func rowMix() {
        let lane = Int.random(in: 0...1)
        add(ESquad(count: squadSize(), brute: false), x: laneX(lane))
        let other = 1 - lane
        let hp = barrelHP()
        add(EBarrel(hp: hp, reward: randomReward(hp)), x: laneX(other) - laneW * 0.2)
        if Bool.random() {
            let hp2 = barrelHP()
            add(EBarrel(hp: hp2, reward: .troops(Int(hp2 * 0.6) + 3)), x: laneX(other) + laneW * 0.2, y: spawnY + 30)
        }
    }

    private func rowMax() {
        let lane = Int.random(in: 0...1)
        add(EGate(op: .max, value: 0, width: laneW - 14, per: 1), x: laneX(lane))
        let (op, v) = gateOption(good: true)
        add(EGate(op: op, value: v, width: laneW - 14, per: max(1, 1.3 * growth)), x: laneX(1 - lane))
    }

    private func warning() {
        banner("WARNING", size: 56, color: EPal.red, hold: 1.1)
        haptics.warning()
        flash(EPal.red, 0.25)
    }

    private func spawnBoss() {
        let hp = 22 * growth * (6 + Double(meters) * 0.03) * (1 + Double(bosses) * 0.3)
        let b = EBoss(hp: hp)
        add(b, x: size.width / 2, y: size.height + 90)
        boss = b
        bossBar.removeAllActions()
        bossBar.run(.fadeIn(withDuration: 0.3))
        infoLabel.alpha = 0
        shake(0.6)
        haptics.slam()
        banner("BOSS", size: 76, color: EPal.rgb(1, 0.5, 0.4))
    }

    // MARK: - できごと（物から呼ばれる）

    func barrelBroken(_ b: EBarrel) {
        let p = b.node.position
        haptics.pop()
        shake(0.18)
        for _ in 0..<12 {
            particle(EArt.shard, at: p, color: EPal.woodLight,
                     vx: CGFloat.random(in: -220...220), vy: CGFloat.random(in: -60...260),
                     life: 0.6, scale: CGFloat.random(in: 0.8...1.6), spin: CGFloat.random(in: -12...12),
                     gravity: -500, scrolls: true)
        }
        burst(at: p, color: EPal.gold, n: 10, speed: 200, size: 1, life: 0.4)
        ringFX(at: p, color: EPal.gold, scale: 0.9)

        switch b.reward {
        case .troops(let n):
            addTroops(n, from: p)
            floatText("+\(EndlessScene.short(n))", at: CGPoint(x: p.x, y: p.y + 30), size: 30, color: EPal.cyan)
        case .weapon(let w):
            switch w {
            case .power: dmgMul *= 1.25
            case .rapid: rateMul *= 1.2
            case .spread: spread = min(spread + 1, 4)
            }
            refreshBuffs()
            banner(w.title, size: 40, color: w.color, y: 0.18)
            flyIcon(EArt.icon(w.symbol, w.color), from: p)
        case .hero(let h):
            gainHero(h, from: p)
        case .bomb:
            explode(at: p, radius: 150, dmg: 28 * growth * dmgMul, color: EPal.rgb(1, 0.5, 0.15))
        }
    }

    func passGate(_ g: EGate) {
        guard mode == .playing else { return }
        let p = g.node.position
        switch g.op {
        case .add:
            if g.value >= 0 {
                addTroops(g.value, from: p)
                floatText("+\(EndlessScene.short(g.value))", at: CGPoint(x: p.x, y: p.y + 40), size: 40, color: EPal.cyan)
                haptics.gate(2 + g.value / 10)
                burst(at: p, color: EPal.cyan, n: 18, speed: 260, size: 1, life: 0.5)
            } else {
                floatText("-\(EndlessScene.short(-g.value))", at: CGPoint(x: p.x, y: p.y + 40), size: 40, color: EPal.red)
                haptics.loss()
                shake(0.5)
                flash(EPal.red, 0.3)
                addTroops(g.value, from: nil)
            }
        case .mul:
            let gain = count * (g.value - 1)
            addTroops(gain, from: p)
            banner("×\(g.value)!!", size: 84, color: EPal.rgb(0.85, 0.55, 1), y: 0.2)
            floatText("+\(EndlessScene.short(gain))", at: CGPoint(x: p.x, y: p.y + 40), size: 36, color: EPal.cyan)
            haptics.gate(5 + g.value)
            shake(0.35)
            flash(EPal.rgb(0.85, 0.6, 1), 0.25)
            burst(at: p, color: EPal.rgb(0.85, 0.55, 1), n: 30, speed: 320, size: 1.2, life: 0.6)
            ringFX(at: CGPoint(x: armyX, y: armyY), color: EPal.rgb(0.85, 0.55, 1), scale: 2.2)
        case .max:
            startFever(7)
        }
    }

    private func startFever(_ t: CGFloat) {
        feverTime = max(feverTime, t)
        vignette.removeAllActions()
        vignette.alpha = 0.6
        banner("MAX", size: 110, color: EPal.gold, y: 0.2, hold: 0.7)
        haptics.fever()
        flash(EPal.gold, 0.45)
        shake(0.5)
        slowmo(0.35, 0.25)
        ringFX(at: CGPoint(x: armyX, y: armyY), color: EPal.gold, scale: 3)
        burst(at: CGPoint(x: armyX, y: armyY), color: EPal.gold, n: 40, speed: 380, size: 1.3, life: 0.7)
    }

    func enemiesKilled(_ n: Int, at p: CGPoint, brute: Bool) {
        kills += n
        combo += n
        comboTimer = 1.8
        haptics.tick()
        if particles.count < 500 {
            burst(at: CGPoint(x: p.x + CGFloat.random(in: -20...20), y: p.y + CGFloat.random(in: -15...15)),
                  color: EPal.rgb(1, 0.35, 0.3), n: min(6, 2 + n), speed: 170, size: 0.8, life: 0.4)
        }
    }

    func squadCleared(_ s: ESquad) {
        shake(0.15)
        ringFX(at: s.node.position, color: EPal.rgb(1, 0.5, 0.4), scale: 1.2)
    }

    func corpse(_ sp: SKSpriteNode, in parent: SKNode) {
        guard particles.count < 560 else { return }
        let p = parent.convert(sp.position, to: world)
        let node = takeParticleNode()
        node.texture = sp.texture
        node.size = sp.texture?.size() ?? sp.size
        node.color = EPal.rgb(0.35, 0.35, 0.4)
        node.colorBlendFactor = 0.85
        node.blendMode = .alpha
        node.zRotation = CGFloat.random(in: -1...1)
        node.position = p
        node.setScale(1)
        floorFX.addChild(node)
        particles.append(EParticle(node: node, vx: CGFloat.random(in: -30...30), vy: CGFloat.random(in: 10...50),
                                   life: 1.0, maxLife: 1.0, startAlpha: 0.9, drag: 4, grow: -0.3,
                                   spin: 0, scrolls: true, gravity: 0))
    }

    func bossSlam(_ b: EBoss) {
        haptics.slam()
        shake(0.7)
        ringFX(at: b.node.position, color: EPal.red, scale: 3.2)
        burst(at: b.node.position, color: EPal.rgb(0.8, 0.7, 0.6), n: 20, speed: 260, size: 1.4, life: 0.6)
        // 子分を呼ぶ
        let n = max(3, squadSize() / 2)
        let sq = ESquad(count: n, brute: false)
        add(sq, x: min(max(b.x + CGFloat.random(in: -60...60), roadL + 30), roadL + roadW - 30), y: b.y - 50)
    }

    func bossDefeated(_ b: EBoss) {
        let p = b.node.position
        bosses += 1
        boss = nil
        nextBossM = meters + 700
        bossBar.run(.fadeOut(withDuration: 0.4))
        infoLabel.alpha = 1
        haptics.bossDown()
        slowmo(0.15, 0.9)
        shake(1)
        flash(.white, 0.7)
        for i in 0..<5 {
            let q = CGPoint(x: p.x + CGFloat.random(in: -60...60), y: p.y + CGFloat.random(in: -50...50))
            run(.sequence([.wait(forDuration: Double(i) * 0.12), .run { [weak self] in
                self?.explosionFX(at: q, radius: 120, color: EPal.rgb(1, 0.55, 0.2))
            }]))
        }
        banner("BOSS 撃破!!", size: 58, color: EPal.gold, y: 0.15, hold: 1)
        let reward = max(20, count / 2)
        run(.sequence([.wait(forDuration: 0.6), .run { [weak self] in
            guard let self else { return }
            self.addTroops(reward, from: p)
            self.floatText("+\(EndlessScene.short(reward))", at: CGPoint(x: p.x, y: p.y + 40), size: 44, color: EPal.cyan)
            self.startFever(4)
            let next = EBiome(rawValue: (self.biome.rawValue + 1) % EBiome.allCases.count) ?? .snow
            self.applyBiome(next, animated: true)
            self.banner("AREA \(self.bosses + 1)  \(next.name)", size: 34, color: .white, y: -0.05, hold: 1.2)
        }]))
    }

    // MARK: ヒーロー

    private func gainHero(_ h: EHero, from p: CGPoint) {
        if let s = heroes.first(where: { $0.kind == h }) {
            s.level = min(s.level + 1, 6)
            s.timer = 0.2
            refreshHeroLabel(s)
            banner("\(h.name) Lv\(s.level)!", size: 30, color: h.color, y: 0.18)
            s.card.run(.sequence([.scale(to: 1.5, duration: 0.12), .scale(to: 1, duration: 0.2)]))
        } else if heroes.count < 3 {
            let s = EHeroSlot(kind: h)
            heroes.append(s)
            hud.addChild(s.card)
            refreshHeroLabel(s)
            layoutHUD()
            s.card.setScale(0)
            s.card.run(.sequence([.scale(to: 1.4, duration: 0.18), .scale(to: 1, duration: 0.15)]))
            banner("\(h.name) 参戦!", size: 32, color: h.color, y: 0.18)
        } else {
            let n = 10 + meters / 20
            addTroops(n, from: p)
            floatText("+\(n)", at: p, size: 30, color: EPal.cyan)
        }
        haptics.pop()
        flash(h.color, 0.2)
    }

    private func refreshHeroLabel(_ s: EHeroSlot) {
        s.lv.attributedText = EArt.text("Lv\(s.level)", 11)
    }

    private func updateHeroes(_ dt: CGFloat) {
        for s in heroes {
            s.timer -= dt
            let cd = s.kind.cooldown(s.level)
            s.shade.yScale = max(0, min(1, s.timer / cd))
            if s.timer <= 0 {
                s.timer = cd
                if castSkill(s) {
                    s.card.run(.sequence([.scale(to: 1.3, duration: 0.08), .scale(to: 1, duration: 0.15)]))
                } else {
                    s.timer = 0.4
                }
            }
        }
        if rainTime > 0 {
            rainTime -= dt
            rainTick -= dt
            for _ in 0..<4 {
                let x = CGFloat.random(in: roadL...(roadL + roadW))
                let y = CGFloat.random(in: (armyY + 120)...(size.height + 20))
                particle(EArt.rainArrow, at: CGPoint(x: x, y: y + 160), color: .white, vx: 0, vy: -1400,
                         life: 0.14, scale: 1, add: true, rotation: .pi)
            }
            if rainTick <= 0 {
                rainTick = 0.1
                haptics.soft()
                let dmg = 3.2 * Double(rainLevel) * growth * dmgMul
                for t in things where t.alive && t.isEnemy && t.y > armyY + 40 && t.y < size.height {
                    t.hit(dmg, self)
                }
            }
        }
    }

    /// 撃てる相手がいなければ false
    private func castSkill(_ s: EHeroSlot) -> Bool {
        let enemies = things.filter { $0.alive && $0.isEnemy && $0.y < size.height - 20 }
        let lv = Double(s.level)
        switch s.kind {
        case .thunder:
            guard !enemies.isEmpty else { return false }
            let targets = enemies.sorted { $0.y < $1.y }.prefix(3 + s.level * 2)
            for t in targets {
                lightning(to: t.node.position)
                t.hit(24 * lv * growth * dmgMul, self)
            }
            flash(EPal.cyan, 0.3)
            shake(0.35)
            haptics.zap()
        case .flame:
            guard let target = enemies.max(by: { a, b in
                ((a as? ESquad)?.count ?? 9999) < ((b as? ESquad)?.count ?? 9999)
            }) else { return false }
            meteor(to: target, dmg: 40 * lv * growth * dmgMul)
        case .rain:
            guard !enemies.isEmpty else { return false }
            rainTime = 1.6
            rainLevel = s.level
            banner("ARROW RAIN", size: 30, color: EHero.rain.color, y: 0.3)
        case .banner:
            let n = 4 + s.level * 3 + meters / 60
            addTroops(n, from: CGPoint(x: armyX, y: armyY - 40))
            bannerBuff = 3
            ringFX(at: CGPoint(x: armyX, y: armyY), color: EHero.banner.color, scale: 2)
            floatText("+\(n)", at: CGPoint(x: armyX, y: armyY + armyR + 40), size: 30, color: EPal.gold)
            haptics.pop()
        }
        return true
    }

    private func lightning(to p: CGPoint) {
        let path = CGMutablePath()
        var cur = CGPoint(x: p.x + CGFloat.random(in: -40...40), y: size.height + 30)
        path.move(to: cur)
        let steps = 9
        for i in 1...steps {
            let f = CGFloat(i) / CGFloat(steps)
            let base = CGPoint(x: cur.x + (p.x - cur.x) * f, y: size.height + 30 + (p.y - size.height - 30) * f)
            let jitter: CGFloat = i == steps ? 0 : CGFloat.random(in: -22...22)
            path.addLine(to: CGPoint(x: base.x + jitter, y: base.y))
        }
        cur = p
        for (width, color, alpha) in [(CGFloat(9), EPal.cyan, CGFloat(0.45)), (CGFloat(3), UIColor.white, CGFloat(1))] {
            let s = SKShapeNode(path: path)
            s.strokeColor = color
            s.lineWidth = width
            s.alpha = alpha
            s.blendMode = .add
            s.lineCap = .round
            s.lineJoin = .round
            fxLayer.addChild(s)
            s.run(.sequence([.wait(forDuration: 0.08), .fadeOut(withDuration: 0.22), .removeFromParent()]))
        }
        burst(at: cur, color: EPal.cyan, n: 10, speed: 240, size: 1, life: 0.4)
        ringFX(at: cur, color: EPal.cyan, scale: 0.8)
    }

    private func meteor(to target: EThing, dmg: Double) {
        let ball = SKSpriteNode(texture: EArt.glow)
        ball.color = EPal.rgb(1, 0.5, 0.15)
        ball.colorBlendFactor = 1
        ball.blendMode = .add
        ball.setScale(0.9)
        let start = CGPoint(x: target.x + 120, y: size.height + 120)
        ball.position = start
        fxLayer.addChild(ball)
        let core = SKSpriteNode(texture: EArt.glow)
        core.setScale(0.4)
        core.blendMode = .add
        ball.addChild(core)
        let dest = CGPoint(x: target.x, y: target.y - speedNow * 0.35)
        let move = SKAction.move(to: dest, duration: 0.35)
        move.timingMode = .easeIn
        ball.run(.sequence([move, .removeFromParent()]))
        ball.run(.repeatForever(.sequence([.run { [weak self, weak ball] in
            guard let self, let ball else { return }
            self.particle(EArt.spark, at: ball.position, color: EPal.rgb(1, 0.6, 0.2), vx: 0, vy: 40,
                          life: 0.3, scale: 1.4, grow: -3, add: true)
        }, .wait(forDuration: 0.02)])))
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in
            guard let self else { return }
            let hitAt = target.alive ? target.node.position : dest
            self.explode(at: hitAt, radius: 130, dmg: dmg, color: EPal.rgb(1, 0.45, 0.12))
        }]))
    }

    private func explode(at p: CGPoint, radius: CGFloat, dmg: Double, color: UIColor) {
        explosionFX(at: p, radius: radius, color: color)
        for t in things where t.alive && t.isEnemy {
            let dx = t.x - p.x, dy = t.y - p.y
            if dx * dx + dy * dy < (radius + t.hw) * (radius + t.hw) {
                t.hit(dmg, self)
            }
        }
    }

    private func explosionFX(at p: CGPoint, radius: CGFloat, color: UIColor) {
        haptics.boom()
        shake(0.55)
        flash(color, 0.18)
        ringFX(at: p, color: color, scale: radius / 40)
        burst(at: p, color: color, n: 26, speed: radius * 2.6, size: 1.6, life: 0.6)
        burst(at: p, color: EPal.rgb(1, 0.9, 0.5), n: 12, speed: radius * 1.4, size: 1.1, life: 0.35)
        let g = SKSpriteNode(texture: EArt.glow)
        g.color = color
        g.colorBlendFactor = 1
        g.blendMode = .add
        g.position = p
        g.setScale(radius / 30)
        fxLayer.addChild(g)
        g.run(.sequence([.group([.scale(to: radius / 20, duration: 0.3), .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
    }

    private func flyIcon(_ tex: SKTexture, from p: CGPoint) {
        let s = SKSpriteNode(texture: tex)
        s.position = p
        s.zPosition = 5
        fxLayer.addChild(s)
        let move = SKAction.move(to: CGPoint(x: armyX, y: armyY), duration: 0.35)
        move.timingMode = .easeIn
        s.run(.sequence([.group([move, .scale(to: 0.4, duration: 0.35)]), .removeFromParent()]))
    }

    // MARK: - 演出の道具

    private func takeParticleNode() -> SKSpriteNode {
        if let n = particlePool.popLast() { return n }
        return SKSpriteNode(texture: EArt.spark)
    }

    private func recycleParticle(_ n: SKSpriteNode) {
        n.removeFromParent()
        n.removeAllActions()
        if particlePool.count < 700 { particlePool.append(n) }
    }

    private func particle(_ tex: SKTexture, at p: CGPoint, color: UIColor, vx: CGFloat, vy: CGFloat,
                          life: CGFloat, scale: CGFloat, grow: CGFloat = 0, add: Bool = false,
                          spin: CGFloat = 0, gravity: CGFloat = 0, scrolls: Bool = false, rotation: CGFloat = 0) {
        guard particles.count < 700 else { return }
        let n = takeParticleNode()
        n.texture = tex
        n.size = tex.size()
        n.color = color
        n.colorBlendFactor = 1
        n.blendMode = add ? .add : .alpha
        n.position = p
        n.setScale(scale)
        n.zRotation = rotation
        n.alpha = 1
        fxLayer.addChild(n)
        particles.append(EParticle(node: n, vx: vx, vy: vy, life: life, maxLife: life, startAlpha: 1,
                                   drag: 2.5, grow: grow, spin: spin, scrolls: scrolls, gravity: gravity))
    }

    private func burst(at p: CGPoint, color: UIColor, n: Int, speed: CGFloat, size: CGFloat, life: CGFloat) {
        for _ in 0..<n {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let v = speed * CGFloat.random(in: 0.3...1)
            particle(EArt.spark, at: p, color: color, vx: cos(a) * v, vy: sin(a) * v,
                     life: life * CGFloat.random(in: 0.6...1), scale: size * CGFloat.random(in: 0.6...1.2),
                     grow: -size, add: true)
        }
    }

    private func blood(at p: CGPoint) {
        guard particles.count < 600 else { return }
        let n = takeParticleNode()
        n.texture = EArt.blood
        n.size = EArt.blood.size()
        n.color = .white
        n.colorBlendFactor = 0
        n.blendMode = .alpha
        n.position = p
        n.zRotation = CGFloat.random(in: 0...(2 * .pi))
        n.setScale(CGFloat.random(in: 0.6...1.3))
        floorFX.addChild(n)
        particles.append(EParticle(node: n, vx: 0, vy: 0, life: 1.6, maxLife: 1.6, startAlpha: 0.8,
                                   drag: 0, grow: 0.1, spin: 0, scrolls: true, gravity: 0))
    }

    private func updateParticles(_ dt: CGFloat) {
        var i = 0
        while i < particles.count {
            var p = particles[i]
            p.life -= dt
            if p.life <= 0 {
                recycleParticle(p.node)
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
                continue
            }
            p.vy += p.gravity * dt
            let d = max(0, 1 - p.drag * dt)
            p.vx *= d
            p.vy *= d
            p.node.position.x += p.vx * dt
            p.node.position.y += (p.vy - (p.scrolls ? speedNow : 0)) * dt
            p.node.alpha = p.startAlpha * min(1, p.life / p.maxLife * 1.6)
            if p.grow != 0 { p.node.setScale(max(0.05, p.node.xScale + p.grow * dt)) }
            if p.spin != 0 { p.node.zRotation += p.spin * dt }
            particles[i] = p
            i += 1
        }
    }

    private func ringFX(at p: CGPoint, color: UIColor, scale: CGFloat) {
        let r = SKSpriteNode(texture: EArt.ring)
        r.color = color
        r.colorBlendFactor = 1
        r.blendMode = .add
        r.position = p
        r.setScale(0.1)
        fxLayer.addChild(r)
        let grow = SKAction.scale(to: scale, duration: 0.35)
        grow.timingMode = .easeOut
        r.run(.sequence([.group([grow, .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
    }

    private func floatText(_ s: String, at p: CGPoint, size: CGFloat, color: UIColor) {
        let l = SKLabelNode(attributedText: EArt.text(s, size, color))
        l.verticalAlignmentMode = .center
        l.position = p
        l.zPosition = 20
        l.setScale(0.3)
        textLayer.addChild(l)
        let pop = SKAction.scale(to: 1.2, duration: 0.12)
        pop.timingMode = .easeOut
        l.run(.sequence([
            pop,
            .group([.scale(to: 1, duration: 0.15), .moveBy(x: 0, y: 70, duration: 0.9),
                    .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.4)])]),
            .removeFromParent(),
        ]))
    }

    /// 画面中央に大きく出る文字（y は画面の高さに対する位置）
    private func banner(_ s: String, size: CGFloat, color: UIColor, y: CGFloat = 0.1, hold: Double = 0.5) {
        let node = SKNode()
        node.name = "banner"
        node.position = CGPoint(x: 0, y: self.size.height * y)
        node.zPosition = 30
        let fit = min(1, (self.size.width - 30) / max(1, CGFloat(s.count) * size * 0.62))
        let glow = SKLabelNode(attributedText: EArt.text(s, size * fit, color, stroke: color, width: -14))
        glow.verticalAlignmentMode = .center
        glow.alpha = 0.45
        glow.blendMode = .add
        glow.setScale(1.06)
        node.addChild(glow)
        let main = SKLabelNode(attributedText: EArt.text(s, size * fit, color, stroke: .black, width: -6))
        main.verticalAlignmentMode = .center
        node.addChild(main)
        node.setScale(2.6)
        node.alpha = 0
        hud.addChild(node)
        let inn = SKAction.group([.scale(to: 1, duration: 0.16), .fadeIn(withDuration: 0.1)])
        inn.timingMode = .easeOut
        node.run(.sequence([
            inn,
            .scale(to: 1.05, duration: hold),
            .group([.scale(to: 1.5, duration: 0.25), .fadeOut(withDuration: 0.25)]),
            .removeFromParent(),
        ]))
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.08), .fadeAlpha(to: 0.5, duration: 0.08)])))
    }

    private func flash(_ color: UIColor, _ alpha: CGFloat) {
        flashSprite.removeAllActions()
        flashSprite.color = color
        flashSprite.alpha = alpha
        flashSprite.run(.fadeOut(withDuration: 0.3))
    }

    private func shake(_ amount: CGFloat) {
        trauma = min(1, trauma + amount)
    }

    private func slowmo(_ scale: CGFloat, _ duration: CGFloat) {
        slowTarget = scale
        slowTimer = duration
    }

    private func updateShake(_ real: CGFloat) {
        trauma = max(0, trauma - real * 1.7)
        let s = trauma * trauma
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        cam.position = CGPoint(x: center.x + CGFloat.random(in: -1...1) * 16 * s,
                               y: center.y + CGFloat.random(in: -1...1) * 16 * s)
        cam.zRotation = CGFloat.random(in: -1...1) * 0.025 * s
    }

    // MARK: HUD

    private func updateHUD() {
        let m = meters
        if m != shownMeters {
            shownMeters = m
            distLabel.attributedText = EArt.text("\(m.formatted()) m", 34)
            let b = max(best, m)
            bestLabel.attributedText = EArt.text(m > best && best > 0 ? "NEW BEST!" : "BEST \(b.formatted()) m", 14,
                                                 m > best && best > 0 ? EPal.gold : UIColor(white: 1, alpha: 0.85),
                                                 stroke: .black, width: -4)
            if boss == nil {
                let left = max(0, nextBossM - m)
                infoLabel.attributedText = EArt.text(bossPending ? "BOSS 接近中" : "BOSS まで \(left)m", 13,
                                                     EPal.rgb(1, 0.6, 0.6), stroke: .black, width: -4)
            }
        }
        if let b = boss {
            let layerHP = b.maxHP / Double(b.layers)
            let left = max(0, b.hp)
            let layers = max(1, Int(ceil(left / layerHP)))
            let frac = CGFloat((left - Double(layers - 1) * layerHP) / layerHP)
            bossFill.xScale = max(0, min(1, frac))
            bossFill.color = layers > 1 ? EPal.red : EPal.rgb(1, 0.75, 0.2)
            bossBack.color = layers > 1 ? EPal.rgb(1, 0.6, 0.2) : EPal.rgb(0.3, 0.05, 0.08)
            let txt = "\(layers)|\(Int(left))"
            if txt != shownBoss {
                shownBoss = txt
                bossLayerLabel.attributedText = EArt.text("×\(layers)", 18)
                bossHPLabel.attributedText = EArt.text(EndlessScene.short(Int(ceil(left))), 20)
            }
        }
        if combo != shownCombo {
            shownCombo = combo
            if combo >= 10 {
                comboLabel.removeAction(forKey: "fade")
                comboLabel.alpha = 1
                let c: UIColor = combo >= 500 ? EPal.pink : combo >= 100 ? EPal.gold : .white
                comboLabel.attributedText = EArt.text("\(combo.formatted()) COMBO", combo >= 100 ? 26 : 20, c)
                comboLabel.setScale(1.2)
                comboLabel.run(.scale(to: 1, duration: 0.1))
            }
        }
    }

    private func refreshBuffs() {
        buffNode.removeAllChildren()
        var items: [(EWeapon, String)] = []
        if dmgMul > 1.001 { items.append((.power, String(format: "×%.1f", dmgMul))) }
        if rateMul > 1.001 { items.append((.rapid, String(format: "×%.1f", rateMul))) }
        if spread > 0 { items.append((.spread, "+\(spread)")) }
        for (i, (w, t)) in items.enumerated() {
            let icon = SKSpriteNode(texture: EArt.icon(w.symbol, w.color))
            icon.setScale(0.62)
            icon.position = CGPoint(x: 0, y: -CGFloat(i) * 32)
            buffNode.addChild(icon)
            let l = SKLabelNode(attributedText: EArt.text(t, 13))
            l.verticalAlignmentMode = .center
            l.horizontalAlignmentMode = .left
            l.position = CGPoint(x: 16, y: -CGFloat(i) * 32)
            buffNode.addChild(l)
        }
    }

    // MARK: 数の表示

    /// 12,345 → 12.3K のように短くする
    static func short(_ v: Int) -> String {
        let a = abs(v)
        let sign = v < 0 ? "-" : ""
        if a >= 1_000_000_000 { return sign + String(format: "%.1fB", Double(a) / 1_000_000_000) }
        if a >= 1_000_000 { return sign + String(format: "%.1fM", Double(a) / 1_000_000) }
        if a >= 10_000 { return sign + String(format: "%.1fK", Double(a) / 1_000) }
        return sign + a.formatted()
    }
}
