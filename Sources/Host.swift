// Where a session lives (which app, which terminal tab), so clicking the card can take you there.

import AppKit
import Darwin

struct Host {
    var pid: Int32?
    var bundleID: String?
    var tty: String?             // "/dev/ttys003" when the session runs in a terminal
    var desktopSession: String?  // the Claude desktop app's own session id ("local_…")

    /// Called from a hook process: walk up the process tree from Claude Code to the first
    /// regular app (Terminal, iTerm2, VS Code, the Claude app…) and note the terminal, if any.
    static func current() -> Host {
        var host = Host()
        if let id = ProcessInfo.processInfo.environment["CLAUDE_CODE_HOST_SESSION_ID"], id.hasPrefix("local_") {
            host.desktopSession = id
        }
        var pid = getppid()
        for _ in 0..<16 {
            guard pid > 1 else { break }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { break }
            if host.tty == nil, info.e_tdev != UInt32.max, let name = devname(dev_t(bitPattern: info.e_tdev), S_IFCHR) {
                host.tty = "/dev/" + String(cString: name)
            }
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
                host.pid = pid
                host.bundleID = app.bundleIdentifier
                break
            }
            pid = pid_t(info.pbi_ppid)
        }
        return host
    }
}

/// Bring the session's app forward, and pick the exact session where the app allows it.
@MainActor func openSession(_ r: SessionRecord) {
    let app = r.hostPID.flatMap { NSRunningApplication(processIdentifier: $0) }
        ?? r.hostApp.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }
    let appURL = app?.bundleURL ?? r.hostApp.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    var did: [String] = []

    // Since macOS 14 a background app can't just `activate()` another one, and the overlay is
    // always in the background. Asking Launch Services to open the app does bring it forward.
    if let appURL {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        did.append("opened \(appURL.lastPathComponent)")
    }

    // The Claude desktop app can then switch to the exact Code session from a link.
    if let id = r.desktopSession, let url = URL(string: "claude://code/continue?session=\(id)") {
        NSWorkspace.shared.open(url)
        did.append("sent \(url.absoluteString)")
    }
    // The Codex app (inside ChatGPT) opens a thread from a link; a Codex hook's session id is the thread id.
    if r.agent == "codex", let id = r.id?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
       r.hostApp == "com.openai.codex", let url = URL(string: "codex://threads/\(id)") {
        NSWorkspace.shared.open(url)
        did.append("sent \(url.absoluteString)")
    }
    defer { noteClick(r, did) }
    if r.desktopSession != nil || did.contains(where: { $0.hasPrefix("sent codex://") }) { return }

    // Terminal and iTerm2 can select the tab running the session by its tty.
    guard let tty = r.tty, let bundle = r.hostApp ?? app?.bundleIdentifier else { return }
    let script: String
    switch bundle {
    case "com.apple.Terminal":
        script = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    if tty of t is "\(tty)" then
                        set selected of t to true
                        set index of w to 1
                        activate
                        return
                    end if
                end repeat
            end repeat
        end tell
        """
    case "com.googlecode.iterm2":
        script = """
        tell application "iTerm2"
            repeat with w in windows
                repeat with t in tabs of w
                    repeat with s in sessions of t
                        if tty of s is "\(tty)" then
                            select w
                            select t
                            select s
                            activate
                            return
                        end if
                    end repeat
                end repeat
            end repeat
        end tell
        """
    default:
        return
    }
    var error: NSDictionary?
    NSAppleScript(source: script)?.executeAndReturnError(&error)
    did.append(error == nil ? "selected tab \(tty)" : "couldn't select tab \(tty): \(error?["NSAppleScriptErrorMessage"] ?? "")")
}

/// What the last click did, for troubleshooting: ~/.claude-cat/last-click.txt
@MainActor func noteClick(_ r: SessionRecord, _ did: [String]) {
    let line = "\(Date()) \(r.label) [\(r.agent ?? "claude")] app=\(r.hostApp ?? "unknown"): \(did.isEmpty ? "nothing to open (no app recorded)" : did.joined(separator: "; "))\n"
    try? line.write(to: baseDir.appendingPathComponent("last-click.txt"), atomically: true, encoding: .utf8)
}
