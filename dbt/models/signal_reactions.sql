-- Side-effect terms for the same cases, so every margin uses one population.
{{ config(indexes=[{'columns': ['primaryid']}, {'columns': ['reaction']}]) }}

select r.primaryid, r.reaction
from {{ ref('case_reactions') }} r
where exists (select 1 from {{ ref('signal_suspects') }} s where s.primaryid = r.primaryid)
  and r.reaction not in (select reaction from {{ ref('non_reaction_terms') }})
