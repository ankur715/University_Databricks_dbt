"""Incrementally copy the Neon Postgres source tables into Unity Catalog bronze tables.

Bronze keeps every distinct version of a source row that has been seen. Each run rereads a lookback
window to catch late-arriving rows, and an insert-only MERGE skips rows that are already stored.
"""
from __future__ import annotations

import argparse
import logging
import uuid
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import unquote, urlsplit

from delta.tables import DeltaTable
from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
LOG = logging.getLogger("jdbc_incremental")
logging.getLogger("py4j").setLevel(logging.WARNING)

SOURCE_TABLES: dict[str, list[str]] = {
    "legacy_sis": ["terms", "programs", "students", "courses", "sections",
                   "section_instructors", "enrollments", "grades", "applications"],
    "legacy_hr": ["departments", "positions", "employees", "job_history"],
    "legacy_fin": ["cost_centers", "gl_transactions", "tuition_charges", "tuition_payments"],
}
LOOKBACK_HOURS = 72


def jdbc_options(url: str) -> dict[str, str]:
    """Turn a postgresql:// URL into Spark JDBC options."""
    parts = urlsplit(url.strip())
    if not (parts.hostname and parts.username and parts.password):
        raise ValueError("neon_url must look like postgresql://user:password@host/database")
    return {
        "url": f"jdbc:postgresql://{parts.hostname}:{parts.port or 5432}{parts.path}?sslmode=require",
        "driver": "org.postgresql.Driver",
        "user": unquote(parts.username),
        "password": unquote(parts.password),
        "fetchsize": "5000",
    }


def source_query(schema: str, table: str, watermark: str | None) -> str:
    """Build the extract query: everything on the first run, the lookback window after that."""
    query = f"select * from {schema}.{table}"
    if watermark is None:
        return query
    return (f"{query} where updated_at > timestamptz '{watermark}+00' "
            f"- interval '{LOOKBACK_HOURS} hours'")


def current_watermark(spark: SparkSession, target: str) -> str | None:
    """Return the newest updated_at already stored in bronze, as UTC text."""
    if not spark.catalog.tableExists(target):
        return None
    newest = F.date_format(F.max("updated_at"), "yyyy-MM-dd HH:mm:ss.SSSSSS")
    return spark.table(target).select(newest).first()[0]


def add_metadata(rows: DataFrame, batch_id: str) -> DataFrame:
    """Add a row hash, a counter for exact duplicates, and load metadata.

    The counter keeps source rows that are exact copies of each other, so bronze matches the source
    row for row. Copies share one updated_at, so they are always reread together.
    """
    hashed = rows.withColumn("_row_hash", F.sha2(F.to_json(F.struct(*rows.columns)), 256))
    copies = Window.partitionBy("_row_hash").orderBy("_row_hash")
    return (hashed.withColumn("_copy_no", F.row_number().over(copies))
            .withColumn("_batch_id", F.lit(batch_id))
            .withColumn("_ingested_at", F.current_timestamp()))


def load_table(spark: SparkSession, options: dict[str, str], catalog: str,
               schema: str, table: str, batch_id: str) -> tuple[str, int]:
    """Load one table and return its name with the number of rows added."""
    target = f"{catalog}.bronze.{schema}__{table}"
    query = source_query(schema, table, current_watermark(spark, target))
    batch = add_metadata(
        spark.read.format("jdbc").options(**options).option("query", query).load(), batch_id)
    if not spark.catalog.tableExists(target):
        batch.limit(0).write.format("delta").saveAsTable(target)
    (DeltaTable.forName(spark, target).alias("t")
     .merge(batch.alias("s"), "t._row_hash = s._row_hash and t._copy_no = s._copy_no")
     .whenNotMatchedInsertAll().execute())
    added = spark.table(target).where(F.col("_batch_id") == batch_id).count()
    LOG.info("%s: %d rows added", target, added)
    return target, added


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", default="northfield")
    catalog = parser.parse_args().catalog

    from databricks.sdk.runtime import dbutils, spark
    spark.conf.set("spark.sql.session.timeZone", "UTC")
    options = jdbc_options(dbutils.secrets.get("northfield", "neon_url"))
    batch_id = uuid.uuid4().hex
    jobs = [(schema, table) for schema, tables in SOURCE_TABLES.items() for table in tables]
    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(
            lambda job: load_table(spark, options, catalog, *job, batch_id), jobs))
    LOG.info("batch %s: %d tables, %d rows added",
             batch_id, len(results), sum(added for _, added in results))


if __name__ == "__main__":
    main()
