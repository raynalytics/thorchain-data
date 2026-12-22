select
    event_id,
    {{ block_height('event_id') }} as block_height,
    {{ block_time('block_timestamp') }} as block_time,
    tx_id,
    from_addr as from_address,
    to_addr as to_address,
    from_asset,
    {{ units('from_e8') }} as from_amount,
    from_e8 as from_amount_e8,
    to_asset,
    {{ units('to_e8') }} as to_amount,
    to_e8 as to_amount_e8,
    memo,
    is_recovered
from (
    select tx_id, from_addr, to_addr, from_asset, from_e8, to_asset, to_e8, memo, event_id, block_timestamp, false as is_recovered
    from {{ source('midgard', 'limit_swap_events') }}

    union all

    -- Limit swap events Midgard dropped inside scheduled contract executions. These carry no addresses or memo.
    select
        attrs->>'txid', attrs->>'from_address', attrs->>'to_address',
        split_part(attrs->>'source', ' ', 2), nullif(split_part(attrs->>'source', ' ', 1), '')::bigint,
        split_part(attrs->>'target', ' ', 2), nullif(split_part(attrs->>'target', ' ', 1), '')::bigint,
        attrs->>'memo', event_id, block_timestamp, true
    from {{ ref('internal__scheduled_execution_events') }}
    where event_type = 'limit_swap'
) as limit_swap_events
