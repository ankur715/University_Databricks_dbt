# Databricks compared with Snowflake + dbt

Based on building the same warehouse on both.

| Topic | Databricks | Snowflake + dbt |
|---|---|---|
| Ingestion | Spark read Postgres directly, with no staging files | Extract to files, stage, then `COPY INTO` |
| History | AUTO CDC handles late rows by sequence column; about ten lines | dbt snapshot, which only sees changes between runs |
| Data quality | Expectations sit on the table and record pass and fail counts | dbt tests: more kinds, run after the build |
| Documentation | Comments added by a separate SQL file | dbt YAML persists them with each model |
| Orchestration | Jobs, pipelines and code deploy together as a bundle | GitHub Actions and dbt Cloud |
| Cost model | Serverless compute billed by use; Free Edition has quotas instead of a bill | Warehouse credits by the second, with a resource monitor |
| Governance | Masks and filters are SQL functions attached to a table | Masking and row access policies, re-attached after each dbt rebuild |

**Track A or Track B?** Both gave the same marts. The dbt port was mostly a change of SQL dialect, and its 168 tests came
with it. The pipeline is the better fit for streaming or change data; dbt suits a team that mainly works in SQL.

**For a university IT team:** a SQL-focused team will be productive sooner with dbt on either platform. Databricks pays off
when Python, streaming or machine learning sit next to the warehouse.
