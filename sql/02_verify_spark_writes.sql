-- ============================================================================
-- Verify Spark writes from Snowflake SQL
-- Run after executing spark/spark_horizon_irc.py
-- ============================================================================

-- Confirm row written by Spark is visible in Snowflake
SELECT * FROM ICEBERG_PROD_DB.RAW.INGEST_LANDING;

-- Row count check
SELECT COUNT(*) AS rows_written_by_spark
FROM ICEBERG_PROD_DB.RAW.INGEST_LANDING
WHERE SOURCE_SYSTEM = 'spark';

-- Iceberg metadata (confirms write committed successfully)
SELECT SYSTEM$GET_ICEBERG_TABLE_INFORMATION('ICEBERG_PROD_DB.RAW.INGEST_LANDING') AS iceberg_info;

-- Cross-check: read-only table should be unchanged
SELECT COUNT(*) AS event_count FROM ICEBERG_PROD_DB.ANALYTICS.EVENTS;

-- Storage metrics
SELECT TABLE_NAME, TABLE_SCHEMA, ACTIVE_BYTES, TIME_TRAVEL_BYTES, FAILSAFE_BYTES
FROM SNOWFLAKE.ACCOUNT_USAGE.TABLE_STORAGE_METRICS
WHERE TABLE_CATALOG = 'ICEBERG_PROD_DB' AND DELETED IS NULL
ORDER BY ACTIVE_BYTES DESC;
