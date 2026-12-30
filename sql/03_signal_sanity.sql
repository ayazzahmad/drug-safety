-- Well-established drug risks should show up if the method works.
SELECT ingredient, reaction, cases, prr, ror_lower_95, is_signal
FROM clean.signals
WHERE (ingredient, reaction) IN (
        ('WARFARIN SODIUM', 'INTERNATIONAL NORMALISED RATIO INCREASED'),
        ('WARFARIN', 'INTERNATIONAL NORMALISED RATIO INCREASED'),
        ('METFORMIN HYDROCHLORIDE', 'LACTIC ACIDOSIS'),
        ('METFORMIN', 'LACTIC ACIDOSIS'),
        ('CLOZAPINE', 'NEUTROPENIA'),
        ('ATORVASTATIN CALCIUM', 'RHABDOMYOLYSIS'),
        ('ATORVASTATIN', 'RHABDOMYOLYSIS'),
        ('CIPROFLOXACIN', 'TENDON RUPTURE'),
        ('CIPROFLOXACIN HYDROCHLORIDE', 'TENDON RUPTURE'))
ORDER BY ingredient, reaction;

SELECT count(*) AS pairs_tested, count(*) FILTER (WHERE is_signal) AS flagged
FROM clean.signals;
