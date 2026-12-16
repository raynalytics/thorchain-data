select
    event_id,
    {{ block_height('event_id') }} as block_height,
    {{ block_time('block_timestamp') }} as block_time,
    tx as tx_id,
    chain,
    from_addr as from_address,
    to_addr as to_address,
    pool,
    asset,
    {{ units('asset_e8') }} as asset_amount,
    asset_e8 as asset_amount_e8,
    {{ units('rune_e8') }} as rune_amount,
    rune_e8 as rune_amount_e8,
    _tx_type as tx_type,
    memo
from {{ source('midgard', 'add_events') }}
-- Midgard also records an add event each time a limit swap is placed or changed (memo `=<`, `m=<` or
-- THOR-MODIFY-LIMIT). Those belong to the limit swap, not donations.
where lower(split_part(coalesce(memo, ''), ':', 1)) not in ('=<', 'm=<', 'thor-modify-limit')
