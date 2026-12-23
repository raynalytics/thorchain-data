{{ config(
    materialized='incremental',
    unique_key='block_height',
    incremental_strategy='delete+insert',
    indexes=[{'columns': ['block_height'], 'unique': true}, {'columns': ['day']}]
) }}

{%- if is_incremental() %}
{%- set last_block = high_water_block() %}
{%- endif %}

-- Midgard records 0 when no price anchor pool was usable in a block. Those blocks take the last
-- recorded price instead, and is_price_recorded is false. Incremental runs carry the price on from
-- the last block already in the table.
--
-- Midgard prices RUNE as the median of its anchor USD pools: three fixed pools before block 9,967,469
-- (BNB.BUSD-BD1, ETH.USDT, ETH.USDC), then the pools with a TORANCHOR setting of 1. It leaves out a pool
-- whose chain or trading is halted, but never on ETH (an exception in its code), and only when the halt
-- setting is exactly 1, while THORNode also halts on a block-height value. So while ETH or a chain halted
-- by height was halted, frozen pools stayed in the median: about $4.6 while BUSD traded at $6.7 to 9.2 in
-- Sep-Oct 2021, 5 to 17% high on 2026-11-01 and 02. In those blocks the price is the median of the anchor
-- pools that were not halted by THORNode's rule (a halt setting above 0 and at or below the block).
with

-- Which pools were anchors, from when to when.
anchor_spans as (
    select pool, 0::bigint as from_height, 9967469::bigint as to_height
    from (
        values
            ('BNB.BUSD-BD1'),
            ('ETH.USDT-0XDAC17F958D2EE523A2206206994597C13D831EC7'),
            ('ETH.USDC-0XA0B86991C6218B36C1D19D4A2E9EB0CE3606EB48')
    ) as pools (pool)

    union all

    select pool, greatest(block_height, 9967469), to_height
    from (
        select
            regexp_replace(substring(upper(key) from 11), '^([A-Z0-9]+)-', '\1.') as pool,
            {{ block_height('event_id') }} as block_height,
            value::text as value,
            coalesce(
                lead({{ block_height('event_id') }}) over (partition by upper(key) order by event_id),
                9223372036854775807
            ) as to_height
        from {{ source('midgard', 'set_mimir_events') }}
        where upper(key) like 'TORANCHOR-%'
    ) as settings
    where value = '1'
        and to_height > 9967469
),

-- Each chain or trading halt setting, in force until the next change of the same setting. A setting of 0
-- lifts the halt and only ends the span before it. midgard_skips: Midgard also left the pool out.
halt_spans as (
    select
        chain,
        greatest(block_height, value) as from_height,
        to_height,
        value = 1 and chain <> 'ETH' as midgard_skips
    from (
        select
            *,
            coalesce(lead(block_height) over (partition by key order by event_id), 9223372036854775807) as to_height
        from (
            select
                event_id,
                {{ block_height('event_id') }} as block_height,
                upper(key) as key,
                substring(upper(key) from '^HALT([A-Z0-9]+?)(?:CHAIN|TRADING)$') as chain,
                case when value::text ~ '^[0-9]{1,18}$' then value::text::bigint else 0 end as value
            from {{ source('midgard', 'set_mimir_events') }}
            where upper(key) ~ '^HALT[A-Z0-9]+(CHAIN|TRADING)$'
                and upper(key) not in ('HALTCHAINGLOBAL')
        ) as settings
    ) as spans
    where value > 0
        and chain is not null
),

prices as (
    select
        blocks.height as block_height,
        blocks.timestamp,
        nullif(prices.rune_price_e8, 0)::numeric as recorded_price_usd,
        false as is_carried_in
    from {{ source('midgard', 'rune_price') }} as prices
    inner join {{ source('midgard', 'block_log') }} as blocks
        on blocks.timestamp = prices.block_timestamp
    where prices.block_timestamp <= {{ run_end_ns() }}
    {%- if is_incremental() %}
        and prices.block_timestamp > {{ block_timestamp_ns(last_block) }}
        and blocks.height > {{ last_block }}

    union all

    select block_height, null, rune_price_usd, true
    from {{ this }}
    where block_height = {{ last_block }}
    {%- endif %}
),

grouped as (
    select
        *,
        count(recorded_price_usd) over (order by block_height) as price_group
    from prices
),

carried as (
    select
        *,
        first_value(recorded_price_usd) over (partition by price_group order by block_height) as rune_price_usd
    from grouped
),

-- Stretches of blocks in which the anchors and their halts stay the same: cut at every start and end.
bounds as (
    select from_height as height from anchor_spans
    union select to_height from anchor_spans
    union select from_height from halt_spans
    union select to_height from halt_spans
),

stretches as (
    select height as from_height, lead(height) over (order by height) as to_height
    from bounds
),

-- Each anchor pool in each stretch: halted by THORNode's rule, and whether Midgard left it out too.
stretch_anchors as (
    select
        stretches.from_height,
        stretches.to_height,
        anchor_spans.pool,
        bool_or(halt_spans.chain is not null) as is_halted,
        coalesce(bool_or(halt_spans.midgard_skips), false) as midgard_skips
    from stretches
    inner join anchor_spans
        on stretches.from_height >= anchor_spans.from_height
        and stretches.from_height < anchor_spans.to_height
    left join halt_spans
        on halt_spans.chain = split_part(anchor_spans.pool, '.', 1)
        and stretches.from_height >= halt_spans.from_height
        and stretches.from_height < halt_spans.to_height
    where stretches.to_height is not null
    group by 1, 2, 3
),

-- Stretches where Midgard used a pool that was halted, with the pools to use instead: those not halted, or
-- where none was, BNB.BUSD-BD1 before block 9,967,469 (each time both were halted, the ETH pools had been
-- frozen longer, and the BUSD pool's depths still followed its rewards). Elsewhere Midgard's price stays.
corrected_stretches as (
    select from_height, to_height, pool
    from (
        select
            *,
            bool_or(is_halted and not midgard_skips) over (partition by from_height) as midgard_used_halted,
            bool_or(not is_halted) over (partition by from_height) as any_usable
        from stretch_anchors
    ) as anchors
    where midgard_used_halted
        and (not is_halted or (not any_usable and from_height < 9967469 and pool = 'BNB.BUSD-BD1'))
),

-- The corrected stretches' blocks (heights generated, then matched to the blocks by equality) and their
-- timestamps; the last stretch is cut at the last block.
stretch_blocks as (
    select corrected_stretches.from_height, corrected_stretches.pool, carried.block_height, carried.timestamp
    from corrected_stretches
    cross join lateral generate_series(
        corrected_stretches.from_height,
        least(corrected_stretches.to_height - 1, (select max(block_height) from carried))
    ) as heights (block_height)
    inner join carried
        on carried.block_height = heights.block_height
    where not carried.is_carried_in
),

-- For each stretch and pool: the pool's last depths before the stretch, then its depth records within it
-- (Midgard's index on pool and block_timestamp), merged with the stretch's blocks (an as-of join).
stretch_ranges as (
    select from_height, pool, min(timestamp) as first_timestamp, max(timestamp) as last_timestamp
    from stretch_blocks
    group by from_height, pool
),

anchor_points as (
    select ranges.from_height, ranges.pool, seed.block_timestamp as timestamp, seed.usd_per_rune, 0 as is_key, null::bigint as block_height
    from stretch_ranges as ranges
    cross join lateral (
        select block_timestamp, asset_e8::numeric / nullif(rune_e8, 0) as usd_per_rune
        from {{ source('midgard', 'block_pool_depths') }} as depths
        where depths.pool = ranges.pool
            and depths.block_timestamp < ranges.first_timestamp
        order by depths.block_timestamp desc
        limit 1
    ) as seed

    union all

    select ranges.from_height, ranges.pool, depths.block_timestamp, depths.asset_e8::numeric / nullif(depths.rune_e8, 0), 0, null
    from stretch_ranges as ranges
    inner join {{ source('midgard', 'block_pool_depths') }} as depths
        on depths.pool = ranges.pool
        and depths.block_timestamp between ranges.first_timestamp and ranges.last_timestamp

    union all

    select from_height, pool, timestamp, null, 1, block_height
    from stretch_blocks
),

anchor_prices as (
    select block_height, percentile_cont(0.5) within group (order by usd_per_rune)::numeric as rune_price_usd
    from (
        select
            block_height,
            is_key,
            first_value(usd_per_rune) over (partition by from_height, pool, depth_group order by timestamp, is_key) as usd_per_rune
        from (
            select
                *,
                count(*) filter (where is_key = 0) over (
                    partition by from_height, pool order by timestamp, is_key rows between unbounded preceding and current row
                ) as depth_group
            from anchor_points
        ) as grouped
    ) as carried_points
    where is_key = 1
        and usd_per_rune > 0
    group by block_height
)

select
    carried.block_height,
    {{ block_time('carried.timestamp') }} as block_time,
    {{ block_day('carried.timestamp') }} as day,
    coalesce(anchor_prices.rune_price_usd, carried.rune_price_usd) as rune_price_usd,
    carried.recorded_price_usd is not null as is_price_recorded,
    anchor_prices.rune_price_usd is not null as is_price_corrected
from carried
left join anchor_prices
    on anchor_prices.block_height = carried.block_height
where not carried.is_carried_in
