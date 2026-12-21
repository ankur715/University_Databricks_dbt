# Decisions

| # | Decision | Alternatives | Why |
|---|---|---|---|
| 1 | Use the existing local copy of the Snowflake repo as the reference, read-only | Clone it again | It is clean and level with its remote-tracking branch |
| 2 | Copy both specs with a source note and absolute links | Rewrite them | They are the shared cross-platform contract, so the content must stay identical |
| 3 | Expect `dim_student` to differ from Snowflake (2,020 rows there) on a first load | Import the Snowflake snapshot | The source overwrites `program_id` and holds 2,000 students. The 20 extra versions exist only in Snowflake's snapshot history. To be confirmed in reconciliation |

Pending: Neon connectivity from Databricks serverless (JDBC or the CSV fallback). It needs a workspace login first.
