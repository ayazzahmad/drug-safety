"""Time the benchmark evaluation query before and after its rewrite, and check
that both return the same rows.

Usage (database running, models built): python -I scripts/benchmark.py
"""
import subprocess, sys, re, statistics
def psql(sql):
    return subprocess.run("docker compose exec -T db psql -U faers -d faers -q -t -A -v ON_ERROR_STOP=1".split(),
                          input=sql.encode(), capture_output=True, check=True).stdout.decode()
q = {n: open(f"sql/perf/evaluation_{n}.sql", encoding="utf-8").read().strip().rstrip(";") for n in ("before", "after")}
times = {"before": [], "after": []}
for i in range(3):
    for n in (("before", "after") if i % 2 == 0 else ("after", "before")):
        out = psql("EXPLAIN (ANALYZE, BUFFERS) " + q[n])
        times[n].append(float(re.search(r"Execution Time: ([\d.]+) ms", out).group(1)) / 1000)
        print(n, f"{times[n][-1]:.1f}s", flush=True)
for n, t in times.items():
    print(f"median {n}: {statistics.median(t):.1f}s")
diff = psql(f"with b as ({q['before']}), a as ({q['after']}) select (select count(*) from b),(select count(*) from a),"
            "(select count(*) from (table b except table a) x),(select count(*) from (table a except table b) y)")
print("rows before|after|only_before|only_after:", diff.strip())
