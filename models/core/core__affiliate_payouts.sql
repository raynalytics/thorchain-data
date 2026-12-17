{{ config(
    materialized='incremental',
    unique_key='block_height',
    incremental_strategy='delete+insert',
    indexes=[{'columns': ['block_height']}, {'columns': ['day']}, {'columns': ['affiliate']}, {'columns': ['tx_id']}]
) }}

{%- set asgard = 'thor1g98cy3n9mmjrpn0sxmn63lztelera37n8n67c0' %}
{%- set collector = 'thor1dl7un46w7l7f3ewrnrm6nq58nerjtp0dradjtd' %}

{#- Payments are read up to the last block of core.swap_legs, which this run's swap legs and affiliate
    fees both cover: Midgard keeps indexing while dbt runs, and a payment found before its swap or fee
    is built would be skipped for good. -#}
{%- set upper_block = scalar('select coalesce(max(block_height), -1) from ' ~ ref('core__swap_legs')) %}
{%- set upper_ns = block_timestamp_ns(upper_block) %}
{%- if is_incremental() %}
{%- set last_block = high_water_block() %}
{%- set since_ns = block_timestamp_ns(last_block) %}
{%- endif %}

-- One row per payment to an affiliate. Each payment is found from its own event (an outbound or a
-- transfer) and linked to its swap by transaction, so an incremental run reads only the blocks after the
-- last one in the table, however long ago the swap or fee was.
with
first_fee_event as (
    select coalesce(
        (
            select event_id
            from {{ source('midgard', 'affiliate_fee_events') }}
            order by block_timestamp, event_id
            limit 1
        ),
        9223372036854775807
    ) as event_id
),

-- Outbounds of the blocks read. Inlined in a full build, so each use reads only the outbounds it needs.
outbounds as {% if not is_incremental() %}not {% endif %}materialized (
    select
        event_id,
        block_timestamp,
        in_tx,
        chain,
        from_addr,
        to_addr,
        asset,
        asset_e8
    from {{ source('midgard', 'outbound_events') }}
    where block_timestamp <= {{ upper_ns }}
    {%- if is_incremental() %}
        and block_timestamp > {{ since_ns }}
    {%- endif %}
),

-- THORNames with a preferred asset are not paid at once: their fees go to the affiliate collector module,
-- which swaps a THORName's RUNE to its preferred asset once enough has accrued (memo
-- THOR-PREFERRED-ASSET-<name>), and the swap's outbound pays the THORName's alias on that asset's chain.
-- The RUNE swapped can include revenue share that the reserve credits to the THORName in the collector.
-- In 2023 some of these swaps took the id of the user's swap that set them off, whose own outbounds then
-- share it: only outbounds in the swap's output asset are the payout.
preferred_swaps as (
    select
        tx_id,
        substring(memo from length('THOR-PREFERRED-ASSET-') + 1) as thorname,
        min(to_asset) filter (where from_asset = 'THOR.RUNE') as asset,
        sum(from_amount_e8) filter (where from_asset = 'THOR.RUNE') as rune_amount_e8
    from {{ ref('core__swap_legs') }}
    where leg_type = 'internal'
        and memo like 'THOR-PREFERRED-ASSET-%'
        and from_address = '{{ collector }}'
        and block_height <= {{ upper_block }}
    {%- if is_incremental() %}
        and tx_id in (select in_tx from outbounds)
    {%- endif %}
    group by tx_id, memo
),

preferred_asset_payouts as (
    select
        outbounds.event_id,
        outbounds.block_timestamp,
        'preferred_asset' as payout_type,
        outbounds.in_tx as tx_id,
        swaps.thorname as affiliate,
        swaps.thorname,
        outbounds.asset,
        outbounds.asset_e8 as amount_e8,
        outbounds.to_addr as to_address,
        swaps.rune_amount_e8
    from outbounds
    inner join preferred_swaps as swaps
        on swaps.tx_id = outbounds.in_tx
        and swaps.asset = outbounds.asset
),

-- Since affiliate fee events exist, a fee paid at once (THORNames without a preferred asset, and
-- THORChain addresses) has an outbound on THORChain from the swap's transaction to the address the fee
-- event names. THORNode also records such an outbound for fees taken in RUNE that went to the collector
-- instead, so only outbounds that a transfer from the Asgard module of the same amount, in the same
-- block, confirms are payments. An affiliate can also be the swap's destination: its own output is left
-- out by amount, as more than 1.5 times the fee (a few payments exceed the fee event's RUNE estimate by
-- 10 to 50%; fees from trade and secured assets, which have no RUNE value in core.affiliate_fees, cannot be
-- checked this way).
event_fees as (
    select
        tx_id,
        affiliate_address,
        min(affiliate) as affiliate,
        min(thorname) as thorname,
        sum(affiliate_fee_e8) as affiliate_fee_e8
    from {{ ref('core__affiliate_fees') }}
    where event_id >= (select event_id from first_fee_event)
        and affiliate_address <> '{{ collector }}'
    {%- if is_incremental() %}
        and tx_id in (select in_tx from outbounds)
    {%- endif %}
    group by tx_id, affiliate_address
),

event_fee_outbounds as materialized (
    select
        outbounds.*,
        fees.affiliate,
        fees.thorname
    from outbounds
    inner join event_fees as fees
        on fees.tx_id = outbounds.in_tx
        and fees.affiliate_address = outbounds.to_addr
    where outbounds.chain = 'THOR'
        and (fees.affiliate_fee_e8 = 0 or outbounds.asset_e8 <= fees.affiliate_fee_e8 * 1.5)
),

event_fee_payouts as (
    select
        outbounds.event_id,
        outbounds.block_timestamp,
        'direct' as payout_type,
        outbounds.in_tx as tx_id,
        outbounds.affiliate,
        outbounds.thorname,
        outbounds.asset,
        outbounds.asset_e8 as amount_e8,
        outbounds.to_addr as to_address,
        case when outbounds.asset = 'THOR.RUNE' then outbounds.asset_e8 end as rune_amount_e8
    from event_fee_outbounds as outbounds
    cross join lateral (
        select 1
        from {{ source('midgard', 'transfer_events') }} as transfers
        where transfers.block_timestamp = outbounds.block_timestamp
            and transfers.from_addr = '{{ asgard }}'
            and transfers.to_addr = outbounds.to_addr
            and transfers.asset = outbounds.asset
            and transfers.amount_e8 = outbounds.asset_e8
        limit 1
    ) as confirmed
),

-- Before affiliate fee events exist (no new fees of this kind since), each fee was paid by a transfer
-- from the Asgard module in the fee's own block: for inputs from other chains, the RUNE the fee leg
-- produced less THORChain's 0.02 RUNE native fee; for RUNE and synth inputs, the payment core.affiliate_fees
-- found (its event_id). Those that went to the collector are left to the preferred-asset payouts.
memo_fees as (
    select
        fees.*,
        blocks.timestamp as block_timestamp
    from {{ ref('core__affiliate_fees') }} as fees
    inner join {{ source('midgard', 'block_log') }} as blocks
        on blocks.height = fees.block_height
    where fees.event_id < (select event_id from first_fee_event)
        and not fees.is_estimated
        and fees.block_height <= {{ upper_block }}
    {%- if is_incremental() %}
        and fees.block_height > {{ last_block }}
    {%- endif %}
),

-- For other-chain inputs, the transfer of the fee less 0.02 RUNE closest to the fee leg. A transfer pays one
-- fee only: where two fees of the same amount in a block found the same one, the closer keeps it and the
-- other goes without (under 400 fees, about 40 RUNE in all, 2022 to 2024).
memo_leg_candidates as (
    select
        payment.event_id,
        fees.block_timestamp,
        fees.tx_id,
        fees.affiliate,
        fees.thorname,
        payment.asset,
        payment.amount_e8,
        payment.to_addr,
        payment.amount_e8 as rune_amount_e8,
        abs(payment.event_id - fees.event_id) as distance
    from memo_fees as fees
    cross join lateral (
        select transfers.*
        from {{ source('midgard', 'transfer_events') }} as transfers
        where transfers.block_timestamp = fees.block_timestamp
            and transfers.from_addr = '{{ asgard }}'
            and transfers.asset = 'THOR.RUNE'
            and transfers.amount_e8 = fees.affiliate_fee_e8 - 2000000
        order by abs(transfers.event_id - fees.event_id), transfers.event_id
        limit 1
    ) as payment
    where fees.asset <> 'THOR.RUNE'
        and fees.asset not like '%/%'
),

memo_leg_payments as (
    select distinct on (event_id)
        event_id,
        block_timestamp,
        tx_id,
        affiliate,
        thorname,
        asset,
        amount_e8,
        to_addr,
        rune_amount_e8
    from memo_leg_candidates
    order by event_id, distance, tx_id
),

memo_native_payments as (
    select
        payment.event_id,
        fees.block_timestamp,
        fees.tx_id,
        fees.affiliate,
        fees.thorname,
        payment.asset,
        payment.amount_e8,
        payment.to_addr,
        fees.affiliate_fee_e8 as rune_amount_e8
    from memo_fees as fees
    cross join lateral (
        select transfers.*
        from {{ source('midgard', 'transfer_events') }} as transfers
        where transfers.block_timestamp = fees.block_timestamp
            and transfers.event_id = fees.event_id
            and transfers.from_addr = '{{ asgard }}'
            and transfers.asset = fees.asset
        limit 1
    ) as payment
    where fees.asset = 'THOR.RUNE'
        or fees.asset like '%/%'
),

memo_fee_payouts as (
    select
        event_id,
        block_timestamp,
        'direct' as payout_type,
        tx_id,
        affiliate,
        thorname,
        asset,
        amount_e8,
        to_addr as to_address,
        rune_amount_e8
    from (
        select * from memo_leg_payments
        union all
        select * from memo_native_payments
    ) as payments
    where to_addr <> '{{ collector }}'
),

payouts as (
    select * from preferred_asset_payouts
    union all
    select * from event_fee_payouts
    union all
    select * from memo_fee_payouts
)

select
    payouts.event_id,
    {{ block_height('payouts.event_id') }} as block_height,
    {{ block_time('payouts.block_timestamp') }} as block_time,
    {{ block_day('payouts.block_timestamp') }} as day,
    payouts.payout_type,
    payouts.tx_id,
    payouts.affiliate,
    payouts.thorname,
    payouts.asset,
    {{ units('payouts.amount_e8') }} as amount,
    payouts.amount_e8,
    payouts.to_address,
    {{ units('payouts.rune_amount_e8') }} as rune_amount,
    payouts.rune_amount_e8::bigint as rune_amount_e8,
    {{ units('payouts.rune_amount_e8') }} * prices.rune_price_usd as rune_amount_usd
from payouts
left join {{ ref('core__rune_price') }} as prices
    on prices.block_height = {{ block_height('payouts.event_id') }}
