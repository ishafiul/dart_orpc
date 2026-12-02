"""One runs.tsv row from an oha JSON report: workload, server, round,
req/s, p50, p99 and the count of non-200 answers and errors (the deadline
cut-off at the end of a run is not an error)."""
import json
import sys

path, workload, server, round_ = sys.argv[1:]
report = json.load(open(path))
latency = report["latencyPercentiles"]
bad = sum(n for code, n in report["statusCodeDistribution"].items() if code != "200")
bad += sum(n for error, n in report["errorDistribution"].items() if "deadline" not in error)
print("\t".join([
    workload,
    server,
    round_,
    f"{report['summary']['requestsPerSec']:.0f}",
    f"{latency['p50'] * 1000:.2f}",
    f"{latency['p99'] * 1000:.2f}",
    str(bad),
]))
