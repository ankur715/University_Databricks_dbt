-- Unity Catalog objects. Safe to rerun.
CREATE CATALOG IF NOT EXISTS northfield COMMENT 'Northfield University (fictional) learning lakehouse';
CREATE SCHEMA IF NOT EXISTS northfield.bronze COMMENT 'Source rows as received, with load metadata';
CREATE SCHEMA IF NOT EXISTS northfield.silver COMMENT 'Deduplicated, typed and cleaned entities';
CREATE SCHEMA IF NOT EXISTS northfield.gold COMMENT 'Star schema marts defined in shared/MART_SPEC.md';
CREATE SCHEMA IF NOT EXISTS northfield.ops COMMENT 'Watermarks, run logs and reconciliation';
CREATE VOLUME IF NOT EXISTS northfield.bronze.landing COMMENT 'Landing area for file-based loads';
CREATE OR REPLACE FUNCTION northfield.ops.key_hash(natural_key STRING) RETURNS BIGINT
  COMMENT 'Surrogate key from shared/MART_SPEC.md: first 15 hex characters of the MD5, as a number'
  RETURN CAST(conv(substr(md5(natural_key), 1, 15), 16, 10) AS BIGINT);
