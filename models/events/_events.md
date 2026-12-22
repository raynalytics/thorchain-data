{% docs events__swaps %}
One row per `swap` event: one pool leg of a swap, as Midgard records it.

- A swap through RUNE has two legs, and a streaming swap has legs for each sub-swap; `tx_id` links them.
- For whole swaps, use `core.swaps`; for the type of each leg (user, affiliate fee or internal), `core.swap_legs`.

**Note:** this view reads Midgard's table directly: every query scans all history and takes about a minute. For recent legs, `core.swap_legs` filtered on `day` takes a second.
{% enddocs %}

{% docs events__bond_yields %}
One row per `bond_yield` event: a bond provider's share of a node's rewards when it is paid out, at a churn.

- `rewards` = `payout_amount` (sent to the provider) + `rebonded_amount` (added to their bond), after the node operator's fee.
- Only providers who chose a payout have rows; rewards that stay bonded in full are not here.
- Payouts are also in `events.bonds`, as `bond_returned`.

**Note:** starts in November 2026, when THORChain began paying rewards out to providers. This view reads Midgard's table directly; it is small.
{% enddocs %}

{% docs events__bonds %}
One row per `bond` event: RUNE bonded to a node, rewarded to it, returned from it or charged to it.

- `bond_change` is signed: negative for `bond_returned` and `bond_cost`.
- `node_address` is the node; `bond_address` is the provider whose bond changed.
- `is_recovered` marks events of scheduled contract executions, which Midgard does not record.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and is slow. For bonded RUNE per day, use `daily.network`.
{% enddocs %}

{% docs events__contract_events %}
One row per CosmWasm contract message (execute, instantiate, migrate, sudo and others, including the scheduled executions THORNode runs at the end of a block), failed ones included.

- `is_success` is false for failed messages; `error_log` says why.
- Events a contract emits (`wasm-*`) are inside `tx_events`, not separate rows.
- Messages of one transaction share its `event_id`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and can be slow.
{% enddocs %}

{% docs events__contract_instantiations %}
One row per `instantiate` event: a CosmWasm contract created.

- Gives each contract's address, the stored code it runs (`code_id`) and its admin.
- A contract's messages are in `events.contract_events`, by `contract_address`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__donations %}
One row per `add` event that adds assets to a pool without issuing liquidity units: donations (memo `donate`) and inbound funds THORNode added to a pool.

- `memo` and `tx_type` tell donations from other funds added to a pool.
- Limit swaps placed or changed, which Midgard also records as `add` events, are left out.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and can be slow.
{% enddocs %}

{% docs events__errata %}
One row per `errata` event: a correction to a pool's depths after a transaction on another chain was rolled back.

- Amounts are changes to the pool's depths and can be negative.
- `tx_id` is the inbound transaction that was corrected.

**Note:** this view reads Midgard's table directly; errata are rare, so the table is small.
{% enddocs %}

{% docs events__failed_deposits %}
One row per failed deposit (`MsgDeposit`): a transaction sent on THORChain itself that did not go through.

- `reason` gives THORNode's error; `memo` shows what was attempted.
- `code` is the non-zero result code.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and can be slow.
{% enddocs %}

{% docs events__gas_reimbursements %}
One row per `gas` event: gas a pool paid for outbound transactions, and the RUNE the network added to the pool in return.

- `asset_amount` is taken from the pool's asset depth; `rune_amount` is added to its RUNE depth.
- `tx_count` is the number of outbound transactions covered.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and can be slow.
{% enddocs %}

{% docs events__limit_swap_changes %}
One row per `limit_swap_mod` event: a limit order whose minimum was changed, or that was cancelled, by its sender.

- `to_amount` is the minimum before the change and `new_to_amount` the one after it; `is_cancelled` marks cancelled orders.
- The event carries no transaction ID: an order is known by its sender, assets and amounts, as in `events.limit_swaps`.
- Orders that filled or expired have no row here.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__limit_swaps %}
One row per `limit_swap` event: a limit order placed in the swap queue.

- `from_asset` and `from_amount` are what the order offers; `to_asset` and `to_amount` the minimum it wants.
- `is_recovered` marks events of scheduled contract executions, which Midgard does not record: they have no addresses or memo, and assets as THORNode writes them (e.g. `ETH-USDC-0X…`).

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__liquidity_adds %}
One row per `add_liquidity` event: liquidity added to a pool, on the RUNE side, the asset side or both.

- `liquidity_units_added` are the units issued to the provider.
- `rune_address` and `asset_address` identify the provider on each side.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and is slow. `core.liquidity_actions` has the same adds with USD values and is fast filtered on `day`.
{% enddocs %}

{% docs events__liquidity_withdrawals %}
One row per `withdraw` event: liquidity removed from a pool.

- `asset_amount` and `rune_amount` are what was paid out; `amount` is only what the request carried (usually dust).
- `basis_points` is the share of the position withdrawn (10000 = all).

**Note:** this view reads Midgard's table directly, so every query scans its whole history and is slow. `core.liquidity_actions` has the same withdrawals with USD values and is fast filtered on `day`.
{% enddocs %}

{% docs events__mimir_changes %}
One row per `set_mimir` event: a Mimir setting changed, by admin or by node vote.

- `key` is the setting; `value` is its new value, as text.
- Node votes on settings are in `events.node_mimir_votes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__mint_burns %}
One row per `mint_burn` event: a native asset minted or burned.

- `direction` is `mint` or `burn`; `reason` says why, e.g. `burn_system_income`.
- Filter on `asset = 'THOR.RUNE'` for changes to the RUNE supply.

**Note:** this view reads Midgard's table directly, so every query scans its whole history and is slow.
{% enddocs %}

{% docs events__network_versions %}
One row per `version` event: the network protocol version changed.

- `version` is the new version, e.g. `3.22.3`.

**Note:** this view reads Midgard's table directly; the table is small, so queries are quick.
{% enddocs %}

{% docs events__new_nodes %}
One row per `new_node` event: a node account registered on THORChain.

- The first event in a node's life; its keys, IP address and version follow in `events.node_keys`, `events.node_ip_addresses` and `events.node_versions`.
- For when nodes join or leave the active set, use `core.node_status_changes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__node_ip_addresses %}
One row per `set_ip_address` event: a node setting its IP address.

- A node can set its address many times; its latest row is its current address.
- Join on `node_address` to the other node views, e.g. `events.node_versions`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__node_keys %}
One row per `set_node_keys` event: a node registering its public keys.

- Usually sent once, right after the node registers (`events.new_nodes`).
- Join on `node_address` to the other node views.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__node_leave_requests %}
One row per `validator_request_leave` event: a request for a node to leave the network.

- `from_address` sent the request; `node_address` is the node asked to leave.
- For when nodes actually leave the active set, use `core.node_status_changes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__node_mimir_votes %}
One row per `set_node_mimir` event: a node voting on a Mimir setting (a network parameter).

- A node can vote on the same key many times; its latest row is its current vote.
- Filter on `key` to follow one setting, e.g. `HALTBTCTRADING`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__node_versions %}
One row per `set_version` event: the software version a node announced.

- A node announces a new version when it upgrades; its latest row is its current version.
- Join on `node_address` to the other node views.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__outbound_fees %}
One row per `fee` event: the network fee charged on an outbound transaction.

- `amount` is the fee in the outbound's asset; `pool_deduct` is the RUNE the pool gave up to cover it.
- `tx_id` links the fee to its inbound transaction, e.g. in `core.swaps`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history. It is large, so queries take a while.
{% enddocs %}

{% docs events__outbounds %}
One row per `outbound` event: a transaction THORChain sent out, to a user or as an affiliate fee paid in RUNE.

- `in_tx_id` links the outbound to the inbound it answers, e.g. `tx_id` in `core.swaps`.
- For affiliate payments only, use `core.affiliate_payouts`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history. It is large, so queries take a while.
{% enddocs %}

{% docs events__pending_liquidity %}
One row per `pending_liquidity` event: one side of a two-sided liquidity add waiting for the other side, or pending liquidity returned.

- `pending_type` is `add` or `withdraw`.
- Completed adds and withdrawals are in `core.liquidity_actions`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__pool_balance_changes %}
One row per `pool_balance_change` event: an adjustment to a pool's depths outside swaps and liquidity flows.

- `reason` says why; most rows are adjustments of the derived pools (`THOR.BTC`, `THOR.ETH`, …) in every block.
- Changes are signed: negative when RUNE or the asset left the pool.

**Note:** this view reads Midgard's table directly, so every query scans its whole history. It is large, so queries take a while.
{% enddocs %}

{% docs events__pool_rewards %}
One row per pool per `rewards` event: the block rewards paid to one pool in one block.

- Also has rows for protocol funds such as `income_burn` and `dev_fund_reward`.
- For daily totals per pool, use `daily.pools`; for network earnings per block, `core.earnings`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history. It is very large, so queries take minutes: use `daily.pools` or `core.earnings` for totals.
{% enddocs %}

{% docs events__pool_status_changes %}
One row per `pool` event: a pool's status changing.

- `status` is the new status: `Available`, `Staged` or `Suspended`.
- A pool's latest row is its current status.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__rebonds %}
One row per `rebond` event: bond moved from one bond provider address to another on the same node.

- The node's total bond does not change; only its owner does.
- For bonds paid in and returned, use `events.bonds`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__refunds %}
One row per `refund` event: an inbound transaction returned to its sender.

- `reason` says why, e.g. a swap's output below its price limit; `code` is the result code.
- `tx_id` is the refunded inbound transaction; a partly refunded swap has `status = 'partly_refunded'` in `core.swaps`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history. It is large, so queries take a while.
{% enddocs %}

{% docs events__reserve_contributions %}
One row per `reserve` event: funds sent to the Reserve.

- `rune_amount` is the RUNE added to the Reserve; `contributor_address` is who is credited.
- Includes reserve events of scheduled contract executions, which Midgard does not record (`is_recovered`).
- Reads Midgard's table directly: every query scans all history, so always filter on `block_time`.
{% enddocs %}

{% docs events__rewards %}
One row per block: the `rewards` event with the block rewards paid to bonded nodes.

- Rewards paid to pools in the same event are in `events.pool_rewards`.
- Reads Midgard's table directly: every query scans all history. For totals, use `core.earnings` (per block, filter on `day`) or `daily.network`.
{% enddocs %}

{% docs events__rune_pool_deposits %}
One row per `rune_pool_deposit` event: RUNE deposited into RUNEPool.

- `rune_pool_units` are the RUNEPool units issued for the deposit.
- Withdrawals are in `events.rune_pool_withdrawals`.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__rune_pool_withdrawals %}
One row per `rune_pool_withdraw` event: RUNE withdrawn from RUNEPool.

- `basis_points` is the share of the position withdrawn (10000 = all of it).
- An affiliate can take a fee on the withdrawal (`affiliate_address`, `affiliate_fee`).
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__scheduled_outbounds %}
One row per `scheduled_outbound` event: an outbound payment queued for the vaults to sign and send.

- `in_tx_id` links the outbound to the inbound transaction it answers.
- `amount` is in `asset`; each outbound pays out one asset.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__secured_asset_deposits %}
One row per `secured_asset_deposit` event: an asset deposited into a secured asset balance on THORChain.

- Secured assets are written `CHAIN-SYMBOL`, e.g. `BTC-BTC`.
- Withdrawals are in `events.secured_asset_withdrawals`.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__secured_asset_withdrawals %}
One row per `secured_asset_withdraw` event: an asset withdrawn from a secured asset balance back to its own chain.

- Secured assets are written `CHAIN-SYMBOL`, e.g. `BTC-BTC`.
- Deposits are in `events.secured_asset_deposits`.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__sends %}
One row per THORChain send transaction (`MsgSend`): a direct transfer of a native asset between two `thor1…` addresses.

- `code` is 0 when the send succeeded; filter on it to skip failed ones.
- Daily totals of all transfers between addresses are in `daily.transfers`.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__slash_points %}
One row per `slash_points` event: slash points given to a node, e.g. for failing to sign.

- `reason` says why, e.g. `fail keysign`.
- Assets taken from pools when a vault is slashed are in `events.slashes`.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__slashes %}
One row per asset per `slash` event: what a pool lost and gained when a vault was slashed.

- An event usually has two rows: the pool's asset with a negative `amount` (taken from the pool) and RUNE with a positive one.
- Slash points given to nodes are in `events.slash_points`.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__streaming_swaps %}
One row per `streaming_swap` event: the summary emitted when a streaming swap finishes.

- `in_amount` below `deposit_amount` means part of the deposit was not swapped; `failed_swaps` lists the sub-swaps that failed.
- `tx_id` links it to its legs in `events.swaps`.
- Reads Midgard's table directly: every query scans all history. For whole swaps with USD values, `core.swaps` (filter on `day` and `is_streaming`) is faster.
{% enddocs %}

{% docs events__switches %}
One row per `switch` event: a token burned on another chain and minted as a native THORChain token, e.g. old BEP2 or ERC20 RUNE to native RUNE, or `GAIA.KUJI` to `THOR.KUJI`.

- `burn_asset` is what was sent in; `mint_asset` is what was minted.
- Reads Midgard's table directly: every query scans all history.

**Note:** rarely used now; query all of its history rather than recent days.
{% enddocs %}

{% docs events__tcy_claims %}
One row per `tcy_claim` event: TCY claimed by a former THORFi creditor.

- `l1_address` is the address on the asset's own chain the claim belongs to; `rune_address` receives the TCY.
- `asset` is the asset of the original THORFi position.
- Reads Midgard's table directly: every query scans all history, so filter on `block_time`.
{% enddocs %}

{% docs events__tcy_distributions %}
One row per `tcy_distribution` event: RUNE paid to a TCY staker.

- One block pays many stakers at once; group by `block_height` to see each payout.
- Stakes and unstakes are in `events.tcy_stakes` and `events.tcy_unstakes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__tcy_stakes %}
One row per `tcy_stake` event: TCY staked by an address.

- `amount` is in TCY, not RUNE.
- Unstakes are in `events.tcy_unstakes`; RUNE paid to stakers in `events.tcy_distributions`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__tcy_unstakes %}
One row per `tcy_unstake` event: TCY unstaked by an address.

- `amount` is in TCY, not RUNE.
- The number in the memo (`tcy-:10000`) is the share of the stake withdrawn, in basis points.
- Stakes are in `events.tcy_stakes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__thorname_changes %}
One row per `thorname` event: a THORName registered, renewed or changed.

- A THORName can point to one address per chain; each address set is its own row, with its `chain`.
- Paying RUNE (`fund_amount`) moves `expiry_block_height` out.
- `core.affiliate_fees` and `daily.affiliates` name affiliates by their THORName.

**Note:** this view reads Midgard's table directly, so every query scans its whole history.
{% enddocs %}

{% docs events__trade_account_deposits %}
One row per `trade_account_deposit` event: an asset deposited into a trade account.

- Trade assets are named `CHAIN~SYMBOL`, e.g. `BTC~BTC`; `rune_address` holds the account.
- Withdrawals are in `events.trade_account_withdrawals`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history; it is large, so queries take a while.
{% enddocs %}

{% docs events__trade_account_withdrawals %}
One row per `trade_account_withdraw` event: an asset withdrawn from a trade account.

- Trade assets are named `CHAIN~SYMBOL`, e.g. `BTC~BTC`; `rune_address` holds the account.
- Deposits are in `events.trade_account_deposits`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history; it is large, so queries take a while.
{% enddocs %}

{% docs events__transfers %}
One row per `transfer` event: a native THORChain asset, such as RUNE, moved between two addresses or modules.

- For flows over days or months, use `daily.transfers` (one row per day, sender, recipient and asset).
- Transfers of exactly 0.02 RUNE are mostly the native transaction fee, paid to the Reserve.

**Note:** this view reads Midgard's table directly: every query scans its whole history, which is very large, and takes minutes. Use `daily.transfers` where you can.
{% enddocs %}

{% docs events__tss_keygen_failures %}
One row per `tss_keygen_failure` event: a vault keygen that failed, with the nodes blamed.

- `blamed_node_addresses` is an array: `unnest()` it to count failures per node.
- Successful keygens are in `events.tss_keygen_successes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history (small here).
{% enddocs %}

{% docs events__tss_keygen_successes %}
One row per `tss_keygen_success` event: a new vault key generated by a group of nodes.

- Keygens run during a churn; the new vaults then appear in `events.vault_activations`.
- Failed keygens are in `events.tss_keygen_failures`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history (small here).
{% enddocs %}

{% docs events__vault_activations %}
One row per `ActiveVault` event: an Asgard vault activated, at the end of a churn.

- Several vaults activate in one block; the vaults they replace retire in `events.vault_deactivations` in the same block.
- Their keygens are in `events.tss_keygen_successes`.

**Note:** this view reads Midgard's table directly, so every query scans its whole history (small here).
{% enddocs %}

{% docs events__vault_deactivations %}
One row per `InactiveVault` event: an Asgard vault retired, at the end of a churn.

- The vaults that replace it activate in `events.vault_activations` in the same block.

**Note:** this view reads Midgard's table directly, so every query scans its whole history (small here).
{% enddocs %}
