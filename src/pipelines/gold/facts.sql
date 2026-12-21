-- Facts. Foreign keys are never null: -1 points to the unknown member.

CREATE OR REFRESH MATERIALIZED VIEW gold.fact_enrollment (
  CONSTRAINT enrollment_key_present EXPECT (enrollment_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT known_members EXPECT (student_key <> -1 AND section_key <> -1 AND term_key <> -1),
  CONSTRAINT earned_within_attempted EXPECT (credits_earned <= credits_attempted)
) COMMENT 'One row per student, section and term' AS
WITH enriched AS (
  SELECT e.*, sec.section_key, t.term_key, coalesce(e.enroll_date, t.start_date) AS effective_date,
    g.grade_point_value, coalesce(g.counts_in_gpa, false) AS counts_in_gpa, coalesce(g.is_passing, false) AS is_passing,
    e.enroll_status IN ('ENROLLED', 'COMPLETED', 'WITHDRAWN') AS is_counted_for_credit
  FROM silver.enrollments_deduplicated e
  LEFT JOIN gold.dim_course_section sec ON e.section_id = sec.section_id AND sec.section_key <> -1
  LEFT JOIN gold.dim_term t ON e.term_id = t.term_id AND t.term_key <> -1
  LEFT JOIN silver.grade_scale g ON e.grade_letter = g.grade_letter
), measured AS (
  -- Major as of the enrollment date, else the current one
  SELECT x.*, coalesce(v.student_key, c.student_key, -1) AS student_key,
    if(x.is_counted_for_credit, x.credit_hours, 0) AS attempted
  FROM enriched x
  LEFT JOIN gold.dim_student v ON x.student_id = v.student_id AND v.student_key <> -1
    AND CAST(x.effective_date AS TIMESTAMP) >= v.valid_from AND CAST(x.effective_date AS TIMESTAMP) < v.valid_to
  LEFT JOIN gold.dim_student c ON x.student_id = c.student_id AND c.is_current AND c.student_key <> -1
)
SELECT ${catalog}.ops.key_hash(concat_ws('|', student_id, section_id)) AS enrollment_key, student_key,
  coalesce(section_key, -1) AS section_key, coalesce(term_key, -1) AS term_key,
  coalesce(CAST(date_format(enroll_date, 'yyyyMMdd') AS INT), -1) AS enroll_date_key,
  enrollment_id, student_id, section_id, term_id, enroll_status, grade_letter, is_counted_for_credit,
  CAST(attempted AS DECIMAL(4,1)) AS credits_attempted,
  CAST(if(enroll_status = 'COMPLETED' AND is_passing, attempted, 0) AS DECIMAL(4,1)) AS credits_earned,
  CAST(if(enroll_status = 'COMPLETED' AND counts_in_gpa, attempted, 0) AS DECIMAL(4,1)) AS gpa_credits,
  grade_point_value,
  CAST(if(enroll_status = 'COMPLETED' AND counts_in_gpa, grade_point_value * attempted, 0) AS DECIMAL(6,2)) AS grade_points,
  source_enrollment_count, updated_at AS source_updated_at
FROM measured;

CREATE OR REFRESH MATERIALIZED VIEW gold.fact_tuition_transactions (
  CONSTRAINT transaction_key_present EXPECT (transaction_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT known_members EXPECT (student_key <> -1 AND term_key <> -1)
) COMMENT 'One row per tuition charge or payment; signed_amount adds up to the balance owed' AS
WITH transactions AS (
  SELECT 'CHARGE' AS transaction_type, charge_id AS transaction_id, student_id, term_id, charge_type,
    CAST(NULL AS STRING) AS payment_method, is_reversal, charge_date AS transaction_date, amount, amount AS signed_amount
  FROM silver.tuition_charges
  UNION ALL
  SELECT 'PAYMENT', payment_id, student_id, term_id, NULL, payment_method, false, payment_date, amount, -amount
  FROM silver.tuition_payments
)
SELECT ${catalog}.ops.key_hash(concat_ws('|', x.transaction_type, x.transaction_id)) AS transaction_key,
  coalesce(v.student_key, c.student_key, -1) AS student_key, coalesce(t.term_key, -1) AS term_key,
  coalesce(CAST(date_format(x.transaction_date, 'yyyyMMdd') AS INT), -1) AS transaction_date_key,
  x.transaction_type, x.transaction_id, x.student_id, x.term_id, x.charge_type, x.payment_method, x.is_reversal,
  x.transaction_date, CAST(x.amount AS DECIMAL(12,2)) AS amount, CAST(x.signed_amount AS DECIMAL(12,2)) AS signed_amount
FROM transactions x
LEFT JOIN gold.dim_student v ON x.student_id = v.student_id AND v.student_key <> -1
  AND CAST(x.transaction_date AS TIMESTAMP) >= v.valid_from AND CAST(x.transaction_date AS TIMESTAMP) < v.valid_to
LEFT JOIN gold.dim_student c ON x.student_id = c.student_id AND c.is_current AND c.student_key <> -1
LEFT JOIN gold.dim_term t ON x.term_id = t.term_id AND t.term_key <> -1;

CREATE OR REFRESH MATERIALIZED VIEW gold.fact_headcount_monthly (
  CONSTRAINT headcount_key_present EXPECT (headcount_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT known_employee EXPECT (employee_key <> -1)
) COMMENT 'One row per active employee at each completed month end since 2025-07-31' AS
WITH active AS (
  SELECT m.date_day AS month_end_date, e.employee_id, e.employment_type
  FROM gold.dim_date m
  JOIN silver.employees e ON NOT e.has_invalid_termination AND e.hire_date <= m.date_day
    AND (e.termination_date IS NULL OR e.termination_date > m.date_day)
  WHERE m.date_day = last_day(m.date_day) AND m.date_day BETWEEN DATE'2025-07-31' AND current_date()
)
SELECT ${catalog}.ops.key_hash(concat_ws('|', a.employee_id, a.month_end_date)) AS headcount_key,
  CAST(date_format(a.month_end_date, 'yyyyMMdd') AS INT) AS month_end_date_key,
  coalesce(v.employee_key, -1) AS employee_key, coalesce(v.department_key, -1) AS department_key, a.employee_id,
  v.department_id, v.position_id, coalesce(v.is_faculty, false) AS is_faculty, a.employment_type, a.month_end_date,
  date_format(a.month_end_date, 'yyyy-MM') AS year_month, 1 AS headcount,
  CAST(CASE a.employment_type WHEN 'PT' THEN 0.5 WHEN 'ADJUNCT' THEN 0.25 ELSE 1 END AS DECIMAL(3,2)) AS fte
FROM active a
LEFT JOIN gold.dim_employee v ON a.employee_id = v.employee_id AND v.employee_key <> -1
  AND a.month_end_date >= v.valid_from AND a.month_end_date < v.valid_to;

CREATE OR REFRESH MATERIALIZED VIEW gold.fact_admissions_funnel (
  CONSTRAINT application_key_present EXPECT (application_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT known_term EXPECT (term_key <> -1)
) COMMENT 'One row per application with its milestone dates; keys are -1 until a milestone is reached' AS
WITH enriched AS (
  SELECT a.*, t.term_key, s.student_key, if(a.enrolled_student_id IS NOT NULL, t.start_date, NULL) AS enrolled_date
  FROM silver.applications a
  LEFT JOIN gold.dim_term t ON a.term_id = t.term_id AND t.term_key <> -1
  LEFT JOIN gold.dim_student s ON a.enrolled_student_id = s.student_id AND s.is_current AND s.student_key <> -1
)
SELECT ${catalog}.ops.key_hash(CAST(application_id AS STRING)) AS application_key, coalesce(term_key, -1) AS term_key,
  coalesce(student_key, -1) AS student_key,
  coalesce(CAST(date_format(application_date, 'yyyyMMdd') AS INT), -1) AS applied_date_key,
  coalesce(CAST(date_format(admit_date, 'yyyyMMdd') AS INT), -1) AS admitted_date_key,
  coalesce(CAST(date_format(deposit_date, 'yyyyMMdd') AS INT), -1) AS deposited_date_key,
  coalesce(CAST(date_format(enrolled_date, 'yyyyMMdd') AS INT), -1) AS enrolled_date_key,
  application_id, program_id, term_id, enrolled_student_id, application_status, 1 AS application_count,
  admit_date IS NOT NULL AS is_admitted, deposit_date IS NOT NULL AS is_deposited,
  enrolled_student_id IS NOT NULL AS is_enrolled, datediff(admit_date, application_date) AS days_to_admit,
  datediff(deposit_date, admit_date) AS days_admit_to_deposit,
  datediff(enrolled_date, application_date) AS days_application_to_enroll
FROM enriched;
