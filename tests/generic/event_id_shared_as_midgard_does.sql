{#- Fails for each event_id that several rows share in a way Midgard does not share ids. Midgard
    numbers an event by its block, where in the block it is and its index there (see the event_id doc),
    and gives several rows one id in only these cases, which `shared_by` lists for a model:
    - message: each message of a transaction with several messages is recorded under the
      transaction's id (sends, failed deposits, contract messages), so the rows share one tx_id;
    - correction: the events Midgard adds itself, to correct old THORNode bugs, are recorded after the
      block's last end-block event under one end-block id;
    - coin: a transfer of several coins is recorded as one row per coin, so the rows differ in asset;
    - scheduled: the transfers a scheduled contract execution makes at the end of a block are recorded under
      the execution's end-block id.
    Outside the message and scheduled cases, rows identical in every column fail: a row loaded twice or a
    join that fans out is a real duplicate. A transaction can hold identical messages and a contract can make
    identical transfers, so there they pass. -#}
{% test event_id_shared_as_midgard_does(model, column_name, shared_by=[]) %}
with repeated_ids as (
    select {{ column_name }} as event_id
    from {{ model }}
    group by {{ column_name }}
    having count(*) > 1
),

repeated as (
    select
        rows.{{ column_name }} as event_id,
        count(*) as row_count,
        count(distinct to_jsonb(rows)) as distinct_rows
        {%- if 'message' in shared_by %},
        count(distinct rows.tx_id) as tx_count
        {%- endif %}
        {%- if 'coin' in shared_by %},
        count(distinct rows.asset) as asset_count
        {%- endif %}
    from {{ model }} as rows
    inner join repeated_ids
        on repeated_ids.event_id = rows.{{ column_name }}
    group by rows.{{ column_name }}
)

select *
from repeated
where not (
    false
    {%- if 'message' in shared_by %}
    -- A transaction's id (the digit after the height is 1 to 8) on rows of one transaction. Its
    -- messages can be identical: a transaction can send the same coins to the same address twice.
    or ((event_id / 1000000000) % 10 between 1 and 8 and tx_count = 1)
    {%- endif %}
    {%- if 'correction' in shared_by %}
    -- An end-block id (the digit after the height is 9) on rows that differ.
    or ((event_id / 1000000000) % 10 = 9 and distinct_rows = row_count)
    {%- endif %}
    {%- if 'coin' in shared_by %}
    -- One row per coin.
    or (asset_count = row_count and distinct_rows = row_count)
    {%- endif %}
    {%- if 'scheduled' in shared_by %}
    -- An end-block id (the digit after the height is 9): a scheduled execution's transfers.
    or (event_id / 1000000000) % 10 = 9
    {%- endif %}
)
{% endtest %}
