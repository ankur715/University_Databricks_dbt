# Learning notes

**Ingestion (ELT, idempotency).** A watermark alone misses rows that arrive late with an old timestamp, so each run rereads
72 hours and a MERGE ignores what is already stored. Trade-off: some rows are read again on every run.

**Exact duplicates.** `enrollments` has no key and holds identical rows. A copy number next to the row hash lets bronze match
the source exactly, and silver removes the duplicates.

**SCD type 2.** AUTO CDC and one MERGE give the same history. The MERGE has to stage a changed row twice, because it needs to
close one version and insert another.

**Data quality.** Known source defects are recorded as warnings (77 unreadable birth dates, 12 unknown majors), while a missing
key stops the pipeline. Failing on every defect would mean the pipeline never runs.

**Migration.** Shared key and metric definitions made it possible to compare platforms number by number. The three differences
were about timing and history, not logic.

**Security.** Group membership changes took from one to more than 5 minutes to reach queries. A leftover membership made a data check
fail even though the data was right, so access tests must confirm the membership both before and after.

**CI/CD.** Actions that receive secrets are limited to this repository's own branches, and the Databricks action is pinned to a commit.
