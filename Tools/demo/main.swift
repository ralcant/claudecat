// Renders the README demo video, frame by frame, with the app's own views (OverlayView,
// DetailsView, drawCat) in a mock desktop: a Claude Code terminal, a Codex window, a scripted
// cursor, captions, and title/end cards: the main story in a Claude Code terminal, quick looks at
// the Claude app and Codex, then the skins. Run ./Tools/make-demo.sh.

import AppKit
import SwiftUI

let fps = 30.0
let duration = 32.5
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

/// The script's beats, in seconds. Everything is timed from these.
enum Beat {
    // 1. The main story, in a Claude Code terminal.
    static let show = 2.2                      // prompt sent → the cat appears
    static let read = 3.6, edit = 4.9
    static let petFrom = 6.0, petTo = 8.0
    static let ask = 8.6, allow = 10.0         // permission prompt, then "Yes"
    static let tailFrom = 10.7, tailHit = 11.4, tailTo = 12.8
    static let done = 13.4
    // 2. A quick look at the Claude app: click the cat, the app jumps to that session.
    static let app = 15.4, appEdit = 16.0, appClick = 17.3
    // 3. A glimpse of Codex.
    static let codex = 19.6
    static let hide = 22.0
    // 4. The skins, then the end card.
    static let coats = 22.4, photos = 25.6, end = 29.0
}

let prompt = "add rate limiting to the upload endpoint"
let head = scene(CGPoint(x: 88, y: 66))
let badge = scene(CGPoint(x: 233, y: 80))
let tail = scene(CGPoint(x: 152, y: 124))
let termOrigin = CGPoint(x: 30, y: 44), termSize = CGSize(width: 560, height: 410)
let lineH: CGFloat = 19
let yesButton = CGPoint(x: termOrigin.x + 16 + 52, y: termOrigin.y + 30 + 14 + lineH * 11.6)   // the "❯ 1. Yes" row
let cardTitle = scene(CGPoint(x: 205, y: 80))

/// Cursor keyframes: time → position (nil = hidden).
let cursorKeys: [(Double, CGPoint?)] = [
    (Beat.petFrom - 0.8, CGPoint(x: 760, y: 560)), (Beat.petFrom, CGPoint(x: head.x, y: head.y - 6)),
    (Beat.petTo, CGPoint(x: head.x, y: head.y - 6)),
    (Beat.ask + 0.4, yesButton), (Beat.allow + 0.2, yesButton), (Beat.tailFrom, tail), (Beat.tailTo, tail),
    (Beat.tailTo + 0.7, CGPoint(x: 720, y: 300)), (Beat.tailTo + 1.4, CGPoint(x: 980, y: 420)),
    (Beat.tailTo + 1.41, nil), (Beat.app + 0.7, nil),                       // hidden in between
    (Beat.app + 0.71, CGPoint(x: 900, y: 560)), (Beat.appClick - 0.2, cardTitle),
    (Beat.appClick + 0.5, cardTitle), (Beat.appClick + 1.3, CGPoint(x: 980, y: 300)),
]
let clicks: [Double] = [Beat.allow, Beat.appClick]

func petting(_ t: Double) -> Bool { t > Beat.petFrom + 0.2 && t < Beat.petTo }

func cursor(_ t: Double) -> CGPoint? {
    guard t >= cursorKeys.first!.0, t <= cursorKeys.last!.0 else { return nil }
    var p = cursorKeys.last!.1!
    for (a, b) in zip(cursorKeys, cursorKeys.dropFirst()) where t >= a.0 && t <= b.0 {
        guard let from = a.1, let to = b.1 else { return nil }
        p = mix(from, to, smooth((t - a.0) / (b.0 - a.0)))
    }
    if petting(t) { p.x += 24 * sin((t - Beat.petFrom) * 5.5); p.y += 4 * sin((t - Beat.petFrom) * 11) }  // stroking
    return p
}

struct Caption { let from, to: Double; let text: String }
let captions = [
    Caption(from: Beat.show + 0.3, to: Beat.petFrom - 0.2, text: "Claude works → the cat shows what it's doing"),
    Caption(from: Beat.petFrom + 0.1, to: Beat.petTo, text: "Pet the cat"),
    Caption(from: Beat.ask, to: Beat.allow + 0.3, text: "Claude needs your OK"),
    Caption(from: Beat.tailFrom, to: Beat.tailTo + 0.3, text: "Don't touch the tail"),
    Caption(from: Beat.done, to: Beat.app - 0.2, text: "Done → a yawn and a ✓"),
    Caption(from: Beat.app + 0.2, to: Beat.appClick - 0.35, text: "Also in the Claude app"),
    Caption(from: Beat.appClick - 0.3, to: Beat.codex - 0.2, text: "Click the cat → it opens that session"),
    Caption(from: Beat.codex + 0.2, to: Beat.hide - 0.1, text: "…and in Codex"),
]

@MainActor func apply(_ t: Double, _ m: CatModel, _ heartClock: inout Double) {
    let shown = t >= Beat.show && t < Beat.hide + 0.4
    if shown && !m.visible { m.brain.reset(); m.since = clock(Beat.show) }
    m.visible = shown
    var r = SessionRecord()
    if t < Beat.app {                       // 1. Claude Code in the terminal
        r.id = "api"; r.agent = "claude"; r.label = "api"; r.started = clock(Beat.show)
        r.prompt = prompt; r.promptAt = clock(Beat.show)
        if t >= Beat.read { r.activity = "Reading upload.ts"; r.activityAt = clock(Beat.read) }
        if t >= Beat.edit { r.activity = "Editing rateLimit.ts"; r.activityAt = clock(Beat.edit) }
        if t >= Beat.ask && t < Beat.allow { r.mode = .attention; r.message = "Claude needs your permission to use Bash" }
        if t >= Beat.allow { r.activity = "Run upload tests"; r.activityAt = clock(Beat.allow) }
        if t >= Beat.done { r.mode = .done }
    } else if t < Beat.codex {              // 2. a session in the Claude app
        r.id = "docs"; r.agent = "claude"; r.label = "docs"; r.started = clock(Beat.app)
        r.prompt = "add install steps to the README"; r.promptAt = clock(Beat.app)
        if t >= Beat.appEdit { r.activity = "Editing README.md"; r.activityAt = clock(Beat.appEdit) }
    } else {                                // 3. a Codex session
        r.id = "website"; r.agent = "codex"; r.label = "website"; r.started = clock(Beat.codex)
        r.activity = "Editing hero-section.tsx"; r.activityAt = clock(Beat.codex)
    }
    if m.visible && m.session.id != r.id { m.brain.reset(); m.since = r.started }   // a new scene says hello
    m.mode = r.mode
    m.session = r
    m.others = 0
    m.sessions = [r]

    // Petting, tail, and where the cat looks.
    let c = cursor(t)
    if let c, petting(t) {
        m.petTime = clock(t).timeIntervalSinceReferenceDate
        let p = panel(c)
        m.pointer = CGPoint(x: p.x - catOrigin.x, y: p.y - catOrigin.y)
        if t - heartClock > 0.42 { heartClock = t; m.hearts.append(Heart(born: clock(t), x: p.x)) }
    }
    m.hearts.removeAll { clock(t).timeIntervalSince($0.born) > 1.8 }
    if t >= Beat.tailHit && t < Beat.tailHit + 0.2 { m.tailTime = clock(t).timeIntervalSinceReferenceDate }
    if let c, !petting(t) {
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
    let typed = String(prompt.prefix(Int(max(0, min(1, (t - 0.8) / 1.2)) * Double(prompt.count))))
    var l: [Line] = [Line(text: "> " + typed + (t < Beat.show ? "▌" : ""), color: white)]
    guard t >= Beat.show else { return l }
    l.append(Line(text: ""))
    if t >= Beat.read { l.append(Line(text: "⏺ Read(src/routes/upload.ts)")) }
    if t >= Beat.read + 0.4 { l.append(Line(text: "  ⎿  Read 84 lines", color: dim)) }
    if t >= Beat.edit { l.append(Line(text: "⏺ Update(src/middleware/rateLimit.ts)")) }
    if t >= Beat.edit + 0.4 { l.append(Line(text: "  ⎿  Added 24 lines", color: dim)) }
    if t >= Beat.ask && t < Beat.allow {
        l += [Line(text: ""), Line(text: " Bash command", color: white, box: true), Line(text: "   npm test -- upload", box: true),
              Line(text: "", box: true), Line(text: " Do you want to proceed?", box: true),
              Line(text: " ❯ 1. Yes", color: clay, box: true), Line(text: "   2. No", box: true)]
        return l
    }
    if t >= Beat.allow { l.append(Line(text: "⏺ Bash(npm test -- upload)")) }
    if t >= Beat.allow + 1.4 { l.append(Line(text: "  ⎿  42 passing", color: ok)) }
    if t >= Beat.done {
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
                Text(chatMode || (t >= Beat.app && t < Beat.codex) ? "Claude" : "Terminal").fontWeight(.semibold)
                Text("Shell").opacity(0.8); Text("Edit").opacity(0.8); Text("View").opacity(0.8)
                Spacer()
                Text("Sat 5:41 PM")
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
            .padding(.horizontal, 14).frame(width: W, height: 24).background(Color.black.opacity(0.28))

            // The terminal, then quick crossfades into the Claude app and Codex (DEMO_CHAT=1: the app throughout).
            let intoApp = chatMode ? 1 : smooth((t - Beat.app) / 0.45)
            let intoCodex = chatMode ? 0 : smooth((t - Beat.codex) / 0.45)
            ZStack {
                if intoApp < 1 { terminal.opacity(1 - intoApp) }
                if intoApp > 0 && intoCodex < 1 { chatApp.opacity(intoApp * (1 - intoCodex)).scaleEffect(0.97 + 0.03 * intoApp) }
                if intoCodex > 0 { codexTerminal.opacity(intoCodex).scaleEffect(0.97 + 0.03 * intoCodex) }
            }
            .frame(width: termSize.width, height: termSize.height).offset(x: termOrigin.x, y: termOrigin.y)
            card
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

    /// A stylized stand-in for the Claude desktop app's Code tab (no logos): sessions on the left,
    /// the conversation with tool steps, a permission card, and the message box.
    var chatApp: some View {
        let text = Color(hex: 0xECEAE4), dim = Color(hex: 0x9C988F), clay = Color(hex: 0xD97757)
        let bg = Color(hex: 0x262624), side = Color(hex: 0x1F1E1D), card = Color(hex: 0x30302E)
        func step(_ icon: String, _ label: String, _ detail: String = "") -> some View {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(dim).frame(width: 14)
                Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(text)
                if !detail.isEmpty { Text(detail).font(.system(size: 11.5)).foregroundStyle(dim) }
            }
        }
        return Window(title: "Claude") {
            HStack(spacing: 0) {
                let selected = chatMode || t >= Beat.appClick ? "docs" : "api"
                VStack(alignment: .leading, spacing: 4) {
                    Label("New session", systemImage: "square.and.pencil").font(.system(size: 12, weight: .medium)).foregroundStyle(text)
                        .padding(.bottom, 10)
                    Text("Sessions").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(dim).padding(.bottom, 2)
                    ForEach(["api", "docs", "website", "billing"], id: \.self) { name in
                        let on = name == selected
                        HStack(spacing: 6) {
                            Circle().fill(name == "docs" ? clay : Color.clear).frame(width: 6, height: 6)
                            Text(name).font(.system(size: 12, weight: on ? .semibold : .regular)).foregroundStyle(on ? text : dim)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.white.opacity(0.07) : .clear))
                    }
                    Spacer()
                }
                .padding(12).frame(width: 150).background(side)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(selected).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(text)
                        Text("· main").font(.system(size: 12)).foregroundStyle(dim)
                        Spacer()
                    }
                    let ask = selected == "docs" ? "add install steps to the README" : prompt
                    HStack {
                        Spacer()
                        Text(ask).font(.system(size: 12.5)).foregroundStyle(text)
                            .padding(.horizontal, 11).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 12).fill(card))
                    }
                    if selected == "docs" {
                        Text("On it: adding an Install section with the two plugin commands.").font(.system(size: 12.5)).foregroundStyle(text)
                        step("doc.text", "Read", "README.md")
                        if t >= Beat.appEdit { step("pencil", "Editing", "README.md") }
                        HStack(spacing: 6) {
                            Image(systemName: "sparkle").font(.system(size: 11)).foregroundStyle(clay).rotationEffect(.degrees(t * 120))
                            Text("Working…").font(.system(size: 12)).foregroundStyle(dim)
                        }
                    } else {
                        Text("I'll add a per-user rate limit to the upload route.").font(.system(size: 12.5)).foregroundStyle(text)
                        VStack(alignment: .leading, spacing: 6) {
                            step("doc.text", "Read", "upload.ts")
                            step("pencil", "Edited", "rateLimit.ts  +24")
                            step("terminal", "Ran", "npm test -- upload")
                            step("checkmark", "42 passing")
                        }
                        Text("Uploads are now limited to 30 per minute per user.").font(.system(size: 12.5)).foregroundStyle(text)
                    }
                    Spacer()
                    HStack {
                        Text("Reply…").font(.system(size: 12.5)).foregroundStyle(dim)
                        Spacer()
                        Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(Circle().fill(clay.opacity(0.85)))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(card))
                }
                .padding(14)
                .background(bg)
            }
        }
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

    /// A Codex session in a terminal, for the short Codex moment.
    var codexTerminal: some View {
        let blue = Color(hex: 0x6FA8F2), dim = Color(hex: 0x7E7B88)
        return Window(title: "~/projects/website — codex") {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    Text("› tighten the hero copy").foregroundStyle(.white)
                    Text(" ")
                    Text("• Read hero-section.tsx")
                    Text("• Edited hero-section.tsx").foregroundStyle(blue)
                    Text("    +6 -4").foregroundStyle(dim)
                    Text(" ")
                    Text("◦ Working…").foregroundStyle(dim)
                }
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(Color(hex: 0xD9D6E0))
                .frame(height: lineH, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
    }

    @ViewBuilder var card: some View {
        let inT = smooth((t - Beat.show) / 0.4), out = smooth((t - Beat.hide) / 0.35)
        OverlayView(model: model)
            .frame(width: panelSize.width, height: panelSize.height)
            .scaleEffect(S, anchor: .topLeading)
            .opacity(inT * (1 - out))
            .offset(x: origin.x, y: origin.y + (1 - inT) * 18)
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
        let a = 1 - smooth((t - 1.4) / 0.5)
        if a > 0 {
            ZStack {
                Color.black.opacity(0.55 * a)
                VStack(spacing: 10) {
                    wordmark.font(.system(size: 56, weight: .heavy, design: .rounded))
                    Text("A cat that keeps you company while Claude Code or Codex works")
                        .font(.system(size: 20, weight: .medium, design: .rounded)).opacity(0.85)
                }
                .foregroundStyle(.white).opacity(a)
            }
            .frame(width: W, height: H)
        }
    }

    /// Beat.coats: the built-in coats; Beat.photos: real photos and the cats their skins became.
    @ViewBuilder var skinsSection: some View {
        let a = smooth((t - Beat.coats) / 0.4) * (1 - smooth((t - Beat.end) / 0.5))
        if a > 0 {
            let photos = t >= Beat.photos
            let b = photos ? smooth((t - Beat.photos) / 0.35) : 1 - smooth((t - (Beat.photos - 0.35)) / 0.35)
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
        let a = smooth((t - Beat.end) / 0.5)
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
                    wordmark.font(.system(size: 46, weight: .heavy, design: .rounded))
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

// The Claude app mock instead of the terminal: DEMO_CHAT=1.
let chatMode = ProcessInfo.processInfo.environment["DEMO_CHAT"] == "1"
// Render only some moments (seconds, comma-separated): DEMO_ONLY=15.5,9
let onlyTimes: [Double]? = ProcessInfo.processInfo.environment["DEMO_ONLY"]?.split(separator: ",").compactMap { Double($0) }

/// "claude" in white, "cat" in the project's orange, as on the website.
let wordmark = Text("claude") + Text("cat").foregroundColor(Color(hex: 0xEE8A63))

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

// MARK: - Social preview (DEMO_SOCIAL=path.png): a happy, purring cat for link cards

struct SocialPreview: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x241E2A), Color(hex: 0x3A2A33), Color(hex: 0x8A5446)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(hex: 0xEE8A63).opacity(0.35), .clear], center: UnitPoint(x: 0.27, y: 0.62),
                           startRadius: 0, endRadius: 260)
            HStack(spacing: 34) {
                ZStack {
                    Canvas { ctx, _ in
                        var pose = Pose()
                        pose.purr = 1; pose.happy = true; pose.lid = 1          // ^ ^ eyes and pink cheeks
                        pose.tilt = -7; pose.headY = -2; pose.headX = -1
                        pose.tailAmp = 9; pose.tailPhase = 1.2; pose.tailHook = 0.55
                        pose.earL = 6; pose.earR = 6
                        drawCat(&ctx, pose, Skin.fallback.look)
                    }
                    .frame(width: 140, height: 130)
                    .scaleEffect(1.85)
                    ForEach(Array([(-62.0, -118.0, 20.0, 0.95), (58.0, -138.0, 15.0, 0.75), (84.0, -92.0, 11.0, 0.55)].enumerated()), id: \.offset) { _, h in
                        Image(systemName: "heart.fill").font(.system(size: h.2)).foregroundStyle(Color(hex: 0xFF7A90).opacity(h.3))
                            .offset(x: h.0, y: h.1)
                    }
                }
                .frame(width: 270, height: 260)
                VStack(alignment: .leading, spacing: 12) {
                    wordmark.font(.system(size: 58, weight: .heavy, design: .rounded))
                    Text("A cat that keeps you company\nwhile Claude Code or Codex works")
                        .font(.system(size: 19, weight: .medium, design: .rounded)).opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("github.com/ralcant/claudecat")
                        .font(.system(size: 15, weight: .semibold, design: .rounded)).opacity(0.8)
                        .fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.09)))
                        .padding(.top, 6)
                }
                .foregroundStyle(.white)
            }
        }
        .frame(width: 640, height: 320)
    }
}

// MARK: - Render

if let path = ProcessInfo.processInfo.environment["DEMO_SOCIAL"] {
    MainActor.assumeIsolated {
        let r = ImageRenderer(content: SocialPreview())
        r.scale = 2
        let png = NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: path))
        print("Wrote \(path)")
    }
    exit(0)
}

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
        if t >= Beat.coats - 0.5 { stepGallery(t) }
        if let onlyTimes, !onlyTimes.contains(where: { abs($0 - t) < 0.5 / fps }) {
            _ = model.brain.step(t: clock(t).timeIntervalSinceReferenceDate, mode: model.mode, petTime: model.petTime,
                                 tailTime: model.tailTime, pointer: model.pointer, mouse: nil)
            continue
        }
        let r = ImageRenderer(content: DemoScene(t: t, model: model))
        r.scale = 2
        guard let img = r.cgImage else { continue }
        let png = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: out).appendingPathComponent(String(format: "f%04d.png", f)))
        if f % 90 == 0 { print("frame \(f)/\(frames)") }
    }
    print("Rendered \(frames) frames to \(out)")
}
