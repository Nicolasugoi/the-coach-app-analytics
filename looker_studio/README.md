# Looker Studio - BigQuery dashboard

A standalone, web-based dashboard that reads the BigQuery reporting views directly. It runs alongside the [Power BI report](../powerbi/README.md), which imports the CSVs in `data/processed`.

```mermaid
flowchart LR
    M["thecoach_mart: export tables"] --> V["rpt_* views (05_reporting_views.sql)"]
    V --> L["Looker Studio: BigQuery connector"]
    L --> P1["Page 1: Target attainment"]
    L --> P2["Page 2: Retention"]
    L --> P3["Page 3: Module usage"]
```

Status: dashboard specification ready; public Looker Studio link will be added once published.

## Data sources

All five sources use the BigQuery connector: My Projects > your project > `thecoach_mart` > view.

| Data source | Grain | Used on |
| --- | --- | --- |
| `rpt_goals` | cohort × plan × period | Page 1 |
| `rpt_goal_summary` | period | Page 1 |
| `rpt_retention` | cohort × plan × week (week-specific eligible users) | Page 2 |
| `rpt_fixed_retention` | week (fixed 91-day cohort) | Page 2 |
| `rpt_modules` | cohort × plan × module | Page 3 |

The views expose only aggregate, small-cell-suppressed data. Keep Data credentials = Owner's credentials (the default) so viewers do not need access to BigQuery.

## Calculated fields

Rates are ratios of sums, so they stay correct under any filter. Never average a precomputed rate. Create these fields in each data source (Resource > Manage added data sources > Edit > Add a field). Set rates to the Percent type.

| Data source | Field | Formula |
| --- | --- | --- |
| `rpt_goals` | Goal attainment | `SUM(goal_users) / SUM(eligible_users)` |
| `rpt_goals` | Study participation | `SUM(study_users) / SUM(eligible_users)` |
| `rpt_goals` | Study hours per eligible learner | `SUM(study_hours) / SUM(eligible_users)` |
| `rpt_retention` | Learning retention | `SUM(study_users) / SUM(eligible_users)` |
| `rpt_retention` | Check-in retention | `SUM(checkin_users) / SUM(eligible_users)` |
| `rpt_retention` | Days per learner | `SUM(study_days) / SUM(study_users)` |
| `rpt_retention` | Minutes per study day | `SUM(study_hours) * 60 / SUM(study_days)` |
| `rpt_modules` | Adoption rate | `SUM(module_users) / SUM(eligible_users)` |
| `rpt_modules` | Repeat among adopters | `SUM(repeat_users) / SUM(module_users)` |
| `rpt_modules` | Hours per adopter | `SUM(module_hours) / SUM(module_users)` |

## Pages

Add two drop-down list controls to every page, using `plan` and `cohort`. A control filters charts from other data sources when the field name and type match, which is why all views share `cohort`, `plan` and `cohort_month`.

### Page 1 - Target attainment

| Chart | Source | Setup |
| --- | --- | --- |
| Scorecard | `rpt_goals` | Metric `eligible_users` (SUM); filter `period_days = 30` |
| Scorecard | `rpt_goals` | Metric `Goal attainment`; filter `period_days = 30` |
| Bar chart | `rpt_goals` | Dimension `period_label`; metric `Goal attainment`; sort `period_days` ascending |
| Column chart | `rpt_goals` | Dimension `cohort`; metric `Goal attainment`; filter `period_days = 30` |
| Table | `rpt_goal_summary` | `period_label`, `target_hours`, `eligible_users`, `attainment_pct`, `mean_study_hours`, `median_study_hours` |

### Page 2 - Retention

| Chart | Source | Setup |
| --- | --- | --- |
| Line chart | `rpt_retention` | Dimension `week_label`; metrics `Learning retention`, `Check-in retention`; sort `week_index` ascending |
| Combo chart | `rpt_fixed_retention` | Dimension `week_label`; line `learning_retention` (AVG; one row per week); bars `minutes_per_study_day` (AVG) |
| Text box | none | "Week-specific populations (line) and the fixed cohort (combo) answer different questions; see docs/METRICS.md." |

### Page 3 - Module usage

| Chart | Source | Setup |
| --- | --- | --- |
| Bar chart | `rpt_modules` | Dimension `module_label`; metric `Adoption rate`; sort descending |
| Bar chart | `rpt_modules` | Dimension `module_label`; metric `Repeat among adopters` |
| Table | `rpt_modules` | `module_label`, `eligible_users`, `module_users`, `repeat_users`, `Hours per adopter` |

## Publish

1. Share > Manage access > Anyone with the link > Viewer.
2. Paste the link at the top of this file and add a screenshot of each page to `looker_studio/`.

> Sandbox note: BigQuery sandbox tables expire 60 days after creation. To keep the live report working, rerun `python sql_bigquery/run_bigquery.py run` before then, or enable billing on the project. Usage at this size stays within the free tier.
