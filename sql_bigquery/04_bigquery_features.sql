-- BigQuery-specific checks: storage layout, cost awareness and metadata.
-- Run after 01_pipeline.sql. Statements are independent; run them one at a time
-- in the console to see each result and the "This query will process ..." estimate.
-- `python sql_bigquery/run_bigquery.py benchmark` dry-runs sections 2-3 and prints bytes.
-- Location qualifier: change `region-asia-southeast1` if your datasets use another location.

-- 1. Partition layout of thecoach_work.daily (integer range: one partition per
-- 7-day activation week; partition_id is the bucket's first day_index).
SELECT COUNT(*) AS partitions,
       MIN(SAFE_CAST(partition_id AS INT64)) AS first_bucket_day,
       MAX(SAFE_CAST(partition_id AS INT64)) AS last_bucket_day,
       SUM(total_rows) AS total_rows,
       ROUND(AVG(total_rows), 1) AS avg_rows_per_partition
FROM thecoach_work.INFORMATION_SCHEMA.PARTITIONS
WHERE table_name = 'daily';

-- 2. Partition pruning. Same query on a partitioned and an unpartitioned copy.
-- A filter on the partitioning column lets BigQuery skip whole partitions,
-- so bytes processed fall roughly in proportion to the share of rows kept.
CREATE OR REPLACE TABLE thecoach_work.daily_unpartitioned AS
SELECT * FROM thecoach_work.daily;

-- 2a. Unpartitioned: scans the referenced columns for every day.
SELECT COUNT(DISTINCT user_id) AS learners, SUM(study_hours) AS study_hours
FROM thecoach_work.daily_unpartitioned
WHERE day_index BETWEEN 0 AND 29;

-- 2b. Partitioned: scans only the partitions for activation days 0-34.
SELECT COUNT(DISTINCT user_id) AS learners, SUM(study_hours) AS study_hours
FROM thecoach_work.daily
WHERE day_index BETWEEN 0 AND 29;

-- 3. Columnar storage: BigQuery bills the columns referenced, not the rows returned.
-- LIMIT does not reduce bytes processed; selecting fewer columns does.
-- 3a. Every column.
SELECT * FROM thecoach_work.daily LIMIT 10;
-- 3b. Two columns.
SELECT user_id, study_hours FROM thecoach_work.daily LIMIT 10;

-- 4. Exact versus approximate median of first-30-day study hours.
-- APPROX_QUANTILES trades a small error for one pass over very large tables.
SELECT PERCENTILE_CONT(study_hours, 0.5) OVER () AS exact_median,
       (SELECT APPROX_QUANTILES(study_hours, 100)[OFFSET(50)]
        FROM thecoach_work.user_windows WHERE period_days = 30) AS approx_median
FROM thecoach_work.user_windows
WHERE period_days = 30
LIMIT 1;

-- 5. Storage footprint of the mart tables that feed exports and Looker Studio.
SELECT table_id AS table_name, row_count, ROUND(size_bytes / 1024, 1) AS size_kb
FROM thecoach_mart.__TABLES__
ORDER BY table_name;

-- 6. My recent jobs: bytes processed, bytes billed and slot time (last 24 hours).
SELECT creation_time, statement_type,
       total_bytes_processed, total_bytes_billed, total_slot_ms,
       LEFT(REGEXP_REPLACE(query, r'\s+', ' '), 80) AS query_start
FROM `region-asia-southeast1`.INFORMATION_SCHEMA.JOBS_BY_USER
WHERE creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)
  AND job_type = 'QUERY' AND statement_type != 'SCRIPT'
ORDER BY creation_time DESC
LIMIT 20;
