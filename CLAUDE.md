# `university-dp-databricks` — Project Brief for Claude Code

A learning project: rebuild the data and ETL from the owner's Snowflake + dbt project on **Databricks**, end to end.

- Reference repo (already built, public): https://github.com/ankur715/university-dp-snowflake-dbt
- Fictional institution: **Northfield University**. Never use a real university's name or data.

## Run mode: work autonomously
The owner wants you to plan, build, test and finish this project **without asking for permission or
confirmation**. Rules:
- **Don't ask; decide.** When something is ambiguous, pick the most reasonable option, record it in
  `docs/decisions.md` (decision · alternatives · why), and keep going.
- **Work through every phase in order** without stopping between them. After each phase:
  run the verification steps, fix failures, update `README.md` and `docs/learning_notes.md`,
  then `git add -A && git commit -m "<phase summary>" && git push`.
- **Verify by running, not assuming.** Deploy, run jobs, and query the resulting tables. A phase is done
  only when its checks pass.
- **When an error happens,** read it, fix it, retry. Try at least three different approaches before
  declaring something blocked. If blocked, record it in `docs/blockers.md`, take the documented
  fallback, and continue with the next task.
- **Stop and ask the owner only if:**
  1. a credential or login is needed that isn't available (never ask for secrets in chat; tell the
     owner which env var or `databricks auth login` step to run),
  2. a step can only be done by clicking in a web UI (give exact click-by-click instructions in
     `docs/manual_steps.md`, then continue with other work while waiting),
  3. an action would cost money or create a paid resource,
  4. an action would delete or change anything outside this repo and this Databricks workspace,
     or write to the Neon source database.
- At the very end, write `docs/FINAL_REPORT.md`: what was built, how to run it, verification results,
  decisions, known gaps.

## Owner constraints
- The laptop has limited memory: **no Docker, no local Spark, no heavy local packages.** Local tools are
  limited to `git`, the Databricks CLI, Python with light packages (`requests`, `psycopg`, `pyyaml`,
  `databricks-sdk`), and optionally `dbt-databricks`. All compute runs in Databricks.
- **Zero spend:** use **Databricks Free Edition** (serverless). Don't create anything paid.
- Secrets are never committed. Use `.env` (gitignored), Databricks secret scopes, or GitHub Actions
  secrets. Commit `.env.example` with variable names only.

## Step 0: bootstrap (do this first, without asking)
1. `git clone https://github.com/ankur715/university-dp-snowflake-dbt ../university-dp-snowflake-dbt`
   (read-only reference). Study its source schema, data generator, dbt models, snapshots, tests,
   marts and reconciliation metrics.
2. Copy its source and mart specs into `shared/` (`SOURCE_CONTRACT.md`, `MART_SPEC.md`). If they don't
   exist as files, write them from the dbt sources and marts. These are the spec for this repo.
3. Confirm Databricks access: `databricks current-user me`. If it fails, write the auth step for the
   owner (`databricks auth login --host <workspace-url>`) and stop until it works.
4. Test network access from Databricks serverless to Neon (a small notebook job with a JDBC read).
   - **Works →** ingest directly over JDBC with watermarks.
   - **Fails →** fallback: a local script or GitHub Action exports source tables from Neon to CSV,
     uploads them to a Unity Catalog volume with the CLI, and Auto Loader ingests them.
     Incremental logic stays the same, driven by `updated_at`.
   Record the result in `docs/decisions.md`.

## Stack mapping (Snowflake + dbt → Databricks)
| Snowflake repo | This repo |
|---|---|
| Python extract → stage → `COPY INTO` | JDBC incremental read, or CSV → UC volume → Auto Loader |
| RAW / staging / marts | Unity Catalog `northfield.bronze` / `silver` / `gold` (+ `ops`) |
| dbt models + tests | **Track A:** Lakeflow Declarative Pipelines with expectations · **Track B:** `dbt-databricks` port of the same dbt models |
| dbt snapshots (SCD2) | AUTO CDC / APPLY CHANGES (SCD type 2) in the pipeline, plus one hand-written Delta `MERGE` version |
| Roles, masking, row access | UC grants to groups, column masks, row filters |
| GitHub Actions / dbt Cloud jobs | Lakeflow Jobs defined in a **Databricks Asset Bundle**, deployed from GitHub Actions |
| Run log + reconciliation | `ops.pipeline_runs`, `reconciliation/metrics.csv` in the same format as the Snowflake repo |

If a feature isn't available on Free Edition, note it in `docs/decisions.md` and use the closest
alternative. Don't try to work around platform limits.

## Repo layout
```
university-dp-databricks/
├── CLAUDE.md  README.md  databricks.yml  .env.example  .gitignore  requirements.txt
├── shared/SOURCE_CONTRACT.md  shared/MART_SPEC.md
├── src/ingestion/        # jdbc_incremental.py | export_to_volume.py | autoloader_ingest.py
├── src/pipelines/        # declarative pipeline: bronze → silver → gold
├── src/notebooks/        # scd2_manual_merge.py, reconciliation.py
├── src/ops/              # run logging, alerts
├── resources/            # bundle job + pipeline YAML
├── sql/                  # UC setup, grants, column masks, row filters
├── dbt/                  # Track B: dbt-databricks port
├── reconciliation/metrics.csv
├── docs/architecture.md decisions.md blockers.md manual_steps.md runbook.md security.md
├── docs/platform_notes.md  learning_notes.md  FINAL_REPORT.md
└── .github/workflows/ci.yml  deploy.yml
```

## Phases
1. **Foundation:** UC catalog `northfield`, schemas, volume; bundle skeleton (`databricks bundle validate`);
   README with Mermaid architecture diagram.
   *Check:* bundle validates and the schemas exist.
2. **Bronze ingestion:** all source tables, incremental by watermark, idempotent, with metadata columns
   (`_ingested_at`, `_source_file`/`_batch_id`).
   *Check:* row counts match the Neon source (or the exported CSVs); a rerun adds no duplicates.
3. **Silver + gold (Track A):** cleaning, dedupe, expectations; SCD2 `dim_student` and `dim_employee`;
   all marts from `MART_SPEC.md` (facts, dims, bridge, unknown members).
   *Check:* pipeline succeeds; expectation metrics recorded; grain uniqueness verified with SQL.
4. **Manual SCD2 + reconciliation:** a hand-written Delta `MERGE` SCD2 for one dimension; export
   `reconciliation/metrics.csv`; compare it with the Snowflake repo's metrics and explain any differences.
   *Check:* the metrics match, or the differences are documented.
5. **Orchestration + observability:** a Lakeflow Job (ingest → pipeline → reconcile) with retries,
   a schedule (paused by default), a failure notification, and `ops.pipeline_runs` logging.
   *Check:* the job runs green end to end.
6. **Security:** groups (simulated AD groups), grants, a column mask on SSN/DOB, a row filter by
   department; `docs/security.md`, including how this maps to Entra ID / SCIM on Azure Databricks.
   *Check:* queries return masked or filtered results for the right roles (document how you verified this).
7. **Track B (dbt-databricks):** port the Snowflake repo's dbt project with minimal changes; run
   `dbt build` against a separate schema; compare results and developer experience with Track A.
   *Check:* `dbt build` passes and the mart totals match Track A.
8. **CI/CD:** GitHub Actions: lint, `bundle validate` on PRs, `bundle deploy` to a dev target on main.
   Workflows must use repository secrets; document which secrets the owner must add.
9. **Docs + wrap-up:** `docs/platform_notes.md` (Databricks vs Snowflake + dbt: setup, cost model,
   governance, skills fit for a university IT team), a "Production on Azure Databricks" section in the README
   (ADLS Gen2, Key Vault-backed secret scopes, Entra ID SSO/SCIM, private networking), runbook,
   and `docs/FINAL_REPORT.md`.

## Standards
- PySpark and SQL in files, not notebook-only; functions small, typed, and using `logging`.
- Idempotent writes (MERGE or overwrite by partition), never blind appends.
- Every gold table and column has a comment.
- `docs/learning_notes.md`: after each phase, 3–5 bullets covering problem, decision,
  trade-off, and which skill it practises (ETL/ELT, SCDs, data quality, lineage, security,
  CI/CD, migration).
