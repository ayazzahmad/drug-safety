-- Suspect drugs per case, without oversized cases. Shared by signals and evaluation.
{{ config(indexes=[{'columns': ['primaryid']}, {'columns': ['ingredient']}]) }}

with all_suspect as (
    select distinct primaryid, ingredient
    from {{ ref('case_drugs') }}
    where role_cod in ('PS', 'SS')  -- primary and secondary suspect
),

-- A few cases list so many drugs and reactions that everything looks linked.
-- Leave them out; the cut-off is a setting so its effect can be tested.
oversized as (
    select d.primaryid
    from (select primaryid, count(*) as n_drugs from all_suspect group by primaryid) d
    join (select primaryid, count(*) as n_reactions
          from {{ ref('case_reactions') }} group by primaryid) r using (primaryid)
    where d.n_drugs * r.n_reactions > {{ var('max_pairs_per_case', 100) }}
),

kept as (
    select s.*
    from all_suspect s
    where not exists (select 1 from oversized o where o.primaryid = s.primaryid)
)

select * from kept
