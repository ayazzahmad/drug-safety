-- Fails if any case on the FDA deletion list survived cleaning.
select c.caseid
from {{ ref('cases') }} c
join {{ source('raw', 'deleted') }} x on x.caseid::bigint = c.caseid
