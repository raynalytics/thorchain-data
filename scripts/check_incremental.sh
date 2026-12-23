#!/usr/bin/env bash
# Checks that incremental runs give exactly the tables a full rebuild gives, on the sample data, also when
# blocks arrive in the middle of a run.
#
#   1. Copies an empty Midgard database to a sample database and loads sample_data/stage_1.sql.
#   2. Builds and tests everything from scratch.
#   3. Loads sample_data/stage_2.sql (later blocks, in which streaming swaps SPR and SFL finish, SFL
#      with no new leg) and builds and tests again, incrementally.
#   4. Loads block 105 (sample_data/new_block.sql) and runs dbt in three parts, with block 106 arriving
#      after core.blocks is built and block 107 after the prices: every table must stop at block 105, with
#      its USD values. The next run takes in blocks 106 and 107.
#   5. Keeps a copy of the core and daily tables, rebuilds everything from scratch, tests again and
#      compares every table row for row with the copy.
#   6. Adds block 108, then leaves the tables as runs did before run_end_block(): rows of the last days without
#      their USD values, and rows of block 108, which core.blocks and core.rune_price do not have yet. Repairs
#      them with reprocess_from (from a day in the middle of streaming swap SPR) and compares.
#   7. Adds block 109 with a normal run, rebuilds everything from scratch and compares again.
#
# Settings (environment variables):
#   DBT_TARGET           dbt target pointing at SAMPLE_DB (default: sample)
#   SAMPLE_DB            database to create and fill (default: midgard_sample); it is dropped and
#                        recreated, and dropped again at the end unless KEEP_SAMPLE_DB=1
#   SAMPLE_DB_OWNER      role to own SAMPLE_DB, so dbt can create its schemas there (default: the PSQL user)
#   MIDGARD_TEMPLATE_DB  empty Midgard database to copy (default: midgard_latest)
#   PSQL                 psql command, run as a role that may create databases (default: psql)
#   DBT                  dbt command (default: dbt)
#
# On the THORChain data server, `sudo thorchain-server check-incremental [REF]` sets all of these up and
# runs this script on a temporary checkout of REF (a branch, tag or commit).
set -euo pipefail
cd "$(dirname "$0")/.."

PSQL=${PSQL:-psql}
DBT=${DBT:-dbt}
TARGET=${DBT_TARGET:-sample}
DB=${SAMPLE_DB:-midgard_sample}
TEMPLATE=${MIDGARD_TEMPLATE_DB:-midgard_latest}

sql() { $PSQL -v ON_ERROR_STOP=1 -q -d "$1"; }
value() { echo "$2" | $PSQL -v ON_ERROR_STOP=1 -At -d "$1"; }

# load FILE [PSQL OPTIONS]
load() {
    local file=$1
    shift
    $PSQL -v ON_ERROR_STOP=1 -q -d "$DB" "$@" < "$file"
    # Midgard's own daily aggregates, which the swaps_match_midgard test compares against
    for aggregate in swaps_5min swaps_hour swaps_day; do
        echo "call refresh_continuous_aggregate('midgard_agg.$aggregate', null, null);" | sql "$DB"
    done
}

expect() {
    local actual
    actual=$(value "$DB" "$1")
    if [ "$actual" != "$2" ]; then
        echo "FAIL: $1 returned '$actual', expected '$2'" >&2
        exit 1
    fi
}

printf 'drop database if exists %s with (force);\ncreate database %s template %s%s;\n' "$DB" "$DB" "$TEMPLATE" \
    "${SAMPLE_DB_OWNER:+ owner $SAMPLE_DB_OWNER}" | sql postgres

echo "== Stage 1: full build"
load sample_data/stage_1.sql
$DBT build --target "$TARGET" --full-refresh
expect "select status || ' ' || streaming_count from core.swaps where tx_id = 'SPR'" "in_progress 2"
expect "select status || ' ' || streaming_count from core.swaps where tx_id = 'SFL'" "in_progress 1"

echo "== Stage 2: incremental build"
load sample_data/stage_2.sql
$DBT build --target "$TARGET"
expect "select status || ' ' || streaming_count from core.swaps where tx_id = 'SPR'" "completed 4"
expect "select status || ' ' || streaming_count from core.swaps where tx_id = 'SFL'" "partly_refunded 2"

echo "== Stage 3: blocks arriving in the middle of a run"
load sample_data/new_block.sql -v h=105 -v t='2026-01-04 12:00:00+00'
$DBT build --target "$TARGET" --select core__blocks
load sample_data/new_block.sql -v h=106 -v t='2026-01-04 18:00:00+00'
$DBT build --target "$TARGET" --select core__rune_price core__pool_depths
load sample_data/new_block.sql -v h=107 -v t='2026-01-05 06:00:00+00'
$DBT build --target "$TARGET" --exclude core__blocks core__rune_price core__pool_depths
for table in blocks rune_price pool_depths swap_legs affiliate_fees affiliate_payouts liquidity_actions earnings node_status_changes; do
    expect "select max(block_height) from core.$table" 105
done
expect "select max(end_block_height) from core.swaps" 105
expect "select status || ' ' || streaming_count from core.swaps where tx_id = 'MID'" "in_progress 1"
for table in affiliates chains network pools swappers transfers; do
    expect "select max(day) from daily.$table" 2026-01-04
done
expect "select sum(transfers) from daily.transfers where day = '2026-01-04'" 1
expect "select active_nodes from daily.network where day = '2026-01-04'" 3
expect "select status || ' ' || liquidity_providers from daily.pools where day = '2026-01-04' and pool = 'BTC.BTC'" "Available 2"
expect "select liquidity_providers from daily.pools where day = '2026-01-04' and pool = 'ETH.ETH'" 5
expect "select total_value_bonded_e8 from daily.network where day = '2026-01-04'" 300200000000000
$DBT build --target "$TARGET"
expect "select max(block_height) from core.swap_legs" 107
expect "select status || ' ' || streaming_count from core.swaps where tx_id = 'MID'" "completed 3"

tables=$(value "$DB" "select table_schema || '.' || table_name from information_schema.tables
    where table_schema in ('core', 'daily') and table_type = 'BASE TABLE'
        and table_name <> 'dbt_runs' order by 1")  # dbt_runs logs each run, so it differs by design
failed=0
# Copies every table to incremental_result.
keep_copy() {
    local table
    {
        echo "drop schema if exists incremental_result cascade; create schema incremental_result;"
        for table in $tables; do
            echo "create table incremental_result.${table/./__} as table $table;"
        done
    } | sql "$DB"
}

# Compares every table with its copy in incremental_result.
compare() {
    local table differences rows
    for table in $tables; do
        differences=$(value "$DB" "select
            (select count(*) from (table incremental_result.${table/./__} except all table $table) as only_copy)
            + (select count(*) from (table $table except all table incremental_result.${table/./__}) as only_now)")
        rows=$(value "$DB" "select count(*) from $table")
        if [ "$differences" != "0" ]; then
            echo "DIFFERENT  $table ($differences rows differ)"
            failed=1
        else
            echo "identical  $table ($rows rows)"
        fi
    done
}

echo "== Full rebuild"
keep_copy
$DBT build --target "$TARGET" --full-refresh
echo "== Comparing incremental and full tables"
compare

echo "== Repair with reprocess_from"
load sample_data/new_block.sql -v h=108 -v t='2026-01-05 12:00:00+00'
$DBT build --target "$TARGET"
keep_copy
sql "$DB" <<'SQL'
delete from core.blocks where block_height = 108;
delete from core.rune_price where block_height = 108;
delete from core.earnings where block_height = 108;
update core.pool_depths set asset_price_usd = null where day >= '2026-01-04';
update core.swap_legs set rune_price_usd = null, asset_price_usd = null, from_amount_usd = null, to_amount_usd = null,
    liquidity_fee_usd = null, swap_volume_usd = null where day >= '2026-01-04';
update core.affiliate_fees set affiliate_fee_usd = null where day >= '2026-01-04';
update core.affiliate_payouts set rune_amount_usd = null where day >= '2026-01-04';
update core.liquidity_actions set rune_amount_usd = null, asset_amount_usd = null, total_value_usd = null where day >= '2026-01-04';
update core.swaps set user_volume_usd = null, swap_volume_usd = null where end_block_time >= '2026-01-04';
update daily.network set user_volume_usd = 0, swap_volume_usd = 0 where day >= '2026-01-03';
update daily.pools set swap_volume_usd = 0, rune_added_usd = 0 where day >= '2026-01-03';
update daily.affiliates set user_volume_usd = 0, affiliate_fee_usd = 0 where day >= '2026-01-03';
update daily.chains set swap_volume_usd = 0 where day >= '2026-01-04';
update daily.swappers set swap_volume_usd = 0 where day >= '2026-01-04';
SQL
# core__blocks and core__rune_price belong in every repair: without them it stops at the old newest block, and
# the rows past it keep no USD value for good.
$DBT run --target "$TARGET" --vars '{reprocess_from: 2026-01-04}' --select core__blocks core__rune_price \
    core__pool_depths core__swap_legs core__affiliate_fees core__affiliate_payouts core__liquidity_actions \
    core__earnings core__swaps daily__affiliates daily__chains daily__network daily__pools daily__swappers
$DBT test --target "$TARGET" --select usd_values_present usd_values_present_all_history
echo "== Comparing repaired tables with those before the damage"
compare

echo "== Normal run after the repair"
load sample_data/new_block.sql -v h=109 -v t='2026-01-05 18:00:00+00'
$DBT build --target "$TARGET"
expect "select max(block_height) from core.swap_legs" 109
keep_copy
$DBT build --target "$TARGET" --full-refresh
echo "== Comparing repaired and full tables"
compare

if [ "${KEEP_SAMPLE_DB:-0}" != "1" ]; then
    echo "drop database $DB with (force);" | sql postgres
fi
exit $failed
