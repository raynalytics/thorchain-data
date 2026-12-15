select
    event_id,
    {{ block_height('event_id') }} as block_height,
    {{ block_time('block_timestamp') }} as block_time,
    tx_id,
    msg_type,
    nullif(contract_address, '') as contract_address,
    sender as sender_address,
    msg,
    funds,
    memo,
    code,
    code = 0 as is_success,
    nullif(logs, '') as error_log,
    events as tx_events
from {{ source('midgard', 'wasm_contracts_msg') }}
