// The cat, drawn in a 140×130 box from a Pose and a skin's Look.

import SwiftUI

private func lerp(_ a: CGPoint, _ b: CGPoint, _ k: CGFloat) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
}

/// The tail as one Bézier from (98, 108): upright and swishing, hooked like a question mark,
/// or whipped round the paws. Shared by drawing and by the "is the cursor on the tail" test.
func tailCurve(_ pose: Pose) -> (c1: CGPoint, c2: CGPoint, tip: CGPoint, width: CGFloat) {
    let sw = sin(pose.tailPhase) * pose.tailAmp
    let lift = 0.25 * sw * sw / max(pose.tailAmp, 1)       // smooth, no cusp at the centre of the swing
    let up = (c1: CGPoint(x: 134, y: 114), c2: CGPoint(x: 138 + sw, y: 86), tip: CGPoint(x: 124 + sw * 0.35, y: 68 + lift))
    let hooked = (c1: CGPoint(x: 136, y: 112), c2: CGPoint(x: 154 + sw * 0.5, y: 40), tip: CGPoint(x: 110 + sw * 0.3, y: 50))
    let tucked = (c1: CGPoint(x: 132, y: 126), c2: CGPoint(x: 92, y: 128), tip: CGPoint(x: 52 + sw * 0.4, y: 122))
    let h = pose.tailHook, k = pose.tailTuck
    return (lerp(lerp(up.c1, hooked.c1, h), tucked.c1, k),
            lerp(lerp(up.c2, hooked.c2, h), tucked.c2, k),
            lerp(lerp(up.tip, hooked.tip, h), tucked.tip, k),
            11 + 6 * pose.tailPuff)
}

/// Is a point (cat coordinates) on the tail as it's drawn right now?
func touchesTail(_ p: CGPoint, _ pose: Pose) -> Bool {
    let (c1, c2, tip, width) = tailCurve(pose)
    let p0 = CGPoint(x: 98 + pose.bodyX, y: 108)
    let x = p.x - pose.bodyX
    for i in 4...24 { // skip the base, which sits behind the body
        let t = CGFloat(i) / 24, u = 1 - t
        let bx = u*u*u * 98 + 3*u*u*t * c1.x + 3*u*t*t * c2.x + t*t*t * tip.x
        let by = u*u*u * p0.y + 3*u*u*t * c1.y + 3*u*t*t * c2.y + t*t*t * tip.y
        if hypot(x - bx, p.y - by) < width / 2 + 3 { return true }
    }
    return false
}

/// Dark coats get a soft light glow around the silhouette so they stand out on the dark card
/// without washing out their outline.
func drawCat(_ base: inout GraphicsContext, _ pose: Pose, _ look: Look) {
    guard look.dark else { return drawCatShapes(&base, pose, look) }
    // The cat is flattened into an inner layer first, so the glow follows its outer silhouette
    // instead of every line inside it.
    base.drawLayer { outer in
        outer.addFilter(.shadow(color: .white.opacity(0.38), radius: 2.5))
        outer.drawLayer { inner in drawCatShapes(&inner, pose, look) }
    }
}

private func drawCatShapes(_ base: inout GraphicsContext, _ pose: Pose, _ look: Look) {
    var ctx = base
    ctx.translateBy(x: pose.bodyX, y: 0)
    let ink = GraphicsContext.Shading.color(look.ink)
    let stripe = GraphicsContext.Shading.color(look.stripe)
    let outline = StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
    /// Patches: ellipses (center x, y, radius x, y) in the context's own coordinates, clipped by it.
    func patch(_ ctx: inout GraphicsContext, _ spots: [String: (CGFloat, CGFloat, CGFloat, CGFloat)]) {
        for (spot, e) in spots {
            guard let color = look.patches[spot] else { continue }
            ctx.fill(Path(ellipseIn: CGRect(x: e.0 - e.2, y: e.1 - e.3, width: e.2 * 2, height: e.3 * 2)), with: .color(color))
        }
    }
    func stroke(_ ctx: inout GraphicsContext, _ pts: [CGPoint], ctrl: CGPoint? = nil, width: CGFloat = 2.3) {
        guard look.stripes else { return }
        var p = Path()
        p.move(to: pts[0])
        if let c = ctrl { p.addQuadCurve(to: pts[1], control: c) } else { pts.dropFirst().forEach { p.addLine(to: $0) } }
        ctx.stroke(p, with: stripe, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    let (c1, c2, tip, tailWidth) = tailCurve(pose)
    let k = pose.tailTuck
    func drawTail(_ ctx: inout GraphicsContext) {
        var tail = Path()
        tail.move(to: CGPoint(x: 98, y: 108))
        tail.addCurve(to: tip, control1: c1, control2: c2)
        ctx.stroke(tail, with: ink, style: StrokeStyle(lineWidth: tailWidth + 4.6, lineCap: .round))
        ctx.stroke(tail, with: .color(look.patches["tail"] ?? look.fur), style: StrokeStyle(lineWidth: tailWidth, lineCap: .round))
        if look.stripes {
            ctx.stroke(tail, with: stripe, style: StrokeStyle(lineWidth: tailWidth, lineCap: .butt, dash: [4, 6], dashPhase: -14))
        }
        let r = tailWidth / 2
        ctx.fill(Path(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)),
                 with: look.patches["tail-tip"].map { .color($0) } ?? (look.stripes ? stripe : .color(look.patches["tail"] ?? look.fur)))
    }
    if k < 0.5 { drawTail(&ctx) }

    // Body.
    let top = 62 - pose.breathe
    var body = Path()
    body.move(to: CGPoint(x: 30, y: 116))
    body.addCurve(to: CGPoint(x: 70, y: top), control1: CGPoint(x: 25, y: 82), control2: CGPoint(x: 44, y: top))
    body.addCurve(to: CGPoint(x: 110, y: 116), control1: CGPoint(x: 96, y: top), control2: CGPoint(x: 115, y: 82))
    body.closeSubpath()
    ctx.fill(body, with: .color(look.fur))
    var flank = ctx
    flank.clip(to: body)
    patch(&flank, ["back-left": (36, 80, 20, 15), "back-right": (104, 80, 20, 15),
                   "flank-left": (30, 98, 11, 8), "flank-right": (104, 92, 12, 16)])
    for y in [80.0, 91.0, 102.0] { // mackerel stripes down each side
        for m in [-1.0, 1.0] {
            stroke(&flank, [CGPoint(x: 70 + m * 44, y: y - 2), CGPoint(x: 70 + m * 27, y: y + 4)],
                   ctrl: CGPoint(x: 70 + m * 34, y: y - 3), width: 3.2)
        }
    }
    flank.fill(Path(ellipseIn: CGRect(x: 55, y: 74, width: 30, height: 40)), with: .color(look.cream))
    ctx.stroke(body, with: ink, style: outline)

    // Paws. The right paw can be raised to the mouth for grooming.
    func drawPaw(_ ctx: inout GraphicsContext, center: CGPoint) {
        let rect = CGRect(x: center.x - 9.5, y: center.y - 5.5, width: 19, height: 11)
        ctx.fill(Path(ellipseIn: rect), with: .color(look.paw))
        stroke(&ctx, [CGPoint(x: center.x - 6, y: rect.minY + 3.5), CGPoint(x: center.x + 6, y: rect.minY + 3.5)],
               ctrl: CGPoint(x: center.x, y: rect.minY + 1.5), width: 1.8)
        ctx.stroke(Path(ellipseIn: rect), with: ink, style: StrokeStyle(lineWidth: 2.1))
        for dx in [-3.0, 3.0] {
            var toe = Path()
            toe.move(to: CGPoint(x: center.x + dx, y: rect.maxY - 1.5))
            toe.addLine(to: CGPoint(x: center.x + dx, y: rect.maxY - 4.5))
            ctx.stroke(toe, with: ink, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
    }
    let rightPaw = lerp(CGPoint(x: 83 + pose.pawsX[1], y: 113.5 - pose.paws[1]), CGPoint(x: 77, y: 74), pose.groom)
    func drawGroomingLeg(_ ctx: inout GraphicsContext) {
        var leg = Path()
        leg.move(to: CGPoint(x: 86, y: 104))
        leg.addQuadCurve(to: rightPaw, control: CGPoint(x: 92, y: 88))
        ctx.stroke(leg, with: ink, style: StrokeStyle(lineWidth: 13.6, lineCap: .round))
        ctx.stroke(leg, with: .color(look.fur), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        drawPaw(&ctx, center: rightPaw)
    }
    drawPaw(&ctx, center: CGPoint(x: 57 + pose.pawsX[0], y: 113.5 - pose.paws[0]))
    if pose.groom < 0.05 { drawPaw(&ctx, center: rightPaw) } else if pose.groom < 0.4 { drawGroomingLeg(&ctx) }
    if k >= 0.5 { drawTail(&ctx) }

    // Head, centred at (70, 50).
    var head = ctx
    head.translateBy(x: 70 + pose.headX, y: 50 + pose.headY - pose.breathe * 0.5)
    head.rotate(by: .degrees(Double(pose.tilt)))

    for m in [-1.0, 1.0] { // m = -1 left ear, +1 right ear (drawn for the right, mirrored)
        var ear = head
        ear.translateBy(x: m * 20, y: -21)
        ear.rotate(by: .degrees(Double(m < 0 ? -pose.earL : pose.earR)))
        var outer = Path()
        outer.move(to: CGPoint(x: m * 16, y: 12))
        outer.addLine(to: CGPoint(x: m * 10, y: -18))
        outer.addQuadCurve(to: CGPoint(x: m * 4.5, y: -19), control: CGPoint(x: m * 8, y: -24))
        outer.addLine(to: CGPoint(x: m * -14, y: 0))
        outer.closeSubpath()
        ear.fill(outer, with: .color(look.patches[m < 0 ? "ear-left" : "ear-right"] ?? look.fur))
        ear.stroke(outer, with: ink, style: outline)
        var inner = Path()
        inner.move(to: CGPoint(x: m * 11, y: 6))
        inner.addLine(to: CGPoint(x: m * 8.5, y: -12))
        inner.addLine(to: CGPoint(x: m * -6, y: 0))
        inner.closeSubpath()
        ear.fill(inner, with: .color(look.earInner))
        for i in 0..<3 { // ear tufts
            var tuft = Path()
            tuft.move(to: CGPoint(x: m * (3 + Double(i) * 2.5), y: 4))
            tuft.addLine(to: CGPoint(x: m * (5 + Double(i) * 2), y: -4 - Double(i) * 1.5))
            ear.stroke(tuft, with: .color(look.cream.opacity(0.85)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }

    let face = Path(ellipseIn: CGRect(x: -37, y: -28, width: 74, height: 58))
    head.fill(face, with: .color(look.fur))
    var skin = head
    skin.clip(to: face)
    patch(&skin, ["forehead-left": (-16, -15, 19, 14), "forehead-right": (16, -15, 19, 14),
                  "eye-left": (-20, -7, 16, 17), "eye-right": (20, -7, 16, 17), "crown": (0, -25, 22, 10)])
    // Forehead "M", crown and cheek stripes.
    stroke(&skin, [CGPoint(x: -10, y: -11), CGPoint(x: -7, y: -21), CGPoint(x: 0, y: -13), CGPoint(x: 7, y: -21), CGPoint(x: 10, y: -11)])
    for (x0, x1) in [(-4.5, -3.5), (0.0, 0.0), (4.5, 3.5)] {
        stroke(&skin, [CGPoint(x: x0, y: -30), CGPoint(x: x1, y: -21)], width: 2.6)
    }
    for m in [-1.0, 1.0] {
        stroke(&skin, [CGPoint(x: m * 22, y: 3), CGPoint(x: m * 38, y: -2)], ctrl: CGPoint(x: m * 30, y: 3), width: 2.2)
        stroke(&skin, [CGPoint(x: m * 24, y: 9), CGPoint(x: m * 38, y: 7)], ctrl: CGPoint(x: m * 31, y: 10), width: 2.2)
    }
    // Light muzzle, chin and "spectacles" around the eyes.
    for m in [-1.0, 1.0] {
        skin.fill(Path(ellipseIn: CGRect(x: m * 5.5 - 7.5, y: 7.5, width: 15, height: 11)), with: .color(look.cream))
        // The light ring around the eyes is a tabby marking; on other coats it reads as grey blotches.
        if look.stripes, look.patches[m < 0 ? "eye-left" : "eye-right"] == nil {
            skin.fill(Path(ellipseIn: CGRect(x: m * 14 - 8.5, y: -6.5, width: 17, height: 15)), with: .color(look.cream.opacity(0.55)))
        }
    }
    skin.fill(Path(ellipseIn: CGRect(x: -5.5, y: 15, width: 11, height: 8)), with: .color(look.cream))
    head.stroke(face, with: ink, style: outline)

    // Cheeks.
    let blush = 0.12 + 0.4 * pose.purr
    for m in [-1.0, 1.0] {
        head.fill(Path(ellipseIn: CGRect(x: m * 24 - 6, y: 10, width: 12, height: 7)), with: .color(look.blush.opacity(blush)))
    }

    // Eyes: iris + slit pupil, and an eyelid that closes smoothly (slanted when annoyed).
    for m in [-1.0, 1.0] {
        let cx = m * 14
        let ry: CGFloat = 5.6 + max(0, pose.pupil - 1) * 0.9
        let eyeRect = CGRect(x: cx - 6.4, y: -ry, width: 12.8, height: ry * 2)
        if pose.lid > 0.93 {
            var arc = Path()
            if pose.happy { // ^ ^
                arc.move(to: CGPoint(x: cx - 5.5, y: 2.5))
                arc.addQuadCurve(to: CGPoint(x: cx + 5.5, y: 2.5), control: CGPoint(x: cx, y: -4.5))
            } else {        // ‿ content
                arc.move(to: CGPoint(x: cx - 5.5, y: 0))
                arc.addQuadCurve(to: CGPoint(x: cx + 5.5, y: 0), control: CGPoint(x: cx, y: 4.5))
            }
            head.stroke(arc, with: ink, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
            continue
        }
        var eye = head
        eye.clip(to: Path(ellipseIn: eyeRect))
        let ix = cx + pose.lookX * 1.6, iy = pose.lookY * 1.2
        eye.fill(Path(ellipseIn: eyeRect.insetBy(dx: -2, dy: -2)), with: .color(look.irisRim))
        eye.fill(Path(ellipseIn: CGRect(x: ix - 5.6, y: iy - 5.2, width: 11.2, height: 10.4)), with: .color(look.iris))
        let pw = 1.5 * pose.pupil
        let px = cx + pose.lookX * 2.6, py = pose.lookY * 1.8
        let ph = 4.6 + max(0, pose.pupil - 1) * 0.6
        eye.fill(Path(ellipseIn: CGRect(x: px - pw, y: py - ph, width: pw * 2, height: ph * 2)), with: .color(look.pupil))
        eye.fill(Path(ellipseIn: CGRect(x: px - 3.4, y: py - 3.6, width: 2.6, height: 2.6)), with: .color(.white))
        if pose.lid > 0.02 {
            let lidY = -ry + ry * 2 * pose.lid
            let slant = 3.2 * pose.annoyed          // inner corner lower = glare
            let inner = CGPoint(x: cx - m * 8, y: lidY + slant), outer = CGPoint(x: cx + m * 8, y: lidY - slant * 0.6)
            var lid = Path()
            lid.move(to: CGPoint(x: cx - 8, y: -ry - 3))
            lid.addLine(to: CGPoint(x: cx + 8, y: -ry - 3))
            lid.addLine(to: m < 0 ? inner : outer)
            lid.addLine(to: m < 0 ? outer : inner)
            lid.closeSubpath()
            eye.fill(lid, with: .color(look.fur))
            var edge = Path()
            edge.move(to: inner)
            edge.addLine(to: outer)
            eye.stroke(edge, with: ink, style: StrokeStyle(lineWidth: 3))
        }
        head.stroke(Path(ellipseIn: eyeRect), with: ink, style: StrokeStyle(lineWidth: 1.8))
    }

    // Nose, mouth (yawn / hiss / chatter), tongue, whiskers.
    var nose = Path()
    nose.move(to: CGPoint(x: -4, y: 7))
    nose.addLine(to: CGPoint(x: 4, y: 7))
    nose.addQuadCurve(to: CGPoint(x: 0.8, y: 11.4), control: CGPoint(x: 4.5, y: 8.5))
    nose.addQuadCurve(to: CGPoint(x: -0.8, y: 11.4), control: CGPoint(x: 0, y: 12))
    nose.addQuadCurve(to: CGPoint(x: -4, y: 7), control: CGPoint(x: -4.5, y: 8.5))
    nose.closeSubpath()
    head.fill(nose, with: .color(look.nose))
    head.stroke(nose, with: ink, style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
    if pose.mouth > 0.08 {
        let w = 3 + 2.2 * pose.mouth, h = 1 + 5.5 * pose.mouth
        let mouthRect = CGRect(x: -w, y: 13, width: w * 2, height: h)
        head.fill(Path(ellipseIn: mouthRect), with: .color(Color(hex: 0x5C2A28)))
        head.fill(Path(ellipseIn: CGRect(x: -w * 0.6, y: 13 + h * 0.55, width: w * 1.2, height: h * 0.45)), with: .color(look.blush))
        if pose.annoyed > 0.3 { // little fangs
            for m in [-1.0, 1.0] {
                var fang = Path()
                fang.move(to: CGPoint(x: m * (w - 2.2), y: 13.4))
                fang.addLine(to: CGPoint(x: m * (w - 1.2), y: 13.4 + 2.6))
                fang.addLine(to: CGPoint(x: m * (w - 0.2), y: 13.4))
                head.fill(fang, with: .color(.white))
            }
        }
        head.stroke(Path(ellipseIn: mouthRect), with: ink, style: StrokeStyle(lineWidth: 1.5))
    } else {
        var mouth = Path()
        mouth.move(to: CGPoint(x: 0, y: 11.5))
        mouth.addLine(to: CGPoint(x: 0, y: 13.5))
        mouth.move(to: CGPoint(x: -5.5, y: 14))
        mouth.addQuadCurve(to: CGPoint(x: 0, y: 13.5), control: CGPoint(x: -2.8, y: 17.5))
        mouth.addQuadCurve(to: CGPoint(x: 5.5, y: 14), control: CGPoint(x: 2.8, y: 17.5))
        head.stroke(mouth, with: ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        if pose.tongue > 0.05 {
            let th = 1.5 + 2.5 * pose.tongue
            head.fill(Path(ellipseIn: CGRect(x: -2.4, y: 15, width: 4.8, height: th)), with: .color(look.blush))
            head.stroke(Path(ellipseIn: CGRect(x: -2.4, y: 15, width: 4.8, height: th)), with: ink, style: StrokeStyle(lineWidth: 0.9))
        }
    }
    let droop = pose.mouth * 3 + pose.purr * 1.5 - pose.annoyed * 3
    for m in [-1.0, 1.0] {
        for (y0, y1) in [(10.0, 5.0), (13.5, 14.0), (16.5, 21.0)] {
            var w = Path()
            w.move(to: CGPoint(x: m * 13, y: y0))
            w.addLine(to: CGPoint(x: m * 46, y: y1 + droop))
            head.stroke(w, with: .color(look.whisker), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }

    if pose.groom >= 0.4 { drawGroomingLeg(&ctx) } // paw in front of the chin while licking

    // Dozing: little z's drifting up.
    if pose.sleepy > 0.55 {
        for i in 0..<2 {
            let ph = CGFloat((pose.t * 0.45 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1))
            let o = Double(sin(ph * .pi) * (pose.sleepy - 0.55) / 0.45)
            base.draw(Text("z").font(.system(size: 9 + ph * 6, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white.opacity(o * 0.85)),
                      at: CGPoint(x: 104 + ph * 14, y: 30 - ph * 22))
        }
    }
}
