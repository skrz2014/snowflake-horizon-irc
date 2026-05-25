#!/usr/bin/env bash
# =============================================================================
# deploy.sh — One-shot Snowflake Horizon IRC setup
# Usage: ./scripts/deploy.sh
#
# Required env vars (set before running or export in your shell):
#   SNOWFLAKE_ACCOUNT     e.g. UHUCOQJ-RBB26913
#   SNOWFLAKE_USER        an ACCOUNTADMIN user
#   SNOWFLAKE_PASSWORD    (or use --authenticator externalbrowser)
#   SNOWFLAKE_REGION      e.g. us-west-2
# =============================================================================
set -euo pipefail

BOLD="\033[1m"; RESET="\033[0m"; GREEN="\033[32m"; YELLOW="\033[33m"; RED="\033[31m"

log()    { echo -e "${BOLD}[deploy]${RESET} $*"; }
ok()     { echo -e "${GREEN}✔${RESET}  $*"; }
warn()   { echo -e "${YELLOW}⚠${RESET}  $*"; }
error()  { echo -e "${RED}✖${RESET}  $*" >&2; exit 1; }

# ── Preflight checks ──────────────────────────────────────────────────────────
log "Preflight checks..."

command -v snowsql  >/dev/null 2>&1 || error "snowsql not found. Install from https://docs.snowflake.com/en/user-guide/snowsql-install-config"
command -v python3  >/dev/null 2>&1 || error "python3 not found."
command -v java     >/dev/null 2>&1 || error "Java not found. Install Java 11+ (brew install openjdk@11)"

: "${SNOWFLAKE_ACCOUNT:?}"  # fail fast if unset
: "${SNOWFLAKE_USER:?}"
: "${SNOWFLAKE_PASSWORD:?}"
: "${SNOWFLAKE_REGION:?}"

ok "All preflight checks passed"

# ── Python deps ───────────────────────────────────────────────────────────────
log "Checking Python dependencies..."
python3 -m pip install --quiet "pyspark==3.5.3"
ok "pyspark installed"

# ── Helper: run a SQL file via snowsql ───────────────────────────────────────
run_sql() {
  local file="$1"
  log "Running SQL: $file"
  snowsql \
    --accountname  "$SNOWFLAKE_ACCOUNT" \
    --username     "$SNOWFLAKE_USER"    \
    --password     "$SNOWFLAKE_PASSWORD"\
    --schemaname   PUBLIC               \
    --filename     "$file"              \
    --option output_format=plain        \
    --option exit_on_error=true
}

# ── Step 1: Infrastructure + tables + RBAC ───────────────────────────────────
run_sql "sql/01_setup.sql"
ok "Snowflake infrastructure, tables, and RBAC configured"

# ── Step 2: PAT instructions ─────────────────────────────────────────────────
echo ""
warn "PAT CREATION: run the following in Snowsight / snowsql interactively and"
warn "SAVE the token_secret — it is shown only ONCE."
echo ""
cat << 'EOF'
ALTER USER IRC_SPARK_ENGINEER
  ADD PROGRAMMATIC ACCESS TOKEN IRC_ENGINEER_PAT
    DAYS_TO_EXPIRY   = 30
    ROLE_RESTRICTION = 'IRC_DATA_ENGINEER'
    COMMENT          = 'Horizon IRC PAT for Spark write operations';
EOF
echo ""

read -r -p "Paste your PAT token_secret here and press Enter: " PAT_SECRET
export SF_PAT_TOKEN="$PAT_SECRET"
ok "PAT stored in SF_PAT_TOKEN (this shell session only)"

# ── Step 3: Verify curl endpoint ─────────────────────────────────────────────
log "Verifying Horizon endpoint..."

TOKEN_RESPONSE=$(curl -s -X POST \
  "https://${SNOWFLAKE_ACCOUNT}.snowflakecomputing.com/polaris/api/catalog/v1/oauth/tokens" \
  --header "Content-Type: application/x-www-form-urlencoded" \
  --data-urlencode "grant_type=client_credentials" \
  --data-urlencode "scope=session:role:IRC_DATA_ENGINEER" \
  --data-urlencode "client_secret=${SF_PAT_TOKEN}")

ACCESS_TOKEN=$(echo "$TOKEN_RESPONSE" | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])" 2>/dev/null || true)

if [[ -z "$ACCESS_TOKEN" ]]; then
  error "OAuth token exchange failed. Response: $TOKEN_RESPONSE"
fi
ok "OAuth token exchange successful"

NAMESPACES=$(curl -s -X GET \
  "https://${SNOWFLAKE_ACCOUNT}.snowflakecomputing.com/polaris/api/catalog/v1/ICEBERG_PROD_DB/namespaces" \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json")
ok "Horizon endpoint reachable. Namespaces: $NAMESPACES"

# ── Step 4: Update account identifier in Spark script ────────────────────────
log "Patching spark/spark_horizon_irc.py with account identifier..."
SCRIPT="spark/spark_horizon_irc.py"

if [[ "$(uname)" == "Darwin" ]]; then
  sed -i '' "s|<your-org>-<your-account>|${SNOWFLAKE_ACCOUNT}|g" "$SCRIPT"
  sed -i '' "s|us-west-2|${SNOWFLAKE_REGION}|g"                    "$SCRIPT"
else
  sed -i "s|<your-org>-<your-account>|${SNOWFLAKE_ACCOUNT}|g"      "$SCRIPT"
  sed -i "s|us-west-2|${SNOWFLAKE_REGION}|g"                       "$SCRIPT"
fi
ok "spark_horizon_irc.py patched"

# ── Step 5: Run Spark read + write test ──────────────────────────────────────
log "Running Spark read/write test (first run downloads Iceberg JARs ~400 MB)..."
python3 "$SCRIPT"
ok "Spark read/write test complete"

# ── Step 6: Verify from Snowflake side ───────────────────────────────────────
run_sql "sql/02_verify_spark_writes.sql"
ok "Snowflake-side verification complete"

echo ""
echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
echo -e "${GREEN}${BOLD}  Snowflake Horizon IRC deployment successful!           ${RESET}"
echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
echo ""
echo "  Next steps:"
echo "  1. Store SF_PAT_TOKEN in AWS Secrets Manager / HashiCorp Vault"
echo "  2. Restrict IRC_SERVICE_NETWORK_POLICY to your Spark cluster CIDR"
echo "  3. Enable PAT rotation via .github/workflows/rotate_pats.yml"
echo "  4. Monitor API usage: SNOWFLAKE.ACCOUNT_USAGE.REST_EVENT_HISTORY"
echo ""
