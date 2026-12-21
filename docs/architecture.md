# Architecture

1. **Ingest** (`src/ingestion/jdbc_incremental.py`): reads rows newer than each bronze table's latest `updated_at` minus
   72 hours, then runs an insert-only MERGE on row hash and copy number. Bronze keeps every row version it has seen.
2. **Transform** (`src/pipelines/`): silver keeps the latest version of each record, cleaned and typed. AUTO CDC builds
   the major history. Gold is the star schema from `shared/MART_SPEC.md`.
3. **SCD2 by hand** (`src/notebooks/scd2_manual_merge.py`): the same history with one MERGE; fails if it differs from AUTO CDC.
4. **Finish** (`src/ops/finish_run.py`): runs `ops.gold_checks`, writes `ops.pipeline_runs`, and fails the job if a check fails.

The job is scheduled daily at 06:00 UTC but **paused**. A failure sends an email to the deploying user.

Not built: `dim_peer_institution`. It comes from an outside API rather than Neon and is not in the mart spec.
