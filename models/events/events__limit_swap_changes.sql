select
    event_id,
    {{ block_height('event_id') }} as block_height,
    {{ block_time('block_timestamp') }} as block_time,
    from_addr as from_address,
    source_asset as from_asset,
    {{ units('source_e8') }} as from_amount,
    source_e8 as from_amount_e8,
    target_asset as to_asset,
    {{ units('target_e8') }} as to_amount,
    target_e8 as to_amount_e8,
    {{ units('modified_target_amount_e8') }} as new_to_amount,
    modified_target_amount_e8 as new_to_amount_e8,
    modified_target_amount_e8 = 0 as is_cancelled
from {{ source('midgard', 'limit_swap_mod_events') }}
