// The floating panel: card, cat, and what each session is up to.

import AppKit
import SwiftUI

let panelSize = CGSize(width: 364, height: 180)
let catOrigin = CGPoint(x: 18, y: 26)   // where the 140×130 cat drawing sits in the panel

enum Accent {
    static let card = Color(hex: 0x1E1915, opacity: 0.94)
    static let text = Color(hex: 0xFFF4EA)
    static let heart = Color(hex: 0xFF7A90)
    /// "Working" takes the agent's own color (Claude warm, Codex cool); the other states are shared.
    static func of(_ m: Mode, agent id: String? = nil) -> Color {
        switch m {
        case .working: Color(hex: agent(id).workingColor)
        case .attention: Color(hex: 0xF5B83D)
        case .done: Color(hex: 0x7CC88A)
        }
    }
}

struct Heart: Identifiable {
    let id = UUID()
    let born: Date
    let x: CGFloat
}

@MainActor final class CatModel: ObservableObject {
    @Published var mode: Mode = .working
    @Published var session = SessionRecord()
    @Published var others = 0               // other busy sessions
    @Published var sessions: [SessionRecord] = []   // every live session, the one on the card first
    @Published var since = Date()
    @Published var visible = false
    @Published var hearts: [Heart] = []
    @Published var skin = Skin.load()

    let brain = CatBrain()
    var petTime: Double = -1e9
    var tailTime: Double = -1e9
    private var tailSince: Double?          // when the cursor started resting on the tail
    static let tailDwell = 0.8

    private var onPaw: Int?
    private var pawCooldown: Double = 0

    /// Called every frame: when the cursor lands on a front paw, the cat sometimes pulls it away.
    func trackPaws(at t: Double) {
        guard panelFrame.contains(NSEvent.mouseLocation), let c = mouseInCat() else { onPaw = nil; return }
        let p = lastPose
        let hit = [CGFloat(57), 83].indices.first { i in
            let x = [CGFloat(57), 83][i] + p.pawsX[i] + p.bodyX, y = 113.5 - p.paws[i]
            return pow((c.x - x) / 13, 2) + pow((c.y - y) / 9, 2) < 1
        }
        if let hit, hit != onPaw, t > pawCooldown, Double.random(in: 0..<1) < 0.55 {
            brain.pullPawAway(hit, at: t)
            pawCooldown = t + 3
        }
        onPaw = hit
    }

    /// Called every frame: the cursor has to stay on the tail for a moment before it counts,
    /// so passing over it on the way to somewhere else does nothing. Returns the warning level.
    func trackTail(at t: Double) -> CGFloat {
        let m = NSEvent.mouseLocation
        let inside = panelFrame.contains(m)
        guard inside, let c = mouseInCat(), touchesTail(c, lastPose) else { tailSince = nil; return 0 }
        let since = tailSince ?? t
        tailSince = since
        let held = t - since
        if held >= Self.tailDwell { tailTime = t; tailSince = nil }
        return CGFloat(min(1, held / Self.tailDwell))
    }
    var pointer: CGPoint?                   // last stroke, cat coordinates
    var panelFrame: CGRect = .zero
    private var lastPoint: CGPoint?
    private var stroke: CGFloat = 0
    private var hearted: CGFloat = 0
    private var lastMove: Double = 0
    var lastPose = Pose()
    var badgeFrame: CGRect = .null          // where the "+N" badge is, in panel coordinates
    var clock: Date?                        // a fixed time to render at (demo video); nil = live
    @Published var detailsMode = DetailsMode.sessions
    var cardStatus = ""                     // the status line as the card shows it
    var textCutOff = false                  // the card's title or status doesn't fit
    private var measured: (String, String, Bool) = ("", "", false)

    /// Whether the title or status line is truncated on the card (measured with the card's fonts).
    func measure(label: String, status: String) {
        let key = (label, status, others > 0)
        guard key != measured else { return }
        measured = key
        func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        }
        let titleFont = font(13.5, .semibold), statusFont = font(11.5, .medium)
        let titleRoom: CGFloat = 166 - 14 - (others > 0 ? 34 : 0)
        let titleWidth = (label as NSString).size(withAttributes: [.font: titleFont]).width
        let statusHeight = (status as NSString).boundingRect(with: CGSize(width: 164, height: 1000),
            options: [.usesLineFragmentOrigin], attributes: [.font: statusFont]).height
        let line = statusFont.ascender - statusFont.descender + statusFont.leading
        textCutOff = titleWidth > titleRoom || statusHeight > line * 2 + 1
    }
    var onFrame: ((Double) -> Void)?        // per-frame work outside SwiftUI (the details panel)
    var onBadgeClick: (() -> Void)?
    var onDismiss: (() -> Void)?

    func pointer(at p: CGPoint) {
        let c = CGPoint(x: p.x - catOrigin.x, y: p.y - catOrigin.y)
        let now = Date().timeIntervalSinceReferenceDate
        if touchesTail(c, lastPose) { lastPoint = nil; return }   // the tail isn't for petting
        // Head and body only. A stroke counts once the cursor has really moved across the cat,
        // so a resting or passing cursor doesn't flicker the cat between moods.
        guard c.x > 26, c.x < 112, c.y > -4, c.y < 122 else { lastPoint = nil; stroke = 0; return }
        if let last = lastPoint {
            let d = hypot(p.x - last.x, p.y - last.y)
            if now - lastMove > 0.6 { stroke = 0 }
            if d > 1 { stroke += d; lastMove = now }
            if stroke > 18 {
                petTime = now
                pointer = c
                hearted += d
                if hearted > 110 {
                    hearted = 0
                    hearts.append(Heart(born: Date(), x: p.x))
                }
            }
        }
        lastPoint = p
    }

    func pointerLeft() { lastPoint = nil; stroke = 0 }

    func mouseInCat() -> CGPoint? {
        guard panelFrame != .zero else { return nil }
        let m = NSEvent.mouseLocation
        return CGPoint(x: m.x - panelFrame.minX - catOrigin.x, y: panelFrame.maxY - m.y - catOrigin.y)
    }

    func pruneHearts() { hearts.removeAll { Date().timeIntervalSince($0.born) > 1.8 } }
}

struct OverlayView: View {
    @ObservedObject var model: CatModel

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !model.visible)) { tl in
            let now = model.clock ?? tl.date
            let t = now.timeIntervalSinceReferenceDate
            let _ = debugLog(t)
            let warning = model.trackTail(at: t)
            let _ = model.trackPaws(at: t)
            let pose = model.brain.step(t: t, mode: model.mode, petTime: model.petTime, tailTime: model.tailTime,
                                        pointer: model.pointer, mouse: model.mouseInCat(), tailWarning: warning)
            let _ = (model.lastPose = pose)
            let _ = DispatchQueue.main.async { [model] in model.onFrame?(t) }
            let accent = Accent.of(model.mode, agent: model.session.agent)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Accent.card)
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                    .frame(width: 324, height: 102)
                    .offset(x: 20, y: 58)

                Canvas { ctx, _ in drawCat(&ctx, pose, model.skin.look) }
                    .frame(width: 140, height: 130)
                    .offset(x: catOrigin.x, y: catOrigin.y)

                badge(t: t).offset(x: 124, y: 20)

                ForEach(model.hearts) { h in
                    let age = now.timeIntervalSince(h.born)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 12 + age * 4))
                        .foregroundStyle(Accent.heart)
                        .opacity(max(0, 1 - age / 1.5))
                        .offset(x: h.x - 8 + CGFloat(sin(age * 7)) * 5, y: 30 - age * 34)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Circle().fill(accent)
                            .frame(width: 7, height: 7)
                            .shadow(color: accent.opacity(0.9), radius: 4)
                            .opacity(model.mode == .done ? 1 : 0.55 + 0.45 * sin(t * 4))
                        Text(model.session.label)
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Accent.text)
                            .lineLimit(1)
                        if model.others > 0 {
                            Text("+\(model.others)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(Accent.text.opacity(0.75))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color.white.opacity(0.12)))
                                .background(GeometryReader { g in
                                    Color.clear.preference(key: BadgeFrameKey.self, value: g.frame(in: .named("panel")))
                                })
                        }
                    }
                    let statusText = status(now: now, pose: pose)
                    let _ = (model.cardStatus = statusText, model.measure(label: model.session.label, status: statusText))
                    Text(statusText)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Accent.text.opacity(0.62))
                        .lineLimit(2)
                        .frame(width: 164, height: 30, alignment: .topLeading)
                    HStack(spacing: 9) {
                        progress(t: t, accent: accent)
                        Text(elapsed(now: now))
                            .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Accent.text.opacity(0.45))
                    }
                    .padding(.top, 2)
                }
                .frame(width: 166, alignment: .leading)
                .offset(x: 172, y: 72)
            }
            .frame(width: panelSize.width, height: panelSize.height, alignment: .topLeading)
            .coordinateSpace(name: "panel")
            .onPreferenceChange(BadgeFrameKey.self) { frame in
                MainActor.assumeIsolated { model.badgeFrame = frame }
            }
        }
    }

    /// The second line: what Claude is doing, or the cat's own commentary.
    func status(now: Date, pose: Pose) -> String {
        let w = model.skin.words
        func pick(_ list: [String], every seconds: Double) -> String {
            list[Int(now.timeIntervalSinceReferenceDate / seconds) % list.count]
        }
        if pose.annoyed > 0.5 { return pick(w.annoyed, every: 2.2) }
        if pose.purr > 0.35 { return pick(w.petting, every: 3) }
        let s = model.session
        switch model.mode {
        case .attention:
            return s.message ?? w.needsYou
        case .done:
            return w.done[Int(model.since.timeIntervalSince1970) % w.done.count]
        case .working:
            if let a = s.activity, let at = s.activityAt, now.timeIntervalSince(at) < 12 { return a }
            if let p = s.prompt, let at = s.promptAt, now.timeIntervalSince(at) < 6 { return "“\(p)”" }
            if pose.sleepy > 0.6 { return pick(w.sleepy, every: 5) }
            return pick(w.working, every: 3.5)
        }
    }

    func elapsed(now: Date) -> String {
        claudecat.elapsed(since: model.since, now: now)
    }

    @ViewBuilder func progress(t: Double, accent: Color) -> some View {
        let w: CGFloat = 112
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.1))
            switch model.mode {
            case .working:
                let p = CGFloat(fmod(t * 0.7, 1))
                Capsule().fill(LinearGradient(colors: [accent.opacity(0), accent, accent.opacity(0)],
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: 40)
                    .offset(x: p * (w + 40) - 40)
            case .attention:
                Capsule().fill(accent.opacity(0.45 + 0.4 * sin(t * 5)))
            case .done:
                Capsule().fill(accent)
            }
        }
        .frame(width: w, height: 4)
        .clipShape(Capsule())
    }

    @ViewBuilder func badge(t: Double) -> some View {
        switch model.mode {
        case .working: EmptyView()
        case .attention: bubble("exclamationmark", Accent.of(.attention)).offset(y: -abs(sin(t * 5)) * 4)
        case .done: bubble("checkmark", Accent.of(.done))
        }
    }

    func bubble(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(Accent.card)
            .frame(width: 20, height: 20)
            .background(Circle().fill(color))
            .overlay(Circle().strokeBorder(Color(hex: 0x2B221B), lineWidth: 2))
    }
}

// MARK: - Panel

/// Root view: hosts SwiftUI and tracks the pointer for petting, even when the app isn't active.
final class TrackingView: NSView {
    let model: CatModel

    init(model: CatModel) {
        self.model = model
        super.init(frame: CGRect(origin: .zero, size: panelSize))
        let host = NSHostingView(rootView: OverlayView(model: model))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    // Clicks: a click opens the session; a drag moves the card.
    private var dragged = false
    private var down: NSEvent?
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { dragged = false; down = event }
    /// Right-click sends the cat away for this session (if it's stuck, or you just don't need it).
    override func rightMouseUp(with event: NSEvent) {
        MainActor.assumeIsolated {
            dismissSession(model.session.id)
            model.onDismiss?()
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard !dragged, let down else { return }
        let a = down.locationInWindow, b = event.locationInWindow
        guard hypot(b.x - a.x, b.y - a.y) > 3 else { return }   // small wobbles still count as a click
        dragged = true
        window?.performDrag(with: down)
    }
    override func mouseUp(with event: NSEvent) {
        guard !dragged else { return }
        let p = convert(event.locationInWindow, from: nil)
        MainActor.assumeIsolated {
            // The "+N" badge opens the session list; anywhere else opens the session on the card.
            if model.others > 0, model.badgeFrame.insetBy(dx: -DetailsController.badgeSlop, dy: -DetailsController.badgeSlop).contains(p) {
                model.onBadgeClick?()
            } else {
                openSession(model.session)
            }
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        MainActor.assumeIsolated { model.pointer(at: p) }
    }

    override func mouseExited(with event: NSEvent) {
        MainActor.assumeIsolated { model.pointerLeft() }
    }
}

@MainActor final class Overlay: NSObject, NSApplicationDelegate {
    let model = CatModel()
    var panel: NSPanel!
    var idleSince = Date()
    lazy var details = DetailsController(model: model)
    var skinStamp: Date?
    let launchedFrom = selfPath()

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: panelSize),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = TrackingView(model: model)
        model.onDismiss = { [weak self] in self?.poll() }
        model.onBadgeClick = { [weak self] in
            guard let self else { return }
            self.details.toggle(above: self.model.panelFrame)
        }
        model.onFrame = { [weak self] t in
            guard let self else { return }
            self.details.update(t: t, cardFrame: self.model.panelFrame, badge: self.model.others > 0 ? self.model.badgeFrame : .null,
                                titleCutOff: self.model.textCutOff, visible: self.model.visible)
        }
        skinStamp = modified(skinURL)
        // The card can be dragged; keep cursor mapping (tail, paws, eyes) in step with it.
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.visible else { return }
                self.model.panelFrame = self.panel.frame
            }
        }

        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
    }

    func modified(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    func poll() {
        let now = Date()
        model.pruneHearts()
        if modified(skinURL) != skinStamp {
            skinStamp = modified(skinURL)
            model.skin = Skin.load()
        }

        // A newer build was installed (plugin update): step aside; the next hook starts the new one.
        if let marker = try? String(contentsOf: binaryMarker, encoding: .utf8), marker != launchedFrom {
            NSApp.terminate(nil)
        }

        let sessions = liveSessions()
        func rank(_ m: Mode) -> Int { m == .attention ? 2 : m == .working ? 1 : 0 }
        // Stick with the session on screen unless another one outranks it, so two busy
        // sessions don't make the card flip back and forth on every tool call.
        let best = sessions.max { (rank($0.mode), $0.updated) < (rank($1.mode), $1.updated) }
        let current = sessions.first { $0.id != nil && $0.id == model.session.id }
        let primary = current.flatMap { c in best.map { rank($0.mode) > rank(c.mode) ? $0 : c } } ?? best

        guard let primary else {
            if model.visible { hide() }
            if now.timeIntervalSince(idleSince) > 30 * 60 { NSApp.terminate(nil) }
            return
        }
        idleSince = now
        let wasDone = model.mode == .done
        if !model.visible || (wasDone && primary.mode != .done) || primary.id != model.session.id {
            model.since = primary.started
        }
        if model.mode != primary.mode { model.mode = primary.mode }
        model.session = primary
        model.others = sessions.filter { $0.mode != .done }.count - (primary.mode == .done ? 0 : 1)
        model.sessions = [primary] + sessions.filter { $0.id != primary.id }
            .sorted { (rank($0.mode), $0.updated) > (rank($1.mode), $1.updated) }
        if !model.visible { show() }
    }

    func show() {
        model.visible = true
        model.brain.reset()
        let vf = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let target = CGRect(x: vf.maxX - panelSize.width - 4, y: vf.minY + 2,
                            width: panelSize.width, height: panelSize.height)
        model.panelFrame = target
        panel.setFrame(target.offsetBy(dx: 0, dy: -18), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1.15)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(target, display: true)
        }
    }

    func hide() {
        model.visible = false
        if details.shown { details.hide() }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.35
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.model.visible else { return }
                self.panel.orderOut(nil)
            }
        })
    }
}

let debugFile: FileHandle? = ProcessInfo.processInfo.environment["CLAUDECAT_DEBUG"].flatMap {
    FileManager.default.createFile(atPath: $0, contents: nil)
    return FileHandle(forWritingAtPath: $0)
}
func debugLog(_ t: Double) {
    debugFile?.write("\(t)\n".data(using: .utf8)!)
}

/// Reports where the "+N" badge sits, so hovering it can open the details panel.
struct BadgeFrameKey: PreferenceKey {
    static var defaultValue: CGRect { .null }
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if !next.isNull { value = next }
    }
}
