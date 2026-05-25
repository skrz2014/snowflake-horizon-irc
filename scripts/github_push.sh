#!/usr/bin/env bash
# =============================================================================
# github_push.sh — Initialize git repo and push to github.com/skrz2014
# Usage: ./github_push.sh <repo-name>
#
# Prerequisites:
#   gh CLI installed and authenticated  (brew install gh && gh auth login)
#   OR set GITHUB_TOKEN env var for non-interactive use
#
# Example:
#   ./github_push.sh snowflake-horizon-irc
# =============================================================================
set -euo pipefail

BOLD="\033[1m"; RESET="\033[0m"; GREEN="\033[32m"; YELLOW="\033[33m"; RED="\033[31m"
log()   { echo -e "${BOLD}[github]${RESET} $*"; }
ok()    { echo -e "${GREEN}✔${RESET}  $*"; }
warn()  { echo -e "${YELLOW}⚠${RESET}  $*"; }
error() { echo -e "${RED}✖${RESET}  $*" >&2; exit 1; }

REPO_NAME="${1:-snowflake-horizon-irc}"
GITHUB_USER="skrz2014"

# ── Preflight ─────────────────────────────────────────────────────────────────
command -v git >/dev/null 2>&1 || error "git not found"
command -v gh  >/dev/null 2>&1 || error "GitHub CLI (gh) not found. Install: brew install gh"

gh auth status >/dev/null 2>&1 || error "Not authenticated with gh. Run: gh auth login"
ok "GitHub CLI authenticated"

# ── Init local repo ───────────────────────────────────────────────────────────
log "Initialising git repository..."
git init
git add .
git commit -m "feat: one-shot Snowflake Horizon IRC deployment

- sql/01_setup.sql       — database, schemas, Iceberg tables, RBAC, service users
- sql/02_verify_spark_writes.sql — post-Spark write verification
- sql/03_token_rotation.sql      — PAT rotation runbook
- sql/04_teardown.sql            — full teardown
- spark/spark_horizon_irc.py     — PySpark read/write demo
- scripts/deploy.sh              — one-shot deploy script
- .github/workflows/rotate_pats.yml — monthly PAT rotation via Actions"
ok "Local commit created"

# ── Create GitHub repo ────────────────────────────────────────────────────────
log "Creating GitHub repository: ${GITHUB_USER}/${REPO_NAME}..."

gh repo create "${GITHUB_USER}/${REPO_NAME}" \
  --public \
  --description "Connect Apache Spark to Snowflake Iceberg tables via Horizon IRC — no cloud bucket required" \
  --source . \
  --remote origin \
  --push

ok "Repository created and pushed"

REPO_URL="https://github.com/${GITHUB_USER}/${REPO_NAME}"
echo ""
echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
echo -e "${GREEN}${BOLD}  Pushed to GitHub!                                            ${RESET}"
echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
echo ""
echo "  Repository : $REPO_URL"
echo ""
echo "  Next steps :"
echo "  1. Add GitHub secrets (Settings → Secrets → Actions):"
echo "     SNOWFLAKE_ACCOUNT, SNOWFLAKE_USER, SNOWFLAKE_PASSWORD"
echo "  2. Star the repo ⭐ if this saved you time"
echo ""
