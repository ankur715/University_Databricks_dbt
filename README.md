# Northfield University lakehouse: Databricks

A learning project that rebuilds the
[Snowflake + dbt version](https://github.com/ankur715/university-dp-snowflake-dbt) of a university
data platform on Databricks Free Edition. Northfield University is fictional and all data is synthetic.

```mermaid
flowchart LR
    NEON[(Neon Postgres<br/>legacy_sis, legacy_hr, legacy_fin)] -->|JDBC, 72 h lookback| B[(bronze)]
    subgraph UC["Unity Catalog: northfield"]
        B --> S[(silver)] --> G[(gold)]
        O[(ops)]
    end
```

## Status
| Phase | State |
|---|---|
| 1. Foundation: catalog, schemas, bundle | Done |
| 2. Bronze ingestion over JDBC | Written, waiting for the source secret |
| 3–9 | Not started |

Setup steps: [docs/manual_steps.md](docs/manual_steps.md). Specs: [shared/](shared/).
