-- BigQuery GoogleSQL script. Run after `run_bigquery.py load`.
-- Translation of ../sql/01_pipeline.sql (DuckDB) with the same metric logic.
--   thecoach_raw  : source CSVs loaded as STRING columns (like DuckDB all_varchar)
--   thecoach_work : PRIVATE user-level build tables (dataset has short table expiry)
--   thecoach_mart : additive aggregate tables used by exports and Looker Studio
-- Source dates are month/day/year and source durations are HOURS.
-- Validation failures stop the whole script through ASSERT; no values are changed.

-- Script variables replace DuckDB's one-row `parameters` table inside this run.
-- DECLARE must precede every other statement in a BigQuery script.
DECLARE observation_start DATE;
DECLARE cutoff DATE;
DECLARE module_tolerance_hours FLOAT64 DEFAULT 0.000001;
DECLARE extreme_threshold_hours FLOAT64 DEFAULT 8.0;

-- DuckDB isfinite() has no direct GoogleSQL equivalent; save as a dataset UDF.
CREATE OR REPLACE FUNCTION thecoach_work.is_finite(x FLOAT64)
RETURNS BOOL AS (NOT IS_INF(x) AND NOT IS_NAN(x));

-- Strict casts deliberately reject malformed IDs, dates and numbers.
CREATE OR REPLACE TABLE thecoach_work.users AS
SELECT
    CAST(user_id AS INT64) AS user_id,
    PARSE_DATE('%m/%d/%Y', install_date) AS install_date,
    PARSE_DATE('%m/%d/%Y', active_at) AS active_at,
    PARSE_DATE('%m/%d/%Y', expire_date) AS expire_date,
    os,
    age,
    motivation,
    plan,
    FORMAT_DATE('%Y-%m', PARSE_DATE('%m/%d/%Y', active_at)) AS cohort
FROM thecoach_raw.users;

ASSERT (
    SELECT COUNT(*) > 0
       AND COUNT(*) = COUNT(DISTINCT user_id)
       AND COUNT(*) = COUNT(install_date)
       AND COUNT(*) = COUNT(active_at)
       AND COUNT(*) = COUNT(expire_date)
    FROM thecoach_work.users
) AS 'users must be nonempty with unique nonnull IDs and valid dates';

-- Strict casts deliberately reject malformed numbers. Missing source values
-- remain missing here; only absent rows inside an eligible window become zero.
CREATE OR REPLACE TABLE thecoach_work.learning_typed AS
SELECT
    CAST(user_id AS INT64) AS user_id,
    PARSE_DATE('%m/%d/%Y', check_in_date) AS log_date,
    CAST(total_using_time AS FLOAT64) AS app_hours,
    CAST(gym AS FLOAT64) AS gym,
    CAST(other AS FLOAT64) AS other,
    CAST(communicate_roadmap AS FLOAT64) AS communicate_roadmap,
    CAST(vocabulary_roadmap AS FLOAT64) AS vocabulary_roadmap,
    CAST(onion_gpt AS FLOAT64) AS onion_gpt,
    CAST(total_complete_lesson AS FLOAT64) AS total_complete_lesson,
    CAST(check_in_day AS INT64) AS check_in_day,
    CAST(check_in_month AS INT64) AS check_in_month,
    CAST(check_in_year AS INT64) AS check_in_year
FROM thecoach_raw.learning;

ASSERT NOT EXISTS (
    SELECT 1 FROM thecoach_work.learning_typed
    WHERE user_id IS NULL OR log_date IS NULL
       OR app_hours IS NULL OR gym IS NULL OR other IS NULL
       OR communicate_roadmap IS NULL OR vocabulary_roadmap IS NULL
       OR onion_gpt IS NULL OR total_complete_lesson IS NULL
       OR NOT thecoach_work.is_finite(app_hours) OR NOT thecoach_work.is_finite(gym) OR NOT thecoach_work.is_finite(other)
       OR NOT thecoach_work.is_finite(communicate_roadmap) OR NOT thecoach_work.is_finite(vocabulary_roadmap)
       OR NOT thecoach_work.is_finite(onion_gpt) OR NOT thecoach_work.is_finite(total_complete_lesson)
       OR LEAST(app_hours, gym, other, communicate_roadmap, vocabulary_roadmap,
                onion_gpt, total_complete_lesson) < 0
) AS 'learning contains null, nonfinite, or negative numeric values';

ASSERT (SELECT COUNT(*) FROM thecoach_work.learning_typed) > 0
   AND NOT EXISTS (SELECT 1 FROM thecoach_work.learning_typed
                   GROUP BY user_id, log_date HAVING COUNT(*) > 1)
   AND NOT EXISTS (SELECT 1 FROM thecoach_work.learning_typed AS l
                   LEFT JOIN thecoach_work.users AS u USING (user_id)
                   WHERE u.user_id IS NULL)
AS 'learning must be nonempty, unique by user/date, with known users';

SET (observation_start, cutoff) = (
    SELECT AS STRUCT MIN(log_date), MAX(log_date) FROM thecoach_work.learning_typed
);

-- Persisted for 02_export.sql and 03_investigate.sql, which run as separate scripts.
CREATE OR REPLACE TABLE thecoach_work.parameters AS
SELECT observation_start, cutoff, module_tolerance_hours, extreme_threshold_hours;

-- Study is the sum of all FIVE counters, including other. This is a recorded
-- time proxy; counters may overlap. A check-in is simply an observed daily row.
-- Integer-range partitioning on day_index (7-day buckets = activation weeks) lets
-- the window queries below skip partitions outside days 0-29 / weeks 0-12;
-- clustering by user_id co-locates each learner's rows for user-level joins.
-- Why not PARTITION BY log_date? The BigQuery sandbox forces a 60-day partition
-- expiration, so 2024 date partitions would be deleted immediately (verified:
-- the table came out empty). Integer-range partitions have no time-based expiry.
-- DROP first: CREATE OR REPLACE cannot change an existing table's partitioning spec.
DROP TABLE IF EXISTS thecoach_work.daily;
CREATE TABLE thecoach_work.daily
PARTITION BY RANGE_BUCKET(day_index, GENERATE_ARRAY(-602, 210, 7))
CLUSTER BY user_id
OPTIONS (description = 'One row per learner and observed day, with quality flags')
AS
WITH measured AS (
    SELECT l.*, u.install_date, u.active_at, u.expire_date,
           u.os, u.age, u.motivation, u.plan, u.cohort,
           DATE_DIFF(l.log_date, u.active_at, DAY) AS day_index,
           l.gym + l.other + l.communicate_roadmap
                 + l.vocabulary_roadmap + l.onion_gpt AS study_hours
    FROM thecoach_work.learning_typed AS l
    JOIN thecoach_work.users AS u USING (user_id)
)
SELECT m.*,
       -- FLOOR, not DIV: DIV truncates toward zero and would misplace negative days.
       CAST(FLOOR(day_index / 7) AS INT64) AS week_index,
       study_hours > 0 AS study_active,
       TRUE AS checkin_active,
       study_hours - app_hours > module_tolerance_hours AS module_over_total,
       study_hours > extreme_threshold_hours
           OR app_hours > extreme_threshold_hours AS extreme_day,
       log_date < active_at AS pre_active,
       log_date > expire_date AS post_expiry,
       log_date < install_date AS before_install,
       total_complete_lesson > 0 AND study_hours = 0 AS lesson_positive_zero_study,
       check_in_day IS DISTINCT FROM EXTRACT(DAY FROM log_date)
           OR check_in_month IS DISTINCT FROM EXTRACT(MONTH FROM log_date)
           OR check_in_year IS DISTINCT FROM EXTRACT(YEAR FROM log_date) AS redundant_date_mismatch
FROM measured AS m;

-- Guard against silent row loss (e.g. partition expiry or a join that drops rows).
ASSERT (SELECT COUNT(*) FROM thecoach_work.daily)
     = (SELECT COUNT(*) FROM thecoach_work.learning_typed)
AS 'daily must keep every validated learning row';

CREATE OR REPLACE TABLE thecoach_work.period_catalog AS
SELECT * FROM UNNEST([
    STRUCT(30 AS period_days, 20.0 AS target_hours),
    STRUCT(120 AS period_days, 100.0 AS target_hours),
    STRUCT(150 AS period_days, 100.0 AS target_hours)
]);

CREATE OR REPLACE TABLE thecoach_work.module_catalog AS
SELECT module
FROM UNNEST(['gym', 'other', 'communicate_roadmap', 'vocabulary_roadmap', 'onion_gpt']) AS module;

-- Eligibility requires the WHOLE inclusive window to be inside the source's
-- observed calendar range. 30 days is day 0..29; 120/150 operationalize 4/5
-- months, not calendar-month arithmetic. Expiry does not censor because repeat
-- purchase history is unavailable. Raw flagged rows remain in primary results.
CREATE OR REPLACE TABLE thecoach_work.user_windows AS
WITH eligible AS (
    SELECT u.*, c.period_days, c.target_hours,
           u.active_at AS window_start,
           DATE_ADD(u.active_at, INTERVAL (c.period_days - 1) DAY) AS window_end
    FROM thecoach_work.users AS u
    CROSS JOIN thecoach_work.period_catalog AS c
    WHERE u.active_at >= observation_start
      AND DATE_ADD(u.active_at, INTERVAL (c.period_days - 1) DAY) <= cutoff
), measured AS (
    SELECT e.user_id, e.cohort, e.plan, e.os, e.age, e.motivation, e.active_at,
           e.period_days, e.target_hours, e.window_start, e.window_end,
           COALESCE(SUM(d.study_hours), 0.0) AS study_hours,
           COALESCE(SUM(d.app_hours), 0.0) AS app_hours,
           COUNTIF(d.study_active) AS study_days,
           COUNT(d.user_id) AS checkin_days,
           COALESCE(SUM(d.total_complete_lesson), 0.0) AS communication_lessons
    FROM eligible AS e
    LEFT JOIN thecoach_work.daily AS d
      ON e.user_id = d.user_id AND d.log_date BETWEEN e.window_start AND e.window_end
    GROUP BY ALL
), study_islands AS (
    -- Gaps-and-islands: consecutive dates share the same (date - row_number).
    SELECT e.user_id, e.period_days,
           DATE_DIFF(d.log_date, DATE '2000-01-01', DAY)
           - ROW_NUMBER() OVER (PARTITION BY e.user_id, e.period_days
                                ORDER BY d.log_date) AS island
    FROM eligible AS e
    JOIN thecoach_work.daily AS d
      ON e.user_id = d.user_id AND d.log_date BETWEEN e.window_start AND e.window_end
    WHERE d.study_active
), streaks AS (
    SELECT user_id, period_days, island, COUNT(*) AS streak_days
    FROM study_islands GROUP BY user_id, period_days, island
), longest AS (
    SELECT user_id, period_days, MAX(streak_days) AS longest_study_streak
    FROM streaks GROUP BY user_id, period_days
)
SELECT m.*,
       study_days > 0 AS study_user,
       study_hours >= target_hours AS goal_user,
       COALESCE(l.longest_study_streak, 0) AS longest_study_streak
FROM measured AS m
LEFT JOIN longest AS l USING (user_id, period_days);

-- Each week has its own eligible denominator. Later weeks can have fewer
-- eligible users. A missing daily row is zero only under complete tracking.
CREATE OR REPLACE TABLE thecoach_work.user_weeks AS
WITH eligible AS (
    SELECT u.*, week_index,
           DATE_ADD(u.active_at, INTERVAL (7 * week_index) DAY) AS window_start,
           DATE_ADD(u.active_at, INTERVAL (7 * week_index + 6) DAY) AS window_end
    FROM thecoach_work.users AS u
    CROSS JOIN UNNEST(GENERATE_ARRAY(0, 12)) AS week_index
    WHERE DATE_ADD(u.active_at, INTERVAL (7 * week_index) DAY) >= observation_start
      AND DATE_ADD(u.active_at, INTERVAL (7 * week_index + 6) DAY) <= cutoff
), measured AS (
    SELECT e.user_id, e.cohort, e.plan, e.os, e.age, e.motivation, e.active_at,
           e.week_index, e.window_start, e.window_end,
           COALESCE(SUM(d.study_hours), 0.0) AS study_hours,
           COALESCE(SUM(d.app_hours), 0.0) AS app_hours,
           COUNTIF(d.study_active) AS study_days,
           COUNT(d.user_id) AS checkin_days
    FROM eligible AS e
    LEFT JOIN thecoach_work.daily AS d
      ON e.user_id = d.user_id AND d.log_date BETWEEN e.window_start AND e.window_end
    GROUP BY ALL
)
SELECT *, study_days > 0 AS study_user, checkin_days > 0 AS checkin_user
FROM measured;

-- Every 30-day-eligible user has five rows, including non-users of a module.
-- Repeat means positive recorded module time on at least two distinct days.
-- UNPIVOT replaces DuckDB's CROSS JOIN LATERAL (VALUES ...).
CREATE OR REPLACE TABLE thecoach_work.module_user30 AS
WITH module_days AS (
    SELECT user_id, module, log_date, module_hours
    FROM (
        SELECT user_id, log_date, day_index,
               gym, other, communicate_roadmap, vocabulary_roadmap, onion_gpt
        FROM thecoach_work.daily
    )
    UNPIVOT (module_hours FOR module IN
             (gym, other, communicate_roadmap, vocabulary_roadmap, onion_gpt))
    WHERE day_index BETWEEN 0 AND 29 AND module_hours > 0
), measured AS (
    SELECT u.user_id, u.cohort, u.plan, u.os, u.age, u.motivation, c.module,
           COALESCE(SUM(m.module_hours), 0.0) AS module_hours,
           COUNT(m.log_date) AS module_days
    FROM thecoach_work.user_windows AS u
    CROSS JOIN thecoach_work.module_catalog AS c
    LEFT JOIN module_days AS m ON u.user_id = m.user_id AND c.module = m.module
    WHERE u.period_days = 30
    GROUP BY ALL
)
SELECT *, module_days > 0 AS module_user, module_days >= 2 AS repeat_user
FROM measured;

-- Window function examples: lagged observed dates and cumulative recorded learning.
-- Pre-activation rows and users whose activation predates observation_start
-- cannot support an activation-to-date trajectory and are excluded here.
DROP TABLE IF EXISTS thecoach_work.daily_progress;
CREATE TABLE thecoach_work.daily_progress
PARTITION BY RANGE_BUCKET(day_index, GENERATE_ARRAY(0, 210, 7))
CLUSTER BY user_id
AS
SELECT d.user_id, d.cohort, d.plan, d.log_date, d.day_index,
       d.study_hours, d.study_active,
       LAG(d.log_date) OVER user_history AS previous_log_date,
       DATE_DIFF(d.log_date, LAG(d.log_date) OVER user_history, DAY)
           AS days_since_previous_log,
       SUM(d.study_hours) OVER (
           user_history ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS cumulative_study_hours,
       COUNTIF(d.study_active) OVER (
           user_history ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS cumulative_study_days
FROM thecoach_work.daily AS d
WHERE d.day_index >= 0 AND d.log_date <= cutoff
  AND d.active_at >= observation_start
WINDOW user_history AS (PARTITION BY d.user_id ORDER BY d.log_date);

CREATE OR REPLACE TABLE thecoach_work.user_milestones AS
WITH progress AS (
    SELECT user_id,
           MIN(IF(study_active, log_date, NULL)) AS first_study_date,
           MIN(IF(study_active, day_index, NULL)) AS days_to_first_study,
           MIN(IF(cumulative_study_hours >= 20, day_index, NULL)) AS day_reached_20_hours,
           MIN(IF(cumulative_study_hours >= 100, day_index, NULL)) AS day_reached_100_hours,
           MAX(cumulative_study_hours) AS observed_study_hours
    FROM thecoach_work.daily_progress
    GROUP BY user_id
), islands AS (
    SELECT user_id,
           DATE_DIFF(log_date, DATE '2000-01-01', DAY)
             - ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY log_date) AS island
    FROM thecoach_work.daily_progress
    WHERE study_active
), streaks AS (
    SELECT user_id, island, COUNT(*) AS streak_days FROM islands GROUP BY user_id, island
), longest AS (
    SELECT user_id, MAX(streak_days) AS longest_study_streak
    FROM streaks GROUP BY user_id
)
SELECT u.user_id, u.cohort, u.plan,
       u.active_at BETWEEN observation_start AND cutoff AS activation_observable,
       r.first_study_date, r.days_to_first_study,
       r.day_reached_20_hours, r.day_reached_100_hours,
       CASE WHEN u.active_at BETWEEN observation_start AND cutoff
            THEN COALESCE(r.observed_study_hours, 0.0) END AS observed_study_hours,
       CASE WHEN u.active_at BETWEEN observation_start AND cutoff
            THEN COALESCE(l.longest_study_streak, 0) END AS longest_study_streak
FROM thecoach_work.users AS u
LEFT JOIN progress AS r ON u.user_id = r.user_id
LEFT JOIN longest AS l ON u.user_id = l.user_id;

-- Public aggregate contracts. These tables retain all cells; 02_export.sql
-- suppresses cells with eligible_users < 10. Rates must be derived from
-- SUM(numerator) / SUM(denominator), never by averaging rates.
CREATE OR REPLACE TABLE thecoach_mart.goals_agg
OPTIONS (description = 'Additive target-attainment counts by cohort, plan and period')
AS
SELECT cohort, plan, period_days, target_hours,
       COUNT(*) AS eligible_users,
       COUNTIF(study_user) AS study_users,
       COUNTIF(goal_user) AS goal_users,
       SUM(study_hours) AS study_hours,
       SUM(app_hours) AS app_hours,
       SUM(study_days) AS study_days
FROM thecoach_work.user_windows
GROUP BY cohort, plan, period_days, target_hours;

CREATE OR REPLACE TABLE thecoach_mart.retention_agg
OPTIONS (description = 'Additive weekly retention counts by cohort, plan and week')
AS
SELECT cohort, plan, week_index,
       COUNT(*) AS eligible_users,
       COUNTIF(checkin_user) AS checkin_users,
       COUNTIF(study_user) AS study_users,
       SUM(study_days) AS study_days,
       SUM(study_hours) AS study_hours,
       SUM(app_hours) AS app_hours,
       SUM(checkin_days) AS checkin_days
FROM thecoach_work.user_weeks
GROUP BY cohort, plan, week_index;

CREATE OR REPLACE TABLE thecoach_mart.modules_agg
OPTIONS (description = 'Additive first-30-day module usage counts by cohort, plan and module')
AS
SELECT cohort, plan, module,
       COUNT(*) AS eligible_users,
       COUNTIF(module_user) AS module_users,
       COUNTIF(repeat_user) AS repeat_users,
       SUM(module_hours) AS module_hours,
       SUM(module_days) AS module_days
FROM thecoach_work.module_user30
GROUP BY cohort, plan, module;

-- Build summary (the last statement's result is what the CLI prints).
SELECT 'users' AS table_name, COUNT(*) AS row_count FROM thecoach_work.users
UNION ALL SELECT 'daily', COUNT(*) FROM thecoach_work.daily
UNION ALL SELECT 'user_windows', COUNT(*) FROM thecoach_work.user_windows
UNION ALL SELECT 'user_weeks', COUNT(*) FROM thecoach_work.user_weeks
UNION ALL SELECT 'module_user30', COUNT(*) FROM thecoach_work.module_user30
UNION ALL SELECT 'goals_agg', COUNT(*) FROM thecoach_mart.goals_agg
UNION ALL SELECT 'retention_agg', COUNT(*) FROM thecoach_mart.retention_agg
UNION ALL SELECT 'modules_agg', COUNT(*) FROM thecoach_mart.modules_agg;
