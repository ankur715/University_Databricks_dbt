"""Export ops.reconciliation_metrics to CSV and compare it with the Snowflake repo's file.

Usage: python src/ops/export_metrics.py <warehouse_id> <snowflake_metrics.csv>
"""
from __future__ import annotations

import csv
import sys
from decimal import Decimal
from pathlib import Path

from run_sql import run

OUT = Path("reconciliation")
FIELDS = ["platform", "metric", "dimension", "value", "computed_at"]


def plain(value: str) -> str:
    """Write whole numbers without a decimal part, like the Snowflake export."""
    number = Decimal(value)
    return str(int(number)) if number == int(number) else str(number)


def main() -> None:
    warehouse_id, other_path = sys.argv[1:3]
    rows = run(warehouse_id, f"select {', '.join(FIELDS)} from northfield.ops.reconciliation_metrics "
                             "order by metric, dimension")
    rows = [[*r[:3], plain(r[3]), r[4]] for r in rows]
    OUT.mkdir(exist_ok=True)
    with (OUT / "metrics.csv").open("w", newline="") as handle:
        csv.writer(handle, lineterminator="\n").writerows([FIELDS, *rows])
    mine = {(r[1], r[2]): Decimal(r[3]) for r in rows}
    with open(other_path, newline="") as handle:
        other = {(r["metric"], r["dimension"]): Decimal(r["value"]) for r in csv.DictReader(handle)}
    keys = sorted(mine.keys() | other.keys())
    different = [k for k in keys if mine.get(k) != other.get(k)]
    print(f"{len(keys) - len(different)} of {len(keys)} metrics match")
    for key in different:
        print(f"DIFF {key[0]} {key[1]}: databricks={mine.get(key)} snowflake={other.get(key)}")


if __name__ == "__main__":
    main()
