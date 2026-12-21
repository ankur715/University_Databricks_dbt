# Reconciliation with Snowflake

`reconciliation/metrics.csv` compared with the Snowflake repo's export of 2026-11-28: **39 of 42 metrics match exactly**,
including net tuition, credits and grade points for every term.

| Metric | Databricks | Snowflake | Why |
|---|---:|---:|---|
| headcount 2026-11 | 350 | none | November had not ended when Snowflake exported |
| row_count fact_headcount_monthly | 5,906 | 5,556 | The same 350 November rows |
| row_count dim_student | 2,000 | 2,020 | Snowflake's snapshot caught 20 major changes. The source overwrites the major, so a first load here cannot see the old ones |

Refresh the file with `python3 src/ops/export_metrics.py <warehouse_id> <snowflake metrics.csv>`.
