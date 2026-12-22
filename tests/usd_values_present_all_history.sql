-- usd_values_present for every row ever: scans the largest tables, so it runs in the daily checks.
{{ config(tags=['heavy']) }}
{{ rows_without_usd_value() }}
