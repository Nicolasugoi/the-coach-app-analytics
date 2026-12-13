-- BigQuery GoogleSQL script. Run after 01_pipeline.sql.
-- Translation of ../sql/02_export.sql. DuckDB writes CSV files with COPY ... TO;
-- BigQuery keeps the export contracts as tables in thecoach_mart. They are then
--   * downloaded to data/processed_bigquery/ by `run_bigquery.py export`, or
--   * read directly by Looker Studio via the rpt_* views, or
--   * written to Cloud Storage with EXPORT DATA (needs billing; example at the end).
-- Only aggregate tables are exported. Cells with eligible_users < 10 are suppressed.
-- Dimension tables declare PRIMARY KEY (NOT ENFORCED) and fact tables declare
-- FOREIGN KEY (NOT ENFORCED) so the star-schema relationships are visible in
-- the BigQuery console Schema tab and INFORMATION_SCHEMA.TABLE_CONSTRAINTS.

-- 1. Lookup dimensions (created first so fact tables can reference their keys).
CREATE OR REPLACE TABLE thecoach_mart.dim_cohort (
    cohort STRING,
    PRIMARY KEY (cohort) NOT ENFORCED
) AS
SELECT DISTINCT cohort FROM thecoach_work.users;

CREATE OR REPLACE TABLE thecoach_mart.dim_plan (
    plan STRING,
    PRIMARY KEY (plan) NOT ENFORCED
) AS
SELECT DISTINCT plan FROM thecoach_work.users;

CREATE OR REPLACE TABLE thecoach_mart.dim_week (
    week_index INT64,
    week_label STRING,
    PRIMARY KEY (week_index) NOT ENFORCED
) AS
SELECT week_index, CONCAT('W', LPAD(CAST(week_index AS STRING), 2, '0')) AS week_label
FROM UNNEST(GENERATE_ARRAY(0, 12)) AS week_index;

CREATE OR REPLACE TABLE thecoach_mart.dim_period (
    period_days INT64,
    period_label STRING,
    target_hours FLOAT64,
    PRIMARY KEY (period_days) NOT ENFORCED
) AS
SELECT period_days, CONCAT('First ', CAST(period_days AS STRING), ' days') AS period_label, target_hours
FROM thecoach_work.period_catalog;

CREATE OR REPLACE TABLE thecoach_mart.dim_module (
    module STRING,
    module_label STRING,
    PRIMARY KEY (module) NOT ENFORCED
) AS
SELECT * FROM UNNEST([
    STRUCT('gym' AS module, 'Gym' AS module_label),
    STRUCT('other' AS module, 'Other learning' AS module_label),
    STRUCT('communicate_roadmap' AS module, 'Communication roadmap' AS module_label),
    STRUCT('vocabulary_roadmap' AS module, 'Vocabulary roadmap' AS module_label),
    STRUCT('onion_gpt' AS module, 'Onion GPT' AS module_label)
]);

-- 2. Star-schema fact tables with explicit PK/FK relationships to dimensions.
CREATE OR REPLACE TABLE thecoach_mart.export_goals (
    cohort STRING,
    plan STRING,
    period_days INT64,
    target_hours FLOAT64,
    eligible_users INT64,
    study_users INT64,
    goal_users INT64,
    study_hours FLOAT64,
    app_hours FLOAT64,
    study_days INT64,
    PRIMARY KEY (cohort, plan, period_days) NOT ENFORCED,
    FOREIGN KEY (cohort) REFERENCES thecoach_mart.dim_cohort(cohort) NOT ENFORCED,
    FOREIGN KEY (plan) REFERENCES thecoach_mart.dim_plan(plan) NOT ENFORCED,
    FOREIGN KEY (period_days) REFERENCES thecoach_mart.dim_period(period_days) NOT ENFORCED
) AS
SELECT * FROM thecoach_mart.goals_agg WHERE eligible_users >= 10;

CREATE OR REPLACE TABLE thecoach_mart.export_retention (
    cohort STRING,
    plan STRING,
    week_index INT64,
    eligible_users INT64,
    checkin_users INT64,
    study_users INT64,
    study_days INT64,
    study_hours FLOAT64,
    app_hours FLOAT64,
    checkin_days INT64,
    PRIMARY KEY (cohort, plan, week_index) NOT ENFORCED,
    FOREIGN KEY (cohort) REFERENCES thecoach_mart.dim_cohort(cohort) NOT ENFORCED,
    FOREIGN KEY (plan) REFERENCES thecoach_mart.dim_plan(plan) NOT ENFORCED,
    FOREIGN KEY (week_index) REFERENCES thecoach_mart.dim_week(week_index) NOT ENFORCED
) AS
SELECT * FROM thecoach_mart.retention_agg WHERE eligible_users >= 10;

CREATE OR REPLACE TABLE thecoach_mart.export_modules (
    cohort STRING,
    plan STRING,
    module STRING,
    eligible_users INT64,
    module_users INT64,
    repeat_users INT64,
    module_hours FLOAT64,
    module_days INT64,
    PRIMARY KEY (cohort, plan, module) NOT ENFORCED,
    FOREIGN KEY (cohort) REFERENCES thecoach_mart.dim_cohort(cohort) NOT ENFORCED,
    FOREIGN KEY (plan) REFERENCES thecoach_mart.dim_plan(plan) NOT ENFORCED,
    FOREIGN KEY (module) REFERENCES thecoach_mart.dim_module(module) NOT ENFORCED
) AS
SELECT * FROM thecoach_mart.modules_agg WHERE eligible_users >= 10;

-- 3. Summary tables.
-- GoogleSQL has no MEDIAN aggregate. PERCENTILE_CONT(x, 0.5) is an analytic
-- function with linear interpolation, matching DuckDB's median().
CREATE OR REPLACE TABLE thecoach_mart.goal_summary (
    period_days INT64,
    target_hours FLOAT64,
    eligible_users INT64,
    goal_users INT64,
    attainment_pct FLOAT64,
    mean_study_hours FLOAT64,
    median_study_hours FLOAT64,
    PRIMARY KEY (period_days) NOT ENFORCED,
    FOREIGN KEY (period_days) REFERENCES thecoach_mart.dim_period(period_days) NOT ENFORCED
) AS
WITH medians AS (
    SELECT DISTINCT period_days,
           PERCENTILE_CONT(study_hours, 0.5) OVER (PARTITION BY period_days) AS median_study_hours
    FROM thecoach_work.user_windows
)
SELECT w.period_days, w.target_hours,
       COUNT(*) AS eligible_users,
       COUNTIF(w.goal_user) AS goal_users,
       100.0 * COUNTIF(w.goal_user) / COUNT(*) AS attainment_pct,
       AVG(w.study_hours) AS mean_study_hours,
       ANY_VALUE(m.median_study_hours) AS median_study_hours
FROM thecoach_work.user_windows AS w
JOIN medians AS m USING (period_days)
GROUP BY w.period_days, w.target_hours;

-- Fixed 91-day cohort: the same learners are followed through weeks 0-12.
CREATE OR REPLACE TABLE thecoach_mart.fixed_retention (
    week_index INT64,
    eligible_users INT64,
    checkin_users INT64,
    study_users INT64,
    study_days INT64,
    study_hours FLOAT64,
    app_hours FLOAT64,
    learning_retention FLOAT64,
    days_per_learner FLOAT64,
    minutes_per_study_day FLOAT64,
    minutes_per_eligible_day FLOAT64,
    PRIMARY KEY (week_index) NOT ENFORCED,
    FOREIGN KEY (week_index) REFERENCES thecoach_mart.dim_week(week_index) NOT ENFORCED
) AS
WITH totals AS (
    SELECT week_index,
           COUNT(*) AS eligible_users,
           COUNTIF(checkin_user) AS checkin_users,
           COUNTIF(study_user) AS study_users,
           SUM(study_days) AS study_days,
           SUM(study_hours) AS study_hours,
           SUM(app_hours) AS app_hours
    FROM thecoach_work.user_weeks
    WHERE DATE_ADD(active_at, INTERVAL 90 DAY) <= (SELECT cutoff FROM thecoach_work.parameters)
    GROUP BY week_index
)
SELECT *,
       study_users / eligible_users AS learning_retention,
       SAFE_DIVIDE(study_days, study_users) AS days_per_learner,
       SAFE_DIVIDE(study_hours * 60, study_days) AS minutes_per_study_day,
       study_hours * 60 / eligible_users / 7 AS minutes_per_eligible_day
FROM totals;

-- Report how many small aggregate cells were omitted.
SELECT 'goals' AS dataset, COUNTIF(eligible_users < 10) AS omitted_cells FROM thecoach_mart.goals_agg
UNION ALL SELECT 'retention', COUNTIF(eligible_users < 10) FROM thecoach_mart.retention_agg
UNION ALL SELECT 'modules', COUNTIF(eligible_users < 10) FROM thecoach_mart.modules_agg;
