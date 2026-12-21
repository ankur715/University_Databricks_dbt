# Final report (2026-12-21)

## Built
All nine phases of the brief: Unity Catalog setup, JDBC ingestion, silver and gold pipeline, SCD2 two ways, reconciliation,
a scheduled job with run logging, masks and a row filter, a dbt port, CI/CD workflows and documentation.

## Verified by running
| Check | Result |
|---|---|
| Bronze against the source | 17 of 17 tables equal, 64,157 rows; rerun adds 0 |
| Gold checks | 19 of 19 pass |
| Metrics against Snowflake | 39 of 42 match, 3 explained ([reconciliation.md](reconciliation.md)) |
| Hand-written SCD2 | Self-test passes; 0 rows differ from AUTO CDC |
| Nightly job | Green end to end |
| Masks and row filter | Confirmed per group ([security.md](security.md)) |
| dbt build | 197 of 197 pass; 11 of 11 marts match gold, apart from columns that differ by design |

## Not verified
- **GitHub Actions:** the workflows have never run. They need repository secrets and a `main` branch.
- **Changed source rows:** the source has not changed since the first load, so a new student version has only been tested
  with made-up rows in the hand-written MERGE, not through ingestion and AUTO CDC.
- **Failure email and grants:** the email is configured but its arrival was not checked. Testing grants needs a second user.

## Known gaps
- `dim_peer_institution` is not built (decision 9).
- Cost centers and general ledger rows are loaded into bronze only; no mart uses them.

Run instructions: [runbook.md](runbook.md). Decisions: [decisions.md](decisions.md).
