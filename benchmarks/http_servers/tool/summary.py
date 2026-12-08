"""Markdown tables from runs.tsv, one per workload: per server, the mean
req/s over the rounds, the lowest and highest round, and the mean p50 and
p99. Under each, rust_http and dart_orpc built from the checkout against
their newest releases (rust_http_pub, dart_orpc_pub), when both ran."""
import csv
import statistics
import sys

by_workload = {}
for row in csv.DictReader(open(sys.argv[1]), delimiter="\t"):
    by_workload.setdefault(row["workload"], {}).setdefault(row["server"], []).append(row)


def mean(rows, key):
    return statistics.mean(float(r[key]) for r in rows)


for workload, by_server in by_workload.items():
    print(f"### {workload}")
    print()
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
    lines = []
    for name in ("rust_http", "dart_orpc"):
        local, published = by_server.get(name), by_server.get(f"{name}_pub")
        if local and published:
            change = mean(local, "rps") / mean(published, "rps") - 1
            p99 = mean(local, "p99_ms") - mean(published, "p99_ms")
            lines.append(
                f"- {name} from this checkout against the release: "
                f"**{change:+.1%}** req/s, p99 {p99:+.2f} ms."
            )
    if lines:
        print()
        print("\n".join(lines))
    print()
