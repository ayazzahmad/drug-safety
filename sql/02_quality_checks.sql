-- 1. Are cases repeated within the quarter, or keys duplicated?
SELECT count(*) AS demo_rows,
       count(DISTINCT caseid) AS distinct_cases,
       count(DISTINCT primaryid) AS distinct_reports
FROM raw.demo;

-- 2. How much key demographic data is missing?
SELECT round(100.0 * count(*) FILTER (WHERE age IS NULL) / count(*), 1) AS pct_no_age,
       round(100.0 * count(*) FILTER (WHERE sex IS NULL) / count(*), 1) AS pct_no_sex,
       round(100.0 * count(*) FILTER (WHERE event_dt IS NULL) / count(*), 1) AS pct_no_event_date
FROM raw.demo;

-- 3. How often is the active ingredient missing, and how many spellings are there?
SELECT round(100.0 * count(*) FILTER (WHERE prod_ai IS NULL) / count(*), 1) AS pct_no_ingredient,
       count(DISTINCT drugname) AS drug_names,
       count(DISTINCT upper(btrim(drugname))) AS names_after_case_trim,
       count(DISTINCT prod_ai) AS ingredients
FROM raw.drug;

-- 4. One ingredient, many names.
SELECT prod_ai, count(DISTINCT upper(btrim(drugname))) AS name_variants, count(*) AS row_count
FROM raw.drug
WHERE prod_ai IS NOT NULL
GROUP BY prod_ai
ORDER BY name_variants DESC
LIMIT 5;

-- 5. Do any deleted cases appear in this quarter?
SELECT count(*) AS deleted_cases_present
FROM raw.demo d
WHERE EXISTS (SELECT 1 FROM raw.deleted x WHERE x.caseid = d.caseid);

-- 6. Orphan drug rows with no matching report.
SELECT count(*) AS orphan_drug_rows
FROM raw.drug d
WHERE NOT EXISTS (SELECT 1 FROM raw.demo m WHERE m.primaryid = d.primaryid);
