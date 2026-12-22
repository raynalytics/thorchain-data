-- Sample data: one more block, at height :h and time :t (psql variables), for the blocks that arrive one by
-- one during and between runs (from stage 3 of scripts/check_incremental.sh on). Each block has its own RUNE price and:
--   N<height> swap BTC -> RUNE, 10 bps to "tr", fee taken from the RUNE output and paid directly
--   MID       a sub-swap of a streaming swap BTC -> RUNE that starts at block 105; THORNode's result comes
--             with its third, at block 107
--   a liquidity add and withdrawal, bond, node, pool status, reward and transfer events
create temp table t (h bigint, ts bigint, id bigint);
insert into t values (:h, (extract(epoch from timestamptz :'t') * 1e9)::bigint, :h * 10000000000);
begin;  -- as Midgard, which commits a block's rows together
insert into midgard.block_log (height, timestamp, hash) select h, ts, decode(lpad(h::text, 4, '0'), 'hex') from t;
insert into midgard.rune_price select h - 101, ts from t;
insert into midgard.block_pool_depths select pool, a, r, 0, ts from t, (values
  ('BTC.BTC', 200000000, 10000000000000), ('ETH.ETH', 1000000000, 1000000000000)) v(pool, a, r);
insert into midgard.swap_events (tx, chain, from_addr, to_addr, from_asset, from_e8, to_asset, to_e8, memo, pool, to_e8_min, swap_slip_bp, liq_fee_e8, liq_fee_in_rune_e8, _direction, _streaming, _tx_type, streaming_count, streaming_quantity, event_id, block_timestamp)
select 'N' || h, 'BTC', 'bc1new', 'bc1vault', 'BTC.BTC', 1000000, 'THOR.RUNE', 49900000000, '=:THOR.RUNE:thor1n:0:tr:10', 'BTC.BTC', 0, 10, 100000000, 100000000, 1, false, 'swap', 1, 1, id + 1000000001, ts from t
union all
select 'MID', 'BTC', 'bc1mid', 'bc1vault', 'BTC.BTC', 300000, 'THOR.RUNE', 14900000000, '=:THOR.RUNE:thor1mid:0/1/3', 'BTC.BTC', 0, 10, 100000000, 100000000, 1, true, 'swap', h - 104, 3, id + 1000000002, ts from t where h <= 107;
insert into midgard.streaming_swap_details_events (tx_id, interval, quantity, count, last_height, deposit_asset, deposit_e8, in_asset, in_e8, out_asset, out_e8, failed_swaps, failed_swap_reasons, event_id, block_timestamp)
select 'MID', 1, 3, 3, h, 'BTC.BTC', 900000, 'BTC.BTC', 900000, 'THOR.RUNE', 44700000000, '{}'::bigint[], '{}'::text[], id + 9000000001, ts from t where h = 107;
insert into midgard.affiliate_fee_events (tx_id, fee_amt, gross_amt, fee_bps, memo, asset, rune_address, thorname, _fee_amt_in_rune, event_id, block_timestamp)
select 'N' || h, 49900000, 49900000000, 10, '=:THOR.RUNE:thor1n:0:tr:10', 'THOR.RUNE', 'thor1aff', 'tr', 49900000, id + 1000000003, ts from t;
insert into midgard.outbound_events (tx, chain, from_addr, to_addr, asset, asset_e8, memo, in_tx, internal, event_id, block_timestamp)
select null, 'THOR', 'thor1g98cy3n9mmjrpn0sxmn63lztelera37n8n67c0', 'thor1aff', 'THOR.RUNE', 47900000, 'OUT:N' || h, 'N' || h, true, id + 1000000004, ts from t;
insert into midgard.transfer_events (from_addr, to_addr, asset, amount_e8, event_id, block_timestamp)
select 'thor1g98cy3n9mmjrpn0sxmn63lztelera37n8n67c0', 'thor1aff', 'THOR.RUNE', 47900000, id + 1000000005, ts from t;
insert into midgard.stake_events (pool, asset_tx, asset_chain, asset_addr, asset_e8, stake_units, rune_tx, rune_addr, rune_e8, _asset_in_rune_e8, memo, event_id, block_timestamp)
select 'ETH.ETH', 'ADD' || h, 'ETH', '0xlp', 100000000, 1000000000, 'ADDR' || h, 'thor1lp2', 100000000000, 100000000000, '+:ETH.ETH', id + 1000000006, ts from t;
insert into midgard.withdraw_events (tx, chain, from_addr, to_addr, asset, asset_e8, emit_asset_e8, emit_rune_e8, memo, pool, stake_units, basis_points, asymmetry, imp_loss_protection_e8, _emit_asset_in_rune_e8, _tx_type, event_id, block_timestamp)
select 'WD' || h, 'THOR', 'thor1lp', 'thor1vault', 'THOR.RUNE', 0, 1000000, 50000000000, '-:BTC.BTC:100', 'BTC.BTC', 100000000, 100, 0, 0, 50000000000, 'withdraw', id + 1000000007, ts from t;
insert into midgard.rewards_events select 100000000, id + 9000000000, ts from t;
insert into midgard.rewards_event_entries select 'BTC.BTC', 50000000, 0, id + 9000000000, ts from t;
insert into midgard.update_node_account_status_events select 'thor1n' || h, 'Ready', 'Active', id + 9000000005, ts from t;
insert into midgard.bond_events (tx, asset_e8, bond_type, e8, node_addr, event_id, block_timestamp)
select 'BOND' || h, 0, 'bond_paid', 100000000000, 'thor1n' || h, id + 1000000008, ts from t;
insert into midgard.pool_events (asset, status, event_id, block_timestamp)
select 'BTC.BTC', case when h % 2 = 1 then 'Available' else 'Suspended' end, id + 9000000020, ts from t;
insert into midgard_agg.members_count (pool, count, block_timestamp) select 'ETH.ETH', h - 100, ts from t;
commit;
