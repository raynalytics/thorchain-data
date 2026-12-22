# Contributing

Thanks for helping. Issues and pull requests are both welcome.

## Reporting a data issue

If a number looks wrong or data is missing, open an issue with the **Data issue** template: the table,
the query, the time range, what you expected (and from which source) and what you got. Check the
[table docs](https://query.thorchain.org/docs/) first: some differences come from definitions, for
example `swap_volume_usd` (every pool leg) versus `user_volume_usd` (each user swap once).

For questions or ideas for new tables, open a blank issue.

## Changing the models

1. Read the conventions in the docs overview (`models/docs.md`): units, `_e8` columns, USD pricing,
   UTC days. New columns follow them.
2. Keep model SQL in `models/<schema>/<schema>__<table>.sql` and describe every new table and column in
   the schema's `.yml` file, with tests where a column has a rule (unique, not null, not negative).
3. `core` and `daily` models are incremental. After changing one, run `scripts/check_incremental.sh`
   (see the comments at its top): incremental runs must give exactly the tables a full rebuild gives.
   Read Midgard's tables with `midgard_rows()` or up to `run_end_ns()`, so that every table of a run stops at
   the same block.
4. Run `dbt build` on a Midgard database if you have one (see "Running it yourself" in the README),
   and say in the pull request what you ran and what changed in the results.
5. Keep pull requests to one change each, with a short description of why.

By contributing you agree that your contribution is licensed under the Apache License 2.0 (see
`LICENSE`).
