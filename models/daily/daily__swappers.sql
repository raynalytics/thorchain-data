{{ config(
    materialized='incremental',
    unique_key=['day', 'address'],
    incremental_strategy='delete+insert',
    indexes=[{'columns': ['day', 'address'], 'unique': true}, {'columns': ['address', 'day']}]
) }}

-- daily_start_day() reads these two inside the incremental branch, where dbt cannot see them when it parses the model.
-- depends_on: {{ ref('core__swaps') }}
-- depends_on: {{ ref('core__blocks') }}
{%- if is_incremental() %}
{%- set start_day = daily_start_day() %}
{%- endif %}

-- One row per UTC day and sending address of core.swap_legs (the address as Midgard stores it, so formats
-- that are case-sensitive keep their case). Legs without a sending address share one row with an empty
-- address. An incremental run recomputes the days from daily_start_day() on.
select
    day,
    coalesce(from_address, '') as address,
    count(distinct tx_id) as swaps,
    count(*) as legs,
    sum(from_amount_usd) as from_amount_usd,
    sum(swap_volume_usd) as swap_volume_usd,
    min(block_time) as first_block_time
from {{ ref('core__swap_legs') }}
{%- if is_incremental() %}
where day >= date '{{ start_day }}'
{%- endif %}
group by day, coalesce(from_address, '')
