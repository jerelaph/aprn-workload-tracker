#!/usr/bin/env bash
# Local dev server for testing the PWA.
#
# Why: service workers only register on https:// or localhost — not file://.
# This serves the directory on http://localhost:8080 so you can verify
# offline-mode, install prompts, and the manifest before deploying.
#
# Usage:
#   ./serve.sh              # serves on port 8080
#   ./serve.sh 3000         # custom port

set -euo pipefail
cd "$(dirname "$0")"

PORT="${1:-8080}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "✗ python3 not found. Install with:  brew install python"
  exit 1
fi

URL="http://localhost:$PORT/"

echo ""
echo "  Serving APRN Workload Tracker at:  $URL"
echo "  Service worker + PWA install will work on this URL."
echo "  Stop with Ctrl-C."
echo ""

# Try to open the browser, but don't fail if open isn't available.
( sleep 0.5; command -v open >/dev/null && open "$URL" >/dev/null 2>&1 || true ) &

python3 -m http.server "$PORT"
