-- Every row of the last two days whose block has a RUNE price must have its USD value. A row built before
-- its block's price never gets one later. On the public server it runs every hour, right after the tables are
-- updated; usd_values_present_all_history checks the rest once a day.
{{ rows_without_usd_value("(select min(block_height) from " ~ ref('core__blocks')
    ~ " where day >= (select max(day) - 1 from " ~ ref('core__blocks') ~ "))") }}
