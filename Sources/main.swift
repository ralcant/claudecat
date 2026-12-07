// claudecat — a cat that keeps you company while Claude Code or Codex works.
//
// One binary, two roles:
//   * `claudecat hook` is what Claude Code runs on each hook event; it updates a small JSON
//     file per session in ~/.claude-cat/sessions and makes sure the overlay is running;
//   * `claudecat run` is the overlay itself (see Overlay.swift).

import AppKit
import SwiftUI

let usage = """
claudecat — a cat that keeps you company while Claude Code or Codex works

  claudecat demo                 walk through every state once
  claudecat skin [name|file]     list skins, or switch (built-in name, .json, or .zip)
  claudecat snapshot [dir] [--skin file] [--only working,petting]
                                 render poses to PNGs (a skin can be previewed without using it)
  claudecat open [session-id]    jump to a session, like clicking the card
  claudecat quit                 stop the overlay

  claudecat install-hooks        add hooks to ~/.claude/settings.json (not needed with the plugin)
  claudecat install-hooks --agent codex   add hooks to ~/.codex/hooks.json for Codex
  claudecat uninstall-hooks [--agent codex]
  claudecat hook                 what Claude Code runs; reads the hook payload on stdin
"""

// MARK: - Demo

func demo() {
    let a = sessionFile("demo-api"), b = sessionFile("demo-web")
    func set(_ url: URL, _ change: (inout SessionRecord) -> Void) {
        var r = readRecord(url) ?? SessionRecord()
        change(&r)
        writeRecord(r, url)
    }
    print("Demo: the cat is in the bottom-right corner.")
    print("Pet it by wiggling the cursor over its head. Don't touch the tail.")
    set(a) { $0.label = "api"; $0.prompt = "add rate limiting to the upload endpoint"; $0.promptAt = Date(); $0.started = Date() }
    ensureDaemon()
    sleep(4)
    set(a) { $0.activity = "Reading upload.ts"; $0.activityAt = Date() }; sleep(3)
    set(a) { $0.activity = "Editing rateLimit.ts"; $0.activityAt = Date() }; sleep(3)
    set(b) { $0.label = "website"; $0.activity = "Searching for “hero”"; $0.activityAt = Date() }
    print("  a second session started (+1)"); sleep(3)
    set(a) { $0.mode = .attention; $0.message = "Claude needs your permission to use Bash" }
    print("  needs you…"); sleep(4)
    set(a) { $0.mode = .working; $0.message = nil; $0.activity = "Run upload tests"; $0.activityAt = Date() }; sleep(3)
    try? FileManager.default.removeItem(at: b)
    set(a) { $0.mode = .done }
    print("  done.")
}

// MARK: - Snapshot (renders poses to PNG, no screen permission needed)

/// `skin` previews a skin without switching to it; `only` limits which poses are rendered.
@MainActor func snapshot(to dir: String, skin: Skin? = nil, only: Set<String>? = nil) {
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    enum Setup { case none, pet, tail, hunt, mouse(CGPoint), action(CatBrain.Action, Double), sleep }
    let shots: [(name: String, mode: Mode, seconds: Double, setup: Setup, record: (inout SessionRecord) -> Void)] = [
        ("working", .working, 1.2, .none, { $0.activity = "Editing rateLimit.ts"; $0.activityAt = Date() }),
        ("attention", .attention, 1.2, .none, { $0.message = "Claude needs your permission to use Bash" }),
        ("done", .done, 0.75, .none, { _ in }),
        ("petting", .working, 1.2, .pet, { _ in }),
        ("annoyed", .working, 0.8, .tail, { _ in }),
        ("looking", .working, 1.2, .mouse(CGPoint(x: -400, y: 10)), { $0.activity = "Reading upload.ts"; $0.activityAt = Date() }),
        ("hunting", .working, 0.9, .hunt, { _ in }),
        ("grooming", .working, 1.6, .action(.groom, 3.4), { _ in }),
        ("codex", .working, 1.2, .none, { $0.agent = "codex"; $0.label = "website"; $0.activity = "Editing hero-section.tsx"; $0.activityAt = Date() }),
        ("paw", .working, 0.5, .action(.pawAway, 1.5), { _ in }),
        ("greeting", .working, 0.7, .action(.greet, 2.4), { $0.prompt = "add rate limiting to the upload endpoint"; $0.promptAt = Date() }),
        ("sleepy", .working, 70, .sleep, { _ in }),
    ]
    for shot in shots where only?.contains(shot.name) ?? true {
        let model = CatModel()
        if let skin { model.skin = skin }
        model.mode = shot.mode
        model.since = Date().addingTimeInterval(-83)
        model.session.label = "api"
        model.others = shot.name == "working" ? 1 : 0
        shot.record(&model.session)
        model.brain.idleActions = false
        let now = Date().timeIntervalSinceReferenceDate
        var start = now - shot.seconds
        _ = model.brain.step(t: start, mode: shot.mode, petTime: -1e9, tailTime: -1e9, pointer: nil, mouse: nil)
        switch shot.setup {
        case .pet:
            model.petTime = now + 60
            model.pointer = CGPoint(x: 92, y: 30)
            model.hearts = [Heart(born: Date().addingTimeInterval(-0.3), x: 98), Heart(born: Date().addingTimeInterval(-0.9), x: 120)]
        case .tail: model.tailTime = now + 60
        case .hunt:
            model.brain.huntUntil = now + 60
            model.brain.freezeMouse = CGPoint(x: 160, y: -40)
        case .mouse(let p): model.brain.freezeMouse = p
        case .action(let kind, let d): model.brain.force(kind, at: start, for: d)
        case .sleep, .none: break
        }
        start += 1 / 60
        while start < now {
            _ = model.brain.step(t: start, mode: shot.mode, petTime: model.petTime, tailTime: model.tailTime,
                                 pointer: model.pointer, mouse: nil)
            start += 1 / 60
        }
        let r = ImageRenderer(content: OverlayView(model: model).background(Color(hex: 0x6E7B8C)))
        r.scale = 2
        guard let img = r.cgImage else { continue }
        let rep = NSBitmapImageRep(cgImage: img)
        try? rep.representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(shot.name).png"))
    }
    if only != nil { print("Wrote \(only!.count) PNGs to \(dir)"); return }
    // The details panel, with a mix of sessions.
    let model = CatModel()
    func rec(_ label: String, _ agent: String, _ mode: Mode, _ mins: Double, _ edit: (inout SessionRecord) -> Void) -> SessionRecord {
        var r = SessionRecord(); r.label = label; r.agent = agent; r.mode = mode
        r.started = Date().addingTimeInterval(-mins * 60); edit(&r); return r
    }
    model.sessions = [
        rec("api", "claude", .attention, 4.2) { $0.message = "Claude needs your permission to use Bash" },
        rec("website", "codex", .working, 1.4) { $0.activity = "Editing hero-section.tsx"; $0.activityAt = Date() },
        rec("Refactor the billing webhooks so failed deliveries retry with backoff", "claude", .working, 12.6) {
            $0.prompt = "refactor the billing webhooks so failed deliveries retry with backoff, and add tests"
        },
    ]
    let r = ImageRenderer(content: DetailsView(model: model, now: Date()).background(Color(hex: 0x6E7B8C)))
    r.scale = 2
    if let img = r.cgImage {
        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("details.png"))
    }
    // The tooltip for a cut-off title and status.
    let tip = CatModel()
    tip.detailsMode = .title
    tip.session.label = "Refactor the billing webhooks and add retries"
    tip.cardStatus = "Claude needs your permission to run: npm run test -- billing/webhooks --watch=false"
    let tr = ImageRenderer(content: DetailsView(model: tip, now: Date()).background(Color(hex: 0x6E7B8C)))
    tr.scale = 2
    if let img = tr.cgImage {
        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("tooltip.png"))
    }
    print("Wrote \(shots.count + 2) PNGs to \(dir)")
}

// MARK: - CLI

ensureDirs()
let args = Array(CommandLine.arguments.dropFirst())

/// `--agent <id>` (or the older `--codex`); Claude Code when absent.
func agentArg() -> Agent {
    if args.contains("--codex") { return agent("codex") }
    if let i = args.firstIndex(of: "--agent"), i + 1 < args.count {
        guard let a = allAgents.first(where: { $0.id == args[i + 1] }) else {
            fail("Unknown agent “\(args[i + 1])”. Known: \(allAgents.map(\.id).joined(separator: ", ")).")
        }
        return a
    }
    return agent(nil)
}
let cmd = args.first ?? "help"

switch cmd {
case "run":
    let fd = open(lockPath, O_RDWR | O_CREAT, 0o644)
    guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else { exit(0) } // already running
    ftruncate(fd, 0)
    _ = "\(getpid())".withCString { write(fd, $0, strlen($0)) }
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let overlay = Overlay()
        app.delegate = overlay
        withExtendedLifetime(overlay) { app.run() }
    }

case "hook": handleHook(agent: agentArg())
case "open":
    // Open a session as if its card were clicked: by id, or the most recently active one.
    let want = args.dropFirst().first
    let sessions = liveSessions().filter { want == nil || $0.id == want }
    guard let r = sessions.max(by: { $0.updated < $1.updated }) else { fail("No matching session.") }
    MainActor.assumeIsolated { openSession(r) }
case "show", "working", "attention", "done", "hide", "clear": handleHook(agent: agentArg(), override: cmd)
case "demo": demo()
case "skin": skinCommand(Array(args.dropFirst()))
case "install-hooks": editHooks(install: true, agent: agentArg())
case "uninstall-hooks": editHooks(install: false, agent: agentArg())

case "quit":
    if let s = try? String(contentsOfFile: lockPath, encoding: .utf8),
       let pid = Int32(s.trimmingCharacters(in: .whitespaces)), daemonRunning() {
        kill(pid, SIGTERM)
    }

case "snapshot":
    // claudecat snapshot [dir] [--skin file.json] [--only working,petting]
    func option(_ name: String) -> String? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
    let dir = args.dropFirst().first.flatMap { $0.hasPrefix("--") ? nil : $0 } ?? baseDir.appendingPathComponent("preview").path
    var skin: Skin?
    if let path = option("--skin") {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: (path as NSString).expandingTildeInPath)),
              let file = try? JSONDecoder().decode(SkinFile.self, from: data) else { fail("Can't read the skin \(path).") }
        skin = Skin(file: file)
    }
    let only = option("--only").map { Set($0.split(separator: ",").map(String.init)) }
    MainActor.assumeIsolated { snapshot(to: (dir as NSString).expandingTildeInPath, skin: skin, only: only) }

default:
    print(usage)
}
