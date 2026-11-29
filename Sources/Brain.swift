// What the cat is doing, frame by frame.
//
// Everything is a target the pose eases towards, so nothing ever snaps. On top of the mode
// (working / attention / done) the cat:
//   * runs a small idle action every few seconds (look around, slow blink, ear twitch or swivel,
//     head tilt, tail flick, yawn, grooming a paw, shuffling a paw),
//   * greets you with a question-mark tail when it appears,
//   * follows the cursor with its eyes, and goes into hunting mode (dilated pupils, butt
//     wiggle, chattering) when the cursor darts around nearby,
//   * leans into your hand when petted,
//   * flattens its ears, glares and whips its puffed tail away when you touch the tail,
//   * dozes off during long tasks when nobody's around, and wakes when you come back.

import Foundation
import CoreGraphics

struct Pose {
    var headX: CGFloat = 0, headY: CGFloat = 0, tilt: CGFloat = 0
    var bodyX: CGFloat = 0
    var lookX: CGFloat = 0, lookY: CGFloat = 0
    var lid: CGFloat = 0              // 0 open … 1 closed
    var pupil: CGFloat = 1            // pupil width multiplier
    var earL: CGFloat = 0, earR: CGFloat = 0   // degrees, + = turned back/out
    var paws: [CGFloat] = [0, 0]
    var pawsX: [CGFloat] = [0, 0]      // sideways, when a paw is pulled out from under the cursor
    var groom: CGFloat = 0            // right paw raised to the mouth
    var tongue: CGFloat = 0
    var tailPhase: CGFloat = 0, tailAmp: CGFloat = 11
    var tailHook: CGFloat = 0         // question-mark tip (greeting)
    var tailTuck: CGFloat = 0         // wrapped round the paws (annoyed)
    var tailPuff: CGFloat = 0
    var mouth: CGFloat = 0            // yawn / hiss / chatter
    var breathe: CGFloat = 0
    var purr: CGFloat = 0
    var sleepy: CGFloat = 0
    var annoyed: CGFloat = 0
    var happy = false
    var t: Double = 0
}

final class CatBrain {
    enum Action { case greet, look, slowBlink, earTwitch, earSwivel, tilt, paw, yawn, tailFlick, groom, pawAway }

    private(set) var pose = Pose()
    var idleActions = true            // off for deterministic snapshots
    var freezeMouse: CGPoint?         // snapshots: pretend the cursor is here and moving
    private var lastT: Double?
    private var action: (kind: Action, start: Double, end: Double, sign: CGFloat, amount: CGFloat)?
    private var nextAction: Double = 0
    private var nextBlink: Double = 0
    private var blinkUntil: Double = 0
    private var lastMode: Mode?
    private var kneadPhase: Double = 0
    private var knead: CGFloat = 0
    private var tailSpeed: CGFloat = 2
    private var lastMouse: CGPoint?
    private var mouseMovedAt: Double = -1e9
    var huntUntil: Double = -1e9
    private var fastFrames = 0
    private var annoyedUntil: Double = 0
    private var modeChangedAt: Double = 0

    /// Called when the overlay reappears, so the cat greets you again.
    func reset() { lastMode = nil; action = nil }

    /// Snapshots: start a specific action now.
    /// The cursor landed on a front paw (0 = left, 1 = right): pull it out from under it,
    /// unless the cat is in the middle of something else.
    func pullPawAway(_ index: Int, at t: Double) {
        if let a = action, [.groom, .yawn, .greet, .pawAway].contains(a.kind) { return }
        action = (.pawAway, t, t + 1.5, index == 0 ? -1 : 1, 1)
        nextAction = max(nextAction, t + 3)
    }

    func force(_ kind: Action, at t: Double, for duration: Double) {
        lastMode = lastMode ?? .working
        start(kind, t, duration)
    }

    private func start(_ kind: Action, _ t: Double, _ duration: Double) {
        action = (kind, t, t + duration, Bool.random() ? 1 : -1, .random(in: 0.5...1))
    }

    /// `tailWarning` (0…1) is how long the cursor has rested on the tail so far; at 1 the caller
    /// reports a touch through `tailTime`.
    func step(t: Double, mode: Mode, petTime: Double, tailTime: Double, pointer: CGPoint?, mouse: CGPoint?,
              tailWarning: CGFloat = 0) -> Pose {
        let dt = min(0.1, max(0, t - (lastT ?? t)))
        lastT = t
        func ease(_ v: inout CGFloat, _ target: CGFloat, _ k: Double) {
            v += (target - v) * CGFloat(1 - exp(-k * dt))
        }

        if mode != lastMode {
            if lastMode == nil { if idleActions { start(.greet, t, 2.4) }; nextBlink = t + 3 }
            else if mode == .done { start(.yawn, t, 1.7) }
            else { action = nil }
            nextAction = t + 3
            modeChangedAt = t
            lastMode = mode
        }

        // Touching the tail beats everything else.
        if t - tailTime < 0.25 {
            if t >= annoyedUntil { action = nil }
            annoyedUntil = max(annoyedUntil, t + 1.6)
        }
        let annoyed = t < annoyedUntil
        let petting = !annoyed && t - petTime < 0.35

        // The cursor: follow it while it moves; hunt it when it darts around nearby.
        var watching = false
        var target = CGPoint.zero
        if let m = freezeMouse ?? mouse {
            if let last = lastMouse, dt > 0 {
                let d = hypot(m.x - last.x, m.y - last.y)
                if d > 0.5 || freezeMouse != nil { mouseMovedAt = t }
                // Only a cursor that keeps darting around close by counts as prey, and not right after a hunt.
                fastFrames = d / CGFloat(dt) > 1800 && hypot(m.x - 70, m.y - 50) < 260 ? fastFrames + 1 : 0
                if fastFrames >= 4, t > huntUntil + 8, !petting, !annoyed, pose.sleepy < 0.2, freezeMouse == nil {
                    huntUntil = t + 1.8
                }
            }
            lastMouse = m
            target = CGPoint(x: m.x - 70, y: m.y - 50)
            watching = t - mouseMovedAt < 2.5 && hypot(target.x, target.y) < 900
        }
        let hunting = t < huntUntil

        // Dozing: a long task with nobody around.
        let awake = max(mouseMovedAt, petTime, tailTime, modeChangedAt)
        ease(&pose.sleepy, mode == .working && t - awake > 40 ? 1 : 0, mode == .working && t - awake > 40 ? 0.25 : 6)
        let sleepy = pose.sleepy

        if let a = action, t > a.end { action = nil }
        if action == nil, idleActions, t > nextAction, !petting, !annoyed, !hunting, sleepy < 0.4 {
            var pool: [Action] = [.look, .look, .look, .slowBlink, .earTwitch, .earTwitch, .earSwivel,
                                  .tilt, .tailFlick, .yawn, .groom]
            if mode != .working { pool += [.paw, .paw] }
            let kind = pool.randomElement()!
            let duration: Double = switch kind {
            case .look: .random(in: 1.2...2.6)
            case .slowBlink: 1.3
            case .earTwitch: 0.35
            case .earSwivel: 1.8
            case .tilt: .random(in: 1.2...2)
            case .paw: 0.8
            case .yawn: 1.7
            case .tailFlick: 1.4
            case .groom: 3.4
            case .greet: 2.4
            case .pawAway: 1.5
            }
            start(kind, t, duration)
            nextAction = t + duration + .random(in: 1.5...4.5)
        }
        if t > nextBlink {
            blinkUntil = t + 0.13
            nextBlink = t + .random(in: 2.5...6)
        }

        // Mode defaults.
        var look = CGPoint(x: mode == .working ? 0.7 : 0, y: mode == .working ? 0.35 : 0) // working: glance at the text
        var headX: CGFloat = 0, headY: CGFloat = 0, tilt: CGFloat = 0, bodyX: CGFloat = 0
        var lid: CGFloat = mode == .done ? 0.72 : 0
        var pupil: CGFloat = mode == .attention ? 1.9 : 1
        var earL: CGFloat = mode == .attention ? -5 : 0, earR = earL
        var mouth: CGFloat = 0
        var speed: CGFloat = mode == .attention ? 6.5 : 1.8
        var amp: CGFloat = mode == .attention ? 8 : 11
        var hook: CGFloat = 0, tuck: CGFloat = 0, puff: CGFloat = 0, groom: CGFloat = 0
        var paws: [CGFloat] = [0, 0], pawsX: [CGFloat] = [0, 0]
        var lidK = 8.0, earK = 8.0, mouthDirect: CGFloat? = nil, tongue: CGFloat = 0

        // Idle action.
        if let a = action {
            let p = CGFloat((t - a.start) / (a.end - a.start))
            let bell = sin(p * .pi)
            let hold = min(1, p * 5, (1 - p) * 5)
            switch a.kind {
            case .greet:
                hook = 1
                lid = p > 0.35 && p < 0.6 ? 1 : 0; lidK = 5
                earL = -3; earR = -3
            case .look:
                look = CGPoint(x: a.sign * a.amount, y: a.amount > 0.8 ? -0.5 : 0.2)
                headX = a.sign * 2.5; tilt = a.sign * 3
            case .slowBlink:
                lid = p < 0.75 ? 1 : 0; lidK = 4
            case .earTwitch:
                if a.sign > 0 { earR = 16 * bell } else { earL = 16 * bell }
                earK = 40
            case .earSwivel:
                if a.sign > 0 { earR = 24 * hold } else { earL = 24 * hold }
                earK = 10
            case .tilt:
                tilt = a.sign * 10 * a.amount
            case .paw:
                paws[a.sign > 0 ? 1 : 0] = 6 * bell
            case .yawn:
                mouth = sin(min(1, p * 1.15) * .pi)
                lid = 1; lidK = 10; headY = -3 * mouth; tilt = 0
                earL = 8 * mouth; earR = 8 * mouth
            case .tailFlick:
                amp = 17; speed = 4.5
            case .groom:
                let g = min(1, p * 4, (1 - p) * 4)
                groom = g
                if g > 0.6 { lid = 1; tongue = CGFloat(0.5 + 0.5 * sin(t * 13)) }
                headY = 2 * g; tilt = -6 * g
            case .pawAway:
                // Quick pull out and up, a short hold, then a slow return.
                let e = p < 0.15 ? p / 0.15 : p < 0.6 ? 1 : (1 - p) / 0.4
                let i = a.sign < 0 ? 0 : 1
                pawsX[i] = a.sign * 14 * e
                paws[i] = 5 * e
                look = CGPoint(x: a.sign * 0.5, y: 1); tilt = -a.sign * 3 * e
            }
        }

        if watching {
            look = CGPoint(x: max(-1, min(1, target.x / 140)), y: max(-1, min(1, target.y / 140)))
            headX = look.x * 2.5; headY = look.y * 1.2; tilt = look.x * 4
        }

        if hunting {
            pupil = 3; earL = -7; earR = -7
            bodyX = CGFloat(sin(t * 6)) * 1.4                      // slow butt wiggle
            mouthDirect = 0.1 + 0.08 * CGFloat(sin(t * 11))        // gentle chattering
            speed = 5; amp = 5
        }

        if petting {
            let lean = pointer.map { max(-1, min(1, ($0.x - 70) / 26)) } ?? 0
            headX = lean * 5; headY = -2.5; tilt = lean * 13
            look = .zero; lid = 1; lidK = 6
            earL = 10; earR = 10
            speed = 1.1; amp = 15
            mouth = 0; groom = 0
        }

        if annoyed {
            earL = 34; earR = 34; earK = 18                        // ears flat
            lid = 0.45; lidK = 14; pupil = 0.55                    // narrow glare…
            look = CGPoint(x: 1, y: 0.4); headX = 3; tilt = -4     // …at the hand on the tail
            mouth = 0.32                                           // a small hiss
            tuck = 1; puff = 1                                     // whip the tail away, puffed up
            speed = 7; amp = 4
            groom = 0; hook = 0
        }

        // A hand resting on the tail: the tip twitches faster and the ears start turning back.
        if tailWarning > 0, !annoyed {
            speed = max(speed, 3 + 6 * tailWarning); amp = max(4, amp * (1 - 0.4 * tailWarning))
            earL = max(earL, 14 * tailWarning); earR = max(earR, 14 * tailWarning); earK = 10
            look = CGPoint(x: 1, y: 0.4 * tailWarning)
        }

        if sleepy > 0.01 {
            lid = max(lid, 0.88 * sleepy)
            headY += 3 * sleepy
            tilt += 4 * sleepy * CGFloat(sin(t * 0.4))
            earL += 6 * sleepy; earR += 6 * sleepy
            amp *= 1 - 0.6 * sleepy
        }

        // Kneading while Claude works.
        let busy = action.map { [.yawn, .groom, .greet, .pawAway].contains($0.kind) } ?? false
        let kneading = mode == .working && !petting && !annoyed && !hunting && !busy
        ease(&knead, kneading ? 1 - 0.8 * sleepy : 0, 3)
        kneadPhase += dt * (5 - 2.5 * Double(sleepy))
        for i in 0..<2 {
            let s = max(0, sin(kneadPhase + Double(i) * .pi))
            paws[i] = max(paws[i], knead * 4.5 * CGFloat(s * s))
        }
        if groom > 0 { paws[1] = 0 }

        if t < blinkUntil && lid < 0.9 && !annoyed { lid = 1; lidK = 40 }

        ease(&pose.headX, headX, 6); ease(&pose.headY, headY, 6); ease(&pose.tilt, tilt, 6)
        ease(&pose.bodyX, bodyX, 20)
        ease(&pose.lookX, look.x, 10); ease(&pose.lookY, look.y, 10)
        ease(&pose.lid, lid, lidK)
        ease(&pose.pupil, pupil, 5)
        ease(&pose.earL, earL, earK); ease(&pose.earR, earR, earK)
        ease(&pose.paws[0], paws[0], 18); ease(&pose.paws[1], paws[1], 18)
        ease(&pose.pawsX[0], pawsX[0], 14); ease(&pose.pawsX[1], pawsX[1], 14)
        ease(&pose.groom, groom, 6)
        pose.tongue = tongue
        if let m = mouthDirect { pose.mouth = m } else { ease(&pose.mouth, mouth, 9) }
        ease(&pose.tailAmp, amp, 3)
        ease(&tailSpeed, speed, 3)
        pose.tailPhase += CGFloat(dt) * tailSpeed
        ease(&pose.tailHook, hook, 3)
        ease(&pose.tailTuck, tuck, annoyed ? 14 : 2.5)
        ease(&pose.tailPuff, puff, annoyed ? 12 : 1.5)
        ease(&pose.annoyed, annoyed ? 1 : 0, annoyed ? 12 : 3)
        ease(&pose.purr, petting ? 1 : 0, petting ? 4 : 1.2)
        pose.breathe = CGFloat(sin(t * (petting ? 1.5 : 2 - Double(sleepy) * 0.8))) * (petting ? 1.8 : 1.2 + sleepy * 0.6)
        pose.happy = pose.purr > 0.3
        pose.t = t
        return pose
    }
}
