-- Dimensions. Each has an unknown member with key -1, except where shared/MART_SPEC.md says otherwise.

CREATE OR REFRESH MATERIALIZED VIEW gold.dim_date (
  CONSTRAINT date_key_present EXPECT (date_key IS NOT NULL) ON VIOLATION FAIL UPDATE
) COMMENT 'One row per calendar day, 2020 to 2030' AS
WITH days AS (SELECT explode(sequence(DATE'2020-01-01', DATE'2030-12-31')) AS d)
SELECT CAST(date_format(d, 'yyyyMMdd') AS INT) AS date_key, d AS date_day, year(d) AS year, quarter(d) AS quarter,
  month(d) AS month, date_format(d, 'MMMM') AS month_name, day(d) AS day_of_month, weekday(d) + 1 AS day_of_week,
  date_format(d, 'E') AS day_name, weekday(d) >= 5 AS is_weekend, date_sub(d, weekday(d)) AS week_start_date,
  if(month(d) >= 7, concat(year(d), '-', year(d) + 1), concat(year(d) - 1, '-', year(d))) AS academic_year
FROM days
UNION ALL
SELECT -1, NULL, NULL, NULL, NULL, 'Unknown', NULL, NULL, 'Unknown', NULL, NULL, 'Unknown';

CREATE OR REFRESH MATERIALIZED VIEW gold.dim_term (
  CONSTRAINT term_key_present EXPECT (term_key IS NOT NULL) ON VIOLATION FAIL UPDATE
) COMMENT 'One row per academic term' AS
SELECT ${catalog}.ops.key_hash(term_id) AS term_key, term_id, term_name, academic_year, term_season, start_date, end_date,
  census_date, row_number() OVER (ORDER BY start_date) AS term_sequence,
  coalesce(current_date() BETWEEN start_date AND end_date, false) AS is_current_term
FROM silver.terms
UNION ALL
SELECT -1, 'UNKNOWN', 'Unknown', 'Unknown', 'Unknown', NULL, NULL, NULL, NULL, false;

CREATE OR REFRESH MATERIALIZED VIEW gold.dim_student (
  CONSTRAINT student_key_present EXPECT (student_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT valid_range EXPECT (valid_from < valid_to)
) COMMENT 'Students, SCD type 2 on major; other attributes show the current value on every version' AS
WITH versions AS (
  -- The source keeps no history, so the first version seen is dated back to 1900
  SELECT student_id, program_id,
    if(row_number() OVER (PARTITION BY student_id ORDER BY __START_AT) = 1, TIMESTAMP'1900-01-01 00:00:00', __START_AT) AS valid_from,
    coalesce(__END_AT, TIMESTAMP'9999-12-31 00:00:00') AS valid_to, __END_AT IS NULL AS is_current
  FROM silver.student_major_history
)
SELECT ${catalog}.ops.key_hash(concat_ws('|', v.student_id, date_format(v.valid_from, 'yyyy-MM-dd HH:mm:ss.SSSSSS'))) AS student_key,
  v.student_id, s.student_number, s.first_name, s.last_name, s.preferred_name, s.email, s.birth_date, s.gender,
  s.residency, s.admit_term_id, s.student_status, v.program_id, coalesce(p.program_code, 'UNKNOWN') AS program_code,
  coalesce(p.program_name, 'Unknown') AS program_name, coalesce(p.degree_level, 'Unknown') AS degree_level,
  p.department_id AS program_department_id, v.valid_from, v.valid_to, v.is_current
FROM versions v
LEFT JOIN silver.students s ON v.student_id = s.student_id
LEFT JOIN silver.programs p ON v.program_id = p.program_id
UNION ALL
SELECT -1, -1, 'UNKNOWN', 'Unknown', 'Unknown', NULL, NULL, NULL, 'U', NULL, NULL, 'Unknown', -1, 'UNKNOWN', 'Unknown',
  'Unknown', NULL, TIMESTAMP'1900-01-01 00:00:00', TIMESTAMP'9999-12-31 00:00:00', true;

CREATE OR REFRESH MATERIALIZED VIEW gold.dim_course_section (
  CONSTRAINT section_key_present EXPECT (section_key IS NOT NULL) ON VIOLATION FAIL UPDATE
) COMMENT 'One row per section with its course attributes' AS
SELECT ${catalog}.ops.key_hash(CAST(s.section_id AS STRING)) AS section_key, s.section_id, s.section_number, s.term_id, s.course_id,
  c.subject_code, c.course_number, concat(c.subject_code, ' ', c.course_number) AS course_code, c.course_title,
  c.credit_hours, c.course_level, c.department_id, s.primary_instructor_id AS primary_instructor_employee_id,
  s.modality, s.capacity
FROM silver.sections s LEFT JOIN silver.courses c ON s.course_id = c.course_id
UNION ALL
SELECT -1, -1, 'UNK', 'UNKNOWN', -1, 'UNK', 'UNK', 'Unknown', 'Unknown', NULL, 'Unknown', NULL, NULL, 'Unknown', NULL;

-- The hierarchy has exactly three levels, so two self joins replace the recursive query used on Snowflake.
CREATE OR REFRESH MATERIALIZED VIEW gold.dim_department (
  CONSTRAINT department_key_present EXPECT (department_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT hierarchy_at_most_three_levels EXPECT (NOT has_deeper_parent) ON VIOLATION FAIL UPDATE
) COMMENT 'Departments with the university, school and department hierarchy flattened' AS
WITH levels AS (
  SELECT d.*, p.department_name AS parent_department_name, g.department_name AS root_name,
    1 + int(p.department_id IS NOT NULL) + int(g.department_id IS NOT NULL) AS hierarchy_level,
    g.parent_department_id IS NOT NULL AS has_deeper_parent
  FROM silver.departments d
  LEFT JOIN silver.departments p ON d.parent_department_id = p.department_id
  LEFT JOIN silver.departments g ON p.parent_department_id = g.department_id
)
SELECT ${catalog}.ops.key_hash(CAST(department_id AS STRING)) AS department_key, department_id, department_code, department_name,
  school_code, school_name, parent_department_id, parent_department_name,
  CASE hierarchy_level WHEN 2 THEN department_id WHEN 3 THEN parent_department_id END AS school_office_id,
  is_academic, hierarchy_level,
  CASE hierarchy_level WHEN 1 THEN 'UNIVERSITY' WHEN 2 THEN 'SCHOOL' ELSE 'DEPARTMENT' END AS hierarchy_level_name,
  concat_ws(' > ', root_name, parent_department_name, department_name) AS hierarchy_path, has_deeper_parent
FROM levels
UNION ALL
SELECT -1, -1, 'UNK', 'Unknown', NULL, NULL, NULL, NULL, NULL, false, NULL, 'Unknown', 'Unknown', false;

CREATE OR REFRESH MATERIALIZED VIEW gold.dim_employee (
  CONSTRAINT employee_key_present EXPECT (employee_key IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT valid_range EXPECT (valid_from < valid_to)
) COMMENT 'Employees, SCD type 2 by assignment (department and position); salary is excluded' AS
SELECT ${catalog}.ops.key_hash(concat_ws('|', h.employee_id, h.job_history_id)) AS employee_key, h.employee_id, h.job_history_id,
  e.employee_number, e.first_name, e.last_name, e.email, e.employment_type, e.hire_date, e.termination_date,
  e.has_invalid_termination,
  (e.termination_date IS NULL OR e.termination_date > current_date()) AND NOT e.has_invalid_termination AS is_active_employee,
  h.department_id, coalesce(d.department_key, -1) AS department_key, h.position_id,
  coalesce(p.position_title, 'Unknown') AS position_title, p.job_family, coalesce(p.is_faculty, false) AS is_faculty,
  h.change_reason, h.effective_date AS valid_from, coalesce(date_add(h.end_date, 1), DATE'9999-12-31') AS valid_to,
  h.end_date IS NULL AS is_current
FROM silver.job_history h
LEFT JOIN silver.employees e ON h.employee_id = e.employee_id
LEFT JOIN silver.positions p ON h.position_id = p.position_id
LEFT JOIN gold.dim_department d ON h.department_id = d.department_id AND d.department_key <> -1
UNION ALL
SELECT -1, -1, -1, 'UNKNOWN', 'Unknown', 'Unknown', NULL, 'UNKNOWN', NULL, NULL, false, false, -1, -1, -1, 'Unknown',
  NULL, false, NULL, DATE'1900-01-01', DATE'9999-12-31', true;

CREATE OR REFRESH MATERIALIZED VIEW gold.bridge_section_instructor (
  CONSTRAINT known_members EXPECT (section_key <> -1 AND employee_key <> -1)
) COMMENT 'Sections to instructors; weights add up to 1 per section' AS
SELECT ${catalog}.ops.key_hash(concat_ws('|', a.section_id, a.employee_id)) AS section_instructor_key,
  coalesce(s.section_key, -1) AS section_key, coalesce(i.employee_key, -1) AS employee_key, a.section_id, a.employee_id,
  a.instructor_role, a.allocation_weight
FROM silver.section_instructors a
LEFT JOIN gold.dim_course_section s ON a.section_id = s.section_id AND s.section_key <> -1
LEFT JOIN gold.dim_employee i ON a.employee_id = i.employee_id AND i.is_current AND i.employee_key <> -1;
