"""Hand-written SCD type 2 for student majors, using one Delta MERGE.

It gives the same result as the AUTO CDC flow in src/pipelines/silver/sis.sql, to show what that flow
does. A changed student needs two actions, closing the old row and inserting the new one, but MERGE
allows one action per matched row. So changed students are staged twice: once with their key, to
close the old version, and once with a null key, which never matches and is therefore inserted.
"""
from __future__ import annotations

import argparse
import logging

from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import IntegerType, StructField, StructType, TimestampType

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
LOG = logging.getLogger("scd2_manual_merge")
logging.getLogger("py4j").setLevel(logging.WARNING)


def create_target(spark: SparkSession, target: str) -> None:
    """Create the history table if it does not exist."""
    spark.sql(f"""create table if not exists {target} (
        student_id int, program_id int, valid_from timestamp, valid_to timestamp, is_current boolean)
        comment 'SCD type 2 history of student majors, built with a hand-written MERGE'""")


def merge_scd2(spark: SparkSession, changes: DataFrame, target: str) -> None:
    """Apply one row per student (student_id, program_id, updated_at) to the history table."""
    current = spark.table(target).where("is_current").select(
        "student_id", F.col("program_id").alias("old_program_id"), "valid_from")
    joined = changes.join(current, "student_id", "left")
    changed = joined.where("valid_from is not null and not (program_id <=> old_program_id) "
                           "and updated_at > valid_from")
    new = joined.where("valid_from is null")
    columns = ["merge_key", "student_id", "program_id", "updated_at"]
    staged = (changed.withColumn("merge_key", F.col("student_id")).select(columns)
              .unionByName(changed.withColumn("merge_key", F.lit(None).cast("int")).select(columns))
              .unionByName(new.withColumn("merge_key", F.col("student_id")).select(columns)))
    staged.createOrReplaceTempView("staged_changes")
    spark.sql(f"""
        merge into {target} t using staged_changes s
        on t.student_id = s.merge_key and t.is_current
        when matched then update set valid_to = s.updated_at, is_current = false
        when not matched then insert (student_id, program_id, valid_from, valid_to, is_current)
          values (s.student_id, s.program_id, s.updated_at, null, true)""")


def self_test(spark: SparkSession, target: str) -> None:
    """Check insert, change, rerun and stale-row behaviour on made-up rows in a throwaway table."""
    schema = StructType([StructField("student_id", IntegerType()), StructField("program_id", IntegerType()),
                         StructField("day", IntegerType())])

    def batch(*rows: tuple[int, int, int]) -> DataFrame:
        return (spark.createDataFrame(rows, schema)
                .withColumn("updated_at", F.expr("timestamp'2026-01-01' + make_interval(0,0,0,day)").cast(TimestampType()))
                .drop("day"))

    spark.sql(f"drop table if exists {target}")
    create_target(spark, target)
    try:
        merge_scd2(spark, batch((1, 10, 1), (2, 20, 1)), target)
        second = batch((1, 11, 5), (2, 20, 5), (3, 30, 5))
        merge_scd2(spark, second, target)
        merge_scd2(spark, second, target)
        merge_scd2(spark, batch((1, 99, 2)), target)
        rows = [(r.student_id, r.program_id, r.is_current, r.valid_to and r.valid_to.day)
                for r in spark.table(target).orderBy("student_id", "valid_from").collect()]
        expected = [(1, 10, False, 6), (1, 11, True, None), (2, 20, True, None), (3, 30, True, None)]
        if rows != expected:
            raise AssertionError(f"expected {expected}, got {rows}")
        LOG.info("self-test passed: %s", rows)
    finally:
        spark.sql(f"drop table if exists {target}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default="northfield")
    catalog = parser.parse_args().catalog
    from databricks.sdk.runtime import spark
    spark.conf.set("spark.sql.session.timeZone", "UTC")

    self_test(spark, f"{catalog}.ops.scd2_self_test")
    target = f"{catalog}.silver.student_major_history_manual"
    create_target(spark, target)
    merge_scd2(spark, spark.table(f"{catalog}.silver.students").select(
        "student_id", "program_id", "updated_at"), target)
    compare = "select student_id, program_id, {} is null as is_current from {}.silver.{}"
    manual = spark.sql(compare.format("valid_to", catalog, "student_major_history_manual"))
    auto = spark.sql(compare.format("__END_AT", catalog, "student_major_history"))
    difference = manual.exceptAll(auto).count() + auto.exceptAll(manual).count()
    LOG.info("%d versions, %d rows differ from AUTO CDC", manual.count(), difference)
    if difference:
        raise RuntimeError("manual SCD2 does not match AUTO CDC")


if __name__ == "__main__":
    main()
