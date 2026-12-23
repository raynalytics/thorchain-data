{#- Helpers for incremental models. Each model keeps its own high-water mark (the highest block it
    holds) and reads Midgard rows after it by the raw block_timestamp, which Midgard's tables are
    partitioned and indexed on.

    Midgard keeps indexing while dbt runs, so every model also stops at the same block, run_end_block().
    Without it, a model built later in the run would read blocks that arrived after core.rune_price was
    built, find no price for them, and never read them again. -#}

{#- First value of a query, run at compile time. -#}
{% macro scalar(query) -%}
    {%- if not execute -%}
        {{- return(none) -}}
    {%- endif -%}
    {%- set result = run_query(query) -%}
    {{- return(result.columns[0].values()[0]) -}}
{%- endmacro %}

{#- Last block of the run: the newest in core.blocks, which is built before every other table. No model reads
    past it; the blocks after it are for the next run. -#}
{% macro run_end_block() -%}
    {{- return(scalar('select coalesce(max(block_height), -1) from ' ~ ref('core__blocks'))) -}}
{%- endmacro %}

{#- Midgard nanosecond timestamp of the last block of the run. -#}
{% macro run_end_ns() -%}
    {{- return(block_timestamp_ns(run_end_block())) -}}
{%- endmacro %}

{#- Highest block height in the model's existing table, or -1 when it is empty.

    To build recent days again (after a bug, say), run dbt with `--vars '{reprocess_from: 2026-12-15}'`: the
    models then act as if they ended just before that UTC day, and replace their rows from there on. Each
    table changes in one transaction, so queries keep working and never see a gap. With --select, always
    include core__blocks and core__rune_price: otherwise the run ends at the old newest block, and rows a
    table already holds past it are not replaced. -#}
{% macro high_water_block(column='block_height') -%}
    {%- set highest = scalar('select coalesce(max(' ~ column ~ '), -1) from ' ~ this) -%}
    {%- if var('reprocess_from', none) is none or not execute -%}
        {{- return(highest) -}}
    {%- endif -%}
    {{- return(scalar(
        'select least(' ~ highest ~ ', (select coalesce(max(height), -1) from ' ~ source('midgard', 'block_log')
        ~ ' where timestamp < ' ~ day_start_ns("date '" ~ var('reprocess_from') ~ "'") ~ '))'
    )) -}}
{%- endmacro %}

{#- Midgard nanosecond timestamp of a block (of the highest block at or below it), or -1. -#}
{% macro block_timestamp_ns(height) -%}
    {{- return(scalar("select coalesce(max(timestamp), -1) from " ~ source('midgard', 'block_log') ~ " where height <= " ~ height)) -}}
{%- endmacro %}

{#- A Midgard table up to the last block of the run, limited to rows matching a condition on its own
    columns, e.g. block_timestamp. -#}
{% macro midgard_rows(table, condition='true') -%}
    (
        select * from {{ source('midgard', table) }}
        where {{ condition }}
            and block_timestamp <= {{ run_end_ns() }}
    ) as {{ table }}
{%- endmacro %}

{#- Last day the model's table holds (which may have been partial), or the reprocess_from day if that is
    earlier (see high_water_block); none for an empty table. -#}
{% macro last_day_held() -%}
    {%- set last_day = scalar('select max(day) from ' ~ this) -%}
    {%- if last_day is none or var('reprocess_from', none) is none -%}
        {{- return(last_day) -}}
    {%- endif -%}
    {{- return(scalar("select least(date '" ~ last_day ~ "', date '" ~ var('reprocess_from') ~ "')")) -}}
{%- endmacro %}

{#- First day a daily model recomputes: last_day_held(), or the start day of any swap that has
    gained legs since then (streaming swaps run over several days).
    For an empty table, the first indexed day. -#}
{% macro daily_start_day() -%}
    {%- set last_day = last_day_held() -%}
    {%- if last_day is none -%}
        {{- return(scalar('select coalesce(min(day), current_date) from ' ~ ref('core__blocks'))) -}}
    {%- endif -%}
    {{- return(scalar(
        "select least(date '" ~ last_day ~ "', (select min(day) from " ~ ref('core__swaps')
        ~ " where end_block_height >= (select min(block_height) from " ~ ref('core__blocks')
        ~ " where day >= date '" ~ last_day ~ "')))"
    )) -}}
{%- endmacro %}

{#- First block on or after a day (a SQL expression). -#}
{% macro first_block_of(day_expression) -%}
    (select coalesce(min(block_height), 9223372036854775807) from {{ ref('core__blocks') }} where day >= {{ day_expression }})
{%- endmacro %}

{#- Midgard nanosecond timestamp of the start of a UTC day (a SQL expression). -#}
{% macro day_start_ns(day_expression) -%}
    (extract(epoch from ({{ day_expression }})::timestamp) * 1000000000)::bigint
{%- endmacro %}
