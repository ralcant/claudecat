// Turning Claude Code hook events into session records, and registering the hooks.

import Foundation
import Darwin

/// Claude Code passes the hook payload as JSON on stdin.
func readPayload() -> [String: Any] {
    guard isatty(0) == 0 else { return [:] }
    let data = FileHandle.standardInput.readDataToEndOfFile()
    return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
}

func oneLine(_ s: String?, max: Int = 120) -> String? {
    guard let s else { return nil }
    let flat = s.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    if flat.isEmpty { return nil }
    return flat.count > max ? String(flat.prefix(max - 1)) + "…" : flat
}

/// A short, human description of what a tool call is doing.
func describeTool(_ name: String, _ input: [String: Any]) -> String {
    func str(_ k: String) -> String? { oneLine(input[k] as? String, max: 48) }
    func file(_ k: String = "file_path") -> String {
        (input[k] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? "a file"
    }
    switch name {
    case "Bash": return str("description") ?? "Running \(str("command") ?? "a command")"
    case "Read": return "Reading \(file())"
    case "Edit", "MultiEdit": return "Editing \(file())"
    case "Write": return "Writing \(file())"
    case "NotebookEdit": return "Editing \(file("notebook_path"))"
    case "Grep": return "Searching for “\(str("pattern") ?? "…")”"
    case "Glob": return "Looking for \(str("pattern") ?? "files")"
    case "WebFetch": return "Reading \((input["url"] as? String).flatMap { URL(string: $0)?.host } ?? "a web page")"
    case "WebSearch": return "Searching the web for “\(str("query") ?? "…")”"
    case "Task", "Agent": return "Sending a helper: \(str("description") ?? "subtask")"
    case "TodoWrite": return "Updating the plan"
    default:
        let parts = name.components(separatedBy: "__")
        let tool = (parts.count >= 3 ? parts[2] : name).replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        return "Using \(tool)"
    }
}

/// One entry point for every hook event: `claudecat hook`.
/// The older per-event commands (show / attention / done / clear) map onto it.
func handleHook(override: String? = nil) {
    ensureDirs()
    let p = readPayload()
    let event = override ?? (p["hook_event_name"] as? String ?? "")
    let id = (p["session_id"] as? String) ?? ProcessInfo.processInfo.environment["CLAUDECAT_SESSION"] ?? "manual"
    let url = sessionFile(id)
    let existing = readRecord(url)
    let now = Date()
    let label = oneLine(p["session_title"] as? String, max: 40)
        ?? (p["cwd"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent }
        ?? existing?.label ?? "Claude"

    func attachHost(_ r: inout SessionRecord) {
        guard r.hostApp == nil && r.desktopSession == nil else { return }
        let h = Host.current()
        r.hostPID = h.pid; r.hostApp = h.bundleID; r.tty = h.tty; r.desktopSession = h.desktopSession
    }

    switch event {
    case "UserPromptSubmit":
        var r = SessionRecord()
        r.id = sanitize(id)
        r.label = label
        r.prompt = oneLine(p["prompt"] as? String)
        r.promptAt = now
        if let e = existing {
            if e.mode != .done { r.started = e.started }
            r.hostPID = e.hostPID; r.hostApp = e.hostApp; r.tty = e.tty; r.desktopSession = e.desktopSession
        }
        attachHost(&r)
        writeRecord(r, url)
        ensureDaemon()

    case "PreToolUse", "PostToolUse", "show", "working":
        var r = existing ?? SessionRecord()
        let toolID = p["tool_use_id"] as? String
        // With parallel tool calls, a tool that was already running can finish while Claude
        // waits for permission on another one: that mustn't clear the "needs you" state.
        if event == "PostToolUse", r.mode == .attention, let waiting = r.waitingTool, let toolID, toolID != waiting {
            return
        }
        r.id = sanitize(id)
        if r.mode == .done { r.started = now }
        r.waitingTool = nil
        if event == "PreToolUse" { r.lastTool = toolID }
        attachHost(&r)
        r.mode = .working
        r.label = label
        r.message = nil
        if let tool = p["tool_name"] as? String, event == "PreToolUse" {
            r.activity = describeTool(tool, p["tool_input"] as? [String: Any] ?? [:])
            r.activityAt = now
        }
        writeRecord(r, url)
        ensureDaemon()

    case "Notification", "attention":
        // Only mid-turn, and only for "Claude is waiting on you" kinds of notifications.
        guard var r = existing, r.mode != .done else { return }
        if let type = p["notification_type"] as? String,
           !["permission_prompt", "elicitation_dialog", "agent_needs_input"].contains(type) { return }
        r.mode = .attention
        r.message = oneLine(p["message"] as? String, max: 80)
        r.waitingTool = r.lastTool
        writeRecord(r, url)
        ensureDaemon()

    case "Stop", "done", "hide":
        guard var r = existing else { return }
        r.mode = .done
        r.message = nil
        writeRecord(r, url)

    case "SessionEnd", "clear":
        try? FileManager.default.removeItem(at: url)

    default:
        break
    }
}

// MARK: - Registering hooks in ~/.claude/settings.json (for installs without the plugin)

let settingsURL = ProcessInfo.processInfo.environment["CLAUDECAT_SETTINGS"].map { URL(fileURLWithPath: $0) }
    ?? home.appendingPathComponent(".claude/settings.json")

let attentionTypes = "permission_prompt|elicitation_dialog|agent_needs_input"
let hookPlan: [(event: String, matcher: String?)] = [
    ("UserPromptSubmit", nil),
    ("PreToolUse", "*"),
    ("PostToolUse", "*"),
    ("Notification", attentionTypes),
    ("Stop", nil),
    ("SessionEnd", nil),
]

func isOurs(_ group: [String: Any]) -> Bool {
    let hooks = group["hooks"] as? [[String: Any]] ?? []
    return hooks.contains { ($0["command"] as? String)?.contains("claudecat") == true }
}

func editHooks(install: Bool) {
    var root: [String: Any] = [:]
    if let data = try? Data(contentsOf: settingsURL) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            fputs("claudecat: \(settingsURL.path) is not valid JSON; not touching it.\n", stderr)
            exit(1)
        }
        root = obj
        try? data.write(to: settingsURL.appendingPathExtension("claudecat-backup"))
    }
    var hooks = root["hooks"] as? [String: Any] ?? [:]
    let exe = selfPath()
    let events = Set(hookPlan.map(\.event)).union(hooks.keys)
    for event in events {
        var groups = (hooks[event] as? [[String: Any]] ?? []).filter { !isOurs($0) }
        if install, let h = hookPlan.first(where: { $0.event == event }) {
            let quoted = "'" + exe.replacingOccurrences(of: "'", with: "'\\''") + "'"
            var g: [String: Any] = ["hooks": [["type": "command", "command": "\(quoted) hook", "timeout": 5]]]
            if let m = h.matcher { g["matcher"] = m }
            groups.append(g)
        }
        hooks[event] = groups.isEmpty ? nil : groups
    }
    root["hooks"] = hooks.isEmpty ? nil : hooks
    try? FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let out = try! JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try! out.write(to: settingsURL)
    print(install ? "Installed claudecat hooks into \(settingsURL.path)" : "Removed claudecat hooks from \(settingsURL.path)")
}
