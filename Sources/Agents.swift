// Coding agents as adapters. Each one knows where its hooks are configured, which events to
// register, how to read its hook payloads into shared `AgentEvent`s, and how to link back to a
// session. Everything else (session state, the overlay, the cat) is shared.
//
// To support another agent with Claude Code–style hooks: add a type conforming to `Agent` and
// list it in `allAgents`. `claudecat install-hooks --agent <id>` and `claudecat hook --agent <id>`
// then work for it.

import Foundation

/// What a hook event means for the cat, independent of which agent sent it.
enum AgentEvent {
    case prompt(String?)                                   // you sent a message
    case toolStart(id: String?, activity: String)          // "Editing upload.ts"
    case toolEnd(id: String?)                              // back to working
    case needsYou(message: String?, toolID: String?, midTurnOnly: Bool)
    case stop                                              // the turn is done
    case end                                               // the session closed
}

struct HookSpec {
    let event: String
    var matcher: String? = nil
    var timeout = 5
}

protocol Agent {
    var id: String { get }                 // stored on each session record
    var name: String { get }               // shown when sessions from several agents are live
    var hooksFile: URL { get }
    var hooks: [HookSpec] { get }
    var setupNote: String? { get }         // printed after installing hooks
    var workingColor: UInt32 { get }       // the card's accent while this agent works
    func event(_ name: String, _ payload: [String: Any]) -> AgentEvent?
    func link(for session: SessionRecord) -> URL?   // opens that exact session, where the app allows it
}

let allAgents: [Agent] = [ClaudeCode(), Codex()]

/// The adapter for a session record's agent (records without one come from Claude Code).
func agent(_ id: String?) -> Agent {
    allAgents.first { $0.id == (id ?? "claude") } ?? allAgents[0]
}

private func overridableURL(_ env: String, _ path: String) -> URL {
    ProcessInfo.processInfo.environment[env].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(path)
}

// MARK: - Claude Code

struct ClaudeCode: Agent {
    let id = "claude"
    let name = "Claude Code"
    var hooksFile: URL { overridableURL("CLAUDECAT_SETTINGS", ".claude/settings.json") }
    let hooks = [
        HookSpec(event: "UserPromptSubmit"),
        HookSpec(event: "PreToolUse", matcher: "*"),
        HookSpec(event: "PostToolUse", matcher: "*"),
        HookSpec(event: "Notification", matcher: "permission_prompt|elicitation_dialog|agent_needs_input"),
        HookSpec(event: "Stop"),
        HookSpec(event: "StopFailure"),      // the turn ended on an API error: a usage limit, an outage
        HookSpec(event: "SessionEnd"),
    ]
    let setupNote: String? = nil
    let workingColor: UInt32 = 0xE07A52

    func event(_ name: String, _ p: [String: Any]) -> AgentEvent? {
        switch name {
        case "UserPromptSubmit": return .prompt(p["prompt"] as? String)
        case "PreToolUse":
            let tool = p["tool_name"] as? String ?? "a tool"
            return .toolStart(id: p["tool_use_id"] as? String, activity: describeTool(tool, p["tool_input"] as? [String: Any] ?? [:]))
        case "PostToolUse", "show", "working": return .toolEnd(id: p["tool_use_id"] as? String)
        case "Notification", "attention":
            // Only "Claude is waiting on you" notifications, and only mid-turn: the idle reminder
            // that follows a finished turn shouldn't bring the cat back.
            if let type = p["notification_type"] as? String,
               !["permission_prompt", "elicitation_dialog", "agent_needs_input"].contains(type) { return nil }
            return .needsYou(message: oneLine(p["message"] as? String, max: 80), toolID: nil, midTurnOnly: true)
        case "Stop", "StopFailure", "done", "hide": return .stop
        case "SessionEnd", "clear": return .end
        default: return nil
        }
    }

    func link(for r: SessionRecord) -> URL? {
        // The Claude desktop app switches to a Code session from this link.
        r.desktopSession.flatMap { URL(string: "claude://code/continue?session=\($0)") }
    }
}

// MARK: - Codex

struct Codex: Agent {
    let id = "codex"
    let name = "Codex"
    var hooksFile: URL { overridableURL("CLAUDECAT_CODEX_HOOKS", ".codex/hooks.json") }
    // Matchers are regexes in Codex; none means every tool. SessionEnd allows at most 3 seconds.
    let hooks = [
        HookSpec(event: "UserPromptSubmit"),
        HookSpec(event: "PreToolUse"),
        HookSpec(event: "PostToolUse"),
        HookSpec(event: "PermissionRequest"),
        HookSpec(event: "Stop"),
        HookSpec(event: "SessionEnd", timeout: 3),
    ]
    let setupNote: String? = "Codex runs new hooks only after you trust them: run /hooks in the Codex CLI, or Review hooks in the app."
    let workingColor: UInt32 = 0x6FA8F2

    func event(_ name: String, _ p: [String: Any]) -> AgentEvent? {
        switch name {
        case "UserPromptSubmit": return .prompt(p["prompt"] as? String)
        case "PreToolUse":
            let tool = p["tool_name"] as? String ?? "a tool"
            return .toolStart(id: p["tool_use_id"] as? String, activity: describeTool(tool, p["tool_input"] as? [String: Any] ?? [:]))
        case "PostToolUse": return .toolEnd(id: p["tool_use_id"] as? String)
        case "PermissionRequest":
            // Codex asks for approval with its own event, carrying the tool it wants to run.
            var message: String?
            if let tool = p["tool_name"] as? String {
                let what = describeTool(tool, p["tool_input"] as? [String: Any] ?? [:])
                message = "Wants your OK: \(what.prefix(1).lowercased() + what.dropFirst())"
            }
            return .needsYou(message: message, toolID: p["tool_use_id"] as? String, midTurnOnly: false)
        case "Stop": return .stop
        case "SessionEnd": return .end
        default: return nil
        }
    }

    func link(for r: SessionRecord) -> URL? {
        // The Codex app (inside the ChatGPT app) opens a thread from this link; a Codex hook's
        // session id is the thread id.
        guard r.hostApp == "com.openai.codex",
              let id = r.id?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        return URL(string: "codex://threads/\(id)")
    }
}
