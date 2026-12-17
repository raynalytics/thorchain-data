{#-
    core.dbt_runs: one row per `dbt build` or `dbt run`, written when the run ends (on-run-end in
    dbt_project.yml), so readers can tell when fresh data is in place. `selector` is empty for a run of the
    whole project (the hourly run); `failures` counts models and tests that ended in an error or failure.
    `last_block_height` and `last_block_time` are the newest block in core.blocks once the run ended.
-#}
{% macro record_dbt_run(results) %}
    {%- if execute and flags.WHICH in ('build', 'run') %}
        {%- set failures = results | selectattr('status', 'in', ['error', 'fail', 'runtime error']) | list | length %}
        {%- set models = results | selectattr('node.resource_type', 'equalto', 'model') | list | length %}
        {%- set selected = (invocation_args_dict.get('select') or []) | join(' ') %}
        create table if not exists core.dbt_runs (
            invocation_id text primary key,
            command text not null,
            selector text,
            started_at timestamptz not null,
            finished_at timestamptz not null,
            models integer not null,
            failures integer not null,
            last_block_height bigint,
            last_block_time timestamptz
        );
        insert into core.dbt_runs
        select
            '{{ invocation_id }}',
            '{{ flags.WHICH }}',
            {{ "'" ~ (selected | replace("'", "''")) ~ "'" if selected else 'null' }},
            '{{ run_started_at.isoformat() }}'::timestamptz,
            now(),
            {{ models }},
            {{ failures }},
            last_block.block_height,
            last_block.block_time
        from (select 1) as one
        left join lateral (
            select block_height, block_time from core.blocks order by block_height desc limit 1
        ) as last_block on true
        on conflict (invocation_id) do nothing
    {%- else %}
        select 1
    {%- endif %}
{% endmacro %}
