"""A Markdown table from runs.tsv: per server, the mean req/s over the
rounds, the lowest and highest round, and the mean p50 and p99."""
import csv
import statistics
import sys

by_server = {}
for row in csv.DictReader(open(sys.argv[1]), delimiter="\t"):
    by_server.setdefault(row["server"], []).append(row)

def mean(rows, key):
    return statistics.mean(float(r[key]) for r in rows)

print("| # | Server | Req/s | Range | p50 | p99 | Errors |")
print("| ---: | --- | ---: | --- | ---: | ---: | ---: |")
ranked = sorted(by_server.items(), key=lambda item: -mean(item[1], "rps"))
for place, (server, rows) in enumerate(ranked, 1):
    rps = [float(r["rps"]) for r in rows]
    print(
        f"| {place} | {server} | {statistics.mean(rps):,.0f} "
        f"| {min(rps) / 1000:.0f}k–{max(rps) / 1000:.0f}k "
        f"| {mean(rows, 'p50_ms'):.2f} ms | {mean(rows, 'p99_ms'):.2f} ms "
        f"| {sum(int(r['bad']) for r in rows)} |"
    )
