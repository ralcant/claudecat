// Headless jitter check: runs CatBrain at 60 fps through long scenarios and reports any pose value
// that reverses direction more than 5 times a second with a visible step (normal blinks peak
// around 4; the shaking this was written to catch measured about 18).
// Run: ./Tests/run-jitter.sh
import Foundation

let fields: [(String, (Pose) -> CGFloat, CGFloat)] = [
    ("headX", { $0.headX }, 0.15), ("headY", { $0.headY }, 0.15), ("tilt", { $0.tilt }, 0.3),
    ("bodyX", { $0.bodyX }, 0.15), ("lookX", { $0.lookX }, 0.03), ("lookY", { $0.lookY }, 0.03),
    ("lid", { $0.lid }, 0.04), ("pupil", { $0.pupil }, 0.04), ("earL", { $0.earL }, 0.6), ("earR", { $0.earR }, 0.6),
    ("paw0", { $0.paws[0] }, 0.15), ("paw1", { $0.paws[1] }, 0.15), ("mouth", { $0.mouth }, 0.03),
    ("tailAmp", { $0.tailAmp }, 0.2), ("sleepy", { $0.sleepy }, 0.02), ("purr", { $0.purr }, 0.02),
]

var flagged = 0

func run(_ name: String, seconds: Double, mode: (Double) -> Mode,
         pet: (Double) -> Bool = { _ in false }, tail: (Double) -> Bool = { _ in false },
         mouse: (Double) -> CGPoint? = { _ in nil }) {
    let brain = CatBrain()
    var petTime = -1e9, tailTime = -1e9
    var prev: [CGFloat] = [], prevVel: [CGFloat] = Array(repeating: 0, count: fields.count)
    var reversals: [[Double]] = Array(repeating: [], count: fields.count)
    let t0 = 1000.0
    var t = t0
    while t < t0 + seconds {
        let s = t - t0
        if pet(s) { petTime = t }
        if tail(s) { tailTime = t }
        let p = brain.step(t: t, mode: mode(s), petTime: petTime, tailTime: tailTime,
                           pointer: CGPoint(x: 70 + 20 * sin(s * 2), y: 30), mouse: mouse(s))
        let vals = fields.map { $0.1(p) }
        if !prev.isEmpty {
            for i in fields.indices {
                let v = vals[i] - prev[i]
                if abs(v) > fields[i].2 / 6, v * prevVel[i] < 0 { reversals[i].append(s) }
                if abs(v) > 1e-6 { prevVel[i] = v }
            }
        }
        prev = vals
        t += 1.0 / 60
    }
    var report: [String] = []
    for i in fields.indices {
        // Worst 1-second window.
        let r = reversals[i]
        var worst = 0, j = 0
        for k in r.indices { while r[k] - r[j] > 1 { j += 1 }; worst = max(worst, k - j + 1) }
        if worst > 5 { report.append("\(fields[i].0)=\(worst)/s") }
    }
    if !report.isEmpty { flagged += 1 }
    print("\(name.padding(toLength: 28, withPad: " ", startingAt: 0)) \(report.isEmpty ? "ok" : report.joined(separator: "  "))")
}

let minutes = 6.0 * 60
run("working, nobody around", seconds: minutes, mode: { _ in .working })
run("attention", seconds: 120, mode: { _ in .attention })
run("done", seconds: 30, mode: { _ in .done })
run("cursor resting + tremor", seconds: 240, mode: { _ in .working },
    mouse: { s in CGPoint(x: 160 + 0.6 * sin(s * 37), y: 20 + 0.6 * cos(s * 29)) })
run("cursor wandering", seconds: 240, mode: { _ in .working },
    mouse: { s in CGPoint(x: 70 + 300 * sin(s * 0.3), y: 40 + 150 * sin(s * 0.23)) })
run("cursor resting on head", seconds: 120, mode: { _ in .working },
    pet: { s in Int(s * 60) % 7 == 0 }, mouse: { s in CGPoint(x: 70 + 0.5 * sin(s * 40), y: 30) })
run("petting strokes", seconds: 120, mode: { _ in .working }, pet: { s in sin(s * 0.5) > 0 })
run("tail touches", seconds: 120, mode: { _ in .working }, tail: { s in s.truncatingRemainder(dividingBy: 6) < 0.4 })
run("mode flapping (multi-session)", seconds: 240, mode: { s in Int(s / 0.8) % 2 == 0 ? .working : .attention })

// Exit status for CI and release.sh: non-zero when anything shook.
exit(flagged == 0 ? 0 : 1)
