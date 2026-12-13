"""Run The Coach SQL pipeline on Google BigQuery through the official `bq` CLI.

Usage, from the repository root (the folder that contains sql_bigquery/):

    python sql_bigquery/run_bigquery.py load      # UTF-8 copies, datasets, raw tables
    python sql_bigquery/run_bigquery.py run       # 01_pipeline, 02_export, 05_reporting_views
    python sql_bigquery/run_bigquery.py export    # download export tables as CSV
    python sql_bigquery/run_bigquery.py benchmark # free dry runs: partition/column pruning
    python sql_bigquery/run_bigquery.py all       # load + run + export

Requires the Google Cloud SDK with an authenticated account and a default
project (`gcloud init`). Uses only the standard library.
"""
from __future__ import annotations

import argparse
import json
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BQ_DIR = pathlib.Path("sql_bigquery")
RAW_DIR = pathlib.Path("data/raw")
UTF8_DIR = RAW_DIR / "_bigquery_utf8"          # ignored by .gitignore (data/raw/_bigquery_utf8/)
EXPORT_DIR = pathlib.Path("data/processed_bigquery")

# Private user-level tables expire automatically (7 days); aggregates do not.
DATASETS = {
    "thecoach_raw": ("Source CSVs loaded as STRING columns", 7 * 24 * 3600),
    "thecoach_work": ("Private user-level build tables", 7 * 24 * 3600),
    "thecoach_mart": ("Aggregate tables for exports and Looker Studio", None),
}

SOURCES = [
    # (file name, source encoding, raw table, schema)
    ("paid_user_data.csv", "windows-1258", "thecoach_raw.users", "raw_users.json"),
    ("paid_user_learning_data.csv", "utf-8", "thecoach_raw.learning", "raw_learning.json"),
]

# Export table -> (CSV name, ORDER BY). Same files and order as ../sql/02_export.sql.
EXPORTS = [
    ("export_goals", "goals.csv", "cohort, plan, period_days"),
    ("export_retention", "retention.csv", "cohort, plan, week_index"),
    ("export_modules", "modules.csv", "cohort, plan, module"),
    ("dim_cohort", "cohort.csv", "cohort"),
    ("dim_plan", "plan.csv", "plan"),
    ("dim_week", "week.csv", "week_index"),
    ("dim_period", "period.csv", "period_days"),
    ("dim_module", "module.csv", None),
    ("goal_summary", "goal_summary.csv", "period_days"),
    ("fixed_retention", "fixed_retention.csv", "week_index"),
]
MODULE_ORDER = ["gym", "other", "communicate_roadmap", "vocabulary_roadmap", "onion_gpt"]


def bq(*args: str, stdin: str | None = None, check: bool = True) -> subprocess.CompletedProcess:
    exe = shutil.which("bq")
    if exe is None:
        sys.exit("bq CLI not found. Install the Google Cloud SDK and run `gcloud init`.")
    cmd = [exe, "--quiet", "--headless", *args]
    result = subprocess.run(cmd, input=stdin, capture_output=True, text=True,
                            encoding="utf-8", cwd=ROOT)
    if check and result.returncode != 0:
        sys.stderr.write(result.stdout + result.stderr)
        sys.exit(f"bq command failed: {' '.join(args[:3])} ...")
    return result


def prepare_utf8() -> None:
    """BigQuery accepts only UTF-8 or ISO-8859-1 CSVs; the user file is Windows-1258."""
    (ROOT / UTF8_DIR).mkdir(parents=True, exist_ok=True)
    for name, encoding, _, _ in SOURCES:
        text = (ROOT / RAW_DIR / name).read_bytes().decode(encoding)  # strict: fails on bad bytes
        (ROOT / UTF8_DIR / name).write_text(text, encoding="utf-8", newline="")
        print(f"UTF-8 copy: {UTF8_DIR / name} (from {encoding})")


def load(location: str) -> None:
    prepare_utf8()
    for dataset, (description, expiration) in DATASETS.items():
        if bq("show", "--format=none", dataset, check=False).returncode == 0:
            print(f"dataset exists: {dataset}")
            continue
        flags = [f"--location={location}", "mk", "--dataset", f"--description={description}"]
        if expiration:
            flags.append(f"--default_table_expiration={expiration}")
        bq(*flags, dataset)
        print(f"dataset created: {dataset} ({location})")
    for name, _, table, schema in SOURCES:
        bq("load", "--source_format=CSV", "--skip_leading_rows=1", "--replace",
           "--allow_quoted_newlines=false", table,
           (UTF8_DIR / name).as_posix(), (BQ_DIR / "schemas" / schema).as_posix())
        rows = bq("query", "--nouse_legacy_sql", "--format=csv",
                  stdin=f"SELECT COUNT(*) AS n FROM {table}").stdout.split()[-1]
        print(f"loaded {table}: {rows} rows")


def save_routines() -> None:
    """Save the SQL scripts as Stored Procedures under thecoach_mart.Routines so
    their full SQL code is directly browsable in the BigQuery Console sidebar."""
    routines = [
        ("sp_01_pipeline", "01_pipeline.sql", "Full pipeline: typing, ASSERT checks, partitioned tables, aggregates"),
        ("sp_02_export", "02_export.sql", "Star-schema export tables with PK/FK constraints and summaries"),
        ("sp_03_investigate", "03_investigate.sql", "Exploratory and sensitivity queries"),
    ]
    for proc_name, filename, desc in routines:
        body = (ROOT / BQ_DIR / filename).read_text(encoding="utf-8").strip()
        ddl = (
            f"CREATE OR REPLACE PROCEDURE thecoach_mart.{proc_name}()\n"
            f"OPTIONS (description = '{desc}')\n"
            f"BEGIN\n{body}\nEND;"
        )
        bq("query", "--nouse_legacy_sql", "--format=none", stdin=ddl)
        print(f"saved routine: thecoach_mart.{proc_name} (from {filename})")


def run_sql(files: list[str]) -> None:
    for name in files:
        path = ROOT / BQ_DIR / name
        print(f"running {BQ_DIR / name} ...")
        out = bq("query", "--nouse_legacy_sql", "--format=pretty",
                 stdin=path.read_text(encoding="utf-8")).stdout.splitlines()
        # The CLI echoes every script statement ("... -- at [line:col]"); keep the
        # assertion count and the final statement's result only.
        asserts = sum(line.strip() == "Assertion successful" for line in out)
        last = max((i for i, line in enumerate(out) if "-- at [" in line), default=-1)
        if asserts:
            print(f"  {asserts} assertions passed")
        print("\n".join(out[last + 1:]).strip())


def export() -> None:
    (ROOT / EXPORT_DIR).mkdir(parents=True, exist_ok=True)
    for table, csv_name, order_by in EXPORTS:
        if order_by is None:  # keep the module order used by the DuckDB export
            order_by = "CASE module " + " ".join(
                f"WHEN '{m}' THEN {i}" for i, m in enumerate(MODULE_ORDER)) + " END"
        query = f"SELECT * FROM thecoach_mart.{table} ORDER BY {order_by}"
        out = bq("query", "--nouse_legacy_sql", "--format=csv", "--max_rows=1000000", stdin=query)
        lines = [line for line in out.stdout.splitlines() if line.strip()]
        (ROOT / EXPORT_DIR / csv_name).write_text("\n".join(lines) + "\n", encoding="utf-8")
        print(f"exported {EXPORT_DIR / csv_name}: {len(lines) - 1} rows")


BENCHMARKS = [
    # (label, query) - mirrors sections 2 and 3 of 04_bigquery_features.sql
    ("2a unpartitioned, days 0-29",
     "SELECT COUNT(DISTINCT user_id), SUM(study_hours) FROM thecoach_work.daily_unpartitioned "
     "WHERE day_index BETWEEN 0 AND 29"),
    ("2b partitioned, days 0-29",
     "SELECT COUNT(DISTINCT user_id), SUM(study_hours) FROM thecoach_work.daily "
     "WHERE day_index BETWEEN 0 AND 29"),
    ("3a SELECT * ... LIMIT 10", "SELECT * FROM thecoach_work.daily LIMIT 10"),
    ("3b two columns ... LIMIT 10", "SELECT user_id, study_hours FROM thecoach_work.daily LIMIT 10"),
]


def benchmark() -> None:
    """Dry runs are free: BigQuery reports bytes that WOULD be processed."""
    bq("query", "--nouse_legacy_sql", stdin="CREATE OR REPLACE TABLE thecoach_work.daily_unpartitioned "
                                           "AS SELECT * FROM thecoach_work.daily")
    print(f"{'query':<36} {'bytes processed':>16}")
    for label, query in BENCHMARKS:
        out = bq("--format=json", "query", "--nouse_legacy_sql", "--dry_run", stdin=query).stdout
        stats = json.loads(out[out.index("{"):])["statistics"]
        print(f"{label:<36} {int(stats['totalBytesProcessed']):>16,}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("step", choices=["load", "run", "export", "benchmark", "all"])
    parser.add_argument("files", nargs="*", help="SQL files for `run` (default: 01, 02 and 05)")
    parser.add_argument("--location", default="asia-southeast1",
                        help="dataset location for new datasets (default: asia-southeast1, Singapore)")
    args = parser.parse_args()
    files = args.files or ["01_pipeline.sql", "02_export.sql", "05_reporting_views.sql"]
    if args.step in ("load", "all"):
        load(args.location)
    if args.step in ("run", "all"):
        run_sql(files)
        if not args.files:
            save_routines()
    if args.step in ("export", "all"):
        export()
    if args.step == "benchmark":
        benchmark()


if __name__ == "__main__":
    main()
