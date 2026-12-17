Open data models and documentation for THORChain.

## Knowing when data is fresh

Every `dbt build` and `dbt run` adds a row to `core.dbt_runs` when it ends: `started_at`, `finished_at`,
`command`, `selector` (empty for a run of the whole project, such as the hourly run), `models`, `failures`
(models and tests that ended in an error or failure) and the newest block once the run ended
(`last_block_height`, `last_block_time`). To refresh something after each complete hourly build, watch for
a new row with an empty `selector` and `failures = 0`.
