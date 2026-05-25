# Snowflake Horizon Iceberg REST Catalog — One-Shot Deployment

Connect Apache Spark (and any Iceberg-compatible engine) to Snowflake Iceberg tables **without configuring an S3 bucket, Azure container, or GCS bucket**. Snowflake manages all storage internally via `SNOWFLAKE_MANAGED`.

> Tested on 2026-05-25 · Snowflake GA release of external write support · PySpark 3.5.3

---

## Architecture

```
[Apache Spark / DuckDB / Trino / Flink]
        │
        │ HTTPS (Iceberg REST protocol)
        ▼
Snowflake Horizon Catalog Endpoint
  https://<account>.snowflakecomputing.com/polaris/api/catalog
        │
        │ Vended credentials (temporary cloud creds)
        ▼
Snowflake-Managed Storage (internal — no bucket config needed)
```

---

## Quick Start

```bash
git clone https://github.com/skrz2014/snowflake-horizon-irc.git
cd snowflake-horizon-irc

export SNOWFLAKE_ACCOUNT="<your-org>-<your-account>"  # e.g. UHUCOQJ-RBB26913
export SNOWFLAKE_USER="<accountadmin_user>"
export SNOWFLAKE_PASSWORD="<password>"
export SNOWFLAKE_REGION="us-west-2"                   # your Snowflake region

chmod +x scripts/deploy.sh
./scripts/deploy.sh
```

The script handles everything end-to-end:

| Step | What it does |
|------|-------------|
| 1 | Preflight: checks `snowsql`, `python3`, `java`, env vars |
| 2 | Installs `pyspark==3.5.3` |
| 3 | Runs `sql/01_setup.sql` — database, schemas, tables, RBAC, service users |
| 4 | Prompts you to paste your PAT token secret |
| 5 | Verifies the Horizon endpoint with curl |
| 6 | Patches and runs the PySpark read/write test |
| 7 | Runs `sql/02_verify_spark_writes.sql` — confirms Snowflake sees the Spark write |

---

## Repository Structure

```
snowflake-horizon-irc/
├── sql/
│   ├── 01_setup.sql                  # Full infrastructure + RBAC + tables
│   ├── 02_verify_spark_writes.sql    # Post-Spark write verification
│   ├── 03_token_rotation.sql         # PAT rotation runbook
│   └── 04_teardown.sql               # Destroy everything
├── spark/
│   └── spark_horizon_irc.py          # PySpark read + write script
├── scripts/
│   └── deploy.sh                     # One-shot deployment script
└── .github/workflows/
    └── rotate_pats.yml               # Monthly PAT rotation via Actions
```

---

## Known Gotchas

| Issue | Fix |
|-------|-----|
| `VARIANT` not supported on Iceberg tables | Use `STRING` — store JSON as text |
| `DEFAULT` column values not supported | Remove defaults, handle in app logic |
| `BASE_LOCATION` errors with `SNOWFLAKE_MANAGED` | Don't specify it — Snowflake sets the path |
| PAT creation fails | Attach a network policy to the service user first |
| Wrong `scope` parameter | Use `session:role:IRC_DATA_ENGINEER` (role name, not username) |
| `.token` vs `.credential` in Spark | Use `.credential` — triggers auto token refresh |

---

## Billing

| Item | Detail |
|------|--------|
| API cost | 0.5 credits per million Horizon IRC API calls |
| Storage | Standard Snowflake storage rates |
| Billing start | H2 2026 (subject to change) |
| Supported regions | All AWS and Azure commercial regions |

---

## Supported Engines

Apache Spark · Apache Flink · Trino · DuckDB · Dremio · StarRocks · Apache Doris · PyIceberg

---

## Production Hardening

- [ ] Restrict `IRC_SERVICE_NETWORK_POLICY` to your Spark cluster's IP range
- [ ] Set PAT `DAYS_TO_EXPIRY = 30` and automate rotation (see `.github/workflows/rotate_pats.yml`)
- [ ] Use `RSA_PUBLIC_KEY_2` for zero-downtime RSA key rotation
- [ ] Enable AWS PrivateLink / Azure Private Link for the Horizon endpoint
- [ ] Monitor API usage: `SNOWFLAKE.ACCOUNT_USAGE.REST_EVENT_HISTORY`
- [ ] Store PAT secrets in AWS Secrets Manager or HashiCorp Vault — never in `.env` or source code

---

## References

- [Snowflake Iceberg Table Documentation](https://docs.snowflake.com/en/user-guide/tables-iceberg)
- [Horizon Catalog (Polaris) Documentation](https://docs.snowflake.com/en/user-guide/polaris-catalog)
- [Apache Iceberg REST Catalog Specification](https://iceberg.apache.org/concepts/catalog)

---

*Not official Snowflake documentation. Apache Iceberg, Apache Spark, and Apache Polaris are trademarks of the Apache Software Foundation.*
