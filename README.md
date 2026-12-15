# claudecat

A cat that sits in the corner of your Mac while Claude Code (or Codex) works.

It shows which session is busy and what Claude is doing right now ("Editing upload.ts",
"Run upload tests"), perks up when Claude needs your OK, and yawns when the turn is done. In
between it behaves like a cat: it kneads, grooms, follows your cursor, dozes through long tasks,
leans into your hand when you pet it, and does not like having its tail touched.

![claudecat in action: working, petting, the session list, a permission prompt, the tail, and done](design/demo.gif)

**[Try the interactive demo](https://ralcant.github.io/claudecat/)**: pet the cat, switch between
Claude Code and Codex, try every skin, and see real cat photos turned into skins. Or
[watch the full video (MP4, 32 s)](https://github.com/ralcant/claudecat/raw/main/design/demo.mp4).

- [What it shows](#what-it-shows)
- [Install](#install)
- [Codex](#codex)
- [Using it](#using-it)
- [The cat's behaviors](#the-cats-behaviors)
- [Skins: make it look like your cat](#skins-make-it-look-like-your-cat)
- [How it works](#how-it-works)
- [Privacy](#privacy)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Development](#development)
- [Contributing](CONTRIBUTING.md)

## What it shows

| | |
|---|---|
| ![](design/snapshots/working.png) | **Working.** The card's title is always the session's title (as the app's sidebar shows it); the line under it is what Claude is doing right now, or the cat's own commentary, taken from each tool call. A `+1` means another session is busy too. |
| ![](design/snapshots/greeting.png) | **Just started.** Right after you send a prompt, the card shows the prompt. The cat greets you with a question-mark tail. |
| ![](design/snapshots/attention.png) | **Needs you.** Claude is waiting for a permission or an answer. The card says why; the cat's eyes go wide and a `!` bounces. |
| ![](design/snapshots/done.png) | **Done.** When the last busy session finishes, the cat yawns, shows a ✓, and slides away after 10 seconds. |

The name is the session title if you've set one with `/rename`, otherwise the project folder.
Claude Code doesn't pass its auto-generated session titles to hooks, so those can't be shown.

**Hover or click the `+N` to see every session.** When more than one session is busy, the card shows a
`+N` badge. Hover or click it and a panel opens above the card with each live session's full name, what
it's doing and how long it's been going, from Claude Code and Codex alike. Click any of them to
open it.

![The details panel listing three sessions](design/snapshots/details.png)

**Long names and statuses.** When the title or status line is cut off on the card, hover it to
see the full text.

![The tooltip with a full title and status](design/snapshots/tooltip.png)

**Click the card to jump to that session.** Drag it to move it. Right-click it to send the cat away for that session. If you stop a turn, or it ends on an error (a usage limit, an outage), the cat leaves on its own.

| Where the session runs | What a click does |
|---|---|
| Claude desktop app (Code tab) | Opens that exact session |
| Codex in the ChatGPT app | Opens that exact Codex thread |
| Terminal or iTerm2 | Brings the app forward and selects the tab running the session. The first time, macOS asks to allow controlling Terminal/iTerm2 |
| VS Code, Cursor, other terminals | Brings the app forward (it can't pick the tab) |

**Several sessions at once.** There is one cat. It shows the session that matters most: one
waiting for you beats one that's working, and among equals the most recently active wins. The
`+N` badge counts the other busy sessions. The cat leaves only when all of them are finished.

**Where it works.** Claude Code in the terminal, the Claude desktop app's Code tab, and the IDE
extensions: anything that runs Claude Code on your Mac. Codex CLI and the Codex app too (see
[Codex](#codex)). It can't show up for claude.ai chat or
for cloud and SSH sessions, because those don't run anything on your Mac.

## Install

Requires macOS 14 (Sonoma) or later, on Apple silicon or Intel.

### As a Claude Code plugin (recommended)

Inside Claude Code:

```
/plugin marketplace add ralcant/claudecat
/plugin install claudecat@claudecat
```

The plugin brings its own hooks and a prebuilt binary, so there's nothing to compile and no
settings to edit. Send a prompt in a new session and the cat appears.

### From source

```bash
git clone https://github.com/ralcant/claudecat.git
cd claudecat
./install.sh
```

This builds the binary (needs the Xcode Command Line Tools: `xcode-select --install`) and adds
the hooks to `~/.claude/settings.json`, after saving a backup to
`~/.claude/settings.json.claudecat-backup`.

Use one method, not both, or every hook will run twice.

## Codex

The same cat works for [Codex](https://developers.openai.com/codex), the CLI and the desktop
app. The card's "working" color tells the agents apart: warm orange for Claude Code, blue for
Codex. Claude Code and Codex sessions can run side by side under one cat.

![A Codex session waiting for approval](design/snapshots/codex.png)

Codex doesn't install hooks from plugins, so set it up with one command (from a clone of this
repo, or with the binary that the Claude Code plugin installed):

```bash
claudecat install-hooks --agent codex
```

This adds claudecat's hooks to `~/.codex/hooks.json` (a backup is saved next to it), keeping any
hooks you already have. Then open Codex and run `/hooks` once to review and trust them: Codex
skips hooks until you do. Remove them with `claudecat uninstall-hooks --agent codex`.

What's different from Claude Code:

- **Needs you** comes from Codex's `PermissionRequest` event, and the card says what Codex wants
  to run ("Wants your OK: running npm run build").
- File edits show the file from the patch Codex applies ("Editing app.css").
- The card's name is the project folder; Codex doesn't pass session titles to hooks.
- Codex cloud tasks run elsewhere, so they can't show the cat.

## Using it

There's nothing to start: Claude Code launches the cat on your first prompt, and it quits by
itself after 30 minutes with nothing to do.

```bash
claudecat demo        # see every state once, with two fake sessions, no Claude needed
claudecat open        # jump to the most recently active session, like clicking the card
claudecat skin        # list skins and show the current one
claudecat quit        # stop the overlay now
```

With the plugin, `claudecat` is at `~/.claude/plugins/…/claudecat/bin/claudecat`; inside Claude
Code you can also just ask Claude to run it. From source, it's `./bin/claudecat`.

Click the card to go to its session; drag it to move it (it returns to the corner the next
time it appears).

## The cat's behaviors

Everything is drawn in code from about 40 vector shapes. Each behavior just moves a few numbers
(eyelids, pupils, each ear's angle, paw lifts, the tail's curve), and every number eases toward
its target, so nothing snaps.

| Behavior | When | |
|---|---|---|
| Kneading | While Claude works | ![](design/snapshots/working.png) |
| Petting: leans into your hand, eyes `^ ^`, purrs, hearts | Stroke its head or body with the cursor | ![](design/snapshots/petting.png) |
| Tail touched: a warning twitch, then ears flat, a glare and a puffed tail whipped away | Rest the cursor on its tail for a moment; just passing over it does nothing | ![](design/snapshots/annoyed.png) |
| Paw pulled away | Sometimes, when the cursor lands on one of its front paws | ![](design/snapshots/paw.png) |
| Grooming a paw | Now and then while idle | ![](design/snapshots/grooming.png) |
| Following the cursor with its eyes | Whenever the cursor moves, anywhere on screen | ![](design/snapshots/looking.png) |
| Hunting: dilated pupils, butt wiggle, chattering | The cursor keeps darting around close by | ![](design/snapshots/hunting.png) |
| Dozing, with drifting z's | A long task and nobody around for 40 seconds | ![](design/snapshots/sleepy.png) |

It also looks around, slow-blinks, twitches and swivels its ears, tilts its head, flicks its
tail and yawns, every few seconds at random.

## Skins: make it look like your cat

A skin is one JSON file with the cat's colors, any patches (calico, tortie, spotted), and, if you
like, everything it says. Eight are built in:

| `tabby` (default) | `ginger` | `tuxedo` | `void` |
|---|---|---|---|
| <img src="design/skins/tabby.png" width="200"> | <img src="design/skins/ginger.png" width="200"> | <img src="design/skins/tuxedo.png" width="200"> | <img src="design/skins/void.png" width="200"> |
| **`grey`** | **`calico`** | **`tortie`** | **`cow`** |
| <img src="design/skins/grey.png" width="200"> | <img src="design/skins/calico.png" width="200"> | <img src="design/skins/tortie.png" width="200"> | <img src="design/skins/cow.png" width="200"> |

```bash
claudecat skin calico     # switch to a built-in
claudecat skin reset      # back to the tabby
```

**Make one of your own cat.** Take one to three photos of your cat, then either:

- with the plugin, run `/claudecat:skin` in Claude Code and attach the photos; Claude writes the
  skin, switches to it and checks a preview against your photos; or
- in any Claude chat (claude.ai, desktop, mobile), attach the photos and paste the prompt from
  [SKINS.md](SKINS.md#2-with-any-claude-chat-claudeai-the-desktop-app-the-mobile-app). Save
  the JSON it returns and run `claudecat skin mochi.json`.

Here are four real photos run through that prompt, and the cats they became:

| <img src="design/examples/mango.jpg" width="150"> | <img src="design/examples/oreo.jpg" width="150"> | <img src="design/examples/smokey.jpg" width="150"> | <img src="design/examples/patches.jpg" width="150"> |
|---|---|---|---|
| <img src="design/examples/mango/working.png" width="200"> | <img src="design/examples/oreo/working.png" width="200"> | <img src="design/examples/smokey/working.png" width="200"> | <img src="design/examples/patches/working.png" width="200"> |
| [Mango](design/examples/mango.json): orange tabby | [Oreo](design/examples/oreo.json): tuxedo | [Smokey](design/examples/smokey.json): grey, amber eyes | [Patches](design/examples/patches.json): calico, with patches |

The cat updates within a second. To share your cat, send the file. [SKINS.md](SKINS.md) has the
full guide, the prompt, every field and the patch spots. Photo credits are in
[design/examples/CREDITS.md](design/examples/CREDITS.md).

## How it works

```
Claude Code / Codex ── hook event ──▶ claudecat hook ──▶ ~/.claude-cat/sessions/<session>.json
                                     │
                                     └─ starts the overlay if it isn't running
                                                │
claudecat run (the overlay) ◀── reads every 0.25 s ──┘
```

`claudecat` is one Swift binary with no app bundle, no network access, and no special
permissions. It plays two roles:

- **`claudecat hook`** is what Claude Code (or Codex, with `--agent codex`) runs on each event. It reads the event from stdin,
  updates that session's small JSON file, and starts the overlay if needed. It takes a few
  milliseconds.
- **`claudecat run`** is the overlay: a borderless, non-activating panel in the bottom-right
  corner. It never takes keyboard focus, shows on every Space and over full-screen apps, and
  quits after 30 idle minutes.

| Hook event | What the cat does |
|---|---|
| `UserPromptSubmit` | Session is working; the card shows your prompt |
| `PreToolUse` | Card shows what the tool is doing ("Editing upload.ts") |
| `PostToolUse` | Back to working after you approve a permission |
| `Notification` (permission, question) | Needs you, with the reason. Codex sends `PermissionRequest` instead |
| `Stop` | Done for this session |
| `SessionEnd` | Forgets the session |

## Privacy

Everything stays on your Mac. claudecat makes no network requests. Per session it keeps the
project folder name, which app and terminal tab it runs in, the first line of your latest prompt (up to 120 characters), and a short
description of the current tool call, in `~/.claude-cat/sessions/`. Each file is deleted 10
seconds after the session's turn ends, when the session closes, or after 6 hours at most.

## Troubleshooting

**The cat doesn't appear.** Start a new Claude Code session; existing sessions may not have
loaded the hooks. Then check the overlay itself with `claudecat demo`. If the demo works but
Claude Code doesn't trigger it, check the hooks are installed: `/plugin` should list claudecat
as enabled, or, for source installs, `~/.claude/settings.json` should contain `claudecat hook`.

**The cat stays after everything's finished.** A session probably crashed without ending. Run
`rm ~/.claude-cat/sessions/*` and it leaves within a second.

**Everything happens twice.** You have both the plugin and the source install. Remove one:
`./bin/claudecat uninstall-hooks` removes the source-install hooks.

**"Claude needs you" never shows.** It relies on Claude Code's `Notification` hook. If your
version doesn't send it for permission prompts, the cat keeps showing "working" while it waits.

**Nothing happens in Codex.** Codex skips hooks until you trust them: run `/hooks` in the Codex
CLI, or Review hooks in the app (the hooks are listed as "Hook 1" to "Hook 6"; Codex has no way
to name them). Codex asks again whenever the hooks change.

**Clicking the card doesn't open the session.** `~/.claude-cat/last-click.txt` records what the
last click did. If it didn't change when you clicked, the click didn't reach the card. If it says
"nothing to open", the session started before claudecat recorded its app; it will work for the
next prompt.

**macOS blocks the binary.** That only happens to files downloaded with a browser. Clear the flag
with `xattr -d com.apple.quarantine bin/claudecat`, or build from source.

## Uninstall

Plugin: run `/plugin`, uninstall claudecat, then `rm -rf ~/.claude-cat`.

From source: `./uninstall.sh` removes the hooks (Claude Code and Codex), stops the overlay and
deletes claudecat's files in `~/.claude-cat`, keeping any skins you made in
`~/.claude-cat/skins`.

Codex only: `claudecat uninstall-hooks --agent codex`.

## Development

```bash
./build.sh                                  # universal binary in bin/
./bin/claudecat demo                        # every state once
./bin/claudecat snapshot design/snapshots   # re-render the README images
./Tests/run-jitter.sh                       # check no animation shakes
./Tools/make-demo.sh                        # re-render design/demo.mp4 and demo.gif (needs ffmpeg)
claude plugin validate .
```

| Path | What's in it |
|---|---|
| `Sources/Agents.swift` | One adapter per agent (Claude Code, Codex): hook config, events, links |
| `Sources/Hooks.swift` | Shared: hook events to session state; tool calls to "Editing upload.ts"; installing hooks |
| `Sources/State.swift` | Session files and starting the overlay |
| `Sources/Host.swift` | Finding a session's app and terminal tab; opening it on click |
| `Sources/Brain.swift` | Behavior: idle actions, petting, tail, hunting, dozing |
| `Sources/Draw.swift` | The cat drawing |
| `Sources/Overlay.swift` | The panel and card |
| `Sources/Details.swift` | The panel above the card: every session (from `+N`), or a cut-off title in full |
| `Sources/Skin.swift` | Skins and the built-in ones |
| `Sources/main.swift` | Command line, demo and snapshots |
| `hooks/hooks.json`, `.claude-plugin/` | Plugin and marketplace manifests |
| `commands/skin.md` | The `/claudecat:skin` command |
| `design/preview.html` | Interactive browser preview, with the behavior code ported to JavaScript |
| `Tests/jitter.swift` | Runs the behavior code for minutes at 60 fps and flags anything that shakes |
| `Tools/demo/main.swift` | The demo video: the app's own views in a scripted mock desktop |

`Brain.swift` and `Draw.swift` are mirrored in `design/preview.html`. Change both together.

**Adding another agent.** Any tool with Claude Code–style command hooks can be supported by one
adapter in `Sources/Agents.swift`: say where its hooks file lives and which events to register,
map its payloads to the shared events (prompt, tool start, tool end, needs you, stop, end), and
optionally give a link that opens a session in its app. List it in `allAgents`, and
`claudecat install-hooks --agent <id>` works for it.

Set `CLAUDECAT_DEBUG=/tmp/frames.txt` when running `claudecat run` to log frame times.

**Contributing.** Pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). The one
rule: pull requests change source only, never `bin/claudecat`, which plugin users run directly.
CI builds and tests every pull request and rejects ones that touch `bin/`.

**Releasing.** `./release.sh 0.11.0` pulls `main`, rebuilds `bin/claudecat` from the reviewed
source, runs the checks, bumps the plugin version (Claude Code keeps users on the installed
version until it changes), commits, tags, pushes and creates a GitHub release. Users get it once
their copy of the marketplace refreshes: `claude plugin marketplace update claudecat` from a
terminal, or the update option for the marketplace in `/plugin`.

## License

MIT. See [LICENSE](LICENSE).
