select
    event_id,
    {{ block_height('event_id') }} as block_height,
    {{ block_time('block_timestamp') }} as block_time,
    node_address,
    provider_address,
    {{ units('reward_share_e8') }} as rewards,
    reward_share_e8 as rewards_e8,
    {{ units('payout_amount_e8') }} as payout_amount,
    payout_amount_e8,
    {{ units('rebonded_amount_e8') }} as rebonded_amount,
    rebonded_amount_e8,
    bps as payout_bps,
    nullif(payout_target, '') as payout_target
from {{ source('midgard', 'bond_yield_events') }}
