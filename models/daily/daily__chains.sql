{{ config(
    materialized='incremental',
    unique_key=['day', 'chain'],
    incremental_strategy='delete+insert',
    indexes=[{'columns': ['day', 'chain'], 'unique': true}]
) }}

-- daily_start_day() reads these two inside the incremental branch, where dbt cannot see them when it parses the model.
-- depends_on: {{ ref('core__swaps') }}
-- depends_on: {{ ref('core__blocks') }}
{%- if is_incremental() %}
{%- set start_day = daily_start_day() %}
{%- endif %}

-- One row per UTC day and chain with swaps: the chain is the prefix of each leg's pool (BTC for BTC.BTC,
-- THOR for THOR.TCY). A swap through pools of two chains counts once on each. An incremental run
-- recomputes the days from daily_start_day() on.
select
    day,
    split_part(pool, '.', 1) as chain,
    count(distinct tx_id) as swaps,
    count(*) as legs,
    sum(from_amount_usd) as from_amount_usd,
    sum(swap_volume_usd) as swap_volume_usd,
    sum(liquidity_fee) as liquidity_fee,
    sum(liquidity_fee_e8)::bigint as liquidity_fee_e8,
    sum(liquidity_fee_usd) as liquidity_fee_usd
from {{ ref('core__swap_legs') }}
{%- if is_incremental() %}
where day >= date '{{ start_day }}'
{%- endif %}
group by day, split_part(pool, '.', 1)
