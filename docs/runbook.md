# Runbook

## First-time setup
1. `databricks auth login --host <workspace-url>`
2. `python3 src/ops/run_sql.py <warehouse_id> sql/01_setup.sql`
3. Create the secret scope (`databricks secrets create-scope northfield`), then follow step 3 of [manual_steps.md](manual_steps.md).
4. `databricks bundle deploy`, then `databricks bundle run nightly`. On the very first run `scd2` succeeds but `finish`
   fails, because the check views need the gold tables to exist.
5. Run `sql/02_reconciliation_views.sql` and `sql/03_gold_column_comments.sql`. Create the groups in
   [security.md](security.md), run `sql/04_security.sql`, then run the job again.

Find the warehouse id with `databricks warehouses list`.

## Daily use
| Need | How |
|---|---|
| Run everything | `databricks bundle run nightly` |
| Run history | `select * from northfield.ops.pipeline_runs order by started_at desc` |
| Failed checks | `select * from northfield.ops.gold_checks where failures <> 0` |
| dbt build | `scripts/dbt.sh deps`, then `scripts/dbt.sh build` (needs `pip install -r requirements.txt` in `.venv`) |
| Rotate the Neon password | Rerun `scripts/set_neon_secret.py` |

Every step can be rerun safely. If ingestion fails halfway, run it again: each table works out its own starting point.

## CI/CD
`ci.yml` lints and validates pull requests. `deploy.yml` deploys the dev target when `main` changes. Both need two
repository secrets: `DATABRICKS_HOST` and `DATABRICKS_TOKEN`.
