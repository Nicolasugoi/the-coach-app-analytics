# The Coach - Paid Learner Engagement

An analysis of how paid learners accumulate recorded study time after their first Pro activation. The project examines the 20-hour first-month target, longer-term accumulation, retention and module usage. Product solutions are outside the current scope.

Team: 5-member product team (my role: Data Analyst). Tools: SQL (DuckDB, Google BigQuery), Python, Power BI, Looker Studio.
Dataset: 13,462 paid users and 413,598 daily records, observed through 24 June 2024.

This portfolio project extends my team's PRODUCKZ submission for Product Pioneer Candidate 2024 by revisiting the measurement approach and adding reproducible SQL and Python pipelines.

## Main findings

- 5.46% of 12,851 eligible learners reached 20 recorded study hours in their first 30 days. Median accumulation was 4.12 hours.
- In a fixed cohort of 7,482 learners, weekly learning participation fell from 98.60% to 38.00% between weeks 0 and 12. Study frequency and duration also declined.
- 93.74% of 30-day-eligible learners tried Onion GPT; 89.12% of its adopters returned on at least two distinct days.
- Studying on 5 to 7 days in the first week was associated with 54.15% week-8 participation. This is an observational association and does not show causation.

[Read the findings in Vietnamese](reports/INSIGHTS_VIE.md) - [Metric definitions](docs/METRICS.md) - [Analysis plan](docs/ANALYSIS_PLAN_VIE.md)

![Python analysis: retention, frequency and duration](reports/figures/02_retention_decomposition.png)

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

## Analytical decisions

- Study time sums five learning-module counters, including `other`; total app time also includes non-learning screens.
- Only fully observable windows enter target and retention denominators. Missing logs within those windows mean no recorded activity, conditional on complete tracking.
- Inconsistent dates, unusually long days and module/app discrepancies are flagged. Primary estimates retain them; sensitivity scenarios show how selected exclusions change results.
- Ratios divide summed numerators by summed denominators. Users cannot be added across modules, weeks or overlapping windows.
- The Python retention figure follows a fixed 91-day cohort; the dashboard also reports week-specific eligible populations. These answer different questions.

## Data access

Both anonymized competition CSVs (with no personal identifiers) are included in `data/raw/`, so you can inspect the raw inputs and reproduce every SQL, Python and Power BI output from scratch. See [data/README.md](data/README.md) for schemas, data quirks and the step-by-step transformation into `data/processed/`.
