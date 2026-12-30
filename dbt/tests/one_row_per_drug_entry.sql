-- Fails if a drug entry appears more than once in the cleaned table.
select primaryid, drug_seq
from {{ ref('case_drugs') }}
group by primaryid, drug_seq
having count(*) > 1
