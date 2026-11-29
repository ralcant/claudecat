// Skins: one JSON file that sets the cat's colours and everything it says.
// Every field is optional; anything missing falls back to the default tabby.
// The schema is documented in SKINS.md.

import Foundation
import SwiftUI

struct SkinFile: Codable {
    var name: String?
    var pattern: String?              // "tabby" (stripes) or "solid"
    var colors: Colors?
    var text: Words?

    struct Colors: Codable {
        var fur, stripe, cream, paws, ears, nose, eyes, outline, whiskers: String?
    }

    struct Words: Codable {
        var working: [String]?        // shown while Claude thinks without using a tool
        var needsYou: String?         // fallback when Claude Code gives no reason
        var done: [String]?
        var petting: [String]?
        var annoyed: [String]?        // somebody touched the tail
        var sleepy: [String]?         // long task, nobody around
    }
}

struct Look {
    var fur, stripe, cream, paw, earInner, nose, iris, irisRim, ink, whisker: Color
    var stripes: Bool
    let pupil = Color(hex: 0x17120E)
    let blush = Color(hex: 0xF0A0A0)
}

struct Words {
    var working = [
        "Kneading your tokens…", "Making biscuits…", "Batting at the stack trace…",
        "Knocking bugs off the table…", "Chasing a stray semicolon…", "Grooming the diff…",
        "Herding subprocesses…", "Sitting on the keyboard… jk",
    ]
    var needsYou = "Waiting for your OK…"
    var done = ["Purrfect. Back to you.", "All yours. I'll be on the windowsill.", "Done. Nap time?"]
    var petting = ["prrrrr… right there", "more, please", "*slow blink*"]
    var annoyed = ["Hey! Not the tail.", "Hsss. Paws off.", "Rude."]
    var sleepy = ["Resting my eyes…", "Still here. Mostly.", "zzz… Claude's still on it"]
}

struct Skin {
    var name = "Tabby"
    var look: Look
    var words = Words()

    static let fallback = Skin(file: builtinSkins["tabby"]!)

    init(file: SkinFile) {
        var look = Skin.fallbackLook
        let c = file.colors
        func col(_ s: String?, _ d: Color) -> Color { s.flatMap { Color(hexString: $0) } ?? d }
        look.fur = col(c?.fur, look.fur)
        look.stripe = col(c?.stripe, look.stripe)
        look.cream = col(c?.cream, look.cream)
        look.paw = col(c?.paws, look.paw)
        look.earInner = col(c?.ears, look.earInner)
        look.nose = col(c?.nose, look.nose)
        if let e = c?.eyes.flatMap({ Color(hexString: $0) }) {
            look.iris = e
            look.irisRim = Color(hexString: c!.eyes!, darken: 0.3) ?? e
        }
        look.ink = col(c?.outline, look.ink)
        look.whisker = col(c?.whiskers, look.whisker)
        look.stripes = (file.pattern ?? "tabby") != "solid"
        self.look = look
        self.name = file.name ?? "Tabby"
        let w = file.text
        func list(_ v: [String]?, _ d: [String]) -> [String] { (v?.isEmpty == false) ? v! : d }
        words.working = list(w?.working, words.working)
        words.needsYou = w?.needsYou ?? words.needsYou
        words.done = list(w?.done, words.done)
        words.petting = list(w?.petting, words.petting)
        words.annoyed = list(w?.annoyed, words.annoyed)
        words.sleepy = list(w?.sleepy, words.sleepy)
    }

    static let fallbackLook = Look(
        fur: Color(hex: 0xA48C70), stripe: Color(hex: 0x4E4034), cream: Color(hex: 0xEAE0D0),
        paw: Color(hex: 0xB8A387), earInner: Color(hex: 0xE3AA9B), nose: Color(hex: 0xCC8270),
        iris: Color(hex: 0xC9BE5E), irisRim: Color(hex: 0x8C8536), ink: Color(hex: 0x2B221B),
        whisker: Color.white.opacity(0.75), stripes: true)

    /// The active skin: ~/.claude-cat/skin.json, else the default tabby.
    static func load() -> Skin {
        guard let data = try? Data(contentsOf: skinURL),
              let file = try? JSONDecoder().decode(SkinFile.self, from: data) else { return .fallback }
        return Skin(file: file)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    init?(hexString: String, darken: Double = 0) {
        let s = hexString.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        let k = 1 - darken
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255 * k,
                  green: Double((v >> 8) & 0xFF) / 255 * k,
                  blue: Double(v & 0xFF) / 255 * k)
    }
}

// MARK: - Built-in skins

let builtinSkinJSON: [String: String] = [
    "tabby": #"""
    {"name": "Tabby", "pattern": "tabby",
     "colors": {"fur": "#A48C70", "stripe": "#4E4034", "cream": "#EAE0D0", "paws": "#B8A387",
                "ears": "#E3AA9B", "nose": "#CC8270", "eyes": "#C9BE5E", "outline": "#2B221B"}}
    """#,
    "ginger": #"""
    {"name": "Ginger", "pattern": "tabby",
     "colors": {"fur": "#E9A46A", "stripe": "#B8662F", "cream": "#FBE7D2", "paws": "#F1BC8C",
                "ears": "#F2A9A0", "nose": "#E58C86", "eyes": "#9CC36A", "outline": "#3B2519"}}
    """#,
    "tuxedo": #"""
    {"name": "Tuxedo", "pattern": "solid",
     "colors": {"fur": "#2A2626", "cream": "#F4F1EC", "paws": "#F4F1EC", "ears": "#D99A92",
                "nose": "#D9908A", "eyes": "#A9C95A", "outline": "#0E0C0C"}}
    """#,
    "void": #"""
    {"name": "Void", "pattern": "solid",
     "colors": {"fur": "#26221F", "cream": "#322D29", "paws": "#2E2925", "ears": "#6E4A47",
                "nose": "#4A3A38", "eyes": "#E8B83A", "outline": "#6B625B"},
     "text": {"done": ["The void approves.", "Done. Back into the shadows."]}}
    """#,
    "grey": #"""
    {"name": "Grey", "pattern": "solid",
     "colors": {"fur": "#8E949C", "cream": "#C3C8CE", "paws": "#A5AAB1", "ears": "#C9A4A0",
                "nose": "#9C8A8E", "eyes": "#8DC07A", "outline": "#23262A"}}
    """#,
]

let builtinSkins: [String: SkinFile] = builtinSkinJSON.compactMapValues {
    try? JSONDecoder().decode(SkinFile.self, from: Data($0.utf8))
}

// MARK: - `claudecat skin`

func skinCommand(_ args: [String]) {
    guard let arg = args.first else {
        let current = (try? JSONDecoder().decode(SkinFile.self, from: Data(contentsOf: skinURL)))?.name ?? "Tabby"
        print("Current skin: \(current)\n")
        print("Built-in skins: \(builtinSkinJSON.keys.sorted().joined(separator: ", "))")
        print("Use one:        claudecat skin ginger")
        print("Use your own:   claudecat skin ~/Downloads/mochi.json   (or a .zip containing one)")
        print("Back to default: claudecat skin reset")
        return
    }
    ensureDirs()
    if arg == "reset" {
        try? FileManager.default.removeItem(at: skinURL)
        print("Back to the default tabby.")
        return
    }
    var data: Data
    if let json = builtinSkinJSON[arg.lowercased()] {
        data = Data(json.utf8)
    } else {
        var url = URL(fileURLWithPath: (arg as NSString).expandingTildeInPath)
        if url.pathExtension.lowercased() == "zip" {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("claudecat-skin-\(getpid())")
            defer { try? FileManager.default.removeItem(at: tmp) }
            func fail(_ m: String) -> Never { try? FileManager.default.removeItem(at: tmp); claudecat.fail(m) }
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-x", "-k", url.path, tmp.path]
            unzip.standardError = FileHandle.nullDevice
            guard (try? unzip.run()) != nil else { fail("Can't open \(url.lastPathComponent).") }
            unzip.waitUntilExit()
            guard unzip.terminationStatus == 0 else { fail("Can't open \(url.lastPathComponent): it isn't a valid zip.") }
            let found = FileManager.default.enumerator(at: tmp, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }
                .first { $0.pathExtension == "json" && !$0.path.contains("__MACOSX") }
            guard let found else { fail("No .json skin found inside \(url.lastPathComponent).") }
            url = found
        }
        guard let d = try? Data(contentsOf: url) else { fail("Can't read \(url.path).") }
        data = d
    }
    do {
        let file = try JSONDecoder().decode(SkinFile.self, from: data)
        try data.write(to: skinURL, options: .atomic)
        print("Now using “\(file.name ?? "Unnamed")”. Run `claudecat demo` to see it.")
    } catch {
        fail("That doesn't look like a claudecat skin: \(error.localizedDescription)\nSee SKINS.md for the format.")
    }
}

func fail(_ message: String) -> Never {
    fputs("claudecat: \(message)\n", stderr)
    exit(1)
}
