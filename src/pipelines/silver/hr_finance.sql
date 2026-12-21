-- HR and finance: one clean, typed row per source key.

CREATE OR REFRESH MATERIALIZED VIEW silver.departments (
  CONSTRAINT department_id_present EXPECT (department_id IS NOT NULL) ON VIOLATION FAIL UPDATE
) COMMENT 'Departments, school offices and the university root' AS
SELECT department_id, upper(trim(department_code)) AS department_code,
  -- fix only all-upper or all-lower names; mixed case such as "Dean's" is left alone
  if(trim(department_name) IN (upper(trim(department_name)), lower(trim(department_name))),
     initcap(trim(department_name)), trim(department_name)) AS department_name,
  nullif(upper(trim(school_code)), '') AS school_code, nullif(trim(school_name), '') AS school_name,
  parent_department_id, upper(trim(is_academic)) = 'Y' AS is_academic, updated_at
FROM bronze.legacy_hr__departments
QUALIFY row_number() OVER (PARTITION BY department_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.positions (
  CONSTRAINT position_id_present EXPECT (position_id IS NOT NULL) ON VIOLATION FAIL UPDATE
) COMMENT 'Job positions' AS
SELECT position_id, upper(trim(position_code)) AS position_code, trim(position_title) AS position_title,
  upper(trim(job_family)) AS job_family, upper(trim(is_faculty)) = 'Y' AS is_faculty, updated_at
FROM bronze.legacy_hr__positions
QUALIFY row_number() OVER (PARTITION BY position_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.employees (
  CONSTRAINT employee_id_present EXPECT (employee_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT termination_after_hire EXPECT (NOT has_invalid_termination),
  CONSTRAINT known_employment_type EXPECT (employment_type <> 'UNKNOWN')
) COMMENT 'Current employee attributes; salary is left out on purpose' AS
SELECT employee_id, upper(trim(employee_number)) AS employee_number, initcap(trim(first_name)) AS first_name,
  initcap(trim(last_name)) AS last_name, nullif(lower(trim(email)), '') AS email, hire_date, termination_date,
  coalesce(termination_date < hire_date, false) AS has_invalid_termination, department_id, position_id,
  CASE WHEN upper(trim(employment_type)) IN ('FT', 'PT', 'ADJUNCT') THEN upper(trim(employment_type))
    ELSE 'UNKNOWN' END AS employment_type, updated_at
FROM bronze.legacy_hr__employees
QUALIFY row_number() OVER (PARTITION BY employee_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.job_history (
  CONSTRAINT job_history_id_present EXPECT (job_history_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT dates_in_order EXPECT (end_date IS NULL OR end_date >= effective_date)
) COMMENT 'Employee assignments over time, as kept by the HR system' AS
SELECT job_history_id, employee_id, department_id, position_id, effective_date, end_date,
  upper(trim(change_reason)) AS change_reason, updated_at
FROM bronze.legacy_hr__job_history
QUALIFY row_number() OVER (PARTITION BY job_history_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.tuition_charges (
  CONSTRAINT charge_id_present EXPECT (charge_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT reversal_sign EXPECT (is_reversal = (amount < 0))
) COMMENT 'Tuition and fee charges; reversals are negative' AS
SELECT charge_id, student_id, upper(trim(term_id)) AS term_id, upper(trim(charge_type)) AS charge_type, amount,
  charge_date, upper(trim(is_reversal)) = 'Y' AS is_reversal, updated_at
FROM bronze.legacy_fin__tuition_charges
QUALIFY row_number() OVER (PARTITION BY charge_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.tuition_payments (
  CONSTRAINT payment_id_present EXPECT (payment_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT positive_amount EXPECT (amount > 0)
) COMMENT 'Tuition payments' AS
SELECT payment_id, student_id, upper(trim(term_id)) AS term_id, amount, upper(trim(payment_method)) AS payment_method,
  payment_date, updated_at
FROM bronze.legacy_fin__tuition_payments
QUALIFY row_number() OVER (PARTITION BY payment_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;
