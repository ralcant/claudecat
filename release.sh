#!/bin/bash
# Release a new version: ./release.sh 0.11.0
#
# Rebuilds bin/claudecat from the reviewed source on main, runs the checks, bumps the plugin
# version (Claude Code keeps users on the installed version until it changes), then commits,
# tags and pushes. Plugin users get it when their marketplace copy refreshes.
set -euo pipefail
cd "$(dirname "$0")"

version="${1:-}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Usage: ./release.sh <version>   (current: $(python3 -c "import json;print(json.load(open('.claude-plugin/plugin.json'))['version'])"))"
  exit 1
fi
[ "$(git branch --show-current)" = "main" ] || { echo "Switch to main first."; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "Commit or stash your changes first."; exit 1; }
git rev-parse -q --verify "refs/tags/v$version" >/dev/null && { echo "v$version already exists."; exit 1; }

echo "→ Pulling main"
git pull --ff-only

echo "→ Building"
./build.sh

echo "→ Checking"
./Tests/run-jitter.sh >/dev/null
if command -v claude >/dev/null; then claude plugin validate .; fi

echo "→ Releasing v$version"
python3 - "$version" <<'PY'
import json, sys
p = ".claude-plugin/plugin.json"
d = json.load(open(p))
d["version"] = sys.argv[1]
open(p, "w").write(json.dumps(d, indent=2) + "\n")
PY
git add .claude-plugin/plugin.json bin/claudecat
git commit -q -m "Release $version"
git tag "v$version"
git push -q origin main "v$version"
if command -v gh >/dev/null; then gh release create "v$version" --generate-notes --title "v$version" >/dev/null && echo "→ Created the GitHub release"; fi
echo "Released v$version."
