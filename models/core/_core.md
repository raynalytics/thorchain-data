{% docs core__swaps %}
One row per user swap: everything one inbound transaction swapped, across all its pool legs and streaming sub-swaps.

- `user_volume_usd` counts each swap once, at its input value; `swap_volume_usd` counts every pool leg.
- `status` shows whether a streaming swap is still running, completed or partly refunded.
- Filter on `day` or `tx_id`: both are indexed.

**Note:** a streaming swap still in progress is updated every hour until it finishes.
{% enddocs %}

{% docs core__affiliate_fees %}
One row per affiliate fee on a swap: who earned it, at what rate, and the fee in the swapped asset, RUNE and USD.

- A swap with several affiliates has one row each; `tx_id` links them to `core.swaps`.
- For daily totals per affiliate, use `daily.affiliates`; for the payments made, `core.affiliate_payouts`.
- Filter on `day`, `tx_id` or `block_height`: all are indexed.

**Note:** for some older swaps the fee is estimated from the memo (`is_estimated`).
{% enddocs %}

{% docs core__affiliate_payouts %}
One row per payment of affiliate fees: what each affiliate was paid, in which asset, to which address.

- `direct`: paid in RUNE with the swap that charged the fee. `preferred_asset`: fees collected, then swapped to the THORName's preferred asset.
- For the fee each swap charged, use `core.affiliate_fees`.
- Filter on `day`, `affiliate` or `tx_id`: all are indexed.

**Note:** `preferred_asset` payouts come after the fees they pay and can include revenue share.
{% enddocs %}

{% docs core__blocks %}
One row per THORChain block, with its time and hash.

- Use it to turn a day or time into block heights, which most `core` tables are indexed on.
- Filter on `block_height` or `day`: both are indexed.
{% enddocs %}

{% docs core__earnings %}
One row per block: liquidity fees, block rewards and earnings, in RUNE and USD, as Midgard's earnings history defines them.

- `earnings` = `liquidity_fee` + `block_rewards`; `block_rewards` = `pool_rewards` + `bond_rewards`.
- For daily totals, `daily.network` is smaller and faster.
- Filter on `day` or `block_height`: both are indexed.
{% enddocs %}

{% docs core__liquidity_actions %}
One row per liquidity add or withdrawal in a pool, with the RUNE and asset amounts and their USD value.

- `action` is `add` or `withdraw`; `liquidity_units_change` is positive for adds, negative for withdrawals.
- The provider is `rune_address`, `asset_address` or both.
- Filter on `day`, `block_height` or `event_id`: all are indexed.
{% enddocs %}

{% docs core__node_status_changes %}
One row per change in a node's status, e.g. from `Standby` to `Active` at a churn.

- `active_node_change` is +1 when a node becomes `Active` and -1 when it stops: sum it per block to see each churn.
- The table is small; `event_id` and `block_height` are indexed.
{% enddocs %}

{% docs core__pool_depths %}
One row per pool per block in which the pool's depths changed: asset, RUNE and synth depths and the asset's price at the end of that block.

- A pool's depth at any block is its latest row at or before that block.
- Filter on `pool` and `block_height` (indexed together); `day` is not indexed, so take block heights from `core.blocks`.
- For end-of-day depths, `daily.pools` is smaller and faster.

**Note:** derived pools (`THOR.BTC` and the like) are left out.
{% enddocs %}

{% docs core__rune_price %}
One row per block: the price of RUNE in USD, the median of Midgard's anchor USD pools.

- Join on `block_height` to price any RUNE amount at its block.
- Filter on `block_height` or `day`: both are indexed.

**Note:** where a halted pool froze Midgard's price (mostly July to October 2021), the price comes from the anchor pools still trading (`is_price_corrected`).
{% enddocs %}

{% docs core__swap_legs %}
One row per pool leg of a swap (one `swap` event), with volume, liquidity fee and USD values.

- A swap through RUNE has two legs, and a streaming swap has legs for each sub-swap; `tx_id` links them to `core.swaps`.
- `leg_type` tells user legs from affiliate fee and internal (protocol) swaps.
- Filter on `day`, `tx_id` or `block_height`: all are indexed.
{% enddocs %}

{% docs core__dbt_runs %}
One row per dbt run, added when the run ends: use it to see how fresh the data is.

- The hourly run builds every table and has an empty `selector`.
- After a new row with an empty `selector` and `failures = 0`, the tables hold data up to `last_block_time`.
{% enddocs %}
