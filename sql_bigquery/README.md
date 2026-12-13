# BigQuery - The same pipeline on Google Cloud

This folder runs the [DuckDB SQL pipeline](../sql/README.md) on Google BigQuery (GoogleSQL), using the same metric definitions, validation rules and export contracts. The BigQuery exports are compared with the DuckDB exports; see [verification](#verification).

```mermaid
flowchart LR
    R["data/raw CSVs"] --> U["UTF-8 copies (Windows-1258 decoded)"]
    U --> L["bq load + JSON schemas"]
    L --> RAW["thecoach_raw"]
    RAW --> P["01_pipeline.sql: ASSERT checks, partitioned and clustered tables"]
    P --> W["thecoach_work: private user-level tables, 7-day expiry"]
    P --> M["thecoach_mart: aggregates"]
    M --> X["02_export.sql: export tables"]
    X --> C["data/processed_bigquery CSVs"]
    X --> V["05_reporting_views.sql: rpt_* views"]
    V --> LS["Looker Studio"]
    C --> CMP["compare_outputs.py: compare with DuckDB exports"]
```

## Files

| File | Purpose |
| --- | --- |
| [run_bigquery.py](run_bigquery.py) | Thin wrapper around the official `bq` CLI: `load`, `run`, `export`, `benchmark`, `all` |
| [schemas/](schemas) | Explicit load schemas: every column is STRING, and the duplicate `check_in_date` header is renamed by position |
| [01_pipeline.sql](01_pipeline.sql) | BigQuery script: typing, `ASSERT` validations, quality flags, windows, weeks, modules, milestones, aggregates |
| [02_export.sql](02_export.sql) | Export tables (small cells suppressed), dimensions, `goal_summary`, `fixed_retention` |
| [03_investigate.sql](03_investigate.sql) | Data quality, retention components, module usage, sensitivity, early-study association |
| [04_bigquery_features.sql](04_bigquery_features.sql) | Partition layout, partition and column pruning, approximate quantiles, table metadata, job cost history |
| [05_reporting_views.sql](05_reporting_views.sql) | `rpt_*` views used by the [Looker Studio dashboard](../looker_studio/README.md) |
| [compare_outputs.py](compare_outputs.py) | Compares two folders of the ten export CSVs within `rtol=1e-10`, `atol=1e-8` |

## Getting started

1. Create a Google Cloud project. The free [BigQuery sandbox](https://cloud.google.com/bigquery/docs/sandbox) is enough and needs no billing account.
2. Install the [Google Cloud SDK](https://cloud.google.com/sdk/docs/install), then run `gcloud init` to sign in and select the project.
3. Place the two source CSVs in `data/raw/`. From the repository root, run:

```sh
python sql_bigquery/run_bigquery.py all        # load -> 01, 02, 05 -> download exports
python sql_bigquery/compare_outputs.py         # compare with data/processed
python sql_bigquery/run_bigquery.py benchmark  # optional: free dry runs
```

`run_bigquery.py` uses only the Python standard library. New datasets are created in `asia-southeast1` (Singapore); use `--location` to change this. `03_investigate.sql` and `04_bigquery_features.sql` are meant for the BigQuery console, one statement at a time.

The same steps work without Python. In the console, upload each CSV with Create table > Upload (header rows to skip = 1, schema from `schemas/`), then paste and run each `.sql` file in order.

## Datasets

| Dataset | Contents | Retention |
| --- | --- | --- |
| `thecoach_raw` | Source rows as STRING (the equivalent of DuckDB `all_varchar`) | Tables expire after 7 days |
| `thecoach_work` | User-level build tables (`users`, `daily`, `user_windows`, ...) | Tables expire after 7 days |
| `thecoach_mart` | Additive aggregates, export tables, dimensions and `rpt_*` views | Project default (60 days in the sandbox) |

DuckDB keeps individual records in an in-memory session. In BigQuery, the closest equivalent is short default table expiration on the datasets that hold user-level rows. Only aggregates are downloaded or exposed to Looker Studio.

## DuckDB to BigQuery translation

| Topic | DuckDB (`../sql`) | BigQuery (this folder) |
| --- | --- | --- |
| Load | `read_csv(..., all_varchar = true, names = [...])` | `bq load` with a JSON schema of STRING columns |
| Source encoding | `encodings` extension, `encoding = 'windows-1258'` | Loads accept only UTF-8 or ISO-8859-1, so the file is decoded to UTF-8 before upload |
| Types | `BIGINT`, `DOUBLE`, `VARCHAR` | `INT64`, `FLOAT64`, `STRING`; IDs kept as STRING labels |
| Date parsing | `strptime(x, '%m/%d/%Y')`, `strftime(d, '%Y-%m')` | `PARSE_DATE('%m/%d/%Y', x)`, `FORMAT_DATE('%Y-%m', d)` (format comes first) |
| Date difference | `date_diff('day', start, end)` | `DATE_DIFF(end, start, DAY)` (argument order reversed) |
| Date arithmetic | `active_at + n` | `DATE_ADD(active_at, INTERVAL n DAY)` |
| Conditional count | `count(*) FILTER (WHERE c)` | `COUNTIF(c)`, also usable as a window function |
| Conditional min | `min(x) FILTER (WHERE c)` | `MIN(IF(c, x, NULL))` |
| Validation | `SELECT CASE WHEN ... THEN error(...)` | `ASSERT <condition> AS 'message'` (stops the script) |
| Parameters | One-row `parameters` table | `DECLARE`/`SET` script variables, also persisted as a table for later scripts |
| Finite check | `isfinite(x)` | Temporary SQL UDF `is_finite(x)` built on `IS_INF` / `IS_NAN` |
| Number series | `range(0, 13)` | `UNNEST(GENERATE_ARRAY(0, 12))` |
| Inline rows | `(VALUES ...) AS t(a, b)` | `UNNEST([STRUCT(... AS a, ... AS b), ...])` |
| Wide to long | `CROSS JOIN LATERAL (VALUES ...)` | `UNPIVOT (module_hours FOR module IN (...))` |
| Median | `median(x)` | `PERCENTILE_CONT(x, 0.5) OVER (PARTITION BY ...)` (no MEDIAN aggregate) |
| Week index | `floor(day_index / 7.0)` | `CAST(FLOOR(day_index / 7) AS INT64)`; `DIV` would truncate negative days toward zero |
| Safe ratio | `x / nullif(y, 0)` | `SAFE_DIVIDE(x, y)` |
| Export | `COPY (...) TO 'file.csv'` | Export tables + `bq query --format=csv`; `EXPORT DATA` to Cloud Storage (needs billing) |

Unchanged: CTE layering, `GROUP BY ALL`, `IS DISTINCT FROM`, `LEAST`, `LAG`, `ROW_NUMBER` gaps-and-islands streaks, running `SUM ... OVER` with a named `WINDOW`.

## Storage design and cost

BigQuery bills bytes scanned and stores data by column, so the design aims to read fewer columns and partitions:

- `daily` uses integer-range partitioning on `day_index`: `RANGE_BUCKET(day_index, GENERATE_ARRAY(-602, 210, 7))` creates one partition per activation week. Filters such as `day_index BETWEEN 0 AND 29` (first 30 days) or weeks 0-12 scan only matching partitions. It is clustered by `user_id`, so each learner's rows sit together for user-level joins and aggregation.
- Why not `PARTITION BY log_date`? The first run used date partitioning, and `daily` came out with 0 rows. The sandbox applies a 60-day partition expiration, so every 2024 partition expired as soon as it was written. Integer-range partitions have no time-based expiry. An `ASSERT` now checks that `daily` keeps every validated learning row, so silent data loss stops the script.
- Dry runs are free. `run_bigquery.py benchmark` asks BigQuery how many bytes each query would process, without running it:

| Query (from `04_bigquery_features.sql`, 413,598 rows) | Bytes processed | Change |
| --- | ---: | ---: |
| 2a. First 30 days, unpartitioned copy | 9,926,352 | baseline |
| 2b. First 30 days, partitioned `daily` | 4,487,736 | -55% (partition pruning) |
| 3a. `SELECT * ... LIMIT 10` | 83,453,503 | baseline |
| 3b. Two columns `... LIMIT 10` | 6,617,568 | -92% (column pruning; `LIMIT` does not reduce cost) |

At this dataset size every query is far below the 1 TB/month free tier. The same design matters at production scale, where scanned bytes drive cost.

## Inspecting SQL, relationships and lineage in the BigQuery Console

Unlike Power BI Desktop (which displays a visual drag-and-drop diagram), BigQuery organizes objects in the left Explorer tree under your project (`data-analyst-portfolio-514518`):

- Saved SQL code (`Routines` and `Views`):
  - Expand `thecoach_mart > Routines` to view the full SQL scripts stored inside BigQuery: `sp_01_pipeline`, `sp_02_export` and `sp_03_investigate`.
  - Expand `thecoach_mart > Views` (`rpt_goals`, `rpt_retention`, `rpt_modules`, `rpt_fixed_retention`, `rpt_goal_summary`) and open the Details tab to inspect the reporting view SQL.
  - All CLI execution runs are also logged under Job history > Personal history at the bottom of the BigQuery console.
- Star-schema relationships (`PRIMARY KEY` / `FOREIGN KEY`):
  - `dim_cohort`, `dim_plan`, `dim_period`, `dim_week` and `dim_module` declare `PRIMARY KEY (...) NOT ENFORCED`.
  - `export_goals`, `export_retention`, `export_modules`, `goal_summary` and `fixed_retention` declare `FOREIGN KEY (...) REFERENCES ... NOT ENFORCED` linking each fact table to its dimensions. These keys are visible in the Schema tab of each table and in `thecoach_mart.INFORMATION_SCHEMA.TABLE_CONSTRAINTS`.

## Verification

Verified on 15 November 2026 in project `data-analyst-portfolio-514518` (`asia-southeast1`, BigQuery sandbox) on the full dataset (13,462 users, 413,598 daily records). All four `ASSERT` checks passed, and `compare_outputs.py` confirmed that all 10 exported CSVs in `data/processed_bigquery/` match `data/processed/` within `rtol=1e-10`, `atol=1e-8`. Full details and dry-run byte counts are in [VERIFICATION.md](../docs/VERIFICATION.md).
