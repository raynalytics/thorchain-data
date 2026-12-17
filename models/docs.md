{% docs __overview__ %}
# THORChain data models

Clean tables built from Midgard's index of THORChain.

| Schema | Holds |
| --- | --- |
| `events` | One table per THORChain event type, renamed and typed, otherwise as recorded on chain. |
| `core` | Main tables that combine events: swaps, liquidity, fees, earnings, prices, nodes. |
| `daily` | Daily summaries for the network, each pool and each affiliate. |
| `legacy` | Retired features: loans and Yggdrasil vaults. |

Conventions used in every table:

- `block_time` is a UTC timestamp and `day` a UTC date.
- Amounts appear twice: `<name>` in real units (1.5 = 1.5 RUNE or 1.5 of the asset) and `<name>_e8` as the raw chain integer (150000000).
- `<name>_usd` values are priced at the block the event happened in: RUNE from Midgard's per-block RUNE price, other assets from their pool's depths at that block times the RUNE price.
- Swap volume comes in two measures: `swap_volume_usd` counts every pool leg (a swap routed through RUNE counts twice), including legs that convert affiliate fees and internal swaps made by the protocol; `user_volume_usd` counts each user swap once at the full value the user sent, before any affiliate fee.
- Swap legs are of three types (`core.swap_legs.leg_type`): `user` legs make up the user's swap; `affiliate_fee` legs swap an affiliate fee to RUNE inside the user's transaction; `internal` legs are swaps the protocol makes on its own account.
- `core` and `daily` tables update incrementally: each refresh adds the new blocks, and a streaming swap still in progress (`core.swaps.status`) is updated, with the days it touches, until it finishes.
- `<name>_usd` columns are unrounded numerics: round them in your query (`round(swap_volume_usd, 2)`).
- `pool_rewards` can be negative, for a pool, a block or a whole day. Under THORChain's incentive pendulum, when the liquidity providers' share of the system income is smaller than the liquidity fees the pools earned, THORChain takes the difference out of the pools and pays it to bonded nodes; Midgard records it as negative pool amounts in the `rewards` events. This happened on some days in most years and on nearly every day since February 2025. `block_rewards` (`pool_rewards` + `bond_rewards`) is the net of those events. Since March 2025 it is close to zero, and from June 2025 slightly negative on some days, when the pools gave up a little more than the same events paid to bonded nodes and to the non-pool entries (see `daily__pools`).

## Which table for what

| Question | Tables |
| --- | --- |
| Swaps and volume | `core.swaps` (one row per user swap), `core.swap_legs` (one row per pool leg), `daily.network` |
| Fees and earnings | `core.swap_legs` (liquidity fee per leg), `core.earnings` (per block), `daily.pools`, `daily.network` |
| Affiliates | `core.affiliate_fees` (fees credited), `core.affiliate_payouts` (payments), `daily.affiliates` |
| Pools, depths and TVL | `daily.pools`, `core.pool_depths` (per block), `daily.network` (network totals) |
| Prices | `core.rune_price` (RUNE in USD per block), `core.pool_depths` (asset prices per block), `daily.pools` (end of day) |
| Swappers and wallets | `daily.swappers`, `daily.transfers` |
| Liquidity adds and withdrawals | `core.liquidity_actions` |
| Nodes | `core.node_status_changes`, `events.bonds` |
| Anything else on chain | the `events` schema, one table per event type |
| Freshness | `core.dbt_runs` (one row per run; see its description) |

The daily tables are small and fast; prefer them over summing `core` tables. When you query a `core` table, filter on an indexed column: `day` or `block_height` in most tables, `pool` and `block_height` in `core.pool_depths`, `tx_id` in `core.swaps` and `core.swap_legs`.
{% enddocs %}

{% docs event_id %}
Midgard's identifier for the event: block height × 10¹⁰ plus the event's position in the block. Orders events within the chain. It is not always unique to a row: the messages of a transaction with several messages share the transaction's id, the events Midgard adds itself to correct old THORNode bugs share one id at the end of their block, a transfer of several coins has one row per coin under one id, and the transfers of a scheduled contract execution at the end of a block share the execution's id.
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
Hash of the transaction, as recorded on its chain (the inbound chain for user transactions).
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
Price of 1 RUNE in USD at the block (end of day in daily tables): Midgard's median over the pools THORChain uses as USD price anchors. Blocks where no anchor pool was usable take the last recorded price.
{% enddocs %}

{% docs asset_price %}
Price of 1 unit of the pool's asset in RUNE: RUNE depth ÷ asset depth.
{% enddocs %}

{% docs asset_price_usd %}
Price of 1 unit of the pool's asset in USD: `asset_price` × RUNE price.
{% enddocs %}

{% docs swap_volume %}
Swap volume in RUNE, every pool leg counted, affiliate fee and internal legs included: the RUNE side of each leg (for legs paying out RUNE, the RUNE paid out plus the liquidity fee). Same measure as Midgard's swap volume.
{% enddocs %}

{% docs swap_volume_usd %}
`swap_volume` in USD at each leg's block. Default volume measure.
{% enddocs %}

{% docs user_volume_usd %}
Full value of the swap's input in USD, before any affiliate fee, at the block of each input leg; each user swap counted once. Before affiliate fee events exist, the fee was skimmed from the input first: swapped to RUNE in its own leg, whose input is included, or for RUNE and synths deposited on THORChain paid by transfer, whose amount is added (estimated where no payment was found). Trade-asset inputs had no fee taken. Equals `core.swaps.from_amount_usd`. Matches the input Midgard reports for a swap, except for those RUNE and synth deposits, where Midgard leaves the fee out.
{% enddocs %}

{% docs liquidity_fee %}
Liquidity fee charged by the pools on swaps, in RUNE (the total for the row: one leg, one swap, one block or one day).
{% enddocs %}

{% docs pool_rewards %}
Block rewards paid to liquidity pools, in RUNE. Can be negative for a pool when rewards are redistributed away from it.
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
Value held in pools, in RUNE: twice the RUNE depth, since each pool holds equal value of RUNE and asset. Includes THORChain's own pools (`THOR.TCY`, `THOR.RUJI`, and `THOR.NAMI` while it held liquidity in September 2025) and the five non-pool entries in Midgard's pool depths (see `daily__pools`), as Midgard's `totalPooledRune` does. Dune's `thorchain.defi_daily_tvl` leaves these three pools out: it drops every pool whose name starts with `thor.`, a filter meant for the derived pools (`THOR.BTC` and the like, which are not in this table), so our pooled value is higher by twice their RUNE depth (about 1% since May 2025).
{% enddocs %}

{% docs non_pool_entries %}
Midgard's pool depths and rewards also carry five entries that are not liquidity pools: `tcy_stake_reward`, `pol_reserve_reward`, `dev_fund_reward`, `income_burn` and `marketing_fund_reward`. Their RUNE depth is the running total of the block rewards sent to them, and their rewards are those block rewards. They are kept as Midgard has them: they have rows in `daily__pools`, count towards `total_value_pooled`, and their rewards count as pool rewards and liquidity earnings, as in Midgard's earnings history. They have no asset depth, price, units or swaps.
{% enddocs %}

{% docs total_value_bonded %}
RUNE bonded by nodes: the running total of bond changes (bonds paid and rewards added, bonds returned and costs subtracted). On 2024-11-01 a THORNode store migration re-emitted every existing bond as a bond payment (110.9M RUNE at block 18,393,714); the total is reset to those restated bonds there instead of adding them. Before that day it is short by the bonds in the chain's genesis state (block 1, 2021-04-10), which have no events (27.4M RUNE at the reset).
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
