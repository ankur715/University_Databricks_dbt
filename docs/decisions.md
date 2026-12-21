# Decisions

| # | Decision | Alternatives | Why |
|---|---|---|---|
| 1 | Use the existing local copy of the Snowflake repo as the reference, read-only | Clone it again | It is clean and level with its remote-tracking branch |
| 2 | Copy both specs with a source note and absolute links | Rewrite them | They are the shared cross-platform contract, so the content must stay identical |
| 3 | Expect `dim_student` to differ from Snowflake (2,020 rows there) on a first load | Import the Snowflake snapshot | The source overwrites `program_id` and holds 2,000 students. The 20 extra versions exist only in Snowflake's snapshot history. To be confirmed in reconciliation |
| 4 | Ingest from Neon over JDBC | CSV export to a volume, then Auto Loader | Tested on serverless: the Neon host resolves, port 5432 opens and Postgres accepts SSL; the Spark `jdbc` Postgres driver loads. A real read is still to be run |
| 5 | Use the newest `updated_at` in each bronze table as its watermark | A separate watermark table | The watermark cannot drift from the data, and a failed load needs no repair |
| 6 | Insert-only MERGE on row hash plus copy number | Append; MERGE on primary key | Reruns add nothing, row versions are kept for SCD2, and exact duplicates in `enrollments` still match the source count |
