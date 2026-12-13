# Verification

DuckDB, Python, and Power BI workflows were verified on 25 October 2026; the BigQuery workflow was verified on 15 November 2026.

## SQL (DuckDB)

- Executed all four SQL files against the original CSVs using DuckDB 2.0.0. SQL performed CSV import and Windows-1258 decoding directly without DataFrame registration.
- Compared every exported CSV with the previous validated outputs: all 10 files matched in columns, rows and values within floating-point tolerance (`rtol=1e-10`, `atol=1e-8`).
- Checked Windows-1258 text decoding against the established source decoding.
- Passed four fixture tests covering complete-window boundaries and inactive users, duplicate user-days, missing/negative values, and unknown user IDs.
- Development checks invoked DuckDB through its Python API; the shipped SQL has no Python dependency.

## SQL (Google BigQuery)

- Verified on 15 November 2026 in project `data-analyst-portfolio-514518` (`asia-southeast1`, BigQuery sandbox) via the official `bq` CLI on the full source dataset (13,462 users and 413,598 daily records).
- Decoded `paid_user_data.csv` from Windows-1258 to UTF-8 and loaded both raw CSVs into `thecoach_raw` with explicit STRING JSON schemas (`sql_bigquery/schemas/`).
- Executed `01_pipeline.sql`, `02_export.sql`, `03_investigate.sql`, `04_bigquery_features.sql` and `05_reporting_views.sql`, and saved `sp_01_pipeline`, `sp_02_export` and `sp_03_investigate` under `thecoach_mart` with `PRIMARY KEY` and `FOREIGN KEY` constraints on the star-schema tables. All four `ASSERT` validations passed.
- Verified that integer-range partitioning (`RANGE_BUCKET(day_index, GENERATE_ARRAY(-602, 210, 7))`) avoids the BigQuery sandbox's 60-day time-partition expiry on 2024 dates while cutting scanned bytes by 55% on first-30-day queries (`4,487,736` vs `9,926,352` bytes), and column selection cuts scanned bytes by 92% vs `SELECT *` (`6,617,568` vs `83,453,503` bytes).
- Compared all 10 exported CSV files (`data/processed_bigquery/`) against the DuckDB exports (`data/processed/`) using `sql_bigquery/compare_outputs.py`: 10/10 files matched in columns, row counts and values within `rtol=1e-10`, `atol=1e-8`.

## Python

- Ran `analyze.py` and `plot_results.py` in an isolated folder containing only those scripts and the two raw CSVs, with no SQL files, processed CSVs or Power BI assets present.
- Compared the full analysis JSON with the previous analysis: all structures and findings matched within the same numeric tolerance.
- Generated four PNG and four SVG figures from Python's own analysis JSON.
- Input assertions and analytical reconciliation checks passed.

## Power BI

- Confirmed both `TheCoach.pbix` and `TheCoach_template.pbit` contain the three report pages.
- Inspected the template: eight model tables, nine relationships and 35 measures; the queries read aggregate CSVs using `DataFolder`.
- Local refresh requires updating `DataFolder` to the local `data/processed` path.

## Repository boundaries

Only analytical Python files live under `src/`. Source validations run independently in SQL and Python. Both anonymized raw CSVs in `data/raw/` and the processed aggregate CSVs in `data/processed/` are tracked in the repository for end-to-end reproducibility; temporary BigQuery staging folders remain ignored by `.gitignore`.
