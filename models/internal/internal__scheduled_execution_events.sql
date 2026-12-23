{{ config(
    materialized='incremental',
    incremental_strategy='append',
    indexes=[{'columns': ['event_type', 'block_timestamp']}]
) }}

-- THORChain events that THORNode emitted inside a scheduled contract execution (at the end of a block,
-- since 2026-05-12) and Midgard did not record: it records only the transfers inside an execution. Midgard
-- keeps the execution's full event list in wasm_contracts_msg.events, so they are taken from there. Only
-- the event types Midgard has a table for and that occur there: reserve, limit_swap and bond.
select
    msgs.event_id,
    msgs.block_timestamp,
    events.event->>'type' as event_type,
    events.event_index,
    attrs.attrs
from {{ source('midgard', 'wasm_contracts_msg') }} as msgs
cross join lateral jsonb_array_elements(msgs.events) with ordinality as events (event, event_index)
cross join lateral (
    select jsonb_object_agg(attr->>'key', attr->>'value') as attrs
    from jsonb_array_elements(events.event->'attributes') as attr
) as attrs
where msgs.msg_type = 'scheduled_execution'
    and events.event->>'type' in ('reserve', 'limit_swap', 'bond')
    and msgs.block_timestamp <= {{ run_end_ns() }}
{%- if is_incremental() %}
    and msgs.block_timestamp > (select coalesce(max(block_timestamp), 0) from {{ this }})
{%- endif %}
