# Decisions

| # | Decision | Alternatives | Why |
|---|---|---|---|
| 1 | Use the existing local copy of the Snowflake repo as the reference, read-only | Clone it again | It is clean and level with its remote-tracking branch |
| 2 | Copy both specs with a source note and absolute links | Rewrite them | They are the shared cross-platform contract, so the content must stay identical |
| 3 | Expect `dim_student` to differ from Snowflake (2,020 rows there) on a first load | Import the Snowflake snapshot | The source overwrites `program_id` and holds 2,000 students. The 20 extra versions exist only in Snowflake's snapshot history. Confirmed in reconciliation |
| 4 | Ingest from Neon over JDBC | CSV export to a volume, then Auto Loader | Tested on serverless: the Neon host resolves, port 5432 opens and Postgres accepts SSL; the Spark `jdbc` Postgres driver loads. Confirmed by the first load: 64,157 rows |
| 5 | Use the newest `updated_at` in each bronze table as its watermark | A separate watermark table | The watermark cannot drift from the data, and a failed load needs no repair |
| 6 | Insert-only MERGE on row hash plus copy number | Append; MERGE on primary key | Reruns add nothing, row versions are kept for SCD2, and exact duplicates in `enrollments` still match the source count |
| 7 | Materialized views for silver and gold | Streaming tables throughout | About 64,000 rows rebuild in roughly a minute, and full recomputation cannot drift |
| 8 | Two self joins for the department hierarchy | Recursive query | The hierarchy has three levels; an expectation fails the pipeline if a deeper one appears |
| 9 | Leave out `dim_peer_institution` | Port the API extractor | Not in the mart spec or in Neon |
| 10 | One job instead of a separate ingestion job | Two jobs | One run to monitor and log |
| 11 | Mask email and birth date; no SSN mask | Invent an SSN column | The source has no SSN |
| 12 | Row filter on `dim_student` only; `nf_engineering` gets no facts | Filter facts through a lookup | Facts have no department column |
| 13 | dbt builds into `dbt_*` schemas with no grants | Share `gold` | Keeps both tracks comparable, and unmasked copies stay private to the owner |

Known limit: Spark's `initcap` only capitalises after spaces, so a name such as O'Neil becomes O'neil. It affects display only.
