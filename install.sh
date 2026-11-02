#!/bin/bash
# For installs without the Claude Code plugin: build claudecat and register its hooks in
# ~/.claude/settings.json (a backup is written to ~/.claude/settings.json.claudecat-backup).
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
./bin/claudecat install-hooks
echo
echo "Done. Send a prompt in Claude Code (terminal or desktop app) and the cat shows up."
echo "Try it now without Claude:  ./bin/claudecat demo"
