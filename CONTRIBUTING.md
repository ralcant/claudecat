# Contributing to claudecat

Thanks for helping! Bug fixes, new cat behaviors, skins, support for more agents and docs
improvements are all welcome.

## The one rule: don't change `bin/claudecat`

Plugin users run `bin/claudecat` straight from this repository, and a compiled binary can't be
reviewed. So pull requests change **source only**; the maintainer rebuilds the binary from the
reviewed source when releasing. CI fails any pull request from a contributor that touches `bin/`.

When you build locally, `./build.sh` rewrites `bin/claudecat`. Before committing, put it back:

```bash
git checkout -- bin/claudecat
```

## Setup

You need macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/<you>/claudecat.git
cd claudecat
./build.sh                    # builds bin/claudecat
./bin/claudecat demo          # every state once, no Claude needed
./Tests/run-jitter.sh         # checks no animation shakes
```

To try your build with Claude Code, point the hooks at it with `./bin/claudecat install-hooks`
(and `./bin/claudecat uninstall-hooks` afterwards). If you also have the plugin installed, disable
it in `/plugin` while testing, or every event runs twice.

## Where things are

| You want to change | Look in |
|---|---|
| What the card shows for a hook event | `Sources/Hooks.swift` |
| Support for another agent | `Sources/Agents.swift`: one adapter, listed in `allAgents` |
| How the cat behaves | `Sources/Brain.swift` |
| How the cat looks | `Sources/Draw.swift` |
| The card, panel and tooltip | `Sources/Overlay.swift`, `Sources/Details.swift` |
| Skins and built-ins | `Sources/Skin.swift`, `SKINS.md` |
| Clicking through to a session | `Sources/Host.swift` |

`Brain.swift` and `Draw.swift` are mirrored in `design/preview.html` (the interactive demo). If you
change how the cat behaves or looks, please update both, or say so in the pull request and the
maintainer will port it.

## Before you open a pull request

- `./build.sh` and `./Tests/run-jitter.sh` pass.
- If you changed anything visible, re-render the images: `./bin/claudecat snapshot design/snapshots`
  (and include before/after screenshots in the pull request).
- Docs are updated if behavior changed (README, SKINS.md).
- `bin/claudecat` is not in the diff.

CI runs the build, the behavior check, a hook round-trip and the plugin validator on every pull
request. GitHub asks the maintainer to approve CI runs for first-time contributors.

`main` is protected: it changes only through pull requests with both CI checks passing
(`build-and-test` and `binary-guard`), and it can't be force-pushed or deleted. Only the
maintainer can bypass this, for releases.

## Sharing a skin

Made a skin you like? Open a pull request adding it to `design/examples/` (the JSON, and a photo
only if you took it yourself or it's freely licensed, with credit in
`design/examples/CREDITS.md`), or post the JSON in an issue.

## Releasing (maintainer)

```bash
./release.sh 0.11.0
```

Pulls `main`, rebuilds `bin/claudecat`, runs the checks, bumps the plugin version, commits, tags,
pushes and creates a GitHub release.
