// Shared state between the short-lived hook processes and the overlay:
// one small JSON file per Claude Code session in ~/.claude-cat/sessions.

import Foundation
import Darwin

let home = FileManager.default.homeDirectoryForCurrentUser
let baseDir = home.appendingPathComponent(".claude-cat")
let sessionsDir = baseDir.appendingPathComponent("sessions")
let skinURL = baseDir.appendingPathComponent("skin.json")
let lockPath = baseDir.appendingPathComponent("daemon.lock").path

enum Mode: String, Codable { case working, attention, done }

struct SessionRecord: Codable {
    var id: String?
    var agent: String?            // nil = Claude Code, "codex" = Codex
    var mode: Mode = .working
    var label = "Claude"          // the session's title, else the project folder
    var titled: Bool?             // label is the session's real title
    var prompt: String?
    var promptAt: Date?
    var activity: String?         // "Editing upload.ts"
    var activityAt: Date?
    var message: String?          // why Claude needs you
    var lastTool: String?         // tool_use_id of the latest PreToolUse
    var waitingTool: String?      // the tool Claude is asking permission for
    var hostPID: Int32?           // the app the session runs in, for "click to open"
    var hostApp: String?
    var tty: String?
    var desktopSession: String?
    var started = Date()
    var updated = Date()
}

func ensureDirs() {
    try? FileManager.default.createDirectory(at: sessionsDir, withIntermediateDirectories: true)
}

func sanitize(_ s: String) -> String {
    let ok = s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
    return ok.isEmpty ? "manual" : String(String.UnicodeScalarView(ok))
}

func sessionFile(_ id: String) -> URL { sessionsDir.appendingPathComponent(sanitize(id) + ".json") }

func readRecord(_ url: URL) -> SessionRecord? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(SessionRecord.self, from: data)
}

func writeRecord(_ record: SessionRecord, _ url: URL) {
    var r = record
    r.updated = Date()
    if let data = try? JSONEncoder().encode(r) { try? data.write(to: url, options: .atomic) }
}

/// How long a finished session stays on the card (the ✓) before the cat leaves.
let doneLinger: TimeInterval = 10

/// A working session that hasn't sent an event for this long ended without telling us.
let workingTimeout: TimeInterval = 30 * 60

/// Forget a session (right-click on the card).
func dismissSession(_ id: String?) {
    guard let id else { return }
    try? FileManager.default.removeItem(at: sessionFile(id))
}

/// All live sessions. Expired "done" records, crashed sessions (6h), silent "working" ones (30 min)
/// and old-format files are removed.
func liveSessions() -> [SessionRecord] {
    let fm = FileManager.default
    let now = Date()
    var out: [SessionRecord] = []
    for f in (try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil)) ?? [] {
        guard let r = readRecord(f) else { try? fm.removeItem(at: f); continue }
        let age = now.timeIntervalSince(r.updated)
        if (r.mode == .done && age > doneLinger) || (r.mode == .working && age > workingTimeout) || age > 6 * 3600 { try? fm.removeItem(at: f); continue }
        out.append(r)
    }
    return out
}

// MARK: - Overlay process

func daemonRunning() -> Bool {
    ensureDirs()
    let fd = open(lockPath, O_RDWR | O_CREAT, 0o644)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    if flock(fd, LOCK_EX | LOCK_NB) == 0 {
        flock(fd, LOCK_UN)
        return false
    }
    return true
}

func selfPath() -> String {
    let raw = Bundle.main.executablePath ?? CommandLine.arguments[0]
    var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
    return realpath(raw, &buf) != nil ? String(cString: buf) : raw
}

/// Start `claudecat run` in its own session so it outlives the short-lived hook process.
func spawnDaemon() {
    let exe = selfPath()
    var attr: posix_spawnattr_t?
    posix_spawnattr_init(&attr)
    posix_spawnattr_setflags(&attr, Int16(0x0400)) // POSIX_SPAWN_SETSID
    var actions: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&actions)
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
    posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
    posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
    var argv: [UnsafeMutablePointer<CChar>?] = [strdup(exe), strdup("run"), nil]
    var pid: pid_t = 0
    posix_spawn(&pid, exe, &actions, &attr, &argv, environ)
    argv.forEach { free($0) }
    posix_spawn_file_actions_destroy(&actions)
    posix_spawnattr_destroy(&attr)
}

/// The binary the hooks are running, so an overlay left over from an older install can retire.
let binaryMarker = baseDir.appendingPathComponent("binary")

func ensureDaemon() {
    let me = selfPath()
    if (try? String(contentsOf: binaryMarker, encoding: .utf8)) != me {
        try? me.write(to: binaryMarker, atomically: true, encoding: .utf8)
    }
    if !daemonRunning() { spawnDaemon() }
}
