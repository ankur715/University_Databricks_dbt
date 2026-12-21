# Northfield University lakehouse: Databricks

A learning project that rebuilds the
[Snowflake + dbt version](https://github.com/ankur715/university-dp-snowflake-dbt) of a university
data platform on Databricks Free Edition. Northfield University is fictional and all data is synthetic.

```mermaid
flowchart LR
    NEON[(Neon Postgres<br/>17 legacy tables)] -->|JDBC, 72 h lookback| B[(bronze<br/>every row version)]
    subgraph UC["Unity Catalog: northfield"]
        B -->|Track A: Lakeflow pipeline| S[(silver)] --> G[(gold<br/>7 dimensions and bridge, 4 facts)]
        B -->|Track B: dbt| D[(dbt_marts)]
        G --> C[checks and reconciliation]
        C --> O[(ops.pipeline_runs)]
    end
```

## Results (2026-12-21)
| | |
|---|---|
| Bronze | 64,157 rows in 17 tables, equal to the source counts; a rerun adds 0 rows |
| Gold | 19 of 19 checks pass (`ops.gold_checks`) |
| Against Snowflake | 39 of 42 metrics match; the other 3 are explained in [reconciliation](docs/reconciliation.md) |
| Track B | `dbt build`: 197 of 197 pass; all 11 marts match Track A row by row, apart from columns that differ by design |
| Nightly job | Ingest, transform, SCD2 and checks run green end to end |

## Run it
```bash
databricks auth login --host <workspace-url>
databricks bundle deploy
databricks bundle run nightly
```
First-time setup is in the [runbook](docs/runbook.md).

## Layout
| Path | What |
|---|---|
| `src/ingestion/` | Incremental JDBC load into bronze |
| `src/pipelines/` | Silver and gold as a Lakeflow declarative pipeline, with expectations and AUTO CDC |
| `src/notebooks/` | Hand-written SCD2 `MERGE`, compared with AUTO CDC on every run |
| `src/ops/` | Run logging, SQL runner, metrics export |
| `sql/` | Catalog setup, check views, column comments, security |
| `dbt/` | Track B: the Snowflake dbt project ported to Databricks |
| `resources/` | Job and pipeline definitions for the asset bundle |
| `docs/` | [Architecture](docs/architecture.md), [decisions](docs/decisions.md), [security](docs/security.md), [platform notes](docs/platform_notes.md), [learning notes](docs/learning_notes.md) |

## Production on Azure Databricks
Not built here. The same code would need these changes:
- **Storage:** catalogs on ADLS Gen2 external locations, reached through a managed identity.
- **Secrets:** a Key Vault-backed secret scope in place of the Databricks one.
- **Identity:** Entra ID single sign-on, with groups synced by SCIM; the grants and masks keep working by group name.
- **Network:** private endpoints for the workspace, storage and source database, with public access off.
- **Deployment:** a separate `prod` target run by a service principal.
