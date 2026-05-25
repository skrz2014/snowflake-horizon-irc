"""
spark_horizon_irc.py — Connect Apache Spark to Snowflake Iceberg tables
via the Horizon Iceberg REST Catalog (IRC) with SNOWFLAKE_MANAGED storage.

Prerequisites
-------------
  pip install pyspark==3.5.3
  Java 11+  (brew install openjdk@11)
  export JAVA_HOME=$(/usr/libexec/java_home -v 11)   # macOS
  export SF_PAT_TOKEN="<your_pat_token_secret>"

Usage
-----
  python spark_horizon_irc.py

Environment variables
---------------------
  SF_PAT_TOKEN   — PAT token secret for IRC_SPARK_ENGINEER (required)
"""

import os
from pyspark.sql import SparkSession

# ── Configuration ─────────────────────────────────────────────────────────────
# Run:  SELECT CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME();
ACCOUNT_IDENTIFIER = "<your-org>-<your-account>"   # e.g. UHUCOQJ-RBB26913
DATABASE_NAME      = "ICEBERG_PROD_DB"
ROLE               = "IRC_DATA_ENGINEER"
REGION             = "us-west-2"                   # match your Snowflake region
ICEBERG_VERSION    = "1.9.1"

CATALOG_URI = (
    f"https://{ACCOUNT_IDENTIFIER}.snowflakecomputing.com"
    "/polaris/api/catalog"
)
OAUTH_URI = (
    f"https://{ACCOUNT_IDENTIFIER}.snowflakecomputing.com"
    "/polaris/api/catalog/v1/oauth/tokens"
)

PAT_TOKEN = os.environ["SF_PAT_TOKEN"]   # never hardcode credentials

# ── SparkSession ──────────────────────────────────────────────────────────────
spark = (
    SparkSession.builder
    .appName("Horizon-IRC-Production")
    .master("local[*]")

    # Iceberg runtime JARs (downloaded automatically on first run)
    .config(
        "spark.jars.packages",
        f"org.apache.iceberg:iceberg-spark-runtime-3.5_2.12:{ICEBERG_VERSION},"
        f"org.apache.iceberg:iceberg-aws-bundle:{ICEBERG_VERSION}",
    )

    # Enable Iceberg SQL extensions (CALL, ALTER TABLE … SET TBLPROPERTIES, etc.)
    .config(
        "spark.sql.extensions",
        "org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions",
    )

    # Set the Snowflake database as the default Spark catalog
    .config("spark.sql.defaultCatalog", DATABASE_NAME)

    # Wire to Iceberg's REST catalog implementation
    .config(f"spark.sql.catalog.{DATABASE_NAME}",
            "org.apache.iceberg.spark.SparkCatalog")
    .config(f"spark.sql.catalog.{DATABASE_NAME}.type", "rest")
    .config(f"spark.sql.catalog.{DATABASE_NAME}.uri", CATALOG_URI)
    .config(f"spark.sql.catalog.{DATABASE_NAME}.warehouse", DATABASE_NAME)

    # Auth: use .credential (not .token) — triggers auto OAuth2 token exchange & refresh
    .config(f"spark.sql.catalog.{DATABASE_NAME}.credential", PAT_TOKEN)
    .config(f"spark.sql.catalog.{DATABASE_NAME}.oauth2-server-uri", OAUTH_URI)
    # scope uses the ROLE NAME, not the username
    .config(f"spark.sql.catalog.{DATABASE_NAME}.scope", f"session:role:{ROLE}")

    # Region must match your Snowflake account region for credential vending
    .config(f"spark.sql.catalog.{DATABASE_NAME}.client.region", REGION)

    # Request vended credentials so Spark reads/writes Iceberg data files directly
    .config(
        f"spark.sql.catalog.{DATABASE_NAME}.header.X-Iceberg-Access-Delegation",
        "vended-credentials",
    )

    # Required for compatibility with Iceberg REST catalog reads
    .config("spark.sql.iceberg.vectorization.enabled", "false")

    .getOrCreate()
)

spark.sparkContext.setLogLevel("WARN")

# ── Read tests ────────────────────────────────────────────────────────────────
print("\n=== READ: ANALYTICS.EVENTS ===")
spark.sql("USE NAMESPACE ANALYTICS")
spark.sql("SELECT * FROM EVENTS").show(truncate=False)

print("\n=== READ: ANALYTICS.USER_PROFILES ===")
spark.sql("SELECT * FROM USER_PROFILES").show(truncate=False)

# ── Write test ────────────────────────────────────────────────────────────────
print("\n=== WRITE: RAW.INGEST_LANDING ===")
spark.sql("USE NAMESPACE RAW")
spark.sql("""
    INSERT INTO INGEST_LANDING
    VALUES ('rec-001', 'spark', '{"ok":true}', current_timestamp())
""")

print("\n=== VERIFY WRITE ===")
spark.sql("SELECT * FROM INGEST_LANDING").show(truncate=False)

spark.stop()
print("\nDone. Verify the write from Snowflake SQL using sql/02_verify_spark_writes.sql")
