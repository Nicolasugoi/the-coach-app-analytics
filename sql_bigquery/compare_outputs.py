"""Compare BigQuery exports with the validated DuckDB exports.

    python sql_bigquery/compare_outputs.py
    python sql_bigquery/compare_outputs.py --expected data/processed --actual data/processed_bigquery

Checks, for each of the ten export files: identical columns, identical row
count, identical text values and numeric values within rtol=1e-10, atol=1e-8
(the tolerance used in docs/VERIFICATION.md). Rows are aligned by their key
columns, so row order does not matter. Exits with code 1 on any mismatch.
"""
from __future__ import annotations

import argparse
import pathlib
import sys

import numpy as np
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parent.parent
FILES = {
    "goals.csv": ["cohort", "plan", "period_days"],
    "retention.csv": ["cohort", "plan", "week_index"],
    "modules.csv": ["cohort", "plan", "module"],
    "cohort.csv": ["cohort"],
    "plan.csv": ["plan"],
    "week.csv": ["week_index"],
    "period.csv": ["period_days"],
    "module.csv": ["module"],
    "goal_summary.csv": ["period_days"],
    "fixed_retention.csv": ["week_index"],
}
RTOL, ATOL = 1e-10, 1e-8


def compare(expected: pathlib.Path, actual: pathlib.Path, keys: list[str]) -> list[str]:
    e = pd.read_csv(expected, dtype=str, keep_default_na=False)
    a = pd.read_csv(actual, dtype=str, keep_default_na=False)
    if list(e.columns) != list(a.columns):
        return [f"columns differ: {list(e.columns)} vs {list(a.columns)}"]
    if len(e) != len(a):
        return [f"row count differs: {len(e)} vs {len(a)}"]
    e = e.sort_values(keys, kind="stable").reset_index(drop=True)
    a = a.sort_values(keys, kind="stable").reset_index(drop=True)
    problems = []
    for col in e.columns:
        en = pd.to_numeric(e[col].replace("", np.nan), errors="coerce")
        an = pd.to_numeric(a[col].replace("", np.nan), errors="coerce")
        numeric = en.notna().eq(e[col].ne("")).all() and an.notna().eq(a[col].ne("")).all()
        if numeric:
            ok = np.isclose(an, en, rtol=RTOL, atol=ATOL, equal_nan=True)
        else:
            ok = (e[col] == a[col]).to_numpy()
        if not ok.all():
            i = int(np.argmin(ok))
            problems.append(f"{col}: {int((~ok).sum())} mismatches, first at keys "
                            f"{e.loc[i, keys].to_dict()}: {e.loc[i, col]!r} vs {a.loc[i, col]!r}")
    return problems


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--expected", default=str(ROOT / "data" / "processed"))
    parser.add_argument("--actual", default=str(ROOT / "data" / "processed_bigquery"))
    args = parser.parse_args()
    failed = 0
    for name, keys in FILES.items():
        problems = compare(pathlib.Path(args.expected) / name, pathlib.Path(args.actual) / name, keys)
        rows = len(pd.read_csv(pathlib.Path(args.expected) / name))
        status = "MATCH" if not problems else "DIFF "
        print(f"{status} {name:<20} {rows:>5} rows")
        for p in problems:
            print(f"       - {p}")
        failed += bool(problems)
    print(f"\n{len(FILES) - failed}/{len(FILES)} files match (rtol={RTOL}, atol={ATOL}).")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
