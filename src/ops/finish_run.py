"""Last task of the job: run the gold checks, log the run in ops.pipeline_runs, and fail if needed."""
from __future__ import annotations

import argparse
import logging

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
LOG = logging.getLogger("finish_run")
logging.getLogger("py4j").setLevel(logging.WARNING)

TASKS = ("ingest", "transform", "scd2")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default="northfield")
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--started-at", required=True)
    for task in TASKS:
        parser.add_argument(f"--{task}", required=True, help=f"result state of the {task} task")
    args = parser.parse_args()
    from databricks.sdk.runtime import spark
    spark.conf.set("spark.sql.session.timeZone", "UTC")

    states = {task: getattr(args, task) for task in TASKS}
    tasks_ok = all(state == "success" for state in states.values())
    failed_checks: list[str] = []
    if tasks_ok:
        failed_checks = [row.check_name for row in
                         spark.table(f"{args.catalog}.ops.gold_checks").where("failures <> 0").collect()]
    status = "SUCCESS" if tasks_ok and not failed_checks else "FAILED"
    details = "; ".join([f"{task}={state}" for task, state in states.items()] + failed_checks)

    table = f"{args.catalog}.ops.pipeline_runs"
    spark.sql(f"""create table if not exists {table} (
        run_id string comment 'Lakeflow Jobs run id', status string comment 'SUCCESS or FAILED',
        started_at timestamp, finished_at timestamp,
        bronze_rows_added bigint comment 'Rows added to bronze since the run started',
        details string comment 'Task states and names of failed checks')
        comment 'One row per run of the nightly job'""")
    tables = spark.sql(f"show tables in {args.catalog}.bronze").select("tableName").collect()
    added = sum(spark.table(f"{args.catalog}.bronze.{t.tableName}")
                .where(f"_ingested_at >= timestamp'{args.started_at}'").count()
                for t in tables if t.tableName.startswith("legacy_"))
    spark.sql(f"""merge into {table} t using (select :run_id as run_id) s on t.run_id = s.run_id
        when matched then update set status = :status, finished_at = current_timestamp(),
          bronze_rows_added = :added, details = :details
        when not matched then insert
          (run_id, status, started_at, finished_at, bronze_rows_added, details) values
          (:run_id, :status, cast(:started_at as timestamp), current_timestamp(), :added, :details)""",
              args={"run_id": args.run_id, "status": status, "added": added, "details": details,
                    "started_at": args.started_at})
    LOG.info("%s: %d bronze rows added, %s", status, added, details)
    if status == "FAILED":
        raise RuntimeError(details)


if __name__ == "__main__":
    main()
