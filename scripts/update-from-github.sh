#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
git fetch origin main
REMOTE="$(git rev-parse origin/main)"
STAMP="$HOME/Library/Application Support/Dock Folder/installed-sha"
INSTALLED=""
if [[ -f "$STAMP" ]]; then
  INSTALLED="$(cat "$STAMP")"
fi
if [[ "$REMOTE" == "$INSTALLED" ]]; then
  echo "unchanged $REMOTE"
  exit 0
fi
git checkout -f -B main origin/main
bash "$ROOT/scripts/install-mac.sh"
mkdir -p "$(dirname "$STAMP")"
printf '%s\n' "$REMOTE" > "$STAMP"
open "$HOME/Applications/Dock Folder.app"
echo "installed $REMOTE"
