-- How large are cases, and do a few huge ones create most drug-reaction pairs?
WITH drugs AS (
    SELECT primaryid, count(DISTINCT ingredient) AS n_drugs
    FROM clean.case_drugs WHERE role_cod IN ('PS', 'SS') GROUP BY primaryid
), reacs AS (
    SELECT primaryid, count(*) AS n_reac FROM clean.case_reactions GROUP BY primaryid
), per_case AS (
    SELECT primaryid, n_drugs, n_reac, n_drugs * n_reac AS n_pairs
    FROM drugs JOIN reacs USING (primaryid)
)
SELECT CASE WHEN n_pairs <= 10 THEN '1: 1-10'
            WHEN n_pairs <= 100 THEN '2: 11-100'
            WHEN n_pairs <= 1000 THEN '3: 101-1000'
            ELSE '4: over 1000' END AS pairs_per_case,
       count(*) AS cases,
       max(n_drugs) AS max_drugs,
       max(n_reac) AS max_reactions,
       round(100.0 * sum(n_pairs) / sum(sum(n_pairs)) OVER (), 1) AS pct_of_all_pairs
FROM per_case
GROUP BY 1 ORDER BY 1;

-- How does the flag rate change with the number of cases behind a pair?
SELECT CASE WHEN cases < 5 THEN '1: 3-4' WHEN cases < 10 THEN '2: 5-9'
            WHEN cases < 50 THEN '3: 10-49' ELSE '4: 50+' END AS case_count,
       count(*) AS pairs,
       round(100.0 * count(*) FILTER (WHERE is_signal) / count(*), 1) AS pct_flagged
FROM clean.signals
GROUP BY 1 ORDER BY 1;
