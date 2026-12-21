-- Metrics in the shared cross-platform format (shared/MART_SPEC.md) and data checks on gold.
CREATE OR REPLACE VIEW northfield.ops.reconciliation_metrics
COMMENT 'Reconciliation metrics computed from the gold marts' AS
WITH terms AS (
  SELECT term_id, CAST(sum(credits_attempted) AS STRING) AS attempted, CAST(sum(credits_earned) AS STRING) AS earned,
    CAST(sum(grade_points) AS STRING) AS points, count(DISTINCT if(credits_attempted > 0, student_id, NULL)) AS students
  FROM northfield.gold.fact_enrollment GROUP BY term_id
), m AS (
  SELECT 'headcount' AS metric, year_month AS dimension, CAST(count(*) AS STRING) AS value
  FROM northfield.gold.fact_headcount_monthly GROUP BY year_month
  UNION ALL SELECT 'net_tuition', term_id, CAST(sum(signed_amount) AS STRING)
  FROM northfield.gold.fact_tuition_transactions WHERE transaction_type = 'CHARGE' GROUP BY term_id
  UNION ALL SELECT 'total_credits_attempted', term_id, attempted FROM terms
  UNION ALL SELECT 'total_credits_earned', term_id, earned FROM terms
  UNION ALL SELECT 'total_grade_points', term_id, points FROM terms
  UNION ALL SELECT 'student_headcount', term_id, CAST(students AS STRING) FROM terms
  UNION ALL SELECT 'row_count', 'bridge_section_instructor', CAST(count(*) AS STRING) FROM northfield.gold.bridge_section_instructor
  UNION ALL SELECT 'row_count', 'dim_course_section', CAST(count(*) AS STRING) FROM northfield.gold.dim_course_section WHERE section_key <> -1
  UNION ALL SELECT 'row_count', 'dim_department', CAST(count(*) AS STRING) FROM northfield.gold.dim_department WHERE department_key <> -1
  UNION ALL SELECT 'row_count', 'dim_employee', CAST(count(*) AS STRING) FROM northfield.gold.dim_employee WHERE employee_key <> -1
  UNION ALL SELECT 'row_count', 'dim_student', CAST(count(*) AS STRING) FROM northfield.gold.dim_student WHERE student_key <> -1
  UNION ALL SELECT 'row_count', 'dim_term', CAST(count(*) AS STRING) FROM northfield.gold.dim_term WHERE term_key <> -1
  UNION ALL SELECT 'row_count', 'fact_admissions_funnel', CAST(count(*) AS STRING) FROM northfield.gold.fact_admissions_funnel
  UNION ALL SELECT 'row_count', 'fact_enrollment', CAST(count(*) AS STRING) FROM northfield.gold.fact_enrollment
  UNION ALL SELECT 'row_count', 'fact_headcount_monthly', CAST(count(*) AS STRING) FROM northfield.gold.fact_headcount_monthly
  UNION ALL SELECT 'row_count', 'fact_tuition_transactions', CAST(count(*) AS STRING) FROM northfield.gold.fact_tuition_transactions
)
SELECT 'databricks' AS platform, metric, dimension, value,
  date_format(current_timestamp(), "yyyy-MM-dd'T'HH:mm:ss'Z'") AS computed_at
FROM m;

CREATE OR REPLACE VIEW northfield.ops.gold_checks
COMMENT 'Each check lists the number of offending rows; 0 means it passes' AS
SELECT 'dim_date key is unique' AS check_name, count(*) - count(DISTINCT date_key) AS failures FROM northfield.gold.dim_date
UNION ALL SELECT 'dim_term key is unique', count(*) - count(DISTINCT term_key) FROM northfield.gold.dim_term
UNION ALL SELECT 'dim_student key is unique', count(*) - count(DISTINCT student_key) FROM northfield.gold.dim_student
UNION ALL SELECT 'dim_course_section key is unique', count(*) - count(DISTINCT section_key) FROM northfield.gold.dim_course_section
UNION ALL SELECT 'dim_department key is unique', count(*) - count(DISTINCT department_key) FROM northfield.gold.dim_department
UNION ALL SELECT 'dim_employee key is unique', count(*) - count(DISTINCT employee_key) FROM northfield.gold.dim_employee
UNION ALL SELECT 'bridge key is unique', count(*) - count(DISTINCT section_instructor_key) FROM northfield.gold.bridge_section_instructor
UNION ALL SELECT 'fact_enrollment grain is unique', count(*) - count(DISTINCT student_id, section_id) FROM northfield.gold.fact_enrollment
UNION ALL SELECT 'fact_tuition_transactions grain is unique', count(*) - count(DISTINCT transaction_type, transaction_id) FROM northfield.gold.fact_tuition_transactions
UNION ALL SELECT 'fact_headcount_monthly grain is unique', count(*) - count(DISTINCT employee_id, month_end_date) FROM northfield.gold.fact_headcount_monthly
UNION ALL SELECT 'fact_admissions_funnel grain is unique', count(*) - count(DISTINCT application_id) FROM northfield.gold.fact_admissions_funnel
UNION ALL SELECT 'every dimension has one unknown member', 6 - count(*) FROM (
  SELECT date_key AS k FROM northfield.gold.dim_date UNION ALL SELECT term_key FROM northfield.gold.dim_term
  UNION ALL SELECT student_key FROM northfield.gold.dim_student UNION ALL SELECT section_key FROM northfield.gold.dim_course_section
  UNION ALL SELECT department_key FROM northfield.gold.dim_department UNION ALL SELECT employee_key FROM northfield.gold.dim_employee) WHERE k = -1
UNION ALL SELECT 'fact_enrollment has no unknown keys', count_if(student_key = -1 OR section_key = -1 OR term_key = -1) FROM northfield.gold.fact_enrollment
UNION ALL SELECT 'bridge weights add up to 1', count(*) FROM (
  SELECT section_id FROM northfield.gold.bridge_section_instructor GROUP BY section_id HAVING abs(sum(allocation_weight) - 1) > 0.0001)
UNION ALL SELECT 'every student and section pair is in fact_enrollment', abs((SELECT count(DISTINCT student_id, section_id) FROM northfield.silver.enrollments)
  - (SELECT count(*) FROM northfield.gold.fact_enrollment))
UNION ALL SELECT 'dim_student versions are contiguous', count_if(nxt <> valid_to) FROM (
  SELECT valid_to, lead(valid_from) OVER (PARTITION BY student_id ORDER BY valid_from) AS nxt FROM northfield.gold.dim_student)
UNION ALL SELECT 'dim_employee versions are contiguous', count_if(nxt <> valid_to) FROM (
  SELECT valid_to, lead(valid_from) OVER (PARTITION BY employee_id ORDER BY valid_from) AS nxt FROM northfield.gold.dim_employee)
UNION ALL SELECT 'one current version per student', count(*) FROM (
  SELECT student_id FROM northfield.gold.dim_student GROUP BY student_id HAVING count_if(is_current) <> 1)
UNION ALL SELECT 'one current version per employee', count(*) FROM (
  SELECT employee_id FROM northfield.gold.dim_employee GROUP BY employee_id HAVING count_if(is_current) <> 1);
