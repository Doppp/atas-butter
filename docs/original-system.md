# The original Atas Butter operations system (2022–2024)

This document reverse-engineers the Google Sheets workbook that ran Atas Butter's
order operations. It is the basis for the 2026 rebuild.

**How it was produced.** The workbook export was read by the scripts in
`scripts/explore/`. They print headers, formulas, row counts and aggregates only.
Any column that could hold personal data (names, emails, phones, addresses, free
text) is never printed. Emails, phone numbers, the PayNow UEN and the payee name
are redacted inside formulas. Google Sheets embeds cached results inside
`DUMMYFUNCTION(...)` formulas, and those results can contain customer data, so
the scripts strip them. Nothing in this document comes from an individual
customer record.

**Legend.** Statements are read directly from formulas or cached values unless
marked **(assumption)**, which means inferred and needing confirmation.

---

## 1. Corrections to the initial readback

| Readback | What the workbook actually shows |
|---|---|
| File `private/atas-butter-2023.xlsx` | The file is `private/ATAS BUTTER MASTER.xlsx`. |
| ~35 tabs | **36 tabs**: 16 visible, 20 hidden. |
| Form responses span Mar–Aug 2023 | True overall. But **all 417 "Boutiques" responses are timestamped March 2023.** They were taken in one burst and scheduled across 13 delivery dates (31 Mar–30 Jun). The reminder email thanks customers "for coming down to visit us at Boutiques", so this was an event pre-order **(assumption: a Boutiques fair pop-up)**. |
| Shopify era ~312 orders, AT-1001+ | **311 dated orders, AT-1001…AT-1312.** "Shopify Raw Data" has 312 rows; one has no delivery date. Rows 3–314 of "Orders from 1 Sept (New)" are **pasted values, not formulas**. The formula rows below them are a dead copy of the old template and evaluate to `#REF!`. |
| Pricing: $8/$10, then bundles $38/$68/$98/$120 | There were **four** form-era schemes (§3.1). The Boutiques tab used **$36/$64/$120** for 3/6/12 slabs, with no 9-slab tier. Its first 26 rows used per-slab pricing. The Last Minute form sold one fixed 6-slab pack. |
| Delivery fee: free over $119, else postcode tiers | That is the formula. But **in the forms era the fee was never added to what the customer paid.** For 100% of paid rows, PAYMENT equals the total without delivery (§5, B1). The Shopify era used different fees: **$11 (Aug–Nov 2023), then $15**, free above about $120. The Postcode tab was not used. |
| Promo: lookup by code + email, usage cap → Valid/Expired | There are **two** promo mechanisms: an email whitelist, and public codes hardcoded into the formulas. **The usage cap never fired**: every whitelist row is "Valid" (§5, B3–B5). The Shopify era ignored the Promo tab; Shopify applied discounts itself. |
| Gift box: $45/box, $15 delivery, free for 3+ | Confirmed: `IF(Pickup,0,IF(boxes>2,0,15)) + boxes×45`. The campaign had 221 orders, 401 online boxes and $18,275 revenue. It also had a **cumulative** box cap per delivery date (125/250/375/475/500). |
| "Combined Orders" = QUERY union of the new-era tabs | Confirmed: `Orders from 1 Sept (New)` ∪ `Manual Orders (New)` ∪ `B2B (New)`. Old-era tabs are not included. |
| Reminder tabs | **"Reminders Zapier (Q2 + Q3)" actually reads "Orders from 1 Sept (New)"**, the Shopify era, despite its name. Manual and B2B orders therefore never got Zapier reminders. |
| "Dashboard" (Q2), "Dasbboard v2" (Q3) | v1 covers the Q2 **and** Q3 form-era dates. v2 covers Shopify-era Q3, Q4 2023 and Q1 2024. **"Retail Revenue" in v2 is typed-in numbers, not formulas.** |
| CR, PP, TP, OF, Bag, ABB unknown | The Shopify item names suggest: CR = OB Finest gluten-free wafer crackers, PP = Party Pack ($60), TP = Taster Pack ($35), OF = Our Faves ($20), Bag = Atas Butter carrier bag, ABB = Atas Butter Box of three 50g slabs ($50) **(assumption: needs confirmation, see §9)**. |

---

## 2. Tab map

### 2.1 Order intake: Google Forms era (orders Mar–Aug 2023, deliveries 31 Mar–29 Sep 2023)

| Tab | Vis. | Purpose | Inputs | Outputs / consumers |
|---|---|---|---|---|
| Order Responses (Boutiques) | hidden | Raw form responses: 417 rows, all March 2023. Seven flavours at $10/50g each, plus a buttermilk interest question. | Google Form | Orders (Boutiques) |
| Orders (Boutiques) | visible | Turns responses into orders: ID, slabs, price, promo, delivery fee, confirmation and reminder HTML. | Responses, Promo, Postcode | Order Dates, Dashboard, WhatsApp, Reminders Zapier (Boutiques) |
| Order Responses (Q2 + Q3) | hidden | Raw responses: 529 rows, Mar–Aug 2023. The customer picks a bundle size (3/6/9/12), then one dropdown per slab ("Butter 1…12"), plus buttermilk litres. | Google Form | Orders (Q2 + Q3), Promo (usage count) |
| Orders (Q2 + Q3) | visible | Counts each flavour across the dropdowns, then computes bundle price, promo, delivery fee and email HTML. | Responses, Promo, Postcode | Order Dates, Dashboard, Zapier Orders |
| Last Minute Responses (Q2 + Q3) | hidden | Raw responses: 35 rows, May–Jun 2023. No flavour choice. | Google Form | Last Minute Orders |
| Last Minute Orders (Q2 + Q3) | visible | A fixed 6-slab pack, one each of the six non-plain flavours, at $68. ID `ATB-LM{n}`. | Responses, Postcode | Dashboard, Zapier Last Min Orders. **Not** counted in Order Dates. |
| Manual Orders (Old) | visible | Orders typed in by hand: 68 rows, `ATB-M23…90`. Flat $10 per slab or litre. Some totals are hardcoded (e.g. `=1234-0.6`). | Manual | Order Dates, Dashboard |
| B2B (Old) | visible | Wholesale orders: 16 rows, `INV-1…19`. Flat $10 per unit. | Manual | Order Dates, Dashboard (B2B revenue) |
| Zapier Orders / Zapier Last Min Orders | hidden | `FILTER` copies of the order tabs that Zapier watched to send confirmation emails. | Orders tabs | Zapier (external) |
| Reminders Zapier (Boutiques) / (…Last Min…) | hidden | `FILTER(orders, date = B1, status = "Paid")`. B1 is set by hand to the next delivery date. | Orders tabs | Zapier reminder emails |
| WhatsApp | hidden | One click-to-chat link per Boutiques order, prefilled with an order-verification message (417 rows). | Copy of Orders (Boutiques) | Manual WhatsApp sends |

### 2.2 Order intake: Shopify era (deliveries 25 Aug 2023–19 Jan 2024)

| Tab | Vis. | Purpose | Inputs | Outputs / consumers |
|---|---|---|---|---|
| Shopify Raw Data | visible | Order export: 312 rows. Item names and quantities as comma-separated strings, discount code, delivery fee, subtotal and final price. Slot string such as `2023-09-08,14:00-19:00,localDelivery-…`. | Shopify → Zapier | Source for "Orders from 1 Sept" **(assumption: transformed by a Zapier step)** |
| Orders from 1 Sept (New) | visible | One column per SKU: 7 flavours × 50g/25g, BM, CR, PP, TP, OF, Bag, ABB, and **73 ABB combination columns** (`ABB KB/SA/SM`, …). Then Total Promo, Delivery, Total, Mail Merge, Reminder Email. 311 orders. | Values | Combined Orders, Dasbboard v2, Reminders Zapier (Q2 + Q3) |
| Manual Orders (New) | visible | Same layout as above: 5 orders (`ATB-M92…95`, one `INV-22`). | Manual | Combined Orders, Dasbboard v2 |
| B2B (New) | visible | Same layout: 10 orders, `INV-20…31`. | Manual | Combined Orders, Dasbboard v2 |
| Combined Orders | visible | `QUERY` union of the three tabs above, plus a compact `"2KB 1SM 3CR"` order string per row. | 3 tabs | Mail Merge, OLD Mail Merge |
| Mail Merge / OLD Mail Merge | vis./hidden | `SORT(FILTER(Combined, date = B1, status = "Paid"))`. A per-date packing and delivery list with per-SKU column totals. Each tab is reused by changing B1. | Combined Orders | Courier / packing (manual) |
| Reminders Zapier (Q2 + Q3) | visible | Misnamed: filters **Orders from 1 Sept (New)** for date = B1 and Paid. | Orders from 1 Sept | Zapier reminder emails |

### 2.3 Gift box campaign (orders Nov 2023, deliveries 1–29 Dec 2023)

| Tab | Vis. | Purpose | Inputs | Outputs |
|---|---|---|---|---|
| Boutiques Gift Box | visible | 221 orders (500 pre-numbered rows; 279 empty). Up to 6 boxes × 3 slabs, buyer **and** recipient details, $45 per box. Summary block (rows 503–515): per-date boxes vs a cumulative cap. | Form/Zapier **(assumption)** | Zapier tabs, BFSTGE23 (Data) |
| Zapier (Boutiques Gift Box Orde… | hidden | `FILTER(gift box, order date = B1)`, used for confirmation emails. | Gift box | Zapier |
| Reminders Zapier (Boutiques Gif… | hidden | `FILTER(gift box, delivery date = B1)`, used for reminders. The reminder includes promo code BFSTGE23 (10% off the next online order). | Gift box | Zapier |
| BFSTGE23 (Data) | hidden | **One row per box** (400 rows, `AT-BFS23-n`) with a per-recipient address and a delivery/pickup slot. Its flavour totals match the gift box tab to within 1–2 slabs. | Gift box (flattened) | Packing / mail merge |

### 2.4 Business logic and configuration

| Tab | Vis. | Purpose |
|---|---|---|
| Order Dates | visible | Column B is the master list of form-era dates. Column C is the slabs ordered (SUMIFS over 4 tabs). Column D is Max Order. Column A, `IF(C<D, date, "")`, is the list of open dates fed to the form. Column F is the Shopify-era date list, with no capacity logic. |
| Postcode | hidden | Delivery-fee tiers by postcode prefix: $12 for 13 two-digit prefixes, $18 for 8 three-digit prefixes, $24 for 2 three-digit prefixes. Anything else is $8. |
| Promo | hidden | Columns J:M are the code table (code, discount, email text, max count). Columns A:G are the whitelist: one row per (code, email), with a lookup, a usage count and Valid/Expired. 474 whitelist rows. |

### 2.5 Reporting

| Tab | Vis. | Purpose |
|---|---|---|
| Dashboard | visible | One row per form-era delivery date: orders, paid orders, buttermilk, slabs per flavour, ordered, UCE (unpaid/cancelled/expired) and paid slabs, unpaid $, cancelled $, D2C $ and B2B $. Q2 and Q3 sections. |
| Dasbboard v2 | visible | One row per Shopify-era slot: paid orders, units per SKU (incl. 25g as `US2`…), D2C $, B2B $, **Retail $ (typed in)** and refunded/cancelled $. Q3, Q4 2023 and Q1 2024 sections. |

### 2.6 Other and obsolete

| Tab | Vis. | Purpose |
|---|---|---|
| Tasting Feedback Form Responses | hidden | 39 free-text feedback responses. Feeds the 5TASTING whitelist **(assumption)**. |
| Emails / Emails 2 | hidden | Email lists (1,340 and 1,474 rows) with a duplicate check, probably for a newsletter or promo whitelist **(assumption)**. |
| Waitlist(kiv delete) | hidden | `IMPORTRANGE` from an external waitlist form (34 rows). "Ordered/Expiry" = `Yes` if the person ordered, else open date + 5 days. It references a sheet that no longer exists. |
| Orders(kiv delete) | hidden | Earliest prototype: 41 orders with a pickup option and a Paid column, without IDs or formulas **(assumption: late-2022 trial)**. |

### 2.7 Dependency diagram

```mermaid
flowchart LR
  subgraph Forms["Google Forms era (Mar–Aug 2023)"]
    GF1[/Form: Boutiques/] --> RB[Order Responses<br/>Boutiques]
    GF2[/Form: Q2+Q3/] --> RQ[Order Responses<br/>Q2+Q3]
    GF3[/Form: Last Minute/] --> RL[Last Minute<br/>Responses]
    RB --> OB[Orders<br/>Boutiques]
    RQ --> OQ[Orders<br/>Q2+Q3]
    RL --> OL[Last Minute<br/>Orders]
    MO[Manual Orders Old]
    BO[B2B Old]
  end
  subgraph Config
    PC[(Postcode)]
    PR[(Promo)]
    OD[(Order Dates)]
  end
  PC --> OB & OQ & OL
  PR --> OB & OQ & OL
  RQ -. usage count .-> PR
  OB & OQ & MO & BO -- slabs per date --> OD
  OD -- open dates --> GF1 & GF2
  OB & OQ & OL & MO & BO --> D1[Dashboard v1]
  OD --> D1
  OB --> WA[WhatsApp links]
  OQ --> ZO[Zapier Orders]
  OL --> ZL[Zapier Last Min]
  OB --> RZB[Reminders Zapier<br/>Boutiques]
  OL --> RZL[Reminders Zapier<br/>Last Min]

  subgraph Shopify["Shopify era (Aug 2023–Jan 2024)"]
    SH[/Shopify/] --> SR[Shopify Raw Data]
    SR -. Zapier transform .-> ON[Orders from 1 Sept]
    MN[Manual Orders New]
    BN[B2B New]
    ON & MN & BN --> CO[Combined Orders]
    CO --> MM[Mail Merge /<br/>OLD Mail Merge]
    ON --> RZQ[Reminders Zapier<br/>'Q2+Q3']
  end
  OD -- date list F --> D2[Dasbboard v2]
  ON & MN & BN --> D2

  subgraph Gift["Gift box (Nov–Dec 2023)"]
    GB[Boutiques Gift Box] --> ZG[Zapier Gift Box]
    GB --> RZG[Reminders Zapier<br/>Gift Box]
    GB -. flattened per box .-> BF[BFSTGE23 Data]
  end

  ZO & ZL & RZB & RZL & RZQ & ZG & RZG --> ZAP{{Zapier: confirmation<br/>& reminder emails}}
```

---

## 3. Business rules (plain English, exact numbers)

### 3.1 Pricing

| Scheme | Where | Rule |
|---|---|---|
| P1: per slab | Orders (Boutiques), first 26 rows | Unsalted and Salted cost **$8**; Smoked, Kombu, Mala, Yuzu and Gula Melaka cost **$10**. Buttermilk is **$10/L**. |
| P2: Boutiques bundles | Orders (Boutiques), rows 29+ | 3 slabs = **$36**, 6 = **$64**, 12 = **$120**, plus buttermilk × $10. Any other count returns the text `"error"`. |
| P3: Q2+Q3 bundles | Orders (Q2 + Q3), Last Minute, and the dead template rows of the Shopify tab | 3 = **$38**, 6 = **$68**, 9 = **$98**, 12 = **$120**, plus buttermilk × $10/L. Any other count returns `FALSE` (= $0). |
| P4: Last Minute pack | Last Minute Orders | A fixed 6-slab pack (Salted, Smoked, Kombu, Mala, Yuzu, Gula Melaka) at **$68** (31 of 35 orders observed). |
| P5: manual / B2B (old) | Manual Orders (Old), B2B (Old) | `(slabs + buttermilk litres) × $10`. Some totals are overridden by hand. |
| P6: Shopify SKUs | Shopify Raw Data (inferred from single-item orders) | 50g slab **$10** (every flavour). Buttermilk **$10**. Taster Pack **$35**. Party Pack **$60**. Our Faves **$20**. Atas Butter Box (3 × 50g) **$50**. The 25g, crackers and bag prices are not observable **(open question)**. |
| P7: gift box | Boutiques Gift Box | **$45** per box of 3 slabs. |

Bundle discount implied by P3: 3 slabs at $38 is $12.67 per slab, and 12 slabs at $120 is $10.00 per slab.

### 3.2 Promotions

* **Code table** (Promo!J:M). Discount `> 0` is used as a **multiplier** on the price. Discount `< 0` is **added** as a fixed amount. The formula is `IF(promo>0, price×promo, price+promo)`, so 0.9 means 10% off and −5 means $5 off.

  | Code | Discount | Max count | Whitelist rows | Paid uses |
  |---|---|---|---|---|
  | 5TASTING | −$5 | 1 | 40 | 4 |
  | ISCREWEDUP | ×0.8 (20% off) | 1 | 18 | 1 (forms) + 1 (Shopify) |
  | PHOTOSHARE | ×0.9 | 1 | 5 | 0 |
  | BOUSS23 | −$2 | 1 | 411 | 0 (see B4) |
  | CNA938 | ×0.9 | 1 | 0 | 1 |
  | MW | ×0.9 | 1 | 0 | **104** |
  | JUNE2023 | ×0.9 | 1 | 0 | 4 |
  | VGAB10 | ×0.9 | 1 | 0 | 0 |
  | CSM | ×0.9 | 1 | 0 | 14 |

* **Whitelist lookup** is an array formula: `MATCH(1, (code = K) × (email = E) × (validity = "Valid"))`. A code only applies if this exact email appears on the whitelist for it.
* **Public codes** (MW, JUNE2023, VGAB10, CSM) do not appear in the whitelist. They work because they are **hardcoded as `IF(K="MW",0.9, …)` in the order formula**, and only from certain rows onward. For example, MW is hardcoded from row 60 of Orders (Q2 + Q3).
* **Usage cap:** `Count = COUNTIFS(responses.email = E, responses.promo = code)`, and `Validity = IF(Count <= Max, "Valid", "Expired")`.
* **Shopify era:** Shopify applied the codes ONEYEAR (34 uses), ATASLAUNCH (10), BFSTGE23 (4), ISCREWEDUP / ISCREWEDUP2 (1 each), RETURNINGOFFICER (1) and one personalised code (1). Total discounts were $399.65.

### 3.3 Delivery fees

* **Forms era (formula):**
  1. Price (before promo, incl. buttermilk) **> $119** → $0.
  2. Else, if the first 2 postcode digits are in {01–08, 17, 18, 19, 22, 23} → **$12**.
  3. Else, if the first 3 digits are in {819, 708, 709, 718, 719, 629, 636, 637} → **$18**.
  4. Else, if the first 3 digits are in {098, 099} → **$24**. This tier was added partway through Orders (Q2 + Q3): rows 3–195 lack it and fall through to $8.
  5. Else → **$8**.

  Observed in Q2+Q3: 473 rows at $8, 39 at $12, 2 at $24 and 15 free. **The fee is not added to the customer total** (B1).
* **Shopify era (observed, not a sheet formula):** **$11** for deliveries Aug–Nov 2023, then **$15** from late Nov 2023. Free when the subtotal is ≥ ~$120 (44 of 45 orders in that band). Pickup is free. The fees do not follow the Postcode tiers: the same 2-digit sectors appear at $0, $11 and $15.
* **Gift box:** pickup $0. Delivery is **$15**, free for **3+ boxes** (`boxes > 2`).

### 3.4 Order IDs

| Prefix | Tab | Formula | Range seen |
|---|---|---|---|
| `ATB-` | Orders (Boutiques) | `"ATB-" & COUNT(timestamps to this row) + 270` | ATB-271…686, plus one ATB-704 |
| `AB-` | Orders (Boutiques), rows 420+ | same, prefix changed to `AB-` | (unused rows) |
| `ATB-` | Orders (Q2 + Q3) | `+686` for rows 3–19, then `+687` | ATB-687…703, ATB-705…1216 |
| `ATB-LM` | Last Minute | `"ATB-LM" & COUNT(...)` (no offset) | ATB-LM1…35 |
| `ATB-M` | Manual Orders (Old/New) | typed by hand | ATB-M23…95 |
| `INV-` | B2B (Old/New), one Manual New | typed by hand | INV-1…31 (gaps) |
| `AT-` | Orders from 1 Sept (New) | Shopify order number | AT-1001…1312 |
| `AT-BFS23-` | BFSTGE23 (Data) | per gift box | AT-BFS23-1…400 |
| `ATB-` | dead template rows of the Shopify tab | `+687` (would collide with Q2+Q3) | none (unused) |

No duplicate ID was found across any of the eight order tabs.

### 3.5 Capacity (form era only)

* Order Dates!C, "Order Count", is the sum of **Total Slabs** for a date across **Orders (Boutiques), Orders (Q2 + Q3), Manual Orders (Old) and B2B (Old)**, regardless of status.
* Order Dates!A = `IF(Count < Max, date, "")`. Only those dates are offered on the forms **(assumption: synced by a form add-on such as Form Ranger, since the sheet only produces the list)**.
* Max Order values were typically **250**, with others: 259, 228, 210, 204, 231, 213, 195, 240, 138. On three dates Max equals Count exactly (123, 298, 129), and some dates have Max 0.
* Gift box capacity is cumulative: by 1/8/15/22/29 Dec, total boxes must stay ≤ 125/250/375/475/500. The final total was 484 of 500.
* The Shopify era has **no capacity logic in the sheet** **(assumption: Shopify inventory or slot limits handled it)**.

### 3.6 Production totals

* Dashboard v1: per date, slabs per flavour = SUMIF over all 5 form-era tabs, **all statuses**. Unpaid/cancelled/expired slabs are then subtracted to get "Paid Slabs".
* Dasbboard v2: per slot, units per SKU = SUMIFS over the 3 Shopify-era tabs with status = **Paid**.
* Mail Merge: per date, paid orders only, with per-SKU column sums. This was the packing list.

### 3.7 Payment and status lifecycle

* Status values seen: **Paid, Cancelled, Expired** (no "Unpaid" left in the export). Status was set by hand.
* Confirmation email: "Please PayNow us $X at UEN … by **{order timestamp + 1 day}** or your order may be voided. Include your order ID as the reference. Send proof via WhatsApp or email."
* "Expired" appears once (1 order, $38). Unpaid orders were presumably cancelled or deleted rather than marked Expired **(assumption)**.

### 3.8 Customer communications

| Message | Source | Content (structure only) |
|---|---|---|
| Order confirmation | `Order Email` column, sent by Zapier | Greeting, order ID, date and address, one line per SKU, promo line, total, PayNow instructions with the D+1 deadline, WhatsApp proof-of-payment link. The Boutiques variant says "we have received your payment" (paid upfront at the event). |
| Delivery reminder | `Reminder Email` column, Zapier, sent via the per-date filter tabs | Date and address. Driver calls; redelivery fees apply. Tell us about last-minute changes. Leave-at-door instructions with a photo via WhatsApp. Write the order ID on the sign. Refrigerate on receipt. Pickup variant: shop address and "we are closed on weekends". Boutiques variant includes promo BFSSS23. Gift box variant includes BFSTGE23. |
| WhatsApp verification | WhatsApp tab | Click-to-chat link prefilled with order ID, email, address, date and items, plus a buttermilk upsell ("we produce limited quantities (around 17L)…"). |
| Packing / courier list | Mail Merge | Paid orders for one date, with per-SKU totals. |

---

## 4. Aggregate metrics

All figures come from cached values. "Revenue" is the sheet's own total column, which equals the PAYMENT column for every paid row.

### 4.1 Orders and revenue by era and channel (paid)

| Era | Channel (tab) | Paid | Cancelled | Expired | Paid revenue |
|---|---|---:|---:|---:|---:|
| Forms | D2C, Boutiques event | 413 | 4 ($146) | 0 | $18,284.00 |
| Forms | D2C, Q2+Q3 form | 503 | 25 ($1,222) | 1 ($38) | $24,282.20 |
| Forms | D2C, Last Minute form | 29 | 6 ($408) | 0 | $1,972.00 |
| Forms | Manual (old) | 68 | 0 | 0 | $11,292.92 |
| Forms | B2B (old) | 16 | 0 | 0 | $7,659.00 |
| **Forms subtotal** | | **1,029** | **35** | **1** | **$63,490.12** |
| Shopify | D2C, Shopify | 305 | 6 ($302) | 0 | $19,940.15 |
| Shopify | Manual (new) | 5 | 0 | 0 | $601.00 |
| Shopify | B2B (new) | 10 | 0 | 0 | $1,896.00 |
| Shopify | Gift box campaign | 221 | – | – | $18,275.00 |
| **Shopify subtotal** | | **541** | **6** | **0** | **$40,712.15** |
| Both | "Retail" (typed into Dasbboard v2) | – | – | – | $8,256.68 |
| **Total** | | **1,570** | **41** | **1** | **$104,202.27** (+ $8,256.68 retail = **$112,458.95**) |

* Cancellation rate: 3.7% for form-era D2C (36 of 981) and 1.9% for Shopify D2C (6 of 311).
* About **1,384 distinct customer emails** across order tabs. 1,066 customers ordered once; 62 twice; 18 three or more times (D2C tabs).
* Forms-era delivery fees that were computed but never collected: **$7,706** on paid rows (B1).
* Shopify: delivery fees charged $1,455; discounts $399.65. Line items per order: 1 → 122 orders, 2 → 74, 3 → 60, 4 → 35, 5+ → 21.
* Forms Q2+Q3 order sizes (no buttermilk): 3 slabs → 348, 6 → 85, 9 → 9, 12 → 12, with buttermilk on 74 orders.
* Gift box: 1 box → 135 orders, 2 → 32, 3 → 35, 4 → 7, 5 → 3, 6 → 9. Pickup 150, delivery 71.

### 4.2 Flavour mix (paid)

| Flavour | Forms era slabs (all 5 tabs) | % | Shopify 50g | Shopify 25g | Gift box slabs |
|---|---:|---:|---:|---:|---:|
| Kombu (KB) | 1,620 | 31.9% | 479 | 90 | 374 |
| Smoked (SM) | 999 | 19.6% | 252 | 80 | 323 |
| Mala (ML) | 648 | 12.7% | 195 | 57 | 134 |
| Salted (SA) | 643 | 12.6% | 173 | 57 | 84 |
| Gula Melaka (GU) | 599 | 11.8% | 173 | 81 | 198 |
| Yuzu (YZ) | 491 | 9.7% | 158 | 66 | 86 |
| Unsalted (US) | 85 | 1.7% | 22 | 1 | 4 |
| **Total** | **5,085** | | **1,452** | **432** | **1,203** |

Buttermilk: 168.5 L in the forms era and 10 units on Shopify. Shopify extras: CR 106, TP 55, PP 28, OF 18, Bag 8, ABB 83 boxes.
**(Assumption:)** the Shopify tab's 50g/25g columns include slabs from packs and boxes. Shopify's own line items list only 351 Kombu 50g against 479 in the tab.

### 4.3 Capacity vs actual per form-era date (slabs)

"Sheet" is Order Dates!C. "All paid" adds the Last Minute tab and drops cancelled/expired orders.

| Delivery date | Max | Sheet count | Boutiques | Q2+Q3 | Last Min | Manual | B2B | All paid | Over max (all paid) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Fri 31 Mar | 250 | 255 | 251 | 0 | 0 | 4 | 0 | 255 | +5 |
| Sat 8 Apr | 250 | 274 | 250 | 9 | 0 | 15 | 0 | 266 | +16 |
| Fri 14 Apr | 250 | 267 | 250 | 0 | 0 | 17 | 0 | 267 | +17 |
| Fri 21 Apr | 250 | 261 | 249 | 3 | 0 | 9 | 0 | 261 | +11 |
| Fri 28 Apr | 259 | 273 | 250 | 9 | 0 | 14 | 0 | 264 | +5 |
| Fri 5 May | 250 | 307 | 192 | 63 | 0 | 2 | 50 | 304 | +54 |
| Fri 12 May | 228 | 315 | 60 | 165 | 0 | 80 | 10 | 309 | +81 |
| Fri 19 May | 210 | 221 | 21 | 189 | 48 | 6 | 5 | 269 | +59 |
| Fri 26 May | 204 | 218 | 6 | 204 | 48 | 8 | 0 | 251 | +47 |
| Sat 3 Jun | 231 | 249 | 15 | 216 | 6 | 18 | 0 | 240 | +9 |
| Fri 9 Jun | 213 | 237 | 6 | 144 | 12 | 27 | 60 | 246 | +33 |
| Fri 16 Jun | 123 | 123 | 0 | 123 | 42 | 0 | 0 | 147 | +24 |
| Fri 23 Jun | 195 | 271 | 9 | 135 | 42 | 57 | 70 | 280 | +85 |
| Fri 30 Jun | 298 | 298 | 9 | 159 | 12 | 5 | 125 | 298 | 0 |
| Fri 14 Jul | 0 | 402 | 0 | 0 | 0 | 2 | 400 | 402 | B2B only |
| Fri 4 Aug | 250 | 322 | 0 | 174 | 0 | 0 | 148 | 310 | +60 |
| Fri 11 Aug | 240 | 284 | 0 | 240 | 0 | 24 | 20 | 284 | +44 |
| Fri 18 Aug | 138 | 205 | 0 | 138 | 0 | 7 | 60 | 196 | +58 |
| Fri 25 Aug | 129 | 129 | 0 | 126 | 0 | 3 | 0 | 120 | −9 |
| Fri 1 Sep | 0 | 72 | 0 | 12 | 0 | 60 | 0 | 72 | manual only |

Dates with no orders (21 Jul with 2 slabs, 28 Jul, 8/15/22/29 Sep with 0–36) are omitted.

**Why dates exceed Max (evidence-based; the real story is an open question):**

1. **Manual and B2B orders bypass the form.** Closing a date only hides it on the form, and typed-in orders still land on full dates. 12 May had +80 manual and +10 B2B. 23 Jun had +57 manual and +70 B2B. 14 Jul was a 400-slab B2B order on a date with Max 0.
2. **The Last Minute form is not counted.** Order Count omits that tab, so the "last minute" pack added up to 48 uncounted slabs per date (19 May, 26 May).
3. **Closure happens after the fact.** The date is only removed once Count ≥ Max, so the order that crosses the line is accepted in full (up to 12 slabs). Any delay in syncing the form options **(assumption)** lets concurrent submissions through. The Boutiques event sold exactly 249–251 slabs per date for the first five dates, which is consistent with a hard 250 target overshot by one order.
4. **Max was edited after the fact.** Max equals Count exactly on 16 Jun, 30 Jun and 25 Aug (a manual way to close a date). On 12 May Max is 228, well below what was already sold **(assumption: capacity was revised down after a production problem)**.
5. **Cancelled and expired orders still count.** This overstates the sheet count slightly (8 Apr: 8 slabs; 23 Jun: 33 slabs), so the sheet over-reports oversell on some dates and under-reports it on others.

### 4.4 Shopify-era slots

Each Friday had two slots after mid-November: **delivery (2pm–7pm)** and **pickup (1pm–6pm)**. Before that, the pickup slot was **Saturday 1pm–4pm**. Paid units per slot ranged from 11 to 235 50g-equivalents. The busiest slots were 19 Jan 2024 delivery (29 orders, 231 × 50g) and 12 Jan 2024 delivery (21 orders, 179 × 50g). Volume ramped up from about 5 orders per slot in Sep–Nov to 20–29 in January 2024.

---

## 5. Double-counting risks

| Overlap | Risk |
|---|---|
| **Combined Orders** ∪ its three source tabs | Summing Combined plus any source counts those orders twice. |
| **Shopify Raw Data** vs **Orders from 1 Sept (New)** | The same 311–312 orders in two shapes. Their totals differ by about $40 (raw Final Price $20,282.15 vs tab total $20,242.15 across all statuses). |
| **BFSTGE23 (Data)** vs **Boutiques Gift Box** | The same 400–401 boxes, per box vs per order. |
| Order Responses ↔ Orders tabs, Zapier/Reminder FILTER tabs, WhatsApp, Mail Merge | Raw data and views of the same rows (417/529/35 counts match exactly). |
| Dashboard v1 "Q3" vs Dasbboard v2 "Q3" | Both are labelled Q3 2023 and cover overlapping dates (25 Aug–29 Sep) but read **different** tabs (form-era vs Shopify-era), so they are additive. Reading either one alone as "Q3 revenue" understates it. |
| Gift box | It appears on **no** dashboard. Neither dashboard's total includes $18,275. |
| Manual Orders (Old) | Contains several large hand-totalled orders that look like wholesale ($11.3k from 68 orders, against $7.7k B2B from 16) **(assumption)**. The D2C/B2B split on Dashboard v1 is therefore uncertain. |

---

## 6. Bugs, fragile logic and inconsistencies

| # | Issue | Evidence | Impact |
|---|---|---|---|
| B1 | **Delivery fee computed but never charged (forms era).** | `Total = IF(promo>0, price×promo, promo+price)` has no delivery term. PAYMENT equals Total on 100% of paid rows. | $7,706 of fees not collected on paid orders, or the column was courier-cost tracking mislabelled as a fee **(open question)**. |
| B2 | **Promo sign convention.** | `>0` multiplies and `<0` adds. A value of 0 means "no promo". Typing `10` for 10% would multiply the price by 10, and `0.10` would charge 10% of the price. Nothing validates it. | One typo can corrupt every order using that code. |
| B3 | **Usage cap never enforced.** | `Count` only looks at "Order Responses (Q2 + Q3)" (rows 3–434), or at a **sheet that no longer exists** ("Order Form Responses", rows 435+). Boutiques, Last Minute and manual orders are never counted. All 474 whitelist rows are "Valid". | Codes like ISCREWEDUP (max 1) could be reused. |
| B4 | **Code mismatch: BOUSS23 vs BFSSS23.** | The code table and whitelist (411 rows) use `BOUSS23`. The email text and the Boutiques reminder tell customers to use **`BFSSS23`**. | The $2 thank-you code could never match; 0 redemptions. |
| B5 | **Public codes hardcoded in formulas, inconsistently.** | MW only works from row 60 of Q2+Q3. JUNE2023/VGAB10 from row 278/364. CSM is hardcoded only in some rows of the Shopify template. Every code has "Max Count 1", which is ignored for these. | The same code gives different results depending on which row an order lands in. |
| B6 | **Bundle sizes outside the menu break pricing.** | P3 returns `FALSE` ($0) and P2 returns `"error"` for slab counts not in {3,6,9,12} / {3,6,12}. Seen once each. | Silent $0 orders. |
| B7 | **Hardcoded ID offsets chain the tabs.** | Each tab's IDs are `COUNT + constant` where the constant is the previous tab's last ID. Q2+Q3 changed the offset from +686 to +687 at row 20 to step around a manually created ATB-704. The Shopify template still has `+687`. Boutiques rows 420+ switch prefix to `AB-`. | Inserting or sorting rows renumbers IDs. Collisions are one copy-paste away. |
| B8 | **Capacity counts the wrong things** (see §4.3). | Excludes the Last Minute tab; includes cancelled/expired; manual and B2B bypass it; closes only after overshoot. | Oversold on 18 of 20 active dates, by up to +85 slabs (+44%). |
| B9 | **Capacity is checked after the order, not before.** | The form offers a date until the sheet recalculates. | Same as B8; structural. |
| B10 | **Delivery-tier drift.** | The $24 tier (098/099) is missing from rows 3–195 of Q2+Q3. | Early far-zone orders priced at $8. |
| B11 | **Dashboard range errors.** | Dasbboard v2 "Total Number of Orders Q4" = `SUM(B32:B42)`, which misses the 13 slots from 11 Nov to 29 Dec, while revenue sums `X32:X57`. The Q3/Q4/Q1 blocks use inconsistent ranges. | Order count understated; revenue and order count are not comparable. |
| B12 | **Dashboard order counts exclude B2B, but slab totals include it.** | v1 "Orders" omits B2B (Old); v2 "Orders" counts Paid only, and v1 counts all statuses. | v1 and v2 are not comparable. |
| B13 | **Typed-in values among formulas.** | "Retail Revenue" in v2. Totals like `=1234-0.6` and `=349+15+15+20` in Manual Orders (Old). Gift-box prices with `-15`/`+5` overrides (6 rows). One Boutiques total with `-4`. | No audit trail for why a number differs from its rule. |
| B14 | **Misnamed / stale tabs.** | "Reminders Zapier (Q2 + Q3)" reads the Shopify tab. "OLD Mail Merge" references column EK (beyond the data). "Dasbboard" typo. Two "kiv delete" tabs. Waitlist references a deleted sheet. | Easy to send reminders from the wrong source. |
| B15 | **Reminders skip manual and B2B orders (Shopify era).** | The reminder filter only reads "Orders from 1 Sept (New)". | Those customers got no automated reminder. |
| B16 | **Dead template rows produce `#REF!`.** | Orders from 1 Sept rows 315+ contain old-layout formulas pointing at deleted columns. | Any new row typed there gets nonsense values. |
| B17 | **Dedupe check covers only part of the list.** | Emails 2: `COUNTIF($A$2:$A$213, B)` over a 1,474-row list. | Duplicates after row 213 are never flagged. |
| B18 | **Payment deadline is cosmetic.** | The "by D+1 or your order may be voided" text is rendered, but nothing flags unpaid orders past the deadline. Only 1 order was ever "Expired". | Manual chasing. |
| B19 | **Status is free text.** | Paid/Cancelled/Expired are typed by hand; any typo drops the order from every SUMIFS. | Silent exclusions. |
| B20 | **Slot labels are the join key.** | Dates are matched as strings such as "Friday 12 May 2023 (12pm-6pm)". Changing a time window ("2pm-7pm" vs "1pm-6pm") splits a date in two. | Fragile joins between Order Dates, the order tabs and the dashboards. |
| B21 | **Wide-column product model.** | 73 `ABB x/y/z` columns, one per ordered flavour combination. | Each new flavour multiplies the column count. |
| B22 | **PII sprawl.** | Customer details are copied into 10+ tabs, including WhatsApp links and HTML emails. | Hard to delete or correct one customer's data. |

---

## 7. Assumptions register

1. "Boutiques" refers to an in-person event or market where orders were taken (March 2023) and paid upfront. The Nov 2023 gift box was a second event of the same name, and BFSTGE23 is its follow-up code.
2. The form date dropdown was synced from Order Dates!A by an add-on.
3. Shopify Raw Data was transformed into "Orders from 1 Sept (New)" by Zapier.
4. The Shopify-era 50g/25g columns include the contents of packs and boxes.
5. CR/PP/TP/OF/Bag/ABB meanings come from Shopify item names (§1).
6. Unpaid orders past the deadline were deleted or set to Cancelled rather than "Expired".
7. "Manual Orders (Old)" includes some wholesale and corporate orders.
8. The Shopify-era delivery fee ($11, then $15) was flat, not zoned, and free from a ~$120 subtotal.

---

## 7a. The production calculator (`Butter Calculator.xlsx`)

This is a separate workbook that sat downstream of the order sheet, and it holds no customer data. The calculator is the `50g` tab. A second tab (`15 Jan`) is a one-off scratch copy and **not part of the calculator**, so it is ignored here. The steps:

1. **Input:** the number of **50g packs** per flavour. The counts are typed in as sums such as `=90+53` or `=16+4` **(assumption: one figure per Friday slot (delivery + pickup), or online + B2B)**.
2. **Butter needed per flavour** (grams of plain cultured butter):

   | Flavour | Butter (g) for N packs | Inclusions (per the formulas) |
   |---|---|---|
   | Unsalted | N × 50 | none |
   | Salted | N × 50 | fine sea salt = butter × 0.5%; sea salt flakes = butter × 1% |
   | Smoked | N × 50 | fine salt 0.5%; flakes 1% (the smoke is a process, not an ingredient) |
   | Gula Melaka | N × 50 × 125/175 | fine salt 0.5%; flakes 1%; **1 gula melaka block per 125 g butter** |
   | Yuzu | N × 50 × 100/110 | fine salt 0.5%; yuzu paste = butter × 10% |
   | Kombu | N × 50 × 100/135 | kombu paste = butter × 35% |
   | Mala | N × 50 | mala powder 10 ml and mala paste 2 ml per 100 g butter |

   Each ratio means the inclusion displaces butter, so a 50g Kombu pack is about 37 g butter plus 13 g paste. The exceptions are Mala and the salts, which are added on top of a full 50 g of butter.
3. **Two base batches:** **First batch** (salted base) = Salted + Smoked + Gula Melaka + Yuzu. **Second batch** (unsalted base) = Unsalted + Kombu + Mala. **Leftover** = raw butter available − butter needed. Raw butter is typed in per batch (7,371 g and 7,393 g).
4. **Suppliers** (row 14) and lead-time notes: fine salt and gula melaka from Phoon Huat; sea salt flakes from FoodXervices (2-day delivery, MOQ $150, next-day cut-off at 4pm Mon–Fri); yuzu paste from Zairyo; kombu paste from Tanesei Trading; mala from Red Hot Chili Pepper.

**Gaps and fragile spots**

| # | Issue |
|---|---|
| C1 | **50g only.** It has no 25g, pack or box inputs, so Shopify-era 25g slabs, Taster/Party/Faves packs and ABB boxes had to be converted to 50g counts by hand. |
| C2 | **No link to orders.** Pack counts are retyped from the dashboard or mail merge, and the `=90+53` sums are where that retyping shows. |
| C3 | **Raw butter is a typed constant** (7,371 g / 7,393 g). Nothing checks that leftover ≥ 0, and leftover butter is not carried forward to the next week. |
| C4 | **Inconsistent displacement.** GU, Yuzu and Kombu subtract inclusions from the butter weight, but Mala and the salts add on top. Mala packs therefore come out about 12% heavier than 50 g, or yield fewer packs **(assumption)**. |
| C5 | **No shelf life, no ingredient stock, no purchase list.** Supplier lead times and MOQ live in free-text notes. |
| C6 | **No history.** Each week overwrites the inputs, so past production plans are not kept. |

**What this means for the rebuild.** This calculator is the "production" half of the workflow. The rebuild links it to orders:

> paid/confirmed orders per slot → packs per flavour and size (packs and boxes expanded into components) → butter grams per base batch → churns needed vs raw butter on hand → ingredient quantities → purchase needs (with supplier lead time and MOQ) → production plan for approval.

---

## 8. Proposed domain model for the rebuild

Money is stored in integer cents and every pricing rule is versioned, so that historical orders re-price exactly as they did originally.

```mermaid
erDiagram
  FLAVOUR ||--o{ SKU : "has"
  SKU ||--o{ LINE_ITEM : "ordered as"
  LINE_ITEM ||--o{ LINE_ITEM_COMPONENT : "box/pack contents"
  CUSTOMER ||--o{ ORDER : places
  ORDER ||--|{ LINE_ITEM : contains
  ORDER }o--|| DELIVERY_SLOT : "booked into"
  ORDER }o--o| DELIVERY_ZONE : "priced by"
  ORDER ||--o{ PROMO_REDEMPTION : uses
  PROMO ||--o{ PROMO_REDEMPTION : "redeemed by"
  PROMO ||--o{ PROMO_ELIGIBILITY : "whitelist"
  ORDER ||--o{ MESSAGE : "about"
  DELIVERY_SLOT ||--o{ PRODUCTION_PLAN_LINE : "plans"
  AGENT_RUN ||--o{ PROPOSAL : produces
  PROPOSAL ||--o{ VALIDATION_RESULT : "checked by"
  PROPOSAL ||--o| APPROVAL : "decided by"
  ANOMALY }o--o| ORDER : flags
  IMPORT_BATCH ||--o{ ORDER : created
```

| Entity | Key fields | Fixes |
|---|---|---|
| **Flavour** | code (US/SA/SM/YZ/GU/KB/ML), name, `plain` (bool) | Plain-vs-flavoured pricing becomes data. |
| **Sku** | code (`KB-50`, `KB-25`, `BM-1L`, `TP`, `PP`, `OF`, `CR`, `BAG`, `ABB`, `GIFTBOX`), kind (slab/pack/box/extra/beverage), flavour, size_g, `slab_equivalents`, price_cents, active_from/to | Replaces the 73 ABB columns (B21). |
| **PriceList / BundleTier** | effective range, channel; tiers (3→$38, 6→$68, 9→$98, 12→$120) | Era-correct pricing (P1–P7). Invalid sizes are rejected, not priced at $0 (B6). |
| **Customer** | name, email (unique, normalised), phone | Single source of personal data (B22). Seeds are synthetic. |
| **Order** | number (sequence per prefix, assigned once), channel (`form`, `shopify`, `manual`, `b2b`, `gift_box`, `retail`), status enum (`pending_payment`, `paid`, `cancelled`, `expired`, `refunded`), fulfilment (delivery/pickup), slot, postcode, subtotal/discount/delivery_fee/total cents, payment_due_at, paid_at, source + external_ref | Fixes B7 (IDs), B19 (status enum) and B1 (the fee is a real component of total). |
| **LineItem / LineItemComponent** | sku, qty, unit_price_cents; components for packs and boxes (3 flavours) | Production totals come from components. |
| **DeliverySlot** | date, window, kind (delivery/pickup), capacity_slabs (50g-equivalents), state (open/closed), cumulative_group (gift box) | Real date and time, not a string key (B20). |
| **SlotCapacity service** | `reserve!(slot, slabs)` in a transaction with a row lock, **before** an order is confirmed. Counts every channel; releases on cancel. | Fixes B8 and B9. Manual and B2B can only exceed capacity with an explicit, logged override. |
| **Promo** | code (unique, case-insensitive), **`discount_type` enum (percent/fixed)**, value, per-customer cap, global cap, `whitelist_only`, valid_from/to, applies_to (items/excl. delivery) | Fixes B2 (no sign convention), B3 (caps counted across all channels), B4 (one canonical code) and B5 (no hardcoding). |
| **PromoRedemption / PromoEligibility** | order, promo, customer / promo, email | Auditable usage. |
| **DeliveryZone / DeliveryPolicy** | zone → postcode prefixes (2- or 3-digit) → fee; policy: free threshold (> $119), default fee, effective range | Fixes B10; supports the Shopify-era flat $11/$15. |
| **Message** | order, kind (confirmation, reminder, payment_chaser, delivery_issue_reply), channel (email/whatsapp), subject, body, status (draft → approved → sent / rejected) | Templates from §3.8; nothing goes out unapproved. |
| **Recipe / RecipeIngredient** | flavour → `base` (salted/unsalted), `butter_ratio` (e.g. Kombu 100/135, Yuzu 100/110, GU 125/175, others 1.0); ingredient + amount per 100 g butter (salt 0.5 g, flakes 1 g, yuzu 10 g, kombu 35 g, mala powder 10 ml, mala paste 2 ml, gula melaka 0.8 block) | Replaces the Butter Calculator. 25g, packs and boxes are expanded first (C1). Displacement is one explicit field per recipe (C4). |
| **Ingredient / Supplier** | unit, on_hand; supplier, lead_time_days, MOQ, order cut-off | Turns the free-text supplier notes into purchase needs (C5). |
| **ProductionPlan / ProductionBatch / Line** | slot or production date; batch per base with raw butter in, butter used, leftover (must be ≥ 0, carried forward); lines per flavour × size; ingredient totals; status (draft → approved) | Agent task (a). Computed from orders, not retyped (C2, C3, C6). |
| **StockLot** | flavour, size, made_on, best_before, qty | Shelf-life constraint for planning. |
| **Anomaly** | kind (over_capacity, duplicate_order, unpaid_past_deadline, promo_misuse, unusual_quantity, postcode_mismatch), subject, severity, status | Agent task (c); every kind maps to a real bug above. |
| **AgentRun / Proposal / ValidationResult / Approval** | task, provider, input/output JSON, latency, retries, error; proposal payload; rule results; decision, reason, actor | Observability and human-in-the-loop. |
| **ImportBatch** | source (forms_csv, shopify_csv, shopify_json, sample), rows, created, skipped, errors | Idempotent re-import via external_ref. |
| **EvalCase / EvalResult** | task, input fixture, expected rule outcome; score | `rake evals`. |

**Guardrails derived from the real bugs:** capacity is reserved before confirmation (B8/B9); promos have an explicit type plus caps (B2–B5); totals are always the sum of their components (B1/B13), with overrides as logged adjustments that carry a reason; status is an enum (B19); slots are typed (B20); IDs are assigned once (B7); and anything customer-facing goes through approval.

---

## 9. Build plan (after approval)

1. **Skeleton and hygiene.** `rails new . --name=atas_butter` (module `AtasButter`), with SQLite, Tailwind, Hotwire and Solid Queue. Merge `.gitignore` with the required rules, run the three `git check-ignore` / `git status --ignored` checks, and **stop for your confirmation** before the first commit.
2. **Domain and rules.** Migrations, models, and the services `Pricing`, `Promos`, `DeliveryFee`, `SlotCapacity` and `ProductionTotals`. Tests reproduce sheet cases, e.g. 3 slabs + 1 L → $48; 6 slabs with MW → $61.20; 5TASTING on 3 slabs → $33; postcode `09xxxx` → $24 under the Q2+Q3 tiers; $120 → free; gift box 2 boxes delivered → $105, 3 → $135.
3. **Synthetic data.** A seed generator driven by the §4 aggregates: slot cadence, flavour mix, order-size mix, the ~3% cancellation rate, the promo mix, B2B share, and repeat-customer rate. It also plants deliberate anomalies.
4. **Import.** Google Forms CSV (both form layouts) and Shopify CSV/JSON, plus a "Load sample data" button. The README notes where a webhook would plug in.
5. **UI shell.** Sidebar layout, Dashboard, Orders, Delivery Slots, with Turbo Frames, filters, pagination, toasts and keyboard shortcuts.
6. **Agent framework.** `AgentProvider#propose`, `MockProvider` (deterministic, seeded, configurable fault rate), validators, retries and fallback, background jobs, Turbo Stream updates, approvals.
7. **Agent tasks.** Production plan, customer messages, anomalies.
8. **Observability.** Agent Runs, Approvals and Failures pages.
9. **Evals.** 24–30 cases and `bin/rails evals:run`, with results in the README.
10. **Docs.** README (architecture, "2023 original vs. 2026 rebuild", Guardrails, "Not production-ready yet") and screenshots.

Each step is one or more commits. The test suite runs before each commit, and the staged files are checked for `.xlsx/.key/.env/.sqlite3`.

---

## 10. Demo defaults (decided)

The rebuild models the **production workflow**, not every quirk of 2023. The open historical questions are therefore settled with these demo defaults. They are labelled as such in the app and the README.

| Topic | Demo default |
|---|---|
| Extras | CR = crackers ($8), PP = Party Pack ($60, 6 × 50g), TP = Taster Pack ($35, 7 × 25g, one per flavour), OF = Our Faves ($20, 2 × 50g), Bag = carrier bag ($2), ABB = Atas Butter Box ($50, 3 × 50g chosen by the customer). 25g slab = $6. |
| Capacity unit | Slab-equivalents: 50g = 1, 25g = 0.5, boxes and packs are expanded into their slabs. Default capacity is **250 per slot**, checked across **all** channels **before** confirmation. |
| Delivery fee | Postcode tiers from §3.3 ($8 / $12 / $18 / $24), free when the subtotal is over $119, **added to the total** (fixes B1). Pickup is free. |
| Channels | `shopify`, `form`, `manual`, `b2b`, `gift_box`. Retail is out of scope. |
| Production | Recipes as in §7a. Raw butter yield is 1,800 g per churn, with at most 10 churns a week (demo values; the calculator typed raw butter in per batch). **Leftover raw butter is carried forward** and used first in later weeks while it is within 14 days of churning. Slab shelf life is 21 days from churning. Suppliers are generic placeholders with lead times of 1–3 days and an MOQ on one supplier. |
| Weekly calendar | Fermentation starts **Monday** and deliveries/pickups are **Friday** (as run in 2023). Demo choices: order cut-off **Saturday 23:59**, churn Wednesday, flavour & pack Thursday. The cut-off was first set to Sunday. Generating demo data showed that cream for Monday's fermentation then had to be ordered on Thursday, before orders were final, so it moved to Saturday and the dairy supplier delivers seven days a week. |
| Business details | Fictional pickup address, PayNow UEN and WhatsApp number. No real business contact details anywhere. |
