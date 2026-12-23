-- Every row of the last two days whose block has a RUNE price must have its USD value. A row built before
-- its block's price never gets one later. Runs with every build; usd_values_present_all_history checks
-- the rest once a day.
{{ rows_without_usd_value("(select min(block_height) from " ~ ref('core__blocks')
    ~ " where day >= (select max(day) - 1 from " ~ ref('core__blocks') ~ "))") }}
