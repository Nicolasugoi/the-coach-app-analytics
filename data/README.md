# Data

Both anonymized competition CSVs are included in `raw/` so anyone can inspect the source data and reproduce the processed outputs from scratch. None of the files contain personal identifiers (names, emails, or phone numbers).

## Raw sources (`raw/`)

- `paid_user_data.csv` (13,462 rows, Windows-1258 encoding): one row per paid learner with `user_id`, `install_date`, `os`, `age`, `motivation`, `active_at`, `expire_date`, split date parts (`install_day`, `install_month`, `install_year`, `expire_day`, `expire_month`, `expire_year`), and `plan`.
- `paid_user_learning_data.csv` (413,598 rows, UTF-8 encoding): one row per learner and check-in date through 24 June 2024 with `user_id`, `check_in_date`, `total_using_time`, five module counters (`gym`, `other`, `communicate_roadmap`, `vocabulary_roadmap`, `onion_gpt`), `total_complete_lesson`, a second `check_in_date` column (day of month), `check_in_month`, and `check_in_year`.

## Raw data quirks preserved for inspection

- Mixed encodings: `paid_user_data.csv` uses Windows-1258 for Vietnamese labels such as `Khác`, while `paid_user_learning_data.csv` uses UTF-8.
- Duplicate header: `paid_user_learning_data.csv` has two columns named `check_in_date` (the first is `MM/DD/YYYY`; the tenth is the day of month).
- Date anomalies: 71 learners have `expire_date` earlier than `active_at`.
- Duration discrepancies: 653 daily records have summed module hours exceeding `total_using_time` beyond a `1e-6` hour tolerance, and 39,963 records have positive `total_using_time` with zero across all five learning modules.

## From `raw/` to `processed/`

The DuckDB pipeline in [sql/](../sql/README.md) transforms `raw/` into the 10 reporting CSVs in `processed/`:

1. [00_import.sql](../sql/00_import.sql): loads both raw CSVs as strings, decodes Windows-1258 inside DuckDB, and renames the duplicate `check_in_date` header by position to `check_in_day`.
2. [01_pipeline.sql](../sql/01_pipeline.sql): parses `MM/DD/YYYY` dates and numeric counters, stops on missing, negative, or duplicate keys, flags questionable dates and >8-hour days without deleting them, builds complete 30/120/150-day windows and weeks 0-12 from `active_at` (day 0), and aggregates counts and hours.
3. [02_export.sql](../sql/02_export.sql): suppresses cohort-by-plan cells with fewer than 10 eligible learners and exports the 10 ready-to-use CSVs (`goals.csv`, `retention.csv`, `modules.csv`, `goal_summary.csv`, `fixed_retention.csv`, plus lookup dimensions `cohort.csv`, `plan.csv`, `period.csv`, `week.csv`, `module.csv`) read by [Power BI](../powerbi/README.md).

Independently, [analyze.py](../src/analyze.py) reads `raw/` directly with pandas, runs the same checks and sensitivity scenarios, and writes `reports/extended_analysis.json` and charts under `reports/figures/`.
