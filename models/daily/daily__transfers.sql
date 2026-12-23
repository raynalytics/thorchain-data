{{ config(
    materialized='incremental',
    unique_key=['day', 'from_address', 'to_address', 'asset', 'is_native_fee_amount'],
    incremental_strategy='delete+insert',
    indexes=[
        {'columns': ['day', 'from_address', 'to_address', 'asset', 'is_native_fee_amount'], 'unique': true},
        {'columns': ['to_address', 'day']},
        {'columns': ['from_address', 'day']}
    ]
) }}

{%- if is_incremental() %}
{%- set start_day = last_day_held() %}
{%- endif %}

-- Transfers summed per UTC day, sender, recipient and asset: about 100,000 rows a month for some 25
-- million transfers, so flows between known addresses (module accounts, a treasury) over any period read
-- quickly. Transfers of exactly 0.02 RUNE (2,000,000 e8, THORChain's native transaction fee, which is paid
-- to the Reserve) are kept apart in their own rows. An incremental run recomputes the last day it holds
-- and adds the days after it, reading Midgard's rows by their timestamp.
select
    (to_timestamp(block_timestamp::numeric / 1000000000) at time zone 'UTC')::date as day,
    coalesce(from_addr, '') as from_address,
    coalesce(to_addr, '') as to_address,
    asset,
    amount_e8 = 2000000 as is_native_fee_amount,
    count(*) as transfers,
    {{ units('sum(amount_e8)') }} as amount,
    sum(amount_e8) as amount_e8
from {{ source('midgard', 'transfer_events') }}
where block_timestamp <= {{ run_end_ns() }}
{%- if is_incremental() %}
    and block_timestamp >= {{ day_start_ns("date '" ~ start_day ~ "'") }}
{%- endif %}
group by 1, 2, 3, 4, 5
