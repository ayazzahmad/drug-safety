# drug-safety

**Drug safety signal detection on FDA adverse event data**
PostgreSQL · SQL · dbt · Python · Docker

Built by [Ayaz Ahmad](https://github.com/ayazzahmad).

**[Live dashboard](https://drug-safety.streamlit.app/)**

Finds side effects that are reported unusually often for a medicine, using the US
FDA Adverse Event Reporting System (FAERS), and measures how reliable those
flags are against a published benchmark.

> A flag is a reason to look closer. It does not show that a drug caused a
> reaction, or how common the reaction is.

## Results (October 2025 to September 2026)

| Measure | Value |
|---|---|
| Report rows loaded | 1,626,375 |
| Older case versions removed | 111,763 |
| Deleted cases removed | 3,808 |
| Clean cases | 1,510,804 |

Validated on 340 drug-outcome pairs from the OMOP reference set (140 known risks,
200 with no known link):

| Rule | Known risks caught | False alarms | Flags that were correct |
|---|---|---|---|
| PRR | 40.0% | 4.0% | 87.5% |
| Information Component | 40.7% | 4.0% | 87.7% |

Ranking quality (AUC, comparing pairs within each outcome) is **0.795**. By
outcome: stomach bleeding 0.90, kidney injury 0.87, liver injury 0.83, heart
attack 0.62.

The method is cautious: when it flags a benchmark pair it is usually right, but
it misses most known risks. Going from 6 to 12 months of data raised AUC from
0.76 to 0.795 and risks caught from 37% to 41%, while false alarms rose from
2.6% to 4.0% (Information Component; the pairs covered grew from 333 to 340).

## How it works

```
FDA quarterly files -> raw schema (as received) -> dbt cleaning -> signals -> evaluation
```

- **One row per case:** latest version only, FDA-deleted cases removed.
- **Drug names:** the FDA active ingredient, with the typed name as a fallback.
  Salt forms are merged when the base name also occurs on its own.
- **Signals:** primary and secondary suspect drugs, at least 3 cases. PRR with
  chi-square, ROR and Information Component.
- **Oversized cases:** cases with more than 100 drug-reaction pairs are left out
  (`max_pairs_per_case`). Without this, 0.15% of cases produced 47% of all pairs
  in the first quarter.

## Background

New to the topic:

- [Pharmacovigilance](https://en.wikipedia.org/wiki/Pharmacovigilance): how drug safety is monitored after a medicine is on sale
- [FDA Adverse Event Reporting System](https://en.wikipedia.org/wiki/FDA_Adverse_Event_Reporting_System): where the data comes from and what it cannot show

The FDA now calls the system the
[Adverse Event Monitoring System (AEMS), formerly FAERS](https://www.fda.gov/drugs/surveillance/questions-and-answers-fdas-adverse-event-reporting-system-faers).
This project uses the older name.

Methods:

- [Evans et al. 2001](https://doi.org/10.1002/pds.677): proportional reporting ratios, the source of the PRR signal rule
- [Norén et al.](https://pmc.ncbi.nlm.nih.gov/articles/PMC6331976): shrinkage that stops scores based on few reports from looking strong
- [Ryan et al. 2013](https://link.springer.com/article/10.1007/s40264-013-0097-8): the reference set used for validation

## Run it

Needs Docker and Python (tested with 3.15; no extra packages). Copy `.env.example`
to `.env` and set a password. The downloads total about 260 MB and the FDA server
can be slow; an interrupted download resumes.

```powershell
docker compose up -d --wait
python -I scripts/download.py 2025q4 2026q1 2026q2 2026q3
python -I scripts/load.py 2025q4          # safe to re-run
python -I scripts/load.py 2026q1
python -I scripts/load.py 2026q2
python -I scripts/load.py 2026q3
docker compose run --rm dbt build         # models and tests
docker compose exec db psql -U faers -d faers -f /sql/07_evaluation.sql
python -I scripts/experiments.py          # compare method variants
```

## Experiments

Benchmark drugs are split in two by name. Changes are compared on one half (68
drugs) and adopted only if AUC rises by at least 0.02 with a 90% bootstrap
interval above zero.

| Variant | AUC | Change | Adopted |
|---|---|---|---|
| Baseline | 0.767 | | |
| Primary suspect drug only | 0.738 | -0.029 | No |
| No oversized-case cut-off | 0.740 | -0.027 | No |
| Adjusted for age and sex | 0.765 | -0.002 | No |
| Adjusted for number of drugs | 0.763 | -0.004 | No |

After the method and data were fixed, the other half (87 drugs) was scored once:
**AUC 0.833**, against 0.767 on the first half. The gap shows how much the score
depends on which drugs are included.

## Dashboard

Explore any drug's signals and see the benchmark scores. It reads the small
exports in `dashboard/`, so it runs without the database or the downloads.

```powershell
docker compose up -d dashboard     # then open http://localhost:8501
```

## Query tuning

The benchmark evaluation matched drug names with a pattern against about two
million case-drug rows. It now matches against the distinct ingredient names
first, then joins on exact values.

| Version | Median of 3 runs | Output |
|---|---|---|
| Before (`sql/perf/evaluation_before.sql`) | 75.2 s | 340 rows |
| After (`sql/perf/evaluation_after.sql`) | 6.3 s | identical 340 rows |

Raising `work_mem` from 4 MB to 64 MB was also tested and not adopted: no gain on
the signals query (49.5 s to 51.2 s), about 16% on the drug table query (32.6 s
to 27.4 s). Times are from `EXPLAIN ANALYZE` on one laptop with 16 GB of RAM.

## Limits

- Reaction terms for each benchmark outcome were chosen by hand
  (`dbt/seeds/outcome_terms.csv`).
- Twelve months of data; many known risks have too few reports to be flagged.
- The held-out half was not used to choose between variants, but its drugs were
  part of earlier overall scores, so it is not completely unseen.
- Duplicate reports under different case numbers are not detected.
- Combination drugs are not split into ingredients.
- Benchmark drugs are mostly long-established.

## Not built yet

Duplicate detection, adjustment for the reason a drug was taken, further query tuning,
scheduling, an API, CI, and an early-warning backtest.

## Sources

- [FAERS quarterly data files](https://fis.fda.gov/extensions/FPD-QDE-FAERS/FPD-QDE-FAERS.html)
- OMOP reference set, from
  [OHDSI MethodEvaluation](https://github.com/OHDSI/MethodEvaluation) (Apache 2.0). `dbt/seeds/reference_pairs.csv` is derived from it.
