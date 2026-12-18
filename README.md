# THORChain data

Open data models and documentation for THORChain: every swap, liquidity action, fee, reward, price and
pool depth since April 2021, as clean SQL tables.

The tables are built with [dbt](https://www.getdbt.com/) from the Postgres database of
[Midgard](https://gitlab.com/thorchain/midgard), THORChain's indexer, and refreshed every hour. A free
public copy is served at **https://query.thorchain.org/**:

| What | Where |
| --- | --- |
| SQL (read-only Postgres) | `postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require` |
| Table and column docs | https://query.thorchain.org/docs/ |
| Daily Parquet files | https://query.thorchain.org/exports/ |
| MCP server for AI assistants | https://query.thorchain.org/mcp |

Contents: [Tables](#tables) · [Connecting with SQL](#connecting-with-sql) · [Limits](#limits) · [Usage and privacy](#usage-and-privacy) ·
[Example queries](#example-queries) · [Parquet files](#parquet-files) · [MCP](#mcp-for-ai-assistants) ·
[Knowing when data is fresh](#knowing-when-data-is-fresh) · [How it is built](#how-it-is-built) ·
[Running it yourself](#running-it-yourself) · [Contributing](#contributing-and-reporting-data-issues) ·
[License](#license)

## Tables

Four schemas:

| Schema | Holds |
| --- | --- |
| `core` | Main tables that combine events: swaps, liquidity, fees, earnings, prices, nodes. |
| `daily` | Daily summaries for the network, each pool, affiliate, chain and swapper. |
| `events` | One table per THORChain event type, renamed and typed, otherwise as recorded on chain. |
| `legacy` | Retired features: loans and Yggdrasil vaults. |

Which table to use for what:

| Question | Tables |
| --- | --- |
| Swaps and volume | `core.swaps` (one row per user swap), `core.swap_legs` (one row per pool leg), `daily.network` |
| Fees and earnings | `core.swap_legs` (liquidity fee per leg), `core.earnings` (per block), `daily.pools` |
| Affiliates | `core.affiliate_fees` (fees credited), `core.affiliate_payouts` (payments: asset, amount, address), `daily.affiliates` |
| Pools, depths and TVL | `daily.pools`, `core.pool_depths` (per block) |
| Prices | `core.rune_price` (RUNE in USD per block), `core.pool_depths` (asset prices per block) |
| Swappers and wallets | `daily.swappers` |
| Freshness | `core.dbt_runs` |

Conventions: timestamps are UTC (`block_time`) and `day` is a UTC date. Amounts come in real units
(`amount`, 1.5 = 1.5 RUNE) and as raw chain integers (`amount_e8`). `_usd` columns are priced at the
block of the event and are unrounded numerics, so round them in your query. Swap volume comes in two
measures: `swap_volume_usd` counts every pool leg (a swap through RUNE counts twice, as Midgard does),
`user_volume_usd` counts each user swap once. The [docs](https://query.thorchain.org/docs/) describe
every table and column.

## Connecting with SQL

Any Postgres client works. Login `reader`, password `reader`, database `thorchain`, port 5432, TLS
required.

**psql**

```sh
psql "postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require"
```

**DBeaver**: New connection → PostgreSQL. Host `query.thorchain.org`, port `5432`, database
`thorchain`, username `reader`, password `reader`; on the SSL tab, tick "Use SSL" and set the SSL mode
to `require`. DBeaver normally opens extra connections, which run into the limit of 2 connections per
address (see [Limits](#limits)). In the connection's settings, set **Metadata → Open separate
connection for metadata read** and **SQL Editor → Open separate connection for each editor** to
*Never* (both can also be set for all connections under Preferences → Connections).

**Python** (psycopg 3 and pandas)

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

Numeric columns arrive in Python as `Decimal`; cast them in SQL (`::float8`) if you want floats.

**DuckDB**: attach the database and send queries to it with `postgres_query`, which runs the query on
the server and returns only its result. Querying the attached tables directly (`select … from
thor.daily.network`) also works but copies whole tables over the network, which is slow for the large
ones.

```sql
install postgres;
load postgres;
attach 'postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require' as thor (type postgres, read_only);

select * from postgres_query('thor', $$
    select day, swap_count, swap_volume_usd from daily.network where day >= current_date - 7
$$);
```

**Checking the certificate**: `sslmode=require` encrypts the connection but does not check who you are
talking to. The server has a Let's Encrypt certificate, so you can verify it with
`sslmode=verify-full` and a set of trusted root certificates: `sslrootcert=system` uses your operating
system's (libpq 16 or newer, such as recent psql), or point `sslrootcert` at a CA bundle, such as the one
from Python's `certifi` package. Some builds of libpq, such as the one inside the `psycopg[binary]`
wheels, cannot find the system certificates, so use a bundle there:

```sh
psql "postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=verify-full&sslrootcert=system"
```

```python
import certifi, psycopg
conn = psycopg.connect(
    "postgresql://reader:reader@query.thorchain.org:5432/thorchain"
    f"?sslmode=verify-full&sslrootcert={certifi.where()}"
)
```

## Limits

The service is shared, so each query and each address gets a fair share:

- **5 minutes per query.** Longer queries are cancelled.
- **6 queries run at a time** across all users. Further queries wait in line and start in order as
  others finish. Waiting has no time limit; cancelling a query or disconnecting takes it out of the
  line.
- **2 connections per address**, and **10 new connections per minute per address**. A third connection
  is refused before it reaches Postgres, so clients report **"connection refused"**, which looks as if
  the server were down. If you see it, close other connections (other tools, notebooks, editor tabs)
  and try again.
- Idle connections are closed after 10 minutes, and connections idle inside an open transaction after
  1 minute.
- Each query gets 16 MB of working memory, at most 2 GB of temporary files, and no parallel workers.
  Queries that sort or group very large row sets may be slow or fail; aggregate in the daily tables
  where you can.
- Connections are pooled per transaction, so session settings (`SET`) do not last beyond the current
  transaction. Use `SET LOCAL` inside a transaction:

  ```sql
  begin;
  set local statement_timeout = '30s';
  select ...;
  commit;
  ```

## Usage and privacy

The public service keeps only daily counts: queries, distinct users, Parquet downloads and MCP calls. No
addresses or query text are stored for them. Failed logins are logged with their address, for security, and
removed as the logs rotate. Everyone shares the `reader` login, so a running query can be seen by other users
in `pg_stat_activity`: never put secrets in a query.

## Example queries

Daily network activity for the last week:

```sql
select day, swap_count, unique_swappers,
       round(user_volume_usd) as user_volume_usd,
       round(swap_volume_usd) as swap_volume_usd,
       round(liquidity_fee_usd) as liquidity_fee_usd
from daily.network
where day >= current_date - 7
order by day;
```

Top affiliates by fees over the last 30 days:

```sql
select affiliate, sum(swap_count) as swaps,
       round(sum(user_volume_usd)) as volume_usd,
       round(sum(affiliate_fee_usd)) as fees_usd
from daily.affiliates
where day >= current_date - 30
group by affiliate
order by fees_usd desc nulls last
limit 10;
```

Largest pools by value pooled yesterday:

```sql
select pool, round(total_value_pooled_usd) as tvl_usd,
       round(swap_volume_usd) as volume_usd, liquidity_providers
from daily.pools
where day = current_date - 1 and asset_depth > 0  -- asset_depth > 0 leaves out the non-pool entries
order by total_value_pooled_usd desc
limit 10;
```

Largest swaps yesterday:

```sql
select block_time, tx_id, from_asset, to_asset, round(from_amount_usd) as from_amount_usd, status
from core.swaps
where day = current_date - 1
order by from_amount_usd desc nulls last
limit 10;
```

On the big `core` tables, filter on an indexed column, usually `day` (or `block_height`, or `tx_id`);
avoid scanning them whole, for example with `max(block_time)` on `core.swap_legs`. For the newest block,
use `core.dbt_runs` (below) or `core.blocks`.

## Parquet files

The tables are also published as Parquet files, one file per table and UTC day:

```
https://query.thorchain.org/exports/<schema.table>/date=YYYY-MM-DD/data_0.parquet
```

https://query.thorchain.org/exports/ lists the tables and their days, and
https://query.thorchain.org/exports/index.json gives the same list as JSON (`{"<schema.table>":
["YYYY-MM-DD", ...]}`); days without rows have no file. HTTPS cannot be globbed, so build the list of
files from `index.json`. With DuckDB in Python:

```python
import json
import urllib.request
import duckdb

BASE = "https://query.thorchain.org/exports"
index = json.load(urllib.request.urlopen(f"{BASE}/index.json"))

table = "daily.pools"
urls = [f"{BASE}/{table}/date={day}/data_0.parquet" for day in index[table] if day >= "2026-12-01"]

duckdb.sql(f"""
    select day, pool, round(total_value_pooled_usd) as tvl_usd
    from read_parquet({urls})
    where pool = 'BTC.BTC'
    order by day
""").show()
```

## MCP for AI assistants

https://query.thorchain.org/mcp is an MCP server (streamable HTTP, no sign-in) with three tools:
`list_tables`, `describe_table` (descriptions from the docs) and `run_sql` (read-only SQL, up to 1,000
rows per result, 5 minutes per query).

**Claude Code**

```sh
claude mcp add --transport http thorchain https://query.thorchain.org/mcp
```

**Claude Desktop** (and claude.ai): Settings → Connectors → Add custom connector, then enter
`https://query.thorchain.org/mcp`.

**Cursor**: add to `~/.cursor/mcp.json` (or `.cursor/mcp.json` in a project):

```json
{
  "mcpServers": {
    "thorchain": {
      "url": "https://query.thorchain.org/mcp"
    }
  }
}
```

Other clients that support remote MCP servers over streamable HTTP take the same URL.

## Knowing when data is fresh

Every `dbt build` and `dbt run` adds a row to `core.dbt_runs` when it ends: `started_at`, `finished_at`,
`command`, `selector` (empty for a run of the whole project, such as the hourly run), `models`, `failures`
(models and tests that ended in an error or failure) and the newest block once the run ended
(`last_block_height`, `last_block_time`). To refresh something after each complete hourly build, watch for
a new row with an empty `selector` and `failures = 0`:

```sql
select finished_at, last_block_height, last_block_time
from core.dbt_runs
where selector is null and failures = 0
order by finished_at desc
limit 1;
```

## How it is built

Midgard indexes THORChain into Postgres (its `midgard` schema). This dbt project reads those tables
(see `models/sources.yml`) and builds:

- `events`: views over Midgard's event tables, one per event type, with clear names and types.
- `core` and `daily`: tables that combine events into swaps, fees, earnings, prices and daily
  summaries. They are incremental: each hourly run adds the new blocks, and updates streaming swaps
  still in progress, with the days they touch, until they finish.
- `legacy`: views for retired features.

Model SQL is in `models/`, shared logic in `macros/`, and tests in `tests/` and the `models/*.yml`
files (`dbt build` runs them); one test checks daily swap totals against Midgard's own aggregates.

`scripts/check_incremental.sh` checks that incremental runs give exactly the same tables as a full
rebuild: it loads the small Midgard sample in `sample_data/` in two stages into a scratch database,
builds after each, then rebuilds from scratch and compares every `core` and `daily` table row for row.
Run it after any change to a model.

## Running it yourself

You need a Midgard database (Midgard 2.34 or newer, on Postgres with TimescaleDB, as Midgard sets it
up) and a login that can create schemas in it; the models are built into the `events`, `core`, `daily`
and `legacy` schemas of the same database. Install dbt with the Postgres adapter (`pip install
dbt-postgres`) and add a profile to `~/.dbt/profiles.yml`:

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

`scripts/check_incremental.sh` needs a second target pointing at a scratch database (default name
`midgard_sample`, target `sample`) and an empty Midgard database to copy; see the comments at the top of
the script for its settings.

## Contributing and reporting data issues

If a number looks wrong or data is missing, [open an issue](../../issues/new/choose) with the table, the
query, what you expected and what you got. Questions and suggestions for new tables are welcome as
issues too. Pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Apache License 2.0; see [LICENSE](LICENSE).
