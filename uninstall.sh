#!/bin/bash
# Remove claudecat's hooks (Claude Code, and Codex if installed) and stop the overlay.
# Skins you made (~/.claude-cat/skins) are kept.
set -euo pipefail
cd "$(dirname "$0")"

./bin/claudecat uninstall-hooks
if [ -f ~/.codex/hooks.json ] && grep -q claudecat ~/.codex/hooks.json; then
  ./bin/claudecat uninstall-hooks --agent codex
fi
./bin/claudecat quit || true
rm -rf ~/.claude-cat/sessions ~/.claude-cat/preview
rm -f ~/.claude-cat/skin.json ~/.claude-cat/daemon.lock ~/.claude-cat/binary
if [ -d ~/.claude-cat/skins ]; then
  echo "Kept your skins in ~/.claude-cat/skins (delete the folder if you don't need them)."
else
  rm -rf ~/.claude-cat
fi
