// The panel above the card. Hover the "+N" badge and it lists every live session in full, each
// one clickable; hover the card's title or status when they're cut off and it shows them in full.

import AppKit
import SwiftUI

/// Status line for any session, without the cat's own commentary.
func sessionStatus(_ r: SessionRecord, now: Date) -> String {
    switch r.mode {
    case .attention: return r.message ?? "Needs your OK"
    case .done: return "Done"
    case .working:
        if let a = r.activity, let at = r.activityAt, now.timeIntervalSince(at) < 60 { return a }
        if let p = r.prompt { return "“\(p)”" }
        return "Working…"
    }
}

enum DetailsMode { case sessions, title }

func elapsed(since start: Date, now: Date) -> String {
    let s = max(0, Int(now.timeIntervalSince(start)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

struct DetailsView: View {
    @ObservedObject var model: CatModel
    var now: Date? = nil              // fixed time for snapshots

    var body: some View {
        if model.detailsMode == .title { titleTooltip } else { sessionList }
    }

    /// The full title and status line of the session on the card.
    var titleTooltip: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.session.label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Accent.text)
            Text(model.cardStatus)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Accent.text.opacity(0.66))
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 252, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Accent.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .padding(10)
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .fixedSize()
    }

    var sessionList: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let now = self.now ?? tl.date
            let rows = model.sessions
            let mixed = Set(rows.map { $0.agent ?? "claude" }).count > 1
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    if i > 0 { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1).padding(.horizontal, 14) }
                    row(r, now: now, mixed: mixed)
                        .contentShape(Rectangle())
                        .onTapGesture { openSession(r) }
                }
                Text(rows.count == 1 ? "Click to open it" : "Click a session to open it")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Accent.text.opacity(0.38))
                    .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 10)
            }
            .padding(.top, 6)
            .frame(width: 300, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Accent.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            .padding(10)   // room for the shadow
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
            .fixedSize()
        }
    }

    func row(_ r: SessionRecord, now: Date, mixed: Bool) -> some View {
        let accent = Accent.of(r.mode, agent: r.agent)
        return HStack(alignment: .top, spacing: 9) {
            Circle().fill(accent)
                .frame(width: 7, height: 7)
                .shadow(color: accent.opacity(0.8), radius: 3)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                // The agent's name follows the title inline, so a long title can use the full width.
                (Text(r.label)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(Accent.text)
                 + Text(mixed ? "  " + agent(r.agent).name : "")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundColor(Accent.text.opacity(0.42)))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sessionStatus(r, now: now))
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Accent.text.opacity(0.66))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Text(elapsed(since: r.started, now: now))
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(Accent.text.opacity(0.42))
                .padding(.top, 1)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }
}

/// Lets the first click on a non-activating panel reach SwiftUI.
extension NSPanel {
    /// Put the panel on screen once, invisible, and leave it there: showing and hiding it then only
    /// changes its opacity. A long-running overlay can reach a state where macOS no longer puts newly
    /// ordered-in windows on any Space (`isVisible` is true, `isOnActiveSpace` is false), while windows
    /// that are already up keep working. So never order out a panel that has to come back.
    func keepOnScreen() {
        alphaValue = 0
        ignoresMouseEvents = true
        orderFrontRegardless()
    }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Shows the panel above the card while the cursor rests on the "+N" badge (the session list),
/// on a cut-off title or status (the full text), or on the panel itself, with a short delay each
/// way so it doesn't flicker.
@MainActor final class DetailsController {
    let model: CatModel
    let panel: NSPanel
    let host: FirstMouseHostingView<DetailsView>
    private var hoverSince: Double?
    private var leftSince: Double?
    private(set) var shown = false


    /// Extra room around the small "+N" badge for hovering and clicking.
    static let badgeSlop: CGFloat = 8

    /// The card's title and status lines, in the main panel's flipped coordinates.
    static let textArea = CGRect(x: 168, y: 68, width: 172, height: 56)

    init(model: CatModel) {
        self.model = model
        host = FirstMouseHostingView(rootView: DetailsView(model: model))
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = host
        panel.keepOnScreen()
    }

    /// Called every frame with the card's screen frame.
    /// `badge` is the "+N" badge in the card's flipped coordinates (`.null` when there's none).
    func update(t: Double, cardFrame: CGRect, badge: CGRect, titleCutOff: Bool, visible: Bool) {
        var m = NSEvent.mouseLocation
        // Test hook: CLAUDECAT_TEST_HOVER=<log file> acts as if the cursor rests on the +1 and logs.
        let testLog = ProcessInfo.processInfo.environment["CLAUDECAT_TEST_HOVER"]
        if testLog != nil, !badge.isNull { m = CGPoint(x: cardFrame.minX + badge.midX, y: cardFrame.maxY - badge.midY) }
        defer {
            if let testLog, Int(t * 4) != Int((t - 1.0 / 60) * 4) {
                let line = "t=\(String(format: "%.2f", t)) others=\(model.others) badgeFrame=\(model.badgeFrame) badge=\(badge) card=\(cardFrame) shown=\(shown) panel=\(panel.frame) visible=\(panel.isVisible) alpha=\(panel.alphaValue)\n"
                if let h = FileHandle(forWritingAtPath: testLog) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
                else { try? line.write(toFile: testLog, atomically: true, encoding: .utf8) }
            }
        }
        let p = CGPoint(x: m.x - cardFrame.minX, y: cardFrame.maxY - m.y)
        let onBadge = !badge.isNull && badge.insetBy(dx: -Self.badgeSlop, dy: -Self.badgeSlop).contains(p)
        let onTitle = titleCutOff && !onBadge && Self.textArea.contains(p)
        if onBadge, model.detailsMode != .sessions { model.detailsMode = .sessions }
        if onTitle, model.detailsMode != .title { model.detailsMode = .title }
        let hovering = visible && (onBadge || onTitle || (shown && model.detailsMode == .sessions && panel.frame.contains(m)))
        if hovering {
            leftSince = nil
            hoverSince = hoverSince ?? t
            if !shown, t - hoverSince! > 0.2 { show(above: cardFrame) }
        } else {
            hoverSince = nil
            leftSince = leftSince ?? t
            if shown, !visible || t - leftSince! > 0.3 { hide() }
        }
        if shown { place(above: cardFrame) }
    }

    private func place(above card: CGRect) {
        let size = host.fittingSize
        // Right-aligned with the card, its bottom just above the cat's ears.
        let frame = CGRect(x: card.minX + 344 + 10 - size.width, y: card.maxY - 20 - 10, width: size.width, height: size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private func show(above card: CGRect) {
        shown = true
        place(above: card)
        panel.ignoresMouseEvents = false
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
    }

    /// Clicking the "+N" opens the list right away. It closes when the cursor leaves, as with
    /// hovering: closing on click would fight the hover, which reopens it on the next frame.
    func open(above card: CGRect) {
        model.detailsMode = .sessions
        if !shown { show(above: card) }
    }

    func hide() {
        shown = false
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 0 }
    }
}
