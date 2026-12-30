-- Share of pairs flagged by each rule, by number of cases behind the pair.
SELECT CASE WHEN cases < 5 THEN '1: 3-4' WHEN cases < 10 THEN '2: 5-9'
            WHEN cases < 50 THEN '3: 10-49' ELSE '4: 50+' END AS case_count,
       count(*) AS pairs,
       round(100.0 * count(*) FILTER (WHERE is_signal) / count(*), 1) AS pct_prr,
       round(100.0 * count(*) FILTER (WHERE is_ic_signal) / count(*), 1) AS pct_ic
FROM clean.signals
GROUP BY ROLLUP (1) ORDER BY 1 NULLS LAST;

SELECT ingredient, reaction, cases, ic, ic_lower_95, is_ic_signal
FROM clean.signals
WHERE (ingredient, reaction) IN (
        ('WARFARIN', 'INTERNATIONAL NORMALISED RATIO INCREASED'),
        ('METFORMIN HYDROCHLORIDE', 'LACTIC ACIDOSIS'),
        ('CLOZAPINE', 'NEUTROPENIA'),
        ('ATORVASTATIN', 'RHABDOMYOLYSIS'),
        ('CIPROFLOXACIN', 'TENDON RUPTURE'))
ORDER BY ingredient;
