import CoreHaptics
import UIKit

// MARK: - 爽快感のためのハプティクス

final class EHaptics {
    /// 0 = オフ、0.55 = 弱、1 = 強
    var level: Float = 1

    private var engine: CHHapticEngine?
    private var needsStart = false
    private var lastTick: CFTimeInterval = 0
    private var lastHurt: CFTimeInterval = 0
    private var lastSoft: CFTimeInterval = 0
    private let fallback = UIImpactFeedbackGenerator(style: .heavy)

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let e = try CHHapticEngine()
            e.playsHapticsOnly = true
            e.isAutoShutdownEnabled = false
            e.stoppedHandler = { [weak self] _ in self?.needsStart = true }
            e.resetHandler = { [weak self] in
                self?.needsStart = true
                self?.wake()
            }
            try e.start()
            engine = e
        } catch {
            engine = nil
        }
    }

    func wake() {
        guard let engine, needsStart else { return }
        do {
            try engine.start()
            needsStart = false
        } catch {}
    }

    // MARK: 部品

    private func tap(_ i: Float, _ s: Float, _ t: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, i * level)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: s),
        ], relativeTime: t)
    }

    private func buzz(_ i: Float, _ s: Float, _ t: TimeInterval, _ d: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, i * level)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: s),
        ], relativeTime: t, duration: d)
    }

    private func play(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) {
        guard level > 0 else { return }
        guard let engine else {
            fallback.impactOccurred(intensity: CGFloat(level))
            return
        }
        wake()
        do {
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            needsStart = true
        }
    }

    /// だんだん弱まる振動
    private func fade(_ start: TimeInterval, _ d: TimeInterval) -> CHHapticParameterCurve {
        CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: start, value: 1),
            .init(relativeTime: start + d, value: 0),
        ], relativeTime: 0)
    }

    // MARK: 演出ごとの振動

    /// 敵を倒したときの小さなコツコツ（間引く）
    func tick() {
        let now = CACurrentMediaTime()
        guard now - lastTick > 0.07 else { return }
        lastTick = now
        play([tap(0.42, 0.85)])
    }

    /// 雨などの細かい振動
    func soft() {
        let now = CACurrentMediaTime()
        guard now - lastSoft > 0.09 else { return }
        lastSoft = now
        play([tap(0.25, 0.6)])
    }

    /// 樽を壊した・アイテムを取った
    func pop() {
        play([tap(0.75, 0.55), tap(0.45, 0.9, 0.05)])
    }

    /// 兵が減っている（接敵中）
    func hurt() {
        let now = CACurrentMediaTime()
        guard now - lastHurt > 0.11 else { return }
        lastHurt = now
        play([tap(0.6, 0.25)])
    }

    /// 門をくぐった（増えるほど段数が多い）
    func gate(_ steps: Int) {
        let n = max(2, min(7, steps))
        var events: [CHHapticEvent] = []
        for i in 0..<n {
            events.append(tap(0.4 + Float(i) * 0.1, 0.5 + Float(i) * 0.07, Double(i) * 0.045))
        }
        events.append(buzz(0.7, 0.4, Double(n) * 0.045, 0.18))
        play(events, curves: [fade(Double(n) * 0.045, 0.18)])
    }

    /// 減る門
    func loss() {
        play([tap(1, 0.1), buzz(0.8, 0.1, 0, 0.25)], curves: [fade(0, 0.25)])
    }

    /// 爆発・スキル
    func boom() {
        play([tap(1, 0.35), buzz(0.9, 0.2, 0, 0.35)], curves: [fade(0, 0.35)])
    }

    /// 雷（鋭い2連）
    func zap() {
        play([tap(1, 1), tap(0.8, 0.9, 0.06), tap(0.6, 0.8, 0.12)])
    }

    /// MAX（フィーバー突入）
    func fever() {
        var events: [CHHapticEvent] = [buzz(0.9, 0.9, 0, 0.6)]
        for i in 0..<8 { events.append(tap(1, 0.9, Double(i) * 0.07)) }
        play(events, curves: [fade(0.1, 0.5)])
    }

    /// ボスの攻撃
    func slam() {
        play([tap(1, 0.05), buzz(1, 0.05, 0, 0.45)], curves: [fade(0, 0.45)])
    }

    /// 警告（ボス登場）
    func warning() {
        play([buzz(0.8, 0.2, 0, 0.2), buzz(0.8, 0.2, 0.35, 0.2), buzz(0.8, 0.2, 0.7, 0.2)])
    }

    /// ボス撃破
    func bossDown() {
        var events: [CHHapticEvent] = [tap(1, 0.5), buzz(1, 0.3, 0, 0.9)]
        for i in 1...8 { events.append(tap(1, 0.7, Double(i) * 0.09)) }
        play(events, curves: [fade(0.2, 0.7)])
    }

    /// ゲームオーバー
    func gameOver() {
        play([tap(1, 0.1), buzz(1, 0.05, 0, 0.9)], curves: [fade(0, 0.9)])
    }
}
