-- ============================================================================
-- Teardown — removes the entire demo setup
-- ⚠ DESTRUCTIVE — data will be lost
-- ============================================================================

USE ROLE ACCOUNTADMIN;

DROP DATABASE      IF EXISTS ICEBERG_PROD_DB;
DROP ROLE          IF EXISTS IRC_DATA_ENGINEER;
DROP ROLE          IF EXISTS IRC_DATA_ANALYST;
DROP USER          IF EXISTS IRC_SPARK_ENGINEER;
DROP USER          IF EXISTS IRC_SPARK_ANALYST;
DROP NETWORK POLICY IF EXISTS IRC_SERVICE_NETWORK_POLICY;
