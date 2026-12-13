-- Reporting views for Looker Studio. BigQuery GoogleSQL. Run after 02_export.sql.
-- Views add readable labels and a DATE cohort field; they store no data and always
-- reflect the latest export tables. Only aggregate, small-cell-suppressed data is exposed.
-- Rates are NOT precomputed here: Looker Studio calculates SUM(numerator)/SUM(denominator)
-- in the current filter context, exactly like the Power BI measures.

CREATE OR REPLACE VIEW thecoach_mart.rpt_goals
OPTIONS (description = 'Looker Studio: target attainment by cohort, plan and period')
AS
SELECT PARSE_DATE('%Y-%m', g.cohort) AS cohort_month,
       g.cohort, g.plan, g.period_days, p.period_label, g.target_hours,
       g.eligible_users, g.study_users, g.goal_users,
       g.study_hours, g.app_hours, g.study_days
FROM thecoach_mart.export_goals AS g
JOIN thecoach_mart.dim_period AS p USING (period_days);

CREATE OR REPLACE VIEW thecoach_mart.rpt_retention
OPTIONS (description = 'Looker Studio: weekly retention with week-specific eligible users')
AS
SELECT PARSE_DATE('%Y-%m', r.cohort) AS cohort_month,
       r.cohort, r.plan, r.week_index, w.week_label,
       r.eligible_users, r.checkin_users, r.study_users,
       r.study_days, r.study_hours, r.app_hours, r.checkin_days
FROM thecoach_mart.export_retention AS r
JOIN thecoach_mart.dim_week AS w USING (week_index);

CREATE OR REPLACE VIEW thecoach_mart.rpt_modules
OPTIONS (description = 'Looker Studio: first-30-day module adoption and repeat use')
AS
SELECT PARSE_DATE('%Y-%m', m.cohort) AS cohort_month,
       m.cohort, m.plan, m.module, d.module_label,
       m.eligible_users, m.module_users, m.repeat_users,
       m.module_hours, m.module_days
FROM thecoach_mart.export_modules AS m
JOIN thecoach_mart.dim_module AS d USING (module);

CREATE OR REPLACE VIEW thecoach_mart.rpt_fixed_retention
OPTIONS (description = 'Looker Studio: fixed 91-day cohort followed across weeks 0-12')
AS
SELECT f.week_index, w.week_label,
       f.eligible_users, f.checkin_users, f.study_users,
       f.study_days, f.study_hours, f.app_hours,
       f.learning_retention, f.days_per_learner,
       f.minutes_per_study_day, f.minutes_per_eligible_day
FROM thecoach_mart.fixed_retention AS f
JOIN thecoach_mart.dim_week AS w USING (week_index);

CREATE OR REPLACE VIEW thecoach_mart.rpt_goal_summary
OPTIONS (description = 'Looker Studio: overall target attainment and study-hour distribution')
AS
SELECT s.period_days, p.period_label, s.target_hours,
       s.eligible_users, s.goal_users, s.attainment_pct,
       s.mean_study_hours, s.median_study_hours
FROM thecoach_mart.goal_summary AS s
JOIN thecoach_mart.dim_period AS p USING (period_days);

SELECT table_name, table_type
FROM thecoach_mart.INFORMATION_SCHEMA.TABLES
WHERE table_name LIKE 'rpt_%'
ORDER BY table_name;
