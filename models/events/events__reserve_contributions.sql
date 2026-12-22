select
    event_id,
    {{ block_height('event_id') }} as block_height,
    {{ block_time('block_timestamp') }} as block_time,
    tx as tx_id,
    chain,
    from_addr as from_address,
    to_addr as to_address,
    asset,
    {{ units('asset_e8') }} as amount,
    asset_e8 as amount_e8,
    addr as contributor_address,
    {{ units('e8') }} as rune_amount,
    e8 as rune_amount_e8,
    _tx_type as tx_type,
    memo,
    is_recovered
from (
    select tx, chain, from_addr, to_addr, asset, asset_e8, addr, e8, _tx_type, memo, event_id, block_timestamp, false as is_recovered
    from {{ source('midgard', 'reserve_events') }}

    union all

    -- Reserve events Midgard dropped inside scheduled contract executions.
    select
        attrs->>'id', attrs->>'chain', attrs->>'from', attrs->>'to',
        split_part(attrs->>'coin', ' ', 2), nullif(split_part(attrs->>'coin', ' ', 1), '')::bigint,
        attrs->>'contributor_address', (attrs->>'amount')::bigint, {{ recovered_tx_type("attrs->>'memo'") }},
        attrs->>'memo', event_id, block_timestamp, true
    from {{ ref('internal__scheduled_execution_events') }}
    where event_type = 'reserve'
) as reserve_events
