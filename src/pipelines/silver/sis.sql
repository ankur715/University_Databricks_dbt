-- Student information system: one clean, typed row per source key (latest version wins).

CREATE OR REFRESH MATERIALIZED VIEW silver.terms (
  CONSTRAINT term_id_present EXPECT (term_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT dates_in_order EXPECT (start_date < end_date)
) COMMENT 'Academic terms' AS
SELECT upper(trim(term_id)) AS term_id, trim(term_name) AS term_name, trim(academic_year) AS academic_year,
  upper(trim(term_season)) AS term_season, start_date, end_date, census_date, updated_at
FROM bronze.legacy_sis__terms
QUALIFY row_number() OVER (PARTITION BY term_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.programs (
  CONSTRAINT program_id_present EXPECT (program_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT known_degree_level EXPECT (degree_level IN ('BS', 'BA', 'MS', 'MBA'))
) COMMENT 'Degree programs (majors)' AS
SELECT program_id, upper(trim(program_code)) AS program_code, trim(program_name) AS program_name,
  upper(trim(degree_level)) AS degree_level, department_id, upper(trim(is_active)) = 'Y' AS is_active, updated_at
FROM bronze.legacy_sis__programs
QUALIFY row_number() OVER (PARTITION BY program_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.students (
  CONSTRAINT student_id_present EXPECT (student_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT student_number_format EXPECT (student_number RLIKE '^N[0-9]{7}$'),
  CONSTRAINT birth_date_parsed EXPECT (birth_date IS NOT NULL),
  CONSTRAINT email_present EXPECT (email IS NOT NULL),
  CONSTRAINT known_program EXPECT (program_id <> 999)
) COMMENT 'Current student attributes; major history is in silver.student_major_history' AS
WITH latest AS (
  SELECT *, trim(birth_dt) AS dob FROM bronze.legacy_sis__students
  QUALIFY row_number() OVER (PARTITION BY student_id ORDER BY updated_at DESC, _ingested_at DESC) = 1
), parsed AS (
  SELECT *, CAST(coalesce(
      try_to_timestamp(dob, 'yyyy-MM-dd'),
      try_to_timestamp(dob, 'MM/dd/yyyy'),
      -- Oracle style 04-MAR-1999: the month name must be title case for the parser
      try_to_timestamp(concat(substr(dob, 1, 3), upper(substr(dob, 4, 1)), lower(substr(dob, 5))), 'dd-MMM-yyyy'),
      try_to_timestamp(dob, 'yyyyMMdd')) AS DATE) AS birth_date_any
  FROM latest
)
SELECT student_id, upper(trim(student_number)) AS student_number, initcap(trim(first_name)) AS first_name,
  initcap(trim(last_name)) AS last_name, nullif(initcap(trim(preferred_name)), '') AS preferred_name,
  nullif(lower(trim(email)), '') AS email,
  CASE WHEN birth_date_any BETWEEN DATE'1930-01-01' AND DATE'2015-12-31' THEN birth_date_any END AS birth_date,
  CASE upper(trim(gender)) WHEN 'F' THEN 'F' WHEN 'FEMALE' THEN 'F' WHEN 'M' THEN 'M' WHEN 'MALE' THEN 'M'
    WHEN 'X' THEN 'X' ELSE 'U' END AS gender,
  nullif(upper(trim(residency)), '') AS residency, program_id, upper(trim(admit_term_id)) AS admit_term_id,
  upper(trim(student_status)) AS student_status, created_at, updated_at
FROM parsed;

-- SCD2 on major. Bronze keeps each row version, and AUTO CDC orders them by updated_at, so late rows
-- land in the right place. Only a change of program_id opens a new version.
CREATE OR REFRESH STREAMING TABLE silver.student_major_history
COMMENT 'SCD type 2 history of each student''s major, built with AUTO CDC';

CREATE FLOW student_major_cdc AS AUTO CDC INTO silver.student_major_history
FROM (SELECT student_id, program_id, updated_at FROM STREAM(bronze.legacy_sis__students))
KEYS (student_id)
SEQUENCE BY updated_at
COLUMNS * EXCEPT (updated_at)
STORED AS SCD TYPE 2
TRACK HISTORY ON program_id;

CREATE OR REFRESH MATERIALIZED VIEW silver.courses (
  CONSTRAINT course_id_present EXPECT (course_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT valid_credit_hours EXPECT (credit_hours BETWEEN 0.5 AND 6)
) COMMENT 'Course catalogue' AS
SELECT course_id, upper(trim(subject_code)) AS subject_code, trim(course_number) AS course_number,
  trim(course_title) AS course_title, CAST(credit_hours AS DECIMAL(4,1)) AS credit_hours, department_id,
  upper(trim(course_level)) AS course_level, updated_at
FROM bronze.legacy_sis__courses
QUALIFY row_number() OVER (PARTITION BY course_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.sections (
  CONSTRAINT section_id_present EXPECT (section_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT known_modality EXPECT (modality <> 'UNKNOWN'),
  CONSTRAINT instructor_present EXPECT (primary_instructor_id IS NOT NULL)
) COMMENT 'Course sections offered in a term' AS
SELECT section_id, course_id, upper(trim(term_id)) AS term_id, lpad(trim(section_number), 3, '0') AS section_number,
  primary_instructor_id,
  CASE regexp_replace(upper(trim(modality)), '[^A-Z]', '') WHEN 'INPERSON' THEN 'IN_PERSON'
    WHEN 'ONLINE' THEN 'ONLINE' WHEN 'HYBRID' THEN 'HYBRID' ELSE 'UNKNOWN' END AS modality,
  capacity, updated_at
FROM bronze.legacy_sis__sections
QUALIFY row_number() OVER (PARTITION BY section_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.section_instructors (
  CONSTRAINT keys_present EXPECT (section_id IS NOT NULL AND employee_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT valid_allocation EXPECT (allocation_pct > 0 AND allocation_pct <= 100)
) COMMENT 'Instructors assigned to each section' AS
SELECT section_id, employee_id, upper(trim(instructor_role)) AS instructor_role, allocation_pct,
  CAST(allocation_pct / 100 AS DECIMAL(5,4)) AS allocation_weight, updated_at
FROM bronze.legacy_sis__section_instructors
QUALIFY row_number() OVER (PARTITION BY section_id, employee_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.enrollments (
  CONSTRAINT keys_present EXPECT (enrollment_id IS NOT NULL AND student_id IS NOT NULL AND section_id IS NOT NULL)
    ON VIOLATION DROP ROW,
  CONSTRAINT known_status EXPECT (enroll_status <> 'UNKNOWN')
) COMMENT 'One row per enrollment_id; exact duplicates removed' AS
SELECT enrollment_id, student_id, section_id, nullif(upper(trim(term_id)), '') AS term_id,
  CASE upper(trim(enroll_status)) WHEN 'ENROLLED' THEN 'ENROLLED' WHEN 'ENR' THEN 'ENROLLED'
    WHEN 'DROPPED' THEN 'DROPPED' WHEN 'DRP' THEN 'DROPPED' WHEN 'WITHDRAWN' THEN 'WITHDRAWN' WHEN 'W' THEN 'WITHDRAWN'
    WHEN 'COMPLETED' THEN 'COMPLETED' WHEN 'CMP' THEN 'COMPLETED' ELSE 'UNKNOWN' END AS enroll_status,
  enroll_date, status_date, CAST(credits_attempted AS DECIMAL(4,1)) AS credits_attempted, updated_at
FROM bronze.legacy_sis__enrollments
QUALIFY row_number() OVER (PARTITION BY enrollment_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.grades (
  CONSTRAINT enrollment_id_present EXPECT (enrollment_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT grade_letter_present EXPECT (grade_letter IS NOT NULL)
) COMMENT 'Posted grades; the legacy grade points are kept for comparison only' AS
SELECT enrollment_id, nullif(upper(trim(grade_letter)), '') AS grade_letter, grade_points AS grade_points_legacy,
  posted_at, updated_at
FROM bronze.legacy_sis__grades
QUALIFY row_number() OVER (PARTITION BY enrollment_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.applications (
  CONSTRAINT application_id_present EXPECT (application_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT milestones_in_order EXPECT (admit_date IS NULL OR admit_date >= application_date)
) COMMENT 'Admission applications; applicant names and emails are left out on purpose' AS
SELECT application_id, program_id, upper(trim(term_id)) AS term_id, application_date, admit_date, deposit_date,
  enrolled_student_id, upper(trim(application_status)) AS application_status, updated_at
FROM bronze.legacy_sis__applications
QUALIFY row_number() OVER (PARTITION BY application_id ORDER BY updated_at DESC, _ingested_at DESC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW silver.grade_scale
COMMENT 'Reference grade scale from shared/MART_SPEC.md' AS
SELECT col1 AS grade_letter, CAST(col2 AS DECIMAL(2,1)) AS grade_point_value, col3 AS counts_in_gpa, col4 AS is_passing
FROM VALUES ('A',4.0,true,true), ('A-',3.7,true,true), ('B+',3.3,true,true), ('B',3.0,true,true), ('B-',2.7,true,true),
  ('C+',2.3,true,true), ('C',2.0,true,true), ('C-',1.7,true,true), ('D+',1.3,true,true), ('D',1.0,true,true),
  ('F',0.0,true,false), ('P',null,false,true), ('NP',null,false,false), ('W',null,false,false), ('I',null,false,false);

-- Fact grain: prefer a live enrollment over a dropped one, then the newest, then the highest id.
CREATE OR REFRESH MATERIALIZED VIEW silver.enrollments_deduplicated
COMMENT 'One row per student and section after resolving drop and re-enrol pairs' AS
SELECT e.enrollment_id, e.student_id, e.section_id, coalesce(s.term_id, e.term_id) AS term_id, e.enroll_status,
  e.enroll_date, e.status_date, coalesce(e.credits_attempted, c.credit_hours) AS credit_hours, g.grade_letter,
  e.updated_at, count(*) OVER (PARTITION BY e.student_id, e.section_id) AS source_enrollment_count
FROM silver.enrollments e
LEFT JOIN silver.sections s ON e.section_id = s.section_id
LEFT JOIN silver.courses c ON s.course_id = c.course_id
LEFT JOIN silver.grades g ON e.enrollment_id = g.enrollment_id
QUALIFY row_number() OVER (PARTITION BY e.student_id, e.section_id
  ORDER BY if(e.enroll_status = 'DROPPED', 1, 0), e.updated_at DESC, e.enrollment_id DESC) = 1;
