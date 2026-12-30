-- Cases that appear in more than one quarter (follow-up versions).
WITH per_case AS (
    SELECT caseid, count(DISTINCT source_quarter) AS quarters
    FROM raw.demo GROUP BY caseid
)
SELECT count(*) AS distinct_cases,
       count(*) FILTER (WHERE quarters > 1) AS in_both_quarters
FROM per_case;

SELECT (SELECT count(*) FROM raw.demo) AS raw_report_rows,
       (SELECT count(*) FROM clean.cases) AS clean_cases,
       (SELECT count(*) FROM raw.demo d
         WHERE EXISTS (SELECT 1 FROM raw.deleted x WHERE x.caseid = d.caseid)) AS deleted_rows_removed;
