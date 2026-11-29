// Renders the README demo video, frame by frame, with the app's own views (OverlayView,
// DetailsView, drawCat) in a mock desktop: a Claude Code terminal, a Codex window, a scripted
// cursor, captions, and title/end cards. Run ./Tools/make-demo.sh.

import AppKit
import SwiftUI

let fps = 30.0
let duration = 35.0
let W: CGFloat = 960, H: CGFloat = 540
let S: CGFloat = 1.3                                   // the card, scaled up for video
let origin = CGPoint(x: W - panelSize.width * S - 6, y: H - panelSize.height * S - 2)
let base = Date(timeIntervalSinceReferenceDate: 800_000_000)
func clock(_ t: Double) -> Date { base.addingTimeInterval(t) }
func smooth(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
func mix(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
}
/// A point on the card (panel coordinates) in the scene.
func scene(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x * S, y: origin.y + p.y * S) }
func panel(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - origin.x) / S, y: (p.y - origin.y) / S) }

// MARK: - Script

let prompt = "add rate limiting to the upload endpoint"
let head = scene(CGPoint(x: 88, y: 66))
let badge = scene(CGPoint(x: 233, y: 80))
let tail = scene(CGPoint(x: 152, y: 124))
let termOrigin = CGPoint(x: 30, y: 44), termSize = CGSize(width: 560, height: 410)
let lineH: CGFloat = 19
let yesButton = CGPoint(x: termOrigin.x + 16 + 52, y: termOrigin.y + 30 + 14 + lineH * 11.6)   // the "❯ 1. Yes" row

/// Cursor keyframes: time → position (nil = hidden).
let cursorKeys: [(Double, CGPoint?)] = [
    (8.8, CGPoint(x: 760, y: 560)), (9.6, CGPoint(x: head.x, y: head.y - 6)),
    (12.2, CGPoint(x: head.x, y: head.y - 6)), (12.9, badge), (14.7, badge),
    (15.7, yesButton), (16.6, yesButton), (17.5, tail), (19.6, tail),
    (20.3, CGPoint(x: 720, y: 300)), (21.3, CGPoint(x: 980, y: 420)),
]
let clicks: [Double] = [16.25]

func cursor(_ t: Double) -> CGPoint? {
    guard t >= cursorKeys.first!.0, t <= cursorKeys.last!.0 else { return nil }
    var p = cursorKeys.last!.1!
    for (a, b) in zip(cursorKeys, cursorKeys.dropFirst()) where t >= a.0 && t <= b.0 {
        p = mix(a.1!, b.1!, smooth((t - a.0) / (b.0 - a.0)))
    }
    if t > 9.8 && t < 12.2 { p.x += 24 * sin((t - 9.8) * 5.5); p.y += 4 * sin((t - 9.8) * 11) }  // stroking
    return p
}

struct Caption { let from, to: Double; let text: String }
let captions = [
    Caption(from: 2.7, to: 7.9, text: "Claude works → the card shows what it's doing"),
    Caption(from: 8.6, to: 9.7, text: "A Codex session starts → +1"),
    Caption(from: 9.8, to: 12.4, text: "Pet the cat"),
    Caption(from: 12.8, to: 14.8, text: "Hover +1 to see every session"),
    Caption(from: 15.0, to: 16.6, text: "Claude needs your OK"),
    Caption(from: 17.5, to: 19.9, text: "Don't touch the tail"),
    Caption(from: 20.6, to: 22.9, text: "Done → a yawn, then it slides away"),
]

@MainActor func apply(_ t: Double, _ m: CatModel, _ heartClock: inout Double) {
    let shown = t >= 2.4 && t < 23.4
    if shown && !m.visible { m.brain.reset(); m.since = clock(2.4) }
    m.visible = shown
    var api = SessionRecord()
    api.id = "api"; api.agent = "claude"; api.label = "api"; api.started = clock(2.4)
    api.prompt = prompt; api.promptAt = clock(2.4)
    if t >= 5 { api.activity = "Reading upload.ts"; api.activityAt = clock(5) }
    if t >= 7 { api.activity = "Editing rateLimit.ts"; api.activityAt = clock(7) }
    if t >= 15 && t < 16.25 { api.mode = .attention; api.message = "Claude needs your permission to use Bash" }
    if t >= 16.25 { api.activity = "Run upload tests"; api.activityAt = clock(16.25) }
    if t >= 20.6 { api.mode = .done }
    var web = SessionRecord()
    web.id = "web"; web.agent = "codex"; web.label = "website"; web.started = clock(8.5)
    web.activity = "Searching for “hero”"; web.activityAt = clock(8.5)
    let codexBusy = t >= 8.5 && t < 20.6
    m.mode = api.mode
    m.session = api
    m.others = codexBusy ? 1 : 0
    m.sessions = codexBusy ? [api, web] : [api]

    // Petting, tail, and where the cat looks.
    let c = cursor(t)
    if let c, t > 9.8 && t < 12.2 {
        m.petTime = clock(t).timeIntervalSinceReferenceDate
        let p = panel(c)
        m.pointer = CGPoint(x: p.x - catOrigin.x, y: p.y - catOrigin.y)
        if t - heartClock > 0.42 { heartClock = t; m.hearts.append(Heart(born: clock(t), x: p.x)) }
    }
    m.hearts.removeAll { clock(t).timeIntervalSince($0.born) > 1.8 }
    if t >= 18.3 && t < 18.5 { m.tailTime = clock(t).timeIntervalSinceReferenceDate }
    if let c, !(t > 9.8 && t < 12.2) {
        let p = panel(c)
        m.brain.freezeMouse = CGPoint(x: p.x - catOrigin.x, y: p.y - catOrigin.y)
    } else {
        m.brain.freezeMouse = nil
    }
    m.clock = clock(t)
}

// MARK: - Scene

struct Line { var text: String; var color: Color = Color(hex: 0xD9D6E0); var box = false }

func transcript(_ t: Double) -> [Line] {
    let dim = Color(hex: 0x7E7B88), clay = Color(hex: 0xE9875F), ok = Color(hex: 0x7CC88A), white = Color.white
    let typed = String(prompt.prefix(Int(max(0, min(1, (t - 0.8) / 1.4)) * Double(prompt.count))))
    var l: [Line] = [Line(text: "> " + typed + (t < 2.4 ? "▌" : ""), color: white)]
    guard t >= 2.4 else { return l }
    l.append(Line(text: ""))
    if t >= 5 { l.append(Line(text: "⏺ Read(src/routes/upload.ts)")) }
    if t >= 5.4 { l.append(Line(text: "  ⎿  Read 84 lines", color: dim)) }
    if t >= 7 { l.append(Line(text: "⏺ Update(src/middleware/rateLimit.ts)")) }
    if t >= 7.4 { l.append(Line(text: "  ⎿  Added 24 lines", color: dim)) }
    if t >= 15 && t < 16.25 {
        l += [Line(text: ""), Line(text: " Bash command", color: white, box: true), Line(text: "   npm test -- upload", box: true),
              Line(text: "", box: true), Line(text: " Do you want to proceed?", box: true),
              Line(text: " ❯ 1. Yes", color: clay, box: true), Line(text: "   2. No", box: true)]
        return l
    }
    if t >= 16.25 { l.append(Line(text: "⏺ Bash(npm test -- upload)")) }
    if t >= 18 { l.append(Line(text: "  ⎿  42 passing", color: ok)) }
    if t >= 20.6 {
        l += [Line(text: ""), Line(text: "⏺ Uploads are now limited to 30 per minute per user.", color: white),
              Line(text: ""), Line(text: "> ▌", color: white)]
    } else {
        let spin = "·✢✳✶✻✽"
        let i = spin.index(spin.startIndex, offsetBy: Int(t * 8) % spin.count)
        l += [Line(text: ""), Line(text: "\(spin[i]) Kneading… (esc to interrupt)", color: clay)]
    }
    return l
}

struct Window<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { Circle().fill(Color(hex: UInt32($0))).frame(width: 11, height: 11) }
                Spacer()
                Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color(hex: 0x8C8A96))
                Spacer()
                Color.clear.frame(width: 47, height: 1)
            }
            .padding(.horizontal, 12).frame(height: 30).background(Color(hex: 0x222128))
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color(hex: 0x17161B))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
        .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
    }
}

struct Arrow: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: .zero)
        for pt in [(0, 17), (4.5, 13.2), (7.6, 19.6), (10.2, 18.5), (7.2, 12.3), (12.6, 12.3)] { p.addLine(to: CGPoint(x: pt.0, y: pt.1)) }
        p.closeSubpath()
        return p
    }
}

struct DemoScene: View {
    let t: Double
    @ObservedObject var model: CatModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            RadialGradient(colors: [Color(hex: 0xE9A07A), Color(hex: 0xB86B5A), Color(hex: 0x4E4A66), Color(hex: 0x23263A)],
                           center: UnitPoint(x: 0.85, y: 1.0), startRadius: 0, endRadius: 900)
            HStack(spacing: 16) {
                Circle().fill(Color.white.opacity(0.9)).frame(width: 11, height: 11)
                Text("Terminal").fontWeight(.semibold)
                Text("Shell").opacity(0.8); Text("Edit").opacity(0.8); Text("View").opacity(0.8)
                Spacer()
                Text("Sat 5:41 PM")
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
            .padding(.horizontal, 14).frame(width: W, height: 24).background(Color.black.opacity(0.28))

            terminal.frame(width: termSize.width, height: termSize.height).offset(x: termOrigin.x, y: termOrigin.y)
            codexWindow
            card
            details
            caption
            pointer
            titleCard
            skinsSection
            endCard
        }
        .frame(width: W, height: H)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    var terminal: some View {
        Window(title: "~/projects/api — claude") {
            let lines = transcript(t)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(l.text.isEmpty ? " " : l.text)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(l.color)
                        .frame(height: lineH, alignment: .leading)
                        .padding(.horizontal, l.box ? 8 : 0)
                        .frame(maxWidth: l.box ? 300 : .infinity, alignment: .leading)
                        .background(l.box ? Color(hex: 0xE9875F).opacity(0.0) : .clear)
                }
            }
            .overlay(alignment: .topLeading) {
                if let first = lines.firstIndex(where: \.box) {
                    let n = lines.filter(\.box).count
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0xE9875F), lineWidth: 1)
                        .frame(width: 300, height: CGFloat(n) * lineH + 8)
                        .offset(y: CGFloat(first) * lineH - 4)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
    }

    @ViewBuilder var codexWindow: some View {
        let a = smooth((t - 8.5) / 0.4) * (1 - smooth((t - 20.6) / 0.4))
        Window(title: "website — codex") {
            VStack(alignment: .leading, spacing: 4) {
                Text("› tighten the hero copy").foregroundStyle(.white)
                Text(" ")
                Text("• Searching for “hero”").foregroundStyle(Color(hex: 0x6FA8F2))
            }
            .font(.system(size: 12, design: .monospaced))
            .padding(14)
        }
        .frame(width: 300, height: 140)
        .opacity(a)
        .offset(x: 630, y: 54 + (1 - a) * 10)
    }

    @ViewBuilder var card: some View {
        let inT = smooth((t - 2.4) / 0.4), out = smooth((t - 23.0) / 0.35)
        OverlayView(model: model)
            .frame(width: panelSize.width, height: panelSize.height)
            .scaleEffect(S, anchor: .topLeading)
            .opacity(inT * (1 - out))
            .offset(x: origin.x, y: origin.y + (1 - inT) * 18)
    }

    @ViewBuilder var details: some View {
        let a = smooth((t - 13.2) / 0.15) * (1 - smooth((t - 14.8) / 0.15))
        if a > 0 {
            DetailsView(model: model, now: clock(t))
                .scaleEffect(S, anchor: .bottomTrailing)
                .opacity(a)
                .frame(width: origin.x + (344 + 10) * S, height: origin.y + 22 * S, alignment: .bottomTrailing)
        }
    }

    @ViewBuilder var caption: some View {
        if let c = captions.first(where: { t >= $0.from && t <= $0.to }) {
            let a = smooth((t - c.from) / 0.25) * smooth((c.to - t) / 0.25)
            Text(c.text)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .opacity(a)
                .frame(width: W, height: 40)
                .offset(y: H - 52)
                .frame(width: W, alignment: .leading)
                .offset(x: termOrigin.x + termSize.width / 2 - W / 2)
        }
    }

    @ViewBuilder var pointer: some View {
        if let c = cursor(t) {
            ZStack(alignment: .topLeading) {
                ForEach(clicks.filter { t >= $0 && t < $0 + 0.45 }, id: \.self) { k in
                    let p = (t - k) / 0.45
                    Circle().strokeBorder(Color.white.opacity(0.8 * (1 - p)), lineWidth: 2)
                        .frame(width: 10 + p * 36, height: 10 + p * 36)
                        .offset(x: -(5 + p * 18), y: -(5 + p * 18))
                }
                Arrow().fill(Color.black).overlay(Arrow().stroke(Color.white, lineWidth: 1.4))
                    .frame(width: 13, height: 20)
                    .scaleEffect(1.25, anchor: .topLeading)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            }
            .offset(x: c.x, y: c.y)
        }
    }

    @ViewBuilder var titleCard: some View {
        let a = 1 - smooth((t - 1.6) / 0.6)
        if a > 0 {
            ZStack {
                Color.black.opacity(0.55 * a)
                VStack(spacing: 10) {
                    Text("claudecat").font(.system(size: 56, weight: .heavy, design: .rounded))
                    Text("A cat that keeps you company while Claude Code or Codex works")
                        .font(.system(size: 20, weight: .medium, design: .rounded)).opacity(0.85)
                }
                .foregroundStyle(.white).opacity(a)
            }
            .frame(width: W, height: H)
        }
    }

    /// 23.4–27.2: the built-in coats; 27.2–31: real photos and the cats their skins became.
    @ViewBuilder var skinsSection: some View {
        let a = smooth((t - 23.4) / 0.4) * (1 - smooth((t - 31.0) / 0.5))
        if a > 0 {
            let photos = t >= 27.2
            let b = photos ? smooth((t - 27.2) / 0.35) : 1 - smooth((t - 26.85) / 0.35)
            ZStack {
                Color(hex: 0x15120F)
                VStack(spacing: 22) {
                    Text(photos ? "…or make it look like your cat, from a photo" : "Pick a coat")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                    if photos { photoRow } else { builtinGrid }
                    Text(photos ? "/claudecat:skin + a photo → Claude writes the skin" : "claudecat skin calico")
                        .font(.system(size: 15, design: .monospaced)).opacity(0.7)
                }
                .foregroundStyle(.white)
                .opacity(b)
            }
            .frame(width: W, height: H)
            .opacity(a)
        }
    }

    var builtinGrid: some View {
        VStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 18) {
                    ForEach(0..<4, id: \.self) { col in
                        let i = row * 4 + col
                        VStack(spacing: 0) {
                            cat(i, look: builtins[i].1.look, mode: i % 3 == 1 ? .done : .working)
                            Text(builtins[i].0).font(.system(size: 14, weight: .semibold, design: .rounded)).opacity(0.8)
                        }
                    }
                }
            }
        }
    }

    var photoRow: some View {
        HStack(alignment: .top, spacing: 26) {
            ForEach(Array(examples.enumerated()), id: \.offset) { i, ex in
                VStack(spacing: 6) {
                    Image(nsImage: ex.photo).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 150, height: 150).clipShape(RoundedRectangle(cornerRadius: 12))
                    Image(systemName: "arrow.down").font(.system(size: 16, weight: .bold)).opacity(0.5)
                    cat(8 + i, look: ex.skin.look, mode: .working)
                    Text(ex.name).font(.system(size: 14, weight: .semibold, design: .rounded)).opacity(0.8)
                }
            }
        }
    }

    func cat(_ i: Int, look: Look, mode: Mode) -> some View {
        let pose = galleryPoses[i]
        return Canvas { ctx, _ in drawCat(&ctx, pose, look) }.frame(width: 140, height: 130)
    }

    @ViewBuilder var endCard: some View {
        let a = smooth((t - 31.0) / 0.5)
        if a > 0 {
            ZStack {
                Color(hex: 0x15120F).opacity(0.92 * a)
                VStack(spacing: 14) {
                    Canvas { ctx, _ in
                        var pose = Pose(); pose.lid = 0; pose.tailAmp = 11; pose.tailPhase = CGFloat(t * 2); pose.t = t
                        pose.breathe = CGFloat(sin(t * 2)) * 1.2
                        drawCat(&ctx, pose, Skin.fallback.look)
                    }
                    .frame(width: 140, height: 130).scaleEffect(1.2)
                    Text("claudecat").font(.system(size: 46, weight: .heavy, design: .rounded))
                    Text("Shows every session · acts like a cat · skins for your own cat · Claude Code and Codex")
                        .font(.system(size: 15, weight: .medium, design: .rounded)).opacity(0.8)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("/plugin marketplace add ralcant/claudecat")
                        Text("/plugin install claudecat@claudecat")
                    }
                    .font(.system(size: 15, design: .monospaced))
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                    Text("github.com/ralcant/claudecat").font(.system(size: 15, weight: .semibold, design: .rounded)).opacity(0.7)
                }
                .foregroundStyle(.white).opacity(a)
            }
            .frame(width: W, height: H)
        }
    }
}

// MARK: - Skins section data

let builtins: [(String, Skin)] = ["tabby", "ginger", "tuxedo", "void", "grey", "calico", "tortie", "cow"].map {
    ($0, Skin(file: builtinSkins[$0]!))
}
struct Example { let name: String; let photo: NSImage; let skin: Skin }
let examples: [Example] = ["mango", "oreo", "smokey", "patches"].map { stem in
    let data = try! Data(contentsOf: URL(fileURLWithPath: "design/examples/\(stem).json"))
    let file = try! JSONDecoder().decode(SkinFile.self, from: data)
    return Example(name: file.name ?? stem.capitalized, photo: NSImage(contentsOfFile: "design/examples/\(stem).jpg")!, skin: Skin(file: file))
}
// One brain per cat in the skins section, stepped every frame so they all move on their own.
let galleryBrains: [CatBrain] = (0..<12).map { _ in CatBrain() }
var galleryPoses: [Pose] = Array(repeating: Pose(), count: 12)
@MainActor func stepGallery(_ t: Double) {
    for i in galleryBrains.indices {
        galleryPoses[i] = galleryBrains[i].step(t: clock(t).timeIntervalSinceReferenceDate + Double(i) * 0.37,
                                                mode: i < 8 && i % 3 == 1 ? .done : .working,
                                                petTime: -1e9, tailTime: -1e9, pointer: nil, mouse: nil)
    }
}

// MARK: - Render

MainActor.assumeIsolated {
    let out = CommandLine.arguments.dropFirst().first ?? ".build/demo-frames"
    try? FileManager.default.removeItem(atPath: out)
    try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    let model = CatModel()
    model.skin = Skin.fallback
    var heartClock = -1.0
    let frames = Int(duration * fps)
    for f in 0..<frames {
        let t = Double(f) / fps
        apply(t, model, &heartClock)
        if t >= 23 { stepGallery(t) }
        let r = ImageRenderer(content: DemoScene(t: t, model: model))
        r.scale = 2
        guard let img = r.cgImage else { continue }
        let png = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: out).appendingPathComponent(String(format: "f%04d.png", f)))
        if f % 90 == 0 { print("frame \(f)/\(frames)") }
    }
    print("Rendered \(frames) frames to \(out)")
}
