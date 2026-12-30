-- One row per case: the latest version, with FDA-deleted cases removed.
{{ config(indexes=[{'columns': ['primaryid'], 'unique': True},
                   {'columns': ['caseid'], 'unique': True}]) }}

with ranked as (
    select
        d.*,
        row_number() over (
            partition by caseid
            -- cast first: as text, '9' would sort above '10'
            order by caseversion::int desc, fda_dt desc nulls last, primaryid::bigint desc
        ) as version_rank
    from {{ source('raw', 'demo') }} d
),

latest as (
    select
        primaryid::bigint as primaryid,
        caseid::bigint as caseid,
        caseversion::int as caseversion,
        source_quarter,
        case when fda_dt ~ '^\d{8}$' then to_date(fda_dt, 'YYYYMMDD') end as fda_received_date,
        -- partial dates (year or year-month only) are left null
        case when event_dt ~ '^\d{8}$' then to_date(event_dt, 'YYYYMMDD') end as event_date,
        case when age ~ '^\d+(\.\d+)?$' then
            age::numeric * case age_cod
                when 'DEC' then 10
                when 'YR' then 1
                when 'MON' then 1.0 / 12
                when 'WK' then 1.0 / 52.18
                when 'DY' then 1.0 / 365.25
                when 'HR' then 1.0 / 8766
            end
        end as age_years,
        case when sex in ('M', 'F') then sex end as sex,
        reporter_country
    from ranked
    where version_rank = 1
)

select
    primaryid, caseid, caseversion, source_quarter, fda_received_date, event_date,
    case when age_years between 0 and 120 then round(age_years, 2) end as age_years,
    sex, reporter_country
from latest l
where not exists (
    select 1 from {{ source('raw', 'deleted') }} x where x.caseid::bigint = l.caseid
)
