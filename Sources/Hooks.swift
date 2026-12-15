// Turning hook events into session records, and registering the hooks. Agent-specific details
// live in Agents.swift.

import Foundation
import Darwin

/// Agents pass the hook payload as JSON on stdin.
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
    case "TodoWrite", "update_plan": return "Updating the plan"
    // Codex
    case "apply_patch": return describePatch(input["command"])
    case "shell", "local_shell", "exec_command", "unified_exec":
        let cmd = (input["command"] as? [String])?.joined(separator: " ") ?? (input["command"] as? String) ?? (input["cmd"] as? String)
        return "Running \(oneLine(cmd, max: 48) ?? "a command")"
    case "web_search": return "Searching the web"
    case "view_image": return "Looking at an image"
    default:
        let parts = name.components(separatedBy: "__")
        let tool = (parts.count >= 3 ? parts[2] : name).replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        return "Using \(tool)"
    }
}

/// Codex edits files through `apply_patch`; name the file(s) from the patch headers.
func describePatch(_ command: Any?) -> String {
    let text = (command as? String) ?? (command as? [String])?.joined(separator: "\n") ?? ""
    var files: [(verb: String, name: String)] = []
    for line in text.split(separator: "\n") {
        for (prefix, verb) in [("*** Update File: ", "Editing"), ("*** Add File: ", "Creating"), ("*** Delete File: ", "Deleting")]
        where line.hasPrefix(prefix) {
            files.append((verb, URL(fileURLWithPath: String(line.dropFirst(prefix.count))).lastPathComponent))
        }
    }
    switch files.count {
    case 0: return "Editing files"
    case 1: return "\(files[0].verb) \(files[0].name)"
    default: return "Editing \(files.count) files"
    }
}

/// One entry point for every hook event: `claudecat hook [--agent <id>]`. The agent's adapter
/// turns the payload into an `AgentEvent`; this applies it to the session's record.
func handleHook(agent a: Agent, override: String? = nil) {
    ensureDirs()
    let p = readPayload()
    guard let event = a.event(override ?? (p["hook_event_name"] as? String ?? ""), p) else { return }
    let id = (p["session_id"] as? String) ?? ProcessInfo.processInfo.environment["CLAUDECAT_SESSION"] ?? "manual"
    let url = sessionFile(id)
    let existing = readRecord(url)
    let now = Date()
    // The session's own title (as the app's sidebar shows it) once it has one; until then the
    // project folder. A title, once seen, sticks even on events whose payload doesn't carry it.
    let title = oneLine(p["session_title"] as? String, max: 120)
        ?? (p["transcript_path"] as? String).flatMap(transcriptTitle).flatMap { oneLine($0, max: 120) }
        ?? (existing?.titled == true ? existing?.label : nil)
    let label = title
        ?? (p["cwd"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent }
        ?? existing?.label ?? a.name

    func attachHost(_ r: inout SessionRecord) {
        guard r.hostApp == nil && r.desktopSession == nil else { return }
        let h = Host.current()
        r.hostPID = h.pid; r.hostApp = h.bundleID; r.tty = h.tty; r.desktopSession = h.desktopSession
    }
    /// The existing record (or a new one), stamped with this session and agent.
    func current() -> SessionRecord {
        var r = existing ?? SessionRecord()
        r.id = sanitize(id)
        r.agent = a.id
        r.label = label
        r.titled = title != nil
        r.transcript = p["transcript_path"] as? String ?? r.transcript
        attachHost(&r)
        return r
    }
    func save(_ r: SessionRecord) {
        writeRecord(r, url)
        ensureDaemon()
    }

    switch event {
    case .prompt(let text):
        var r = SessionRecord()
        r.id = sanitize(id)
        r.agent = a.id
        r.label = label
        r.titled = title != nil
        r.transcript = p["transcript_path"] as? String ?? existing?.transcript
        r.prompt = oneLine(text)
        r.promptAt = now
        if let e = existing {
            if e.mode != .done { r.started = e.started }
            r.hostPID = e.hostPID; r.hostApp = e.hostApp; r.tty = e.tty; r.desktopSession = e.desktopSession
        }
        attachHost(&r)
        save(r)

    case .toolStart(let toolID, let activity):
        var r = current()
        if r.mode == .done { r.started = now }
        r.mode = .working
        r.message = nil
        r.waitingTool = nil
        r.lastTool = toolID
        r.activity = activity
        r.activityAt = now
        save(r)

    case .toolEnd(let toolID):
        // With parallel tool calls, a tool that was already running can finish while the agent
        // waits for permission on another one: that mustn't clear the "needs you" state.
        if let e = existing, e.mode == .attention, let waiting = e.waitingTool, let toolID, toolID != waiting { return }
        var r = current()
        if r.mode == .done { r.started = now }
        r.mode = .working
        r.message = nil
        r.waitingTool = nil
        save(r)

    case .needsYou(let message, let toolID, let midTurnOnly):
        if midTurnOnly, existing == nil || existing?.mode == .done { return }
        var r = current()
        r.mode = .attention
        r.message = message
        r.waitingTool = toolID ?? r.lastTool
        save(r)

    case .stop:
        guard var r = existing else { return }
        r.mode = .done
        r.message = nil
        writeRecord(r, url)

    case .end:
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Registering hooks in an agent's config (for installs without the Claude Code plugin)

func isOurs(_ group: [String: Any]) -> Bool {
    let hooks = group["hooks"] as? [[String: Any]] ?? []
    return hooks.contains { ($0["command"] as? String)?.contains("claudecat") == true }
}

func editHooks(install: Bool, agent a: Agent) {
    let file = a.hooksFile
    var root: [String: Any] = [:]
    if let data = try? Data(contentsOf: file) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            fputs("claudecat: \(file.path) is not valid JSON; not touching it.\n", stderr)
            exit(1)
        }
        root = obj
        try? data.write(to: file.appendingPathExtension("claudecat-backup"))
    }
    var hooks = root["hooks"] as? [String: Any] ?? [:]
    let quoted = "'" + selfPath().replacingOccurrences(of: "'", with: "'\\''") + "'"
    let command = a.id == "claude" ? "\(quoted) hook" : "\(quoted) hook --agent \(a.id)"
    for event in Set(a.hooks.map(\.event)).union(hooks.keys) {
        var groups = (hooks[event] as? [[String: Any]] ?? []).filter { !isOurs($0) }
        if install, let h = a.hooks.first(where: { $0.event == event }) {
            var g: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": h.timeout]]]
            if let m = h.matcher { g["matcher"] = m }
            groups.append(g)
        }
        hooks[event] = groups.isEmpty ? nil : groups
    }
    root["hooks"] = hooks.isEmpty ? nil : hooks
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let out = try! JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try! out.write(to: file)
    print(install ? "Installed claudecat hooks for \(a.name) into \(file.path)" : "Removed claudecat hooks from \(file.path)")
    if install, let note = a.setupNote { print(note) }
}

/// The latest title Claude Code saved for a session (generated or set with /rename): the last
/// `custom-title` entry in its transcript. Only the end of the file is read; titles are re-saved often.
func transcriptTitle(_ path: String) -> String? {
    guard let h = FileHandle(forReadingAtPath: path) else { return nil }
    defer { try? h.close() }
    let size = (try? h.seekToEnd()) ?? 0
    try? h.seek(toOffset: size > 1_000_000 ? size - 1_000_000 : 0)
    guard let data = try? h.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
    for line in text.split(separator: "\n").reversed() where line.contains("\"custom-title\"") {
        if let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
           let t = obj["customTitle"] as? String, !t.isEmpty { return t }
    }
    return nil
}
