-- ============================================================================
-- PAT Token Rotation
-- Run every 30 days (or automate via CI — see .github/workflows/rotate_pats.yml)
-- ============================================================================

-- Engineer PAT
ALTER USER IRC_SPARK_ENGINEER REMOVE PROGRAMMATIC ACCESS TOKEN IRC_ENGINEER_PAT;
ALTER USER IRC_SPARK_ENGINEER
  ADD PROGRAMMATIC ACCESS TOKEN IRC_ENGINEER_PAT
    DAYS_TO_EXPIRY   = 30
    ROLE_RESTRICTION = 'IRC_DATA_ENGINEER'
    COMMENT          = 'Rotated PAT — update SF_PAT_TOKEN secret in your secrets manager';

-- Analyst PAT
ALTER USER IRC_SPARK_ANALYST REMOVE PROGRAMMATIC ACCESS TOKEN IRC_ANALYST_PAT;
ALTER USER IRC_SPARK_ANALYST
  ADD PROGRAMMATIC ACCESS TOKEN IRC_ANALYST_PAT
    DAYS_TO_EXPIRY   = 30
    ROLE_RESTRICTION = 'IRC_DATA_ANALYST'
    COMMENT          = 'Rotated PAT — update SF_ANALYST_PAT_TOKEN secret in your secrets manager';

-- ── RSA zero-downtime rotation (alternative) ────────────────────────────────
-- Step 1: load new key into secondary slot
-- ALTER USER IRC_SPARK_ENGINEER SET RSA_PUBLIC_KEY_2 = '<new_public_key>';
-- Step 2: update client to use new private key, confirm working
-- Step 3: promote to primary, clear secondary
-- ALTER USER IRC_SPARK_ENGINEER SET RSA_PUBLIC_KEY   = '<new_public_key>';
-- ALTER USER IRC_SPARK_ENGINEER UNSET RSA_PUBLIC_KEY_2;
