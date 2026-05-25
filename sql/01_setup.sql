-- ============================================================================
-- Snowflake Horizon Iceberg REST Catalog (IRC) — Full Setup
-- SNOWFLAKE_MANAGED storage · No external cloud bucket required
-- Author : @skrz2014
-- Tested : 2026-05-25
-- ============================================================================

-- ── PART 1: Infrastructure ──────────────────────────────────────────────────

USE ROLE ACCOUNTADMIN;

CREATE OR REPLACE DATABASE ICEBERG_PROD_DB
  COMMENT = 'Production Iceberg tables accessible via Horizon IRC';

CREATE OR REPLACE SCHEMA ICEBERG_PROD_DB.ANALYTICS
  COMMENT = 'Analytics Iceberg tables';

CREATE OR REPLACE SCHEMA ICEBERG_PROD_DB.RAW
  COMMENT = 'Raw ingestion Iceberg tables';

ALTER DATABASE ICEBERG_PROD_DB SET CATALOG         = 'SNOWFLAKE';
ALTER DATABASE ICEBERG_PROD_DB SET EXTERNAL_VOLUME = 'SNOWFLAKE_MANAGED';

-- ── PART 2: Iceberg Tables ──────────────────────────────────────────────────
-- GOTCHAS: no VARIANT (use STRING), no DEFAULT values, no BASE_LOCATION

CREATE OR REPLACE ICEBERG TABLE ICEBERG_PROD_DB.ANALYTICS.EVENTS (
    event_id        STRING NOT NULL,
    event_type      STRING,
    user_id         STRING,
    event_timestamp TIMESTAMP_NTZ,
    payload         STRING,
    ingested_at     TIMESTAMP_NTZ
)
  CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'SNOWFLAKE_MANAGED';

CREATE OR REPLACE ICEBERG TABLE ICEBERG_PROD_DB.ANALYTICS.USER_PROFILES (
    user_id     STRING NOT NULL,
    email       STRING,
    signup_date DATE,
    tier        STRING,
    last_active TIMESTAMP_NTZ
)
  CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'SNOWFLAKE_MANAGED';

CREATE OR REPLACE ICEBERG TABLE ICEBERG_PROD_DB.RAW.INGEST_LANDING (
    record_id     STRING,
    source_system STRING,
    raw_payload   STRING,
    received_at   TIMESTAMP_NTZ
)
  CATALOG = 'SNOWFLAKE' EXTERNAL_VOLUME = 'SNOWFLAKE_MANAGED';

-- Sample data
INSERT INTO ICEBERG_PROD_DB.ANALYTICS.EVENTS (event_id, event_type, user_id, event_timestamp)
VALUES
  ('evt-001', 'page_view', 'usr-100', '2026-05-20 10:00:00'),
  ('evt-002', 'purchase',  'usr-101', '2026-05-20 10:05:00'),
  ('evt-003', 'signup',    'usr-102', '2026-05-20 10:10:00');

INSERT INTO ICEBERG_PROD_DB.ANALYTICS.USER_PROFILES (user_id, email, signup_date, tier, last_active)
VALUES
  ('usr-100', 'alice@example.com', '2025-01-15', 'gold',   '2026-05-20 09:00:00'),
  ('usr-101', 'bob@example.com',   '2025-03-22', 'silver', '2026-05-19 14:30:00'),
  ('usr-102', 'carol@example.com', '2026-05-20', 'free',   '2026-05-20 10:10:00');

-- ── PART 3: RBAC ────────────────────────────────────────────────────────────

CREATE OR REPLACE ROLE IRC_DATA_ENGINEER
  COMMENT = 'Full read/write access to Iceberg tables via Horizon IRC';
CREATE OR REPLACE ROLE IRC_DATA_ANALYST
  COMMENT = 'Read-only access to analytics Iceberg tables via Horizon IRC';

GRANT ROLE IRC_DATA_ENGINEER TO ROLE SYSADMIN;
GRANT ROLE IRC_DATA_ANALYST  TO ROLE SYSADMIN;

-- Engineer: full access
GRANT USAGE ON DATABASE ICEBERG_PROD_DB                          TO ROLE IRC_DATA_ENGINEER;
GRANT USAGE ON ALL SCHEMAS IN DATABASE ICEBERG_PROD_DB           TO ROLE IRC_DATA_ENGINEER;
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
  ON ALL ICEBERG TABLES IN SCHEMA ICEBERG_PROD_DB.ANALYTICS      TO ROLE IRC_DATA_ENGINEER;
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
  ON ALL ICEBERG TABLES IN SCHEMA ICEBERG_PROD_DB.RAW            TO ROLE IRC_DATA_ENGINEER;
GRANT CREATE ICEBERG TABLE ON SCHEMA ICEBERG_PROD_DB.RAW         TO ROLE IRC_DATA_ENGINEER;

-- Future grants (critical — covers tables created after this script runs)
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
  ON FUTURE ICEBERG TABLES IN SCHEMA ICEBERG_PROD_DB.ANALYTICS   TO ROLE IRC_DATA_ENGINEER;
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
  ON FUTURE ICEBERG TABLES IN SCHEMA ICEBERG_PROD_DB.RAW         TO ROLE IRC_DATA_ENGINEER;

-- Analyst: read-only
GRANT USAGE  ON DATABASE ICEBERG_PROD_DB                         TO ROLE IRC_DATA_ANALYST;
GRANT USAGE  ON SCHEMA   ICEBERG_PROD_DB.ANALYTICS               TO ROLE IRC_DATA_ANALYST;
GRANT SELECT ON ALL ICEBERG TABLES IN SCHEMA ICEBERG_PROD_DB.ANALYTICS TO ROLE IRC_DATA_ANALYST;
GRANT SELECT ON FUTURE ICEBERG TABLES IN SCHEMA ICEBERG_PROD_DB.ANALYTICS TO ROLE IRC_DATA_ANALYST;

-- ── PART 4: Service Users ───────────────────────────────────────────────────

CREATE OR REPLACE USER IRC_SPARK_ENGINEER
  TYPE = SERVICE DEFAULT_ROLE = IRC_DATA_ENGINEER
  COMMENT = 'Spark service account — read/write via Horizon IRC';

CREATE OR REPLACE USER IRC_SPARK_ANALYST
  TYPE = SERVICE DEFAULT_ROLE = IRC_DATA_ANALYST
  COMMENT = 'Spark service account — read-only via Horizon IRC';

GRANT ROLE IRC_DATA_ENGINEER TO USER IRC_SPARK_ENGINEER;
GRANT ROLE IRC_DATA_ANALYST  TO USER IRC_SPARK_ANALYST;

-- Network policy (PAT creation requires one)
-- ⚠ Replace 0.0.0.0/0 with your Spark cluster CIDR in production
CREATE OR REPLACE NETWORK POLICY IRC_SERVICE_NETWORK_POLICY
  ALLOWED_IP_LIST = ('0.0.0.0/0')
  COMMENT = 'Restrict to Spark cluster IP range in production';

ALTER USER IRC_SPARK_ENGINEER SET NETWORK_POLICY = 'IRC_SERVICE_NETWORK_POLICY';
ALTER USER IRC_SPARK_ANALYST  SET NETWORK_POLICY = 'IRC_SERVICE_NETWORK_POLICY';

-- ── PART 5: PAT Creation ────────────────────────────────────────────────────
-- Run these interactively. SAVE the token_secret immediately — shown only once.

ALTER USER IRC_SPARK_ENGINEER
  ADD PROGRAMMATIC ACCESS TOKEN IRC_ENGINEER_PAT
    DAYS_TO_EXPIRY   = 30
    ROLE_RESTRICTION = 'IRC_DATA_ENGINEER'
    COMMENT          = 'Horizon IRC PAT for Spark write operations';

ALTER USER IRC_SPARK_ANALYST
  ADD PROGRAMMATIC ACCESS TOKEN IRC_ANALYST_PAT
    DAYS_TO_EXPIRY   = 30
    ROLE_RESTRICTION = 'IRC_DATA_ANALYST'
    COMMENT          = 'Horizon IRC PAT for Spark read operations';

-- ── PART 6: Verification ────────────────────────────────────────────────────

SELECT CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME() AS account_identifier;

SHOW ICEBERG TABLES IN DATABASE ICEBERG_PROD_DB;

SELECT * FROM ICEBERG_PROD_DB.ANALYTICS.EVENTS;
SELECT * FROM ICEBERG_PROD_DB.ANALYTICS.USER_PROFILES;
