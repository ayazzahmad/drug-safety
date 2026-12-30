-- How well does each rule separate known risks from pairs with no known link?
SELECT rule,
       count(*) FILTER (WHERE known = 1) AS known_risks,
       count(*) FILTER (WHERE known = 0) AS no_link,
       round(100.0 * count(*) FILTER (WHERE flag AND known = 1) / count(*) FILTER (WHERE known = 1), 1) AS pct_risks_caught,
       round(100.0 * count(*) FILTER (WHERE flag AND known = 0) / count(*) FILTER (WHERE known = 0), 1) AS pct_false_alarms,
       round(100.0 * count(*) FILTER (WHERE flag AND known = 1) / nullif(count(*) FILTER (WHERE flag), 0), 1) AS pct_flags_correct
FROM (SELECT 'PRR' AS rule, is_known_risk AS known, prr_flag AS flag FROM clean.evaluation_pairs
      UNION ALL SELECT 'IC', is_known_risk, ic_flag FROM clean.evaluation_pairs) x
GROUP BY rule ORDER BY rule;

-- AUC: chance a known risk outranks a no-link pair (0.5 = guessing).
SELECT coalesce(p.outcome, 'ALL') AS outcome,
       round(avg(CASE WHEN p.ic_lower_95 > n.ic_lower_95 THEN 1
                      WHEN p.ic_lower_95 = n.ic_lower_95 THEN 0.5 ELSE 0 END), 3) AS auc
FROM clean.evaluation_pairs p
JOIN clean.evaluation_pairs n ON n.outcome = p.outcome AND n.is_known_risk = 0
WHERE p.is_known_risk = 1
GROUP BY ROLLUP (p.outcome) ORDER BY 1;
