-- Distinct reaction terms on the retained version of each case.
{{ config(indexes=[{'columns': ['primaryid']}, {'columns': ['reaction']}]) }}

select distinct
    c.primaryid,
    upper(btrim(r.pt)) as reaction
from {{ source('raw', 'reac') }} r
join {{ ref('cases') }} c on c.primaryid = r.primaryid::bigint
where nullif(btrim(r.pt), '') is not null
