"""Fails when this checkout is slower than the newest release.

For each workload, rust_http is compared with rust_http_pub and dart_orpc
with dart_orpc_pub, by mean req/s over the rounds. Both ran in the same
rounds on the same machine, so the comparison holds on a noisy runner.

  check.py runs.tsv [max_regression_percent]

Prints a Markdown list, one line per comparison, and exits 1 when any
comparison is slower than the limit (default 10%) or either side answered
with errors. Pairs that did not both run are skipped.
"""
import csv
import statistics
import sys

PAIRS = (("rust_http", "rust_http_pub"), ("dart_orpc", "dart_orpc_pub"))

limit = float(sys.argv[2]) if len(sys.argv) > 2 else 10.0
by_workload = {}
for row in csv.DictReader(open(sys.argv[1]), delimiter="\t"):
    by_workload.setdefault(row["workload"], {}).setdefault(row["server"], []).append(row)

failed = False
lines = []
for workload, by_server in by_workload.items():
    for local, published in PAIRS:
        ours, theirs = by_server.get(local), by_server.get(published)
        if not (ours and theirs):
            continue
        change = (
            statistics.mean(float(r["rps"]) for r in ours)
            / statistics.mean(float(r["rps"]) for r in theirs)
            - 1
        ) * 100
        errors = sum(int(r["bad"]) for r in ours + theirs)
        if errors:
            verdict = f"failed: {errors} errors"
        elif change < -limit:
            verdict = f"failed: more than {limit:g}% slower"
        else:
            verdict = "ok"
        failed = failed or verdict != "ok"
        lines.append(f"- {workload}, {local} against the release: {change:+.1f}% req/s, {verdict}")

print(f"### Regression check (limit: {limit:g}% slower than the release)")
print()
print("\n".join(lines) if lines else "- Nothing to compare: no server ran with its release.")
sys.exit(1 if failed else 0)
