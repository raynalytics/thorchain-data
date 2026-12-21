{% docs daily__pools %}
One row per pool per day: depths, value pooled and prices at the end of the day, with the day's swaps, fees, rewards and liquidity flows.

- Flows are totals for the day; depths and prices are as of the end of the day.
- Five rows per day are protocol funds, not pools: `asset_depth > 0` leaves them out.

**Note:** `pool_rewards` can be negative, when the incentive pendulum moves rewards from the pools to the nodes.
{% enddocs %}

{% docs daily__affiliates %}
One row per affiliate per day with swaps or fee payments.

- Built from `core.swaps` and `core.affiliate_fees`; a swap with several affiliates counts towards each.
- `user_volume_usd` counts each swap once; `affiliate_fee_usd` is what the affiliate earned.
- Filter on `day`, then group by `affiliate` for any period.

**Note:** some older fees are estimated from swap memos; `is_affiliate_fee_estimated` flags those days.
{% enddocs %}

{% docs daily__network %}
One row per day for the whole network: the day's swaps, fees and rewards, with value pooled and bonded at the end of the day.

- Every day, no gaps. Flows are totals for the day; balances, prices and `active_nodes` are as of its end.
- Per pool, use `daily.pools`; per chain, `daily.chains`.

**Note:** `total_value_bonded` is reset on 2024-11-01, when a THORNode migration restated every bond; before that day it misses the genesis bonds (about 27.4M RUNE).
{% enddocs %}

{% docs daily__swappers %}
One row per address per day with at least one swap leg sent from it.

- Built from the sending addresses of `core.swap_legs`; legs without one are under an empty `address`.
- Count distinct `address` over any period for unique swappers, or take `min(day)` for an address's first swap.
- Filter on `day` or `address`: both are indexed.
{% enddocs %}

{% docs daily__chains %}
One row per chain per day with swaps.

- The chain is the prefix of each leg's pool: `BTC` for `BTC.BTC`, `THOR` for `THOR.TCY`.
- A swap through pools on two chains counts once on each, so `swaps` does not add up across chains.
- Built from `core.swap_legs`; for network totals, use `daily.network`.
{% enddocs %}

{% docs daily__transfers %}
One row per day, sender, recipient and asset: that day's transfers summed.

- The same transfers as `events.transfers`, small enough to read the flows of known addresses over any period quickly.
- Filter on `from_address` or `to_address`, with a `day` range: both are indexed.
- Transfers of exactly 0.02 RUNE, the native transaction fee, are in rows of their own (`is_native_fee_amount`).
{% enddocs %}
