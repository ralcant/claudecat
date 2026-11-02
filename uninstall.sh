#!/bin/bash
# Remove claudecat's hooks from ~/.claude/settings.json and stop the overlay.
set -euo pipefail
cd "$(dirname "$0")"

./bin/claudecat uninstall-hooks
./bin/claudecat quit || true
rm -rf ~/.claude-cat
