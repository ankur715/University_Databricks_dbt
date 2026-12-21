"""Run a .sql file or one statement on a SQL warehouse through the Databricks CLI.

Usage: python src/ops/run_sql.py <warehouse_id> <file.sql | "statement">
Statements are split on semicolons at the end of a line.
"""
from __future__ import annotations

import json
import logging
import re
import subprocess
import sys
import time
from pathlib import Path

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
LOG = logging.getLogger("run_sql")


def api(method: str, path: str, body: dict | None = None) -> dict:
    """Call the Databricks REST API with the CLI's own login."""
    cmd = ["databricks", "api", method, path]
    if body is not None:
        cmd += ["--json", json.dumps(body)]
    done = subprocess.run(cmd, check=False, capture_output=True, text=True, timeout=90)
    if done.returncode:
        raise RuntimeError(done.stderr.strip())
    return json.loads(done.stdout)


def run(warehouse_id: str, statement: str) -> list[list[str | None]]:
    """Run one statement, wait for it to finish and return its rows."""
    body = {"warehouse_id": warehouse_id, "statement": statement, "wait_timeout": "50s"}
    reply = api("post", "/api/2.0/sql/statements", body)
    while reply["status"]["state"] in ("PENDING", "RUNNING"):
        time.sleep(2)
        reply = api("get", f"/api/2.0/sql/statements/{reply['statement_id']}")
    if reply["status"]["state"] != "SUCCEEDED":
        raise RuntimeError(reply["status"].get("error", {}).get("message", "statement failed"))
    return reply.get("result", {}).get("data_array", [])


def split_statements(text: str) -> list[str]:
    """Drop comment lines and split on semicolons that end a line."""
    text = re.sub(r"^\s*--.*$", "", text, flags=re.MULTILINE)
    return [part.strip() for part in re.split(r";\s*(?:\n|$)", text) if part.strip()]


def main() -> None:
    warehouse_id, source = sys.argv[1:3]
    text = Path(source).read_text() if source.endswith(".sql") else source
    for statement in split_statements(text):
        LOG.info(statement.splitlines()[0][:100])
        for row in run(warehouse_id, statement):
            print("\t".join("" if v is None else str(v) for v in row))


if __name__ == "__main__":
    main()
