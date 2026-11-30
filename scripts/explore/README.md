# Exploration scripts (Phase 1)

Read-only scripts used to reverse-engineer the original workbook for
`docs/original-system.md`. They print to stdout only and never write files.

Privacy guard (`pii.py`):
- Columns whose headers look like personal data are never printed.
- Emails, phone numbers, UENs and the PayNow payee name are redacted inside formulas.
- Google Sheets `DUMMYFUNCTION(...)` cached fallback values (which can contain
  customer data) are stripped before printing.

Usage (the workbook lives in the git-ignored `private/` folder):

    cd scripts/explore
    python3 01_tabs.py "../../private/ATAS BUTTER MASTER.xlsx"
    MAXLEN=500 python3 02_formulas.py "../../private/ATAS BUTTER MASTER.xlsx" "Orders (Q2 + Q3)"
    python3 05_aggregates.py "../../private/ATAS BUTTER MASTER.xlsx"

| Script | Output |
|---|---|
| 01_tabs.py | Tabs, dimensions, formula counts, header rows |
| 02_formulas.py | Distinct formula patterns per column (row refs made relative) |
| 03_dump_small.py | Cell dump for small config/aggregate tabs (Order Dates, Postcode, Dashboards) |
| 04_cell.py | Specific cells' formulas (literal values withheld) |
| 05_aggregates.py | Per-tab status/revenue/mix/promo aggregates |
| 06_checks.py | Payment vs total, cross-tab ID overlap |
| 07_misc.py | Promo table, gift box, Shopify raw, misc tab counts |
| 08_rules.py | Rule verification against cached values |
| 09_capacity.py | Slabs per date vs capacity |
| 10_shopify_prices.py | SKU unit prices from single-item Shopify orders |
