{% docs legacy__loan_opens %}
One row per loan opened (a `loan_open` event).

- Lending is retired: history only, the last loan was opened on 2024-09-05.
- Repayments are in `legacy.loan_repayments`; `owner_address` and `collateral_asset` link the two.
- Debt is in TOR, a USD value. The view reads Midgard's table directly.
{% enddocs %}

{% docs legacy__loan_repayments %}
One row per loan repayment (a `loan_repayment` event).

- Lending is retired: history only, the last repayment was on 2025-01-24.
- Loans opened are in `legacy.loan_opens`; `owner_address` and `collateral_asset` link the two.
- Debt is in TOR, a USD value. The view reads Midgard's table directly.
{% enddocs %}

{% docs legacy__yggdrasil_fundings %}
One row per funding of a Yggdrasil vault by an Asgard vault (an `asgard_fund_yggdrasil` event).

- Yggdrasil vaults are retired: history only, the last funding was on 2023-06-29.
- The view reads Midgard's table directly.
{% enddocs %}
