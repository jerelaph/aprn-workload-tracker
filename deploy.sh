#!/usr/bin/env bash
# One-command deploy to GitHub Pages.
#
# First run:
#   ./deploy.sh                       # uses default repo name "aprn-workload-tracker"
#   ./deploy.sh my-repo-name          # override repo name
#   ./deploy.sh my-repo --org umpnc   # publish under an organization
#
# Subsequent runs: just commits + pushes. The script is re-runnable.
#
# Requirements:
#   - gh CLI installed and authenticated (`brew install gh && gh auth login`)
#   - git installed
#
# What it does:
#   1. git init (if needed) + .gitignore
#   2. Creates the GitHub repo (if it doesn't exist)
#   3. Commits all files
#   4. Pushes to main
#   5. Enables GitHub Pages on main branch / root
#   6. Prints the live URL

set -euo pipefail

REPO_NAME="${1:-aprn-workload-tracker}"
ORG=""
VISIBILITY="public"   # change to "private" if desired — note: GH Pages on private repos requires GitHub Pro/Team

# Parse flags
shift || true
while [[ $# -gt 0 ]]; do
  case "$1" in
    --org)     ORG="$2"; shift 2 ;;
    --private) VISIBILITY="private"; shift ;;
    --public)  VISIBILITY="public"; shift ;;
    *) echo "Unknown flag: $1" >&2; exit 1 ;;
  esac
done

cd "$(dirname "$0")"

# --- preflight checks ------------------------------------------------------
if ! command -v gh >/dev/null 2>&1; then
  echo "✗ The GitHub CLI ('gh') is not installed."
  echo "  Install with:  brew install gh"
  echo "  Then run:      gh auth login"
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "✗ Not logged in to GitHub. Run:  gh auth login"
  exit 1
fi

if ! command -v git >/dev/null 2>&1; then
  echo "✗ git is not installed. Install Xcode Command Line Tools:  xcode-select --install"
  exit 1
fi

# --- .gitignore ------------------------------------------------------------
if [[ ! -f .gitignore ]]; then
  cat > .gitignore <<'EOF'
# Build artifacts
_build_*.py
__pycache__/
*.pyc

# OS noise
.DS_Store
Thumbs.db

# Editor noise
.vscode/
.idea/
*.swp

# Local backups the user might generate
aprn-workload-backup_*.json
EOF
  echo "✓ Wrote .gitignore"
fi

# --- git init --------------------------------------------------------------
if [[ ! -d .git ]]; then
  git init >/dev/null
  # `git init -b main` requires git 2.28+; Apple ships 2.24. Set HEAD manually.
  git symbolic-ref HEAD refs/heads/main 2>/dev/null || true
  echo "✓ Initialized git repo"
fi

# Ensure main branch (works on all git versions)
git symbolic-ref HEAD refs/heads/main 2>/dev/null || git branch -M main 2>/dev/null || true

# --- create or detect remote ----------------------------------------------
if ! git remote get-url origin >/dev/null 2>&1; then
  TARGET="$REPO_NAME"
  if [[ -n "$ORG" ]]; then TARGET="$ORG/$REPO_NAME"; fi

  # Check if the repo already exists on GitHub
  if gh repo view "$TARGET" >/dev/null 2>&1; then
    echo "✓ Repo $TARGET already exists on GitHub — wiring up as origin"
    URL=$(gh repo view "$TARGET" --json sshUrl --jq '.sshUrl')
    git remote add origin "$URL"
  else
    echo "→ Creating GitHub repo $TARGET ($VISIBILITY)"
    gh repo create "$TARGET" --"$VISIBILITY" --source=. --remote=origin --description "Personal time tracker for UMPNC workload review (APRN edition)." --disable-wiki
  fi
fi

# --- commit + push ---------------------------------------------------------
git add -A
if git diff --cached --quiet; then
  echo "• Nothing to commit."
else
  STAMP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  git commit -m "deploy: $STAMP" >/dev/null
  echo "✓ Committed changes"
fi

git push -u origin main
echo "✓ Pushed to origin/main"

# --- enable GitHub Pages ---------------------------------------------------
OWNER=$(gh repo view --json owner --jq '.owner.login')
NAME=$(gh repo view --json name --jq '.name')

echo "→ Enabling GitHub Pages (main branch, root)"
# `gh api` returns 409 if Pages is already configured — fine.
gh api -X POST "repos/$OWNER/$NAME/pages" -f source[branch]=main -f source[path]=/ 2>/dev/null \
  || gh api -X PUT "repos/$OWNER/$NAME/pages" -f source[branch]=main -f source[path]=/ 2>/dev/null \
  || true

# Wait briefly then fetch the published URL
sleep 2
URL=$(gh api "repos/$OWNER/$NAME/pages" --jq '.html_url' 2>/dev/null || echo "")
if [[ -z "$URL" ]]; then
  URL="https://${OWNER}.github.io/${NAME}/"
fi

echo ""
echo "──────────────────────────────────────────────────────────────"
echo "  Deployed."
echo "  Live URL (allow ~1 minute for first publish): $URL"
echo "  Repo: https://github.com/$OWNER/$NAME"
echo "──────────────────────────────────────────────────────────────"
echo ""
echo "To redeploy after changes: just run ./deploy.sh again."
