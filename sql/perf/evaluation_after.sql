-- Score each benchmark drug-outcome pair with the same rules as the signals table.
-- Benchmark: OMOP reference set, from OHDSI MethodEvaluation (Apache 2.0).
with eligible as (
    select distinct primaryid from "faers"."clean"."signal_reactions"
),

-- Match names once, against the few thousand distinct ingredients, instead of
-- pattern-matching millions of case rows (see sql/perf).
ingredient_names as (
    select distinct ingredient
    from "faers"."clean"."signal_suspects"
    -- single ingredients only, however a combination is written
    where ingredient !~ '[\\;+/]| AND '
      and ingredient <> 'ADENOSINE TRIPHOSPHATE'  -- a different substance, not a salt
),

drug_names as (
    select p.drug, i.ingredient
    from (select distinct drug from "faers"."clean"."reference_pairs") p
    join ingredient_names i
      on i.ingredient = p.drug or starts_with(i.ingredient, p.drug || ' ')
),

drug_cases as (
    select distinct n.drug, s.primaryid
    from drug_names n
    join "faers"."clean"."signal_suspects" s using (ingredient)
    join eligible e on e.primaryid = s.primaryid
),

outcome_cases as (
    select distinct t.outcome, r.primaryid
    from "faers"."clean"."outcome_terms" t
    join "faers"."clean"."signal_reactions" r using (reaction)
),

drug_totals as (
    select drug, count(*)::numeric as drug_n from drug_cases group by drug
),

outcome_totals as (
    select outcome, count(*)::numeric as outcome_n from outcome_cases group by outcome
),

both_counts as (
    select d.drug, o.outcome, count(*)::numeric as a
    from drug_cases d
    join outcome_cases o using (primaryid)
    group by d.drug, o.outcome
),

cells as (
    select
        p.drug, p.outcome, p.is_known_risk,
        coalesce(x.a, 0) as a,
        d.drug_n - coalesce(x.a, 0) as b,
        o.outcome_n - coalesce(x.a, 0) as c,
        n.n - d.drug_n - o.outcome_n + coalesce(x.a, 0) as d,
        n.n
    from "faers"."clean"."reference_pairs" p
    join drug_totals d using (drug)  -- drops drugs with no reports
    join outcome_totals o using (outcome)
    cross join (select count(*)::numeric as n from eligible) n
    left join both_counts x using (drug, outcome)
),

scores as (
    select *,
        (a / (a + b)) / (c / (c + d)) as prr,
        n * power(greatest(abs(a * d - b * c) - n / 2, 0), 2)
            / nullif((a + b) * (c + d) * (a + c) * (b + d), 0) as chi_square,
        ln((a + 0.5) / ((a + b) * (a + c) / n + 0.5)) / ln(2.0) as ic
    from cells
)

select
    drug, outcome, is_known_risk, a::int as cases,
    round(prr, 2) as prr,
    round(ic - 3.3 / sqrt(a + 0.5) - 2 / power(a + 0.5, 1.5), 3) as ic_lower_95,
    (a >= 3 and prr >= 2 and chi_square >= 4) as prr_flag,
    (a >= 3 and ic - 3.3 / sqrt(a + 0.5) - 2 / power(a + 0.5, 1.5) > 0) as ic_flag
from scores