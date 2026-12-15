# The Coach - Paid Learner Engagement

An analysis of how paid learners accumulate recorded study time after their first Pro activation, examining the 20-hour first-month target, longer-term accumulation, retention, module usage and testable product experiments.

Team: 5-member product team (my role: Data Analyst). Tools: SQL (DuckDB, Google BigQuery), Python, Power BI, Looker Studio.
Dataset: 13,462 paid users and 413,598 daily records, observed through 24 June 2024.

This portfolio project extends my team's PRODUCKZ submission for Product Pioneer Candidate 2024 by revisiting the measurement approach, adding reproducible SQL and Python pipelines, and framing experiment proposals grounded in the observed data.

## Business problem

After paying for Pro, 94.54% of 30-day-eligible learners (12,149 of 12,851) miss the 20-hour first-month study benchmark (median 4.12 hours), and weekly learning participation in a fixed 91-day cohort falls from 98.60% in week 0 to 38.00% by week 12. Product leadership needs to know where in the post-activation lifecycle engagement breaks down and whether interventions should prioritize bringing learners back, raising weekly study days, or extending session length. Because historical logs are observational and contain no randomized treatments, this project measures the drop-off across cohorts and modules, stress-tests results against logging anomalies, and translates the findings into three controlled product experiments.

## Main findings

- 5.46% of 12,851 eligible learners reached 20 recorded study hours in their first 30 days. Median accumulation was 4.12 hours.
- In a fixed cohort of 7,482 learners, weekly learning participation fell from 98.60% to 38.00% between weeks 0 and 12. Study frequency and duration also declined.
- 93.74% of 30-day-eligible learners tried Onion GPT; 89.12% of its adopters returned on at least two distinct days.
- Studying on 5 to 7 days in the first week was associated with 54.15% week-8 participation. This is an observational association and does not show causation.

[Read the findings in Vietnamese](reports/INSIGHTS_VIE.md) - [Metric definitions](docs/METRICS.md) - [Analysis plan](docs/ANALYSIS_PLAN_VIE.md)

![Python analysis: retention, frequency and duration](reports/figures/02_retention_decomposition.png)

## Recommendations

### 1. Intervene on the days 7-20 lapse cliff with a 48-hour recovery prompt

In the fixed 91-day cohort (7,482 learners), participation loss accounts for 49.43% of the week 0-12 log drop in daily study minutes per eligible user (24.70 to 3.59 minutes), ahead of weekly frequency (30.19%, 4.57 to 2.55 days) and study-day duration (20.38%, 38.34 to 25.87 minutes). Participation falls steepest from week 0 to week 1 (98.60% to 81.73%, 7,377 to 6,115 learners, -16.87 percentage points) and week 1 to week 2 (81.73% to 71.02%, 6,115 to 5,314 learners, -10.71 percentage points), meaning 45.5% of the 12-week participation drop (-27.57 of -60.60 percentage points) occurs in days 7-20.

Run a user-level A/B test that triggers a 5-minute review prompt after 48 hours of inactivity during days 7-20. Primary metrics: week-2 learning participation (`study_hours > 0`) and 30-day cumulative study hours. Guardrails: notification opt-out rate, uninstalls, and zero-study check-in share.

### 2. Test a week-0 study schedule paired with weekly milestone targets

Among learners observable through week 8 (10,117 learners), studying on 5 to 7 days in week 0 (5,271 learners) is associated with 54.15% week-8 participation (2,854 / 5,271), compared with 36.63% for 3 to 4 days (1,158 / 3,161) and 32.88% for 0 to 2 days (554 / 1,685; risk ratio 1.65). Because this link is observational and confounded by baseline motivation, it requires experimental validation. Right now, 47.90% (4,846 / 10,117) study fewer than 5 days in week 0, and in the 30-day window (12,851 learners), 57.12% (7,340 / 12,851) finish under 5 hours while 14.06% (1,807 / 12,851) reach 10 to under 20 hours (90th percentile 14.77 hours) with no intermediate milestone below 20 hours.

Run an activation A/B test combining an opt-in week-0 study schedule with stepped weekly hour milestones instead of a single 20-hour monthly target. Primary metrics: share reaching 5 or more study days in week 0, 30-day median study hours, and week-8 learning participation. Guardrails: minutes per study day (to catch trivial sub-minute check-ins) and week-1 drop-off.

### 3. Audit telemetry and test one-tap lesson resume for zero-study app visits

Across post-activation logs, 8.49% of daily records (28,793 / 339,346; 39,963 / 413,598 = 9.66% overall) show positive `total_using_time` with zero hours across all five study modules. In the first 30 days, 324 learners reach 20 app hours without reaching 20 study hours (7.98% vs 5.46%), and by week 12 in the fixed cohort, 42.86% (3,207 / 7,482) check in while 38.00% (2,843 / 7,482) record module study, leaving 364 returning visitors (11.35% of week-12 visitors) with zero recorded study time.

First run a client-telemetry audit (proposed follow-up check) to separate unlogged learning screens from home or account browsing; where browsing friction is confirmed, A/B test a one-tap "Resume next activity" home card. Primary metrics: weekly check-in-to-study conversion (`study_users / checkin_users`) and 30-day recorded study hours. Guardrails: communication lesson completion rate and session bounce rate.

Promoting Onion GPT or targeting longer AI-chat duration was rejected as a recommendation: 93.74% of 30-day-eligible learners (12,046 / 12,851) already try Onion GPT and 89.12% of adopters (10,735 / 12,046) return on at least two distinct days (20.25% of recorded study hours), so trial headroom is small, and without prompt-level logs or proficiency tests, optimizing for longer chat minutes risks inflating clock time rather than learning outcomes.

## Analysis workflow

```mermaid
flowchart LR
    R[Raw user and learning CSVs] --> D[DuckDB SQL: profile, validate, clean]
    D --> C[Aggregate CSVs]
    C --> B[Power BI: model, DAX and report]
    R --> BQ[BigQuery GoogleSQL: ASSERT, partition, cluster]
    BQ --> M[Mart tables and rpt_* views]
    M --> LS[Looker Studio: cloud BI report]
    R --> P[Python: pandas exploration and analysis]
    P --> J[Python analysis results]
    J --> F[Matplotlib charts and findings]
```

1. DuckDB + Power BI (local SQL + desktop BI): DuckDB SQL (`sql/`) handles source loading, types, quality flags, observation windows and analytical tables, exporting aggregate CSVs (`data/processed/`). Power BI imports the CSVs and presents filter-aware DAX measures across three interactive report pages.

2. Google BigQuery + Looker Studio (cloud data warehouse + web BI): BigQuery GoogleSQL (`sql_bigquery/`) runs the same analytical logic on Google Cloud using `ASSERT` data-quality gates, integer-range partitioning, `user_id` clustering and `UNPIVOT`. Looker Studio connects directly to the `thecoach_mart.rpt_*` views.

3. Python (independent verification + statistical figures): pandas reads the original CSVs directly, validates the data and calculates study targets, retention, module usage and sensitivity scenarios. Matplotlib presents the findings in four figures.

All three workflows use the same metric definitions and observation windows, and their outputs are cross-checked for numerical consistency.

## Where to start

| Folder | Contents |
| --- | --- |
| [sql](sql/README.md) | Ordered DuckDB SQL files for import, cleaning, investigation and exports |
| [sql_bigquery](sql_bigquery/README.md) | Google BigQuery (GoogleSQL) pipeline, `bq` CLI runner, cost/partition benchmarks and output comparison |
| [powerbi](powerbi/README.md) | Final PBIX, reusable PBIT, [exported PDF](powerbi/TheCoach.pdf) and model/dashboard walkthrough |
| [looker_studio](looker_studio/README.md) | Looker Studio dashboard specification connected to BigQuery `rpt_*` views |
| [src](src/README.md) | Python analysis and chart code |
| [reports](reports/INSIGHTS_VIE.md) | Written findings, Python analysis results and figures |
| [docs](docs/ANALYSIS_PLAN_VIE.md) | Analysis plan, metric definitions and verification notes |
| [data](data/README.md) | Raw competition CSVs, schema notes and processed aggregate outputs |

## Getting started

### SQL (DuckDB) + Power BI

The SQL in `sql/` uses DuckDB syntax. From the repository root, open a DuckDB SQL session and run:

```text
.bail on
.read sql/00_import.sql
.read sql/01_pipeline.sql
.read sql/02_export.sql
.read sql/03_investigate.sql
```

The first three files import, process and export data; the fourth contains additional exploratory queries. Use the same session and stop if any validation fails. The encoding extension is installed on first use.

To preview the three dashboard pages directly in your browser without Power BI Desktop, view [TheCoach.pdf](powerbi/TheCoach.pdf).

Otherwise, open [TheCoach.pbix](powerbi/TheCoach.pbix), or start from [TheCoach_template.pbit](powerbi/TheCoach_template.pbit). For the `.pbix` file, if a data source error appears, open the Home tab, choose Transform Data > DataFolder parameter, paste your own absolute path to `data/processed` (for example, `C:\Users\Nicolas\Documents\the-coach-analytics\data\processed`), and refresh.
I set up the `.pbit` file to prompt for that folder path on open. See the [Power BI walkthrough](powerbi/README.md).

### SQL (Google BigQuery) + Looker Studio

The SQL in `sql_bigquery/` uses BigQuery GoogleSQL (with `ASSERT` checks, `UNPIVOT`, `PERCENTILE_CONT`, integer-range partitioning and `user_id` clustering). With the Google Cloud SDK authenticated (`gcloud init`):

```sh
python sql_bigquery/run_bigquery.py all        # load -> 01, 02, 05 -> download exports
python sql_bigquery/compare_outputs.py         # compare with DuckDB exports
python sql_bigquery/run_bigquery.py benchmark  # optional: free dry runs
```

See the [BigQuery walkthrough](sql_bigquery/README.md) and the [Looker Studio dashboard specification](looker_studio/README.md).

### Python

With Python 3.12+ installed, run from the repository root:

```sh
python -m pip install -r requirements.txt
python src/analyze.py --input-dir data/raw
python src/plot_results.py
```

The analysis writes `reports/extended_analysis.json` and four PNG/SVG figures under `reports/figures`.

## Data quality and analytical decisions

| Issue | Scope in dataset | How handled | Effect on 30-day goal (5.46% = 702 / 12,851) |
| --- | --- | --- | --- |
| Mixed encodings and duplicate header | `Windows-1258` user CSV; two `check_in_date` columns in 413,598 learning rows | Decoded in SQL/Python; 10th column renamed to `check_in_day` (0 date-part mismatches) | Preserves Vietnamese labels (`Khác`, 8,588 users) and prevents column overwrite |
| Incomplete windows and absent daily logs | 611 of 13,462 users activated after 2024-05-26 lack 30-day follow-up; inactive days omit rows | Exclude incomplete windows; left-join and zero-fill absent days inside eligible windows | Prevents mistaking shorter follow-up for churn; keeps 68 zero-study users in denominator |
| Unusually long days (`>8h` study or app) | 259 rows across 153 users; 72 users in first 30 days | Flagged (`extreme_day`), kept in primary results, tested via row exclusion | Omitting `>8h` rows shifts attainment to 5.34% (686 / 12,851); median stays 4.12h |
| Module sum exceeding app time | 653 rows across 164 users (`study > app + 1e-6`); 17 post-activation rows, 2 users in 30 days | Flagged (`module_over_total`), kept in primary results, tested alone and with `>8h` | Omitting overlap rows gives 5.45% (701 / 12,851); omitting either flag gives 5.33% (685 / 12,851) |
| Date conflicts and pre-activation logs | 71 `expire_date < active_at`, 1 `install_date > active_at`; 74,252 rows with `day_index < 0` | Windows start at `day_index >= 0`; date-conflict users kept and tested via exclusion | Excluding the 72 users gives 5.49% (701 / 12,779); median becomes 4.14h |

- Study time sums five learning-module counters, including `other`, whereas `total_using_time` also includes non-learning screens (raising 30-day 20-hour attainment to 7.98%, or 1,026 / 12,851).
- Ratios divide summed numerators by summed denominators. Users cannot be added across modules, weeks or overlapping windows.
- The Python retention figure follows a fixed 91-day cohort; the dashboard also reports week-specific eligible populations. See [data/README.md](data/README.md) and [docs/METRICS.md](docs/METRICS.md) for schema and formula details.

## Data access

Both anonymized competition CSVs (with no personal identifiers) are included in `data/raw/`, so you can inspect the raw inputs and reproduce every SQL, Python and Power BI output from scratch. See [data/README.md](data/README.md) for schemas, data quirks and the step-by-step transformation into `data/processed/`.
