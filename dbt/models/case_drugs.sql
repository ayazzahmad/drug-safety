-- Drugs on the retained version of each case, grouped by active ingredient.
{{ config(indexes=[{'columns': ['ingredient', 'primaryid']},
                   {'columns': ['primaryid']}]) }}

with drugs as (
    select
        c.primaryid,
        d.drug_seq::int as drug_seq,
        d.role_cod,
        nullif(nullif(upper(btrim(d.prod_ai)), ''), 'UNSPECIFIED INGREDIENT') as active_ingredient,
        -- fallback name; a trailing full stop is a common typing variant
        nullif(rtrim(upper(btrim(d.drugname)), ' .'), '') as typed_name
    from {{ source('raw', 'drug') }} d
    join {{ ref('cases') }} c on c.primaryid = d.primaryid::bigint
),

named as (
    select
        primaryid, drug_seq, role_cod,
        coalesce(active_ingredient, typed_name) as name,
        case when active_ingredient is not null then 'fda' else 'typed' end as ingredient_source
    from drugs
    where coalesce(active_ingredient, typed_name) is not null
),

known_names as (
    select distinct name from named
),

-- Merge a salt form into its base drug, but only when the base name also occurs
-- on its own. Combinations and mineral bases (e.g. MAGNESIUM SULFATE) are left alone.
salt_map as (
    select k.name as salt_name, b.name as base_name
    from known_names k
    join known_names b
      on b.name = regexp_replace(k.name,
         ' (DIHYDROCHLORIDE|HYDROCHLORIDE|HYDROBROMIDE|SODIUM|CALCIUM|POTASSIUM|SULFATE|MESYLATE|MALEATE|TARTRATE|FUMARATE|SUCCINATE|BESYLATE)$', '')
     and b.name <> k.name
    where position(chr(92) in k.name) = 0
      and b.name not in ('SODIUM', 'CALCIUM', 'POTASSIUM', 'MAGNESIUM', 'ZINC', 'IRON', 'FERROUS')
)

-- the FDA file can repeat a drug entry (e.g. once per dosing record)
select distinct
    n.primaryid,
    n.drug_seq,
    n.role_cod,
    coalesce(m.base_name, n.name) as ingredient,
    n.ingredient_source
from named n
left join salt_map m on m.salt_name = n.name
