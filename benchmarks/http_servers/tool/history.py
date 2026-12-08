"""Appends one run's results to the benchmark history.

  history.py runs.tsv history.tsv commit date

Adds a row per workload and server: the date, the commit, the mean req/s,
p50 and p99 over the rounds, and the errors. Creates history.tsv with its
header when missing. The workflow keeps it from one main run to the next,
so it shows how each server's numbers moved over time; rows from different
runners compare less well than the servers within one run.
"""
import csv
import os
import statistics
import sys

runs, history, commit, date = sys.argv[1:]
by_key = {}
for row in csv.DictReader(open(runs), delimiter="\t"):
    by_key.setdefault((row["workload"], row["server"]), []).append(row)

columns = ["date", "commit", "workload", "server", "rps", "p50_ms", "p99_ms", "bad"]
new = not os.path.exists(history)
with open(history, "a", newline="") as out:
    writer = csv.writer(out, delimiter="\t", lineterminator="\n")
    if new:
        writer.writerow(columns)
    for (workload, server), rows in by_key.items():
        writer.writerow([
            date,
            commit,
            workload,
            server,
            f"{statistics.mean(float(r['rps']) for r in rows):.0f}",
            f"{statistics.mean(float(r['p50_ms']) for r in rows):.2f}",
            f"{statistics.mean(float(r['p99_ms']) for r in rows):.2f}",
            sum(int(r["bad"]) for r in rows),
        ])
