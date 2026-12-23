{% docs __overview__ %}
# THORChain data

THORChain's swaps, pools, fees and other events since 2021, as Postgres tables, updated hourly.

**Connect:** `postgresql://reader:reader@query.thorchain.org:5432/thorchain?sslmode=require` ([setup and limits](https://query.thorchain.org/))

- Amounts are in real units; `_e8` columns hold the raw integer and `_usd` columns the USD value at the block.
- `block_time` is UTC; `day` is the UTC date. Group by `day`, not by the date of `block_time`: some tools convert times to your local time.
- Start with the `daily` tables: they are small and fast. Filter `core` tables on `day`, but `core.pool_depths` on `pool` and `block_height`: it has no index on `day`.

## Which table for what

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
| Chains | `daily.chains` |
| Nodes | `core.node_status_changes`, `events.bonds` |
| Any other chain event | `events`: one view per event type |
| When data was last updated | `core.dbt_runs` |
{% enddocs %}

{% docs event_id %}
Midgard's event id: block height × 10¹⁰ plus the event's position in the block. Not always unique to a row.
{% enddocs %}

{% docs block_height %}
THORChain block height.
{% enddocs %}

{% docs block_time %}
Time of the block, UTC.
{% enddocs %}

{% docs day %}
UTC date.
{% enddocs %}

{% docs tx_id %}
Hash of the transaction on its chain (the inbound chain for user transactions).
{% enddocs %}

{% docs chain %}
Chain the transaction came in on, e.g. `BTC`, `ETH`, `THOR`.
{% enddocs %}

{% docs from_address %}
Address that sent the transaction.
{% enddocs %}

{% docs to_address %}
Address the transaction was sent to.
{% enddocs %}

{% docs pool %}
Pool, named by its asset, e.g. `BTC.BTC`.
{% enddocs %}

{% docs asset %}
Asset in THORChain notation (`CHAIN.SYMBOL`, `CHAIN/SYMBOL` for synths, `CHAIN~SYMBOL` for trade assets, `CHAIN-SYMBOL` for secured assets).
{% enddocs %}

{% docs amount %}
Amount of `asset`, in real units.
{% enddocs %}

{% docs amount_e8 %}
Amount of `asset`, raw chain integer (1e-8 units).
{% enddocs %}

{% docs memo %}
Transaction memo.
{% enddocs %}

{% docs tx_type %}
Transaction type Midgard reads from the memo, e.g. `swap`, `add`, `withdraw`, `bond`, `unknown`.
{% enddocs %}

{% docs rune_address %}
THORChain (`thor1…`) address.
{% enddocs %}

{% docs asset_address %}
Address on the asset's own chain.
{% enddocs %}

{% docs node_address %}
Node operator's THORChain address.
{% enddocs %}

{% docs affiliate %}
Affiliate: its THORName where it has one, otherwise its THORChain address.
{% enddocs %}

{% docs rune_price_usd %}
Price of 1 RUNE in USD at the block (at the end of the day in daily tables).
{% enddocs %}

{% docs asset_price %}
Price of the pool's asset in RUNE: RUNE depth ÷ asset depth.
{% enddocs %}

{% docs asset_price_usd %}
Price of the pool's asset in USD.
{% enddocs %}

{% docs swap_volume %}
Swap volume in RUNE, every pool leg counted, as Midgard counts it.
{% enddocs %}

{% docs swap_volume_usd %}
`swap_volume` in USD at each leg's block: the usual volume measure.
{% enddocs %}

{% docs user_volume_usd %}
Value of the swap's input in USD, before any affiliate fee; each user swap counted once.
{% enddocs %}

{% docs liquidity_fee %}
Liquidity fee charged by the pools, in RUNE.
{% enddocs %}

{% docs pool_rewards %}
Block rewards paid to pools, in RUNE. Can be negative.
{% enddocs %}

{% docs bond_rewards %}
Block rewards paid to bonded nodes, in RUNE.
{% enddocs %}

{% docs block_rewards %}
Block rewards paid out, in RUNE: `pool_rewards` + `bond_rewards`.
{% enddocs %}

{% docs liquidity_earnings %}
Earnings of liquidity providers, in RUNE: `liquidity_fee` + `pool_rewards`.
{% enddocs %}

{% docs earnings %}
Total protocol earnings, in RUNE: `liquidity_fee` + `block_rewards`.
{% enddocs %}

{% docs total_value_pooled %}
Value held in pools, in RUNE: twice the RUNE depth.
{% enddocs %}

{% docs non_pool_entries %}
Five protocol funds that Midgard records as pools (`tcy_stake_reward`, `pol_reserve_reward`, `dev_fund_reward`, `income_burn`, `marketing_fund_reward`). They have a RUNE depth but no asset depth.
{% enddocs %}

{% docs total_value_bonded %}
RUNE bonded by nodes: the running total of bond changes.
{% enddocs %}

{% docs total_value_locked %}
`total_value_pooled` + `total_value_bonded`, in RUNE.
{% enddocs %}

{% docs liquidity_units %}
Liquidity provider units of the pool.
{% enddocs %}

{% docs vault_pubkey %}
Public key of the THORChain vault.
{% enddocs %}
