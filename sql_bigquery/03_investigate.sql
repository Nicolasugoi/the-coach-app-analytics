-- Optional exploration after 01_pipeline.sql. BigQuery GoogleSQL.
-- Translation of ../sql/03_investigate.sql. User-level tables are not exported.
-- Each statement returns its own result: run them one at a time in the console,
-- or run the whole script and open each child job under "Execution details".

-- 1. Quantify suspect records; flag rather than arbitrarily overwrite them.
SELECT COUNT(*) AS log_rows,
       COUNTIF(pre_active) AS pre_activation_rows,
       COUNTIF(module_over_total) AS module_exceeds_app_rows,
       COUNTIF(extreme_day) AS over_8_hour_rows,
       COUNTIF(post_expiry) AS post_expiry_rows,
       COUNTIF(before_install) AS before_install_rows,
       COUNTIF(redundant_date_mismatch) AS redundant_date_mismatch_rows,
       COUNTIF(app_hours > 0 AND study_hours = 0) AS app_without_study_rows
FROM thecoach_work.daily;

SELECT plan, COUNT(*) AS users_with_date_conflict
FROM thecoach_work.users
WHERE install_date > active_at OR expire_date < active_at
GROUP BY plan;

-- 2. Reach, frequency and duration: do not mistake shorter follow-up for churn.
SELECT week_index, SUM(eligible_users) AS eligible_users,
       SUM(checkin_users) / SUM(eligible_users) AS checkin_retention,
       SUM(study_users) / SUM(eligible_users) AS learning_retention,
       SAFE_DIVIDE(SUM(study_days), SUM(study_users)) AS days_per_learner,
       SAFE_DIVIDE(60 * SUM(study_hours), SUM(study_days)) AS minutes_per_study_day
FROM thecoach_mart.retention_agg
GROUP BY week_index
ORDER BY week_index;

-- 3. Module reach and repeat use have different denominators.
SELECT module, SUM(eligible_users) AS eligible_users,
       SUM(module_users) / SUM(eligible_users) AS adoption_rate,
       SAFE_DIVIDE(SUM(repeat_users), SUM(module_users)) AS repeat_among_adopters,
       SAFE_DIVIDE(SUM(module_hours), SUM(module_users)) AS hours_per_adopter
FROM thecoach_mart.modules_agg
GROUP BY module
ORDER BY adoption_rate DESC;

-- 4. Sensitivity: removing flagged days is a lower recorded-hours scenario,
-- not a claim that the remaining values are the true hours. Denominator stays fixed.
WITH sensitivity AS (
    SELECT w.user_id, w.study_hours AS primary_hours,
           COALESCE(SUM(IF(NOT d.extreme_day, d.study_hours, NULL)), 0) AS without_extreme_hours,
           COALESCE(SUM(IF(NOT d.module_over_total, d.study_hours, NULL)), 0) AS without_overlap_hours
    FROM thecoach_work.user_windows AS w
    LEFT JOIN thecoach_work.daily AS d
      ON w.user_id = d.user_id AND d.day_index BETWEEN 0 AND 29
    WHERE w.period_days = 30
    GROUP BY w.user_id, w.study_hours
)
SELECT COUNT(*) AS eligible_users,
       COUNTIF(primary_hours >= 20) AS primary_achievers,
       COUNTIF(without_extreme_hours >= 20) AS without_extreme_achievers,
       COUNTIF(without_overlap_hours >= 20) AS without_overlap_achievers
FROM sensitivity;

-- 5. Early behavior versus later learning: association, not causation.
WITH eligible AS (
    SELECT u.user_id
    FROM thecoach_work.users AS u CROSS JOIN thecoach_work.parameters AS p
    WHERE u.active_at >= p.observation_start
      AND DATE_ADD(u.active_at, INTERVAL 62 DAY) <= p.cutoff
), behavior AS (
    SELECT e.user_id,
           COUNTIF(d.day_index BETWEEN 0 AND 6 AND d.study_active) AS early_days,
           COUNTIF(d.day_index BETWEEN 56 AND 62 AND d.study_active) > 0 AS w8_learning
    FROM eligible AS e
    LEFT JOIN thecoach_work.daily AS d USING (user_id)
    GROUP BY e.user_id
)
SELECT CASE WHEN early_days <= 2 THEN CAST(early_days AS STRING)
            WHEN early_days <= 4 THEN '3-4' ELSE '5-7' END AS early_study_days,
       COUNT(*) AS eligible_users,
       COUNTIF(w8_learning) AS w8_study_users,
       COUNTIF(w8_learning) / COUNT(*) AS w8_study_rate
FROM behavior
GROUP BY early_study_days
ORDER BY early_study_days;
