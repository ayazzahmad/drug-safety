"""Compare signal method variants against the benchmark without leakage.

Drugs are split in two by a hash of their name. Variants are compared on the
'dev' half only. The 'holdout' half is scored only when --final is given.

Rule fixed in advance: adopt a variant only if its dev AUC beats the baseline by
at least 0.02 AND the 90% bootstrap interval of the gain is above zero.

Usage: python -I scripts/experiments.py [--final VARIANT]
"""
import csv
import hashlib
import io
import random
import subprocess
import sys
from collections import defaultdict
from math import log2, sqrt
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIN_GAIN = 0.02
RESAMPLES = 2000

# name: (suspect roles, max drug x reaction pairs per case, stratum expression)
VARIANTS = {
    "baseline": ("'PS','SS'", 100, "'all'"),
    "primary_only": ("'PS'", 100, "'all'"),
    "no_cutoff": ("'PS','SS'", 10**8, "'all'"),
    "adjust_age_sex": ("'PS','SS'", 100,
                       "coalesce(sex,'U') || '/' || CASE WHEN age_years IS NULL THEN 'U' "
                       "WHEN age_years < 18 THEN '0' WHEN age_years < 45 THEN '1' "
                       "WHEN age_years < 65 THEN '2' ELSE '3' END"),
    "adjust_drug_count": ("'PS','SS'", 100,
                          "CASE WHEN n_drugs = 1 THEN '1' WHEN n_drugs <= 3 THEN '2' "
                          "WHEN n_drugs <= 7 THEN '3' ELSE '4' END"),
}

# Observed count and expected count (summed over strata) for every benchmark pair.
QUERY = """
WITH s AS (
    SELECT DISTINCT primaryid, ingredient FROM clean.case_drugs WHERE role_cod IN ({roles})
), sizes AS (
    SELECT primaryid, count(*) AS n_drugs FROM s GROUP BY primaryid
), terms AS (
    SELECT r.primaryid, r.reaction FROM clean.case_reactions r
    WHERE r.reaction NOT IN (SELECT reaction FROM clean.non_reaction_terms)
), term_counts AS (
    SELECT primaryid, count(*) AS n_all FROM clean.case_reactions GROUP BY primaryid
), eligible AS (
    SELECT z.primaryid, {stratum} AS stratum
    FROM sizes z
    JOIN term_counts t USING (primaryid)
    JOIN clean.cases c USING (primaryid)
    WHERE z.n_drugs * t.n_all <= {cutoff}
      AND EXISTS (SELECT 1 FROM terms x WHERE x.primaryid = z.primaryid)
), strata AS (
    SELECT stratum, count(*)::numeric AS n FROM eligible GROUP BY stratum
), drug_cases AS (
    SELECT DISTINCT p.drug, s.primaryid, e.stratum
    FROM (SELECT DISTINCT drug FROM clean.reference_pairs) p
    JOIN s ON (s.ingredient = p.drug OR s.ingredient LIKE p.drug || ' %')
          AND s.ingredient !~ '[\\\\;+/]| AND '
          AND s.ingredient <> 'ADENOSINE TRIPHOSPHATE'
    JOIN eligible e ON e.primaryid = s.primaryid
), outcome_cases AS (
    SELECT DISTINCT o.outcome, t.primaryid, e.stratum
    FROM clean.outcome_terms o
    JOIN terms t USING (reaction)
    JOIN eligible e ON e.primaryid = t.primaryid
), drug_n AS (
    SELECT drug, stratum, count(*) AS n FROM drug_cases GROUP BY drug, stratum
), outcome_n AS (
    SELECT outcome, stratum, count(*) AS n FROM outcome_cases GROUP BY outcome, stratum
), expected AS (
    SELECT d.drug, o.outcome, sum(d.n * o.n / st.n) AS expected
    FROM drug_n d
    JOIN outcome_n o USING (stratum)
    JOIN strata st USING (stratum)
    GROUP BY d.drug, o.outcome
), observed AS (
    SELECT d.drug, o.outcome, count(*) AS a
    FROM drug_cases d JOIN outcome_cases o USING (primaryid)
    GROUP BY d.drug, o.outcome
)
SELECT p.drug, p.outcome, p.is_known_risk, coalesce(ob.a, 0) AS a, ex.expected
FROM clean.reference_pairs p
JOIN expected ex USING (drug, outcome)
LEFT JOIN observed ob USING (drug, outcome)
ORDER BY p.drug, p.outcome
"""


def split_of(drug):
    return "dev" if hashlib.md5(drug.encode()).digest()[0] % 2 == 0 else "holdout"


def score(variant):
    roles, cutoff, stratum = VARIANTS[variant]
    query = QUERY.format(roles=roles, cutoff=cutoff, stratum=stratum)
    result = subprocess.run(
        ["docker", "compose", "exec", "-T", "db", "psql", "-U", "faers", "-d", "faers",
         "-v", "ON_ERROR_STOP=1", "-q"],
        input=f"COPY ({query}) TO STDOUT WITH (FORMAT csv, HEADER);".encode(),
        cwd=ROOT, check=True, capture_output=True)
    pairs = {}
    for row in csv.DictReader(io.StringIO(result.stdout.decode())):
        a, expected = int(row["a"]), float(row["expected"])
        ic = log2((a + 0.5) / (expected + 0.5))
        lower = ic - 3.3 / sqrt(a + 0.5) - 2 / (a + 0.5) ** 1.5
        pairs[row["drug"], row["outcome"]] = (int(row["is_known_risk"]), lower)
    return pairs


def auc(pairs, drug_weights):
    """Chance a known risk outranks a no-link pair of the same outcome."""
    by_outcome = defaultdict(lambda: ([], []))
    for (drug, outcome), (known, value) in pairs.items():
        if drug_weights.get(drug):
            by_outcome[outcome][known].append((value, drug_weights[drug]))
    won = total = 0.0
    for negatives, positives in by_outcome.values():
        for p, wp in positives:
            for n, wn in negatives:
                total += wp * wn
                won += wp * wn * (1.0 if p > n else 0.5 if p == n else 0.0)
    return won / total


def gain_interval(base, other, drugs):
    rng = random.Random(0)
    gains = []
    for _ in range(RESAMPLES):
        weights = defaultdict(int)
        for drug in rng.choices(drugs, k=len(drugs)):
            weights[drug] += 1
        gains.append(auc(other, weights) - auc(base, weights))
    gains.sort()
    return gains[int(0.05 * RESAMPLES)], gains[int(0.95 * RESAMPLES)]


def main():
    final = sys.argv[2] if len(sys.argv) == 3 and sys.argv[1] == "--final" else None
    names = ["baseline", final] if final else list(VARIANTS)
    scores = {name: score(name) for name in dict.fromkeys(names)}
    # compare every variant on exactly the same pairs
    shared = set.intersection(*(set(s) for s in scores.values()))
    part = "holdout" if final else "dev"
    scores = {n: {k: v for k, v in s.items() if k in shared and split_of(k[0]) == part}
              for n, s in scores.items()}
    base = scores["baseline"]
    drugs = sorted({drug for drug, _ in base})
    weights = dict.fromkeys(drugs, 1)
    known = sum(v[0] for v in base.values())
    print(f"{part}: {len(drugs)} drugs, {known} known risks, {len(base) - known} no-link pairs")
    print(f"{'variant':18} {'AUC':>6} {'gain':>7}  90% interval      adopt?")
    base_auc = auc(base, weights)
    for name, pairs in scores.items():
        value = auc(pairs, weights)
        if name == "baseline":
            print(f"{name:18} {value:6.3f}")
            continue
        low, high = gain_interval(base, pairs, drugs)
        adopt = "yes" if value - base_auc >= MIN_GAIN and low > 0 else "no"
        print(f"{name:18} {value:6.3f} {value - base_auc:+7.3f}  [{low:+.3f}, {high:+.3f}]  {adopt}")


if __name__ == "__main__":
    main()
