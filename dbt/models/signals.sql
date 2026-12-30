-- Disproportionality for each suspect drug and reaction pair.
--            reaction   no reaction
--   drug        a            b
--   others      c            d
{{ config(indexes=[{'columns': ['ingredient']}, {'columns': ['reaction']}]) }}

with suspect as (
    select * from {{ ref('signal_suspects') }}
),

reactions as (
    select * from {{ ref('signal_reactions') }}
),

eligible as (
    select distinct primaryid from reactions
),

total as (
    select count(*)::numeric as n from eligible
),

drug_totals as (
    select s.ingredient, count(*)::numeric as drug_cases
    from suspect s
    join eligible e using (primaryid)
    group by s.ingredient
),

reaction_totals as (
    select reaction, count(*)::numeric as reaction_cases
    from reactions
    group by reaction
),

pairs as (
    select s.ingredient, r.reaction, count(*)::numeric as a
    from suspect s
    join reactions r using (primaryid)
    group by s.ingredient, r.reaction
    having count(*) >= 3
),

cells as (
    select
        p.ingredient,
        p.reaction,
        p.a,
        d.drug_cases - p.a as b,
        x.reaction_cases - p.a as c,
        t.n - d.drug_cases - x.reaction_cases + p.a as d,
        t.n
    from pairs p
    join drug_totals d using (ingredient)
    join reaction_totals x using (reaction)
    cross join total t
),

stats as (
    select
        *,
        (a / (a + b)) / (c / (c + d)) as prr,
        -- Information Component: log2 of observed over expected, shrunk by 0.5
        ln((a + 0.5) / ((a + b) * (a + c) / n + 0.5)) / ln(2.0) as ic,
        (a * d) / (b * c) as ror,
        sqrt(1 / a - 1 / (a + b) + 1 / c - 1 / (c + d)) as se_ln_prr,
        sqrt(1 / a + 1 / b + 1 / c + 1 / d) as se_ln_ror,
        -- chi-square with Yates correction
        n * power(greatest(abs(a * d - b * c) - n / 2, 0), 2)
            / ((a + b) * (c + d) * (a + c) * (b + d)) as chi_square
    from cells
    where b > 0 and c > 0 and d > 0  -- ratios are undefined otherwise
)

select
    ingredient,
    reaction,
    a::int as cases, b::int as b, c::int as c, d::int as d,
    round(prr, 2) as prr,
    round(exp(ln(prr) - 1.96 * se_ln_prr), 2) as prr_lower_95,
    round(ror, 2) as ror,
    round(exp(ln(ror) - 1.96 * se_ln_ror), 2) as ror_lower_95,
    round(chi_square, 2) as chi_square,
    round(ic, 2) as ic,
    -- approximate lower 95% bound; above zero counts as a cautious signal
    round(ic - 3.3 / sqrt(a + 0.5) - 2 / power(a + 0.5, 1.5), 2) as ic_lower_95,
    (ic - 3.3 / sqrt(a + 0.5) - 2 / power(a + 0.5, 1.5)) > 0 as is_ic_signal,
    -- common screening rule: at least 3 cases, PRR >= 2, chi-square >= 4
    (prr >= 2 and chi_square >= 4) as is_signal
from stats
