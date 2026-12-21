-- Access rules for gold. Safe to rerun. The account groups must exist first (docs/security.md).
--   nf_reporter     reads all gold rows, with personal data masked
--   nf_engineering  reads only students in School of Engineering programs, with personal data masked
--   nf_pii_reader   added to either group's members to unmask personal data
CREATE TABLE IF NOT EXISTS northfield.ops.department_access (group_name STRING, department_id INT)
  COMMENT 'Departments a restricted group may see';
INSERT OVERWRITE northfield.ops.department_access
  SELECT 'nf_engineering', department_id FROM northfield.silver.departments WHERE school_code = 'SOE';

CREATE OR REPLACE FUNCTION northfield.ops.mask_email(email STRING) RETURNS STRING
  COMMENT 'Hides the part before the @ unless the reader is in nf_pii_reader'
  RETURN CASE WHEN is_account_group_member('nf_pii_reader') THEN email ELSE regexp_replace(email, '^[^@]+', '*****') END;
CREATE OR REPLACE FUNCTION northfield.ops.mask_birth_date(birth_date DATE) RETURNS DATE
  COMMENT 'Shows only the birth year (as 1 January) unless the reader is in nf_pii_reader'
  RETURN CASE WHEN is_account_group_member('nf_pii_reader') THEN birth_date ELSE trunc(birth_date, 'YEAR') END;
CREATE OR REPLACE FUNCTION northfield.ops.department_filter(row_department_id INT) RETURNS BOOLEAN
  COMMENT 'Limits nf_engineering to its own departments; other groups see every row'
  RETURN NOT is_account_group_member('nf_engineering') OR EXISTS (
    SELECT 1 FROM northfield.ops.department_access a
    WHERE a.group_name = 'nf_engineering' AND a.department_id = row_department_id);

ALTER MATERIALIZED VIEW northfield.gold.dim_student ALTER COLUMN email SET MASK northfield.ops.mask_email;
ALTER MATERIALIZED VIEW northfield.gold.dim_student ALTER COLUMN birth_date SET MASK northfield.ops.mask_birth_date;
ALTER MATERIALIZED VIEW northfield.gold.dim_employee ALTER COLUMN email SET MASK northfield.ops.mask_email;
ALTER MATERIALIZED VIEW northfield.gold.dim_student SET ROW FILTER northfield.ops.department_filter ON (program_department_id);

GRANT USE CATALOG ON CATALOG northfield TO `nf_reporter`;
GRANT USE SCHEMA, SELECT ON SCHEMA northfield.gold TO `nf_reporter`;
GRANT USE CATALOG ON CATALOG northfield TO `nf_engineering`;
GRANT USE SCHEMA ON SCHEMA northfield.gold TO `nf_engineering`;
-- Dimensions only: the fact tables have no department column to filter on.
GRANT SELECT ON TABLE northfield.gold.dim_student TO `nf_engineering`;
GRANT SELECT ON TABLE northfield.gold.dim_term TO `nf_engineering`;
GRANT SELECT ON TABLE northfield.gold.dim_date TO `nf_engineering`;
GRANT SELECT ON TABLE northfield.gold.dim_department TO `nf_engineering`;
GRANT SELECT ON TABLE northfield.gold.dim_course_section TO `nf_engineering`;
