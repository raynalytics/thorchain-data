# THORChain data

THORChain's swaps, pools, fees, rewards and other events since April 2021, as SQL tables, updated hourly.
Built with [dbt](https://www.getdbt.com/) from the database of
[Midgard](https://gitlab.com/thorchain/midgard), THORChain's indexer. A public copy runs at
**https://query.thorchain.org/**:

| What | Where |
| --- | --- |
| SQL (read-only Postgres) | `postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require` |
| Tables and columns | https://query.thorchain.org/docs/ |
| Daily Parquet files | https://query.thorchain.org/exports/ |
| MCP server | https://query.thorchain.org/mcp |

Contents: [Tables](#tables) · [Connecting with SQL](#connecting-with-sql) · [Limits](#limits) ·
[Example queries](#example-queries) · [Parquet files](#parquet-files) ·
[MCP](#mcp-for-ai-assistants) · [Knowing when data is fresh](#knowing-when-data-is-fresh) ·
[How it is built](#how-it-is-built) · [Running it yourself](#running-it-yourself) ·
[Contributing](#contributing-and-reporting-data-issues) · [License](#license)

## Tables

| Schema | Holds |
| --- | --- |
| `daily` | Daily totals for the network, each pool, affiliate, chain and swapper. Small and fast: start here. |
| `core` | Swaps, liquidity, fees, earnings, prices and nodes, combined from events. Filter on `day`, except in [`core.pool_depths`](#example-queries). |
| `events` | One view per THORChain event type, as recorded on chain. |
| `legacy` | Retired features: loans and Yggdrasil vaults. |

Which table for what:

| You want | Table |
| --- | --- |
| Network totals per day | `daily.network` |
| Swaps | `core.swaps` (one row per swap), `core.swap_legs` (one row per pool leg) |
| Pools: depth, value pooled, volume, fees | `daily.pools`, `core.pool_depths` (per block) |
| Affiliates (interfaces) | `daily.affiliates`, `core.affiliate_fees`, `core.affiliate_payouts` |
| Prices | `core.rune_price` (RUNE in USD), `core.pool_depths` (assets) |
| Earnings and rewards | `core.earnings`, `daily.network` |
| Liquidity adds and withdrawals | `core.liquidity_actions` |
| Swappers and transfers | `daily.swappers`, `daily.transfers` |
| Nodes | `core.node_status_changes`, `events.bonds`, `events.bond_yields` |
| When data was last updated | `core.dbt_runs` |

Conventions: times are UTC (`block_time`) and `day` is a UTC date. For daily figures, group by `day`, not by
the date of `block_time`: some tools convert times to your local time, which moves rows to another day. The
`events` and `legacy` views have no `day`; use `(block_time at time zone 'UTC')::date` there. Amounts are in
real units (1.5 = 1.5 RUNE); `_e8` columns hold the raw chain integer and `_usd` columns the USD value at the
block (unrounded: round it in your query). `user_volume_usd` counts each swap once; `swap_volume_usd` counts
every pool leg, as Midgard does. The [docs](https://query.thorchain.org/docs/) describe every table and column, with example queries.

## Connecting with SQL

Any Postgres client works: login `reader`, password `reader`, database `thorchain`, port 5432, TLS required.

**psql**

```sh
psql "postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require"
```

**DBeaver**: New connection → PostgreSQL, with the host, port, database, login and password above; on the SSL
tab, tick "Use SSL" with mode `require`. DBeaver opens extra connections by default, which run into the
limit of 2 per address: set **Metadata → Open separate connection for metadata read** and **SQL Editor →
Open separate connection for each editor** to *Never*.

**Python** (psycopg 3 and pandas)

```sh
pip install "psycopg[binary]" pandas
```

```python
import pandas as pd
import psycopg

URL = "postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require"

with psycopg.connect(URL) as conn:
    cur = conn.execute("""
        select day, swap_count, round(swap_volume_usd)::float8 as swap_volume_usd
        from daily.network
        where day >= %s
        order by day
    """, ["2026-01-01"])
    df = pd.DataFrame(cur.fetchall(), columns=[c.name for c in cur.description])
```

Numeric columns arrive as `Decimal`; cast them in SQL (`::float8`) for floats.

**DuckDB**: send queries with `postgres_query`, which runs them on the server and returns only the result
(reading attached tables directly copies whole tables over the network).

```sql
install postgres;
load postgres;
attach 'postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require' as thor (type postgres, read_only);

select * from postgres_query('thor', $$
    select day, swap_count, swap_volume_usd from daily.network where day >= current_date - 7
$$);
```

**Verifying the certificate**: `sslmode=require` encrypts but does not check the server. To check its Let's
Encrypt certificate, use `sslmode=verify-full&sslrootcert=system` (libpq 16 or newer), or point `sslrootcert`
at a CA bundle such as Python's `certifi.where()`.

## Limits

The service is shared:

- **5 minutes per query**; longer queries are cancelled.
- **6 queries at a time** across all users; more wait in line, in order. Cancelling or disconnecting leaves
  the line.
- **2 connections and 10 new connections per minute per address.** A third connection is refused, which
  clients report as "connection refused": close other tools or tabs and try again.
- Idle connections close after 10 minutes, and idle inside a transaction after 1 minute.
- 16 MB of working memory, 2 GB of temporary files and no parallel workers per query: aggregate in the
  `daily` tables where you can. A query that uses more than 4 GB of memory is ended.
- **4 Parquet downloads at a time per address.** A fifth is refused with error 503 (Service Unavailable): wait
  until one has finished and try again. To download fewer files at once:
  - your own Python code: at most 4 workers, for example `ThreadPoolExecutor(max_workers=4)`;
  - DuckDB: `set threads = 4`, and in DuckDB 2 also `set async_threads = 0`;
  - Polars: no setting keeps it to 4, but it tries refused files again by itself. For large tables, download
    the files first, 4 at a time.
- **50 download requests per second per address**, with bursts of up to 20,000. Beyond that the server
  answers 429: wait a little and try again. Reading a year of one table with DuckDB takes about 730 requests.
- Connections are pooled per transaction, so `SET` lasts only for the transaction: use `SET LOCAL` inside
  `begin; … commit;`.

## Example queries

Network activity, last 7 days:

```sql
select day, swap_count, unique_swappers,
       round(user_volume_usd) as volume_usd,
       round(liquidity_fee_usd) as fees_usd
from daily.network
where day >= current_date - 7
order by day;
```

Largest swaps yesterday:

```sql
select block_time, from_asset, to_asset,
       round(from_amount_usd) as amount_usd, status, tx_id
from core.swaps
where day = current_date - 1
order by from_amount_usd desc nulls last
limit 10;
```

BTC price in its pool over the last hour:

```sql
select block_time, round(asset_price_usd, 2) as btc_usd
from core.pool_depths
where pool = 'BTC.BTC'
  and block_height >= (select max(block_height) - 600 from core.blocks)
order by block_height desc;
```

Every table's page in the [docs](https://query.thorchain.org/docs/) has more, and those of the `core` tables say
which columns are indexed. On `core` tables, filter on `day`. The exception is `core.pool_depths`, by far the
largest: it has no index on `day`, so filter on `pool` and `block_height`, as above, and look up the heights in
`core.blocks`. `events` views read Midgard's tables directly, so queries on the large ones scan all history.

## Parquet files

Every table, one file per UTC day:

```
https://query.thorchain.org/exports/<schema.table>/date=YYYY-MM-DD/data_0.parquet
```

https://query.thorchain.org/exports/ lists the tables and their days, and `index.json` there gives the same list
as JSON (`{"<schema.table>": ["YYYY-MM-DD", ...]}`); days without rows have no file. HTTPS cannot be globbed,
so build the file list from `index.json`:

```python
import json
import urllib.request

BASE = "https://query.thorchain.org/exports"
index = json.load(urllib.request.urlopen(f"{BASE}/index.json"))

table = "daily.pools"
urls = [f"{BASE}/{table}/date={day}/data_0.parquet" for day in index[table] if day >= "2026-12-01"]
```

Then read those files with **DuckDB** (`pip install duckdb`), which fetches only the parts it needs:

```python
import duckdb

duckdb.sql(f"""
    select day, pool, round(total_value_pooled_usd) as tvl_usd
    from read_parquet({urls})
    where pool = 'BTC.BTC'
    order by day
""").show()
```

The files of the `daily` tables are small, so this stays within the limit of 4 downloads at a time. Larger tables,
such as `core.swaps`, need `duckdb.sql("set threads = 4")` first, and in DuckDB 2 also
`duckdb.sql("set async_threads = 0")` (see [Limits](#limits)).

With **pandas** (`pip install pandas pyarrow`; pandas needs pyarrow to read Parquet):

```python
import pandas as pd

df = pd.concat((pd.read_parquet(url) for url in urls), ignore_index=True)
btc = df[df["pool"] == "BTC.BTC"].astype({"total_value_pooled_usd": float})
print(btc[["day", "total_value_pooled_usd"]])
```

pandas downloads whole files one after another: for long periods DuckDB and Polars are much faster.

With **Polars** (`pip install polars`):

```python
import polars as pl

btc = (
    pl.scan_parquet(urls)
    .filter(pl.col("pool") == "BTC.BTC")
    .select("day", pl.col("total_value_pooled_usd").cast(pl.Float64))
    .collect()
)
print(btc)
```

Amounts are exact decimals, which is why pandas and Polars convert them to floats here.

**Recent days can still change.** A day's files appear shortly after midnight UTC and are written again on the
next two nights, because some swaps take days to finish. After that they normally stay as they are: a swap that
runs even longer keeps `status = 'in_progress'` in its file, while `core.swaps` in SQL has its final state.

## MCP for AI assistants

https://query.thorchain.org/mcp is an MCP server (streamable HTTP, no sign-in) with three tools:
`list_tables`, `describe_table` (descriptions from the docs) and `run_sql` (read-only, up to 1,000 rows per
result, 5 minutes per query).

- **Claude Code**: `claude mcp add --transport http thorchain https://query.thorchain.org/mcp`
- **Claude Desktop** and claude.ai: Settings → Connectors → Add custom connector, with the URL above.
- **Cursor**: in `~/.cursor/mcp.json`: `{"mcpServers": {"thorchain": {"url": "https://query.thorchain.org/mcp"}}}`

Other clients that support remote MCP servers over streamable HTTP take the same URL.

## Knowing when data is fresh

Each `dbt build` and `dbt run` adds a row to `core.dbt_runs` when it ends. A complete hourly build has an empty
`selector` and `failures = 0`; `last_block_height` and `last_block_time` give the newest block it includes:

```sql
select finished_at, last_block_height, last_block_time
from core.dbt_runs
where selector is null and failures = 0
order by finished_at desc
limit 1;
```

## How it is built

Midgard indexes THORChain into Postgres (its `midgard` schema). This dbt project reads those tables (see
`models/sources.yml`) and builds:

- `events`: views over Midgard's event tables, one per event type, with clear names and types.
- `core` and `daily`: incremental tables. Each hourly run adds the new blocks and updates streaming swaps still
  in progress, with the days they touch, until they finish. Midgard keeps indexing meanwhile, so `core.blocks`
  is built first and every other table stops at its newest block.
- `legacy`: views for retired features.
- `internal`: working tables the others are built from; not published.

Model SQL is in `models/`, shared logic in `macros/`, tests in `tests/` and `models/*.yml` (`dbt build` runs
them); one test checks daily swap totals against Midgard's own, another that every row whose block has a RUNE
price has its USD value. `scripts/check_incremental.sh` checks that incremental runs give exactly the tables a
full rebuild gives, also when blocks arrive in the middle of a run, on the Midgard sample in `sample_data/`: run
it after any change to a model.

## Running it yourself

You need a Midgard database (Midgard 2.34 or newer, on Postgres with TimescaleDB) and a login that can create
schemas in it. Install dbt with the Postgres adapter (`pip install dbt-postgres`) and add a profile to
`~/.dbt/profiles.yml`:

```yaml
thorchain_data:
  target: prod
  outputs:
    prod:
      type: postgres
      host: localhost
      port: 5432
      user: dbt
      password: "{{ env_var('DBT_PASSWORD') }}"
      dbname: midgard
      schema: public   # unused: every model sets its own schema
      threads: 4
```

Then:

```sh
dbt build --full-refresh   # first build: all history
dbt build                  # later runs: only new blocks
```

To build recent days again, for example after fixing a bug in a model, add
`--vars '{reprocess_from: 2026-12-15}'`: the tables replace their rows from that UTC day on, while queries keep
working. Do not let two runs overlap, and if you select models, include `core__blocks` and `core__rune_price`.

`scripts/check_incremental.sh` needs a second target pointing at a scratch database (default `midgard_sample`,
target `sample`); see the comments at the top of the script.

## Contributing and reporting data issues

If a number looks wrong or data is missing, [open an issue](../../issues/new/choose) with the table, the query,
what you expected and what you got. Questions and ideas for new tables are welcome as issues; pull requests
are welcome too (see [CONTRIBUTING.md](CONTRIBUTING.md)).

## License

Apache License 2.0; see [LICENSE](LICENSE).
