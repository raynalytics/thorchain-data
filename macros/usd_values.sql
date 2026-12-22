{#- Rows of the core tables that have no USD value although core.rune_price has a price for their block, from
    block `since_block` (a SQL expression) on: one row per table and block, with the number of rows. For
    tests/usd_values_present*.sql. Rows that have no value for another reason (an asset with no pool price,
    a fee with no RUNE amount) are left out. -#}
{% macro rows_without_usd_value(since_block='0') -%}
    {%- set checks = {
        'core__pool_depths': 'rows.asset_price is not null and rows.asset_price_usd is null',
        'core__swap_legs': 'rows.rune_price_usd is null or rows.asset_price_usd is null or rows.from_amount_usd is null'
            ~ ' or rows.to_amount_usd is null or rows.liquidity_fee_usd is null or rows.swap_volume_usd is null',
        'core__swaps': 'rows.user_volume_usd is null or rows.swap_volume_usd is null',
        'core__affiliate_fees': 'rows.affiliate_fee_e8 is not null and rows.affiliate_fee_usd is null',
        'core__affiliate_payouts': 'rows.rune_amount_e8 is not null and rows.rune_amount_usd is null',
        'core__liquidity_actions': 'rows.rune_amount_e8 is not null and rows.rune_amount_usd is null',
        'core__earnings': 'rows.rune_price_usd is null or rows.earnings_usd is null',
    } -%}
    {%- for model, missing in checks.items() %}
    select '{{ model | replace('__', '.') }}' as table_name, rows.block_height, count(*) as rows_without_usd_value
    from {{ ref(model) }} as rows
    inner join {{ ref('core__rune_price') }} as prices
        on prices.block_height = rows.block_height
    where rows.block_height >= {{ since_block }}
        and prices.rune_price_usd is not null
        and ({{ missing }})
    group by rows.block_height
    {% if not loop.last %}
    union all
    {% endif %}
    {%- endfor %}
{%- endmacro %}
