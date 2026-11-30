# Atas Butter Ops

An operations console for a small cultured-butter brand. Orders come in from Shopify,
Google Forms or by hand. The app works backwards from them to a **weekly production
plan**: slabs per flavour, butter per churn batch, cream, ingredients and supplier
purchases. A **simulated AI ops agent** drafts production plans, customer messages and
anomaly reports. Deterministic rules check everything it proposes, and a person
approves or rejects it.

It rebuilds the Google Sheets + Zapier system I actually ran for Atas Butter from late
2022 to early 2024 (about 1,570 paid orders and 1,400 customers). The original is
reverse-engineered in [`docs/original-system.md`](docs/original-system.md). Every rule
from that system is here as tested Ruby, and every bug I found in it has an explicit
fix.

> **The agent is simulated.** No model is called and no API key is needed. A
> deterministic `MockProvider` produces realistic proposals from the data and templates,
> and at a configurable rate it deliberately gets things wrong, so the validators,
> retries and fallbacks are actually exercised. Swapping in a real LLM is one class
> (see [Plugging in a real LLM](#plugging-in-a-real-llm)).

| Dashboard | Production plan |
|---|---|
| ![Dashboard](docs/screenshots/dashboard.jpg) | ![Production plan](docs/screenshots/production-plan.jpg) |
| **Approvals queue** | **Agent run log** |
| ![Approvals](docs/screenshots/approvals.jpg) | ![Agent run](docs/screenshots/agent-run.jpg) |

---

## Run it (under 5 minutes)

You need **Ruby 4.0.10** (from `.ruby-version`; [mise](https://mise.jdx.dev),
rbenv or asdf will pick it up) and SQLite 3. You don't need Node, Redis, API keys or
any paid service.

```sh
git clone https://github.com/Doppp/atas-butter.git
cd atas-butter
bin/setup        # installs gems, creates the SQLite DB, seeds synthetic data, starts the server
```

Then open http://localhost:3000. To start the server again later, run `bin/dev`.

| Command | What it does |
|---|---|
| `bin/setup --skip-server` | Set up without starting the server |
| `bin/rails test` | 103 tests: rules, importers, agent tasks, controllers, evals |
| `bin/rails test:system` | Browser tests (headless Chrome): keyboard approvals queue, tile tooltips, collapsible sidebar, and every page at phone width (390px) without sideways scrolling |
| `bin/rails evals:run` | Score the agent on the 27-case eval set (exits non-zero on any failure) |
| `bin/rails db:seed` | Regenerate the demo data (also on the Imports page: *Reset all demo data*) |

All demo data is **synthetic** and dated relative to today, so the console always shows
a live week. Its patterns come from the 2023 aggregates (flavour mix, basket sizes,
pickup/delivery split, promo usage, cancellations, the December uplift). The real
workbook never enters the repo (see [Data and privacy](#data-and-privacy)).

**Keyboard:** `g` then `d`/`o`/`s`/`p`/`m`/`n`/`a`/`r`/`e` jumps between sections. On the
Production Plan page, `[` and `]` switch weeks and `a` approves. In Approvals, `j`/`k`
move, `a` approves and `r` rejects with a reason.

---

## The weekly production run

```
Sat 23:59   Mon            Wed            Thu              Fri
order   ──▶ ferment   ──▶  churn     ──▶  flavour &   ──▶  deliver &
cut-off     cream          butter         pack             pickup
```

1. **Orders → slabs.** Paid orders, plus unpaid ones still inside the PayNow window, are
   expanded: packs become their fixed slabs, and gift boxes become the three flavours the
   customer picked.
2. **Slabs → butter and ingredients.** These are the original Butter Calculator's
   recipes: Kombu is 100/135 butter plus 35% paste, Yuzu 100/110, Gula Melaka 125/175
   with a block per 125 g, plus the salts and mala. 25 g slabs scale automatically. Tests
   replay the calculator's own cells (first batch 2,809.09 g, second 6,996.30 g, …).
3. **Butter → churns.** Salted and unsalted bases are churned separately at 1.8 kg per
   churn. Leftover raw butter from earlier weeks is used first (oldest first, for
   whichever base it saves a churn), and new leftover carries forward for 14 days.
4. **Churns → purchasing.** Cream and culture are needed for Monday's fermentation;
   flavourings for Thursday. Order-by dates work back from each supplier's lead time
   (working days, unless the supplier delivers at weekends) and are flagged when late
   or below a supplier's minimum order.
5. **Approve.** Approving freezes the plan as a snapshot, records the butter stock it
   used and produced, and locks in any buffer the agent proposed.

Every number lives in config: recipes, SKUs, suppliers, delivery zones and promos in
[`config/catalog.yml`](config/catalog.yml); the calendar, yields and capacity in
[`config/production.yml`](config/production.yml); the agent in
[`config/agent.yml`](config/agent.yml).

---

## Architecture

```mermaid
flowchart LR
  subgraph In["Inputs"]
    SH[/Shopify CSV / JSON/]
    GF[/Google Form CSV/]
    MO[/Manual & B2B form/]
  end

  subgraph Rules["Deterministic rules (source of truth)"]
    PL[Orders::Place<br/>quote → cut-off → capacity]
    PR[Pricing<br/>DeliveryFee · PromoCheck · Bundle]
    CAP[Production::Capacity]
    PLN[Production::Planner<br/>BillOfMaterials · ButterStock · Calendar]
    DET[Anomalies::Detectors]
  end

  subgraph Agent["Simulated agent"]
    RUN[Agent::Runner<br/>retry · backoff · fallback]
    PROV[[AgentProvider#propose<br/>MockProvider]]
    TASK[Tasks: production plan ·<br/>customer message · anomaly scan]
  end

  subgraph Human["People"]
    APP[Approvals queue]
  end

  DB[(SQLite)]

  SH & GF --> IMP[Imports] --> DB
  GF --> PL
  MO --> PL
  PL --> PR & CAP
  PL --> DB
  DB --> PLN --> UI[Production Plan · Dashboard · Slots]
  DB --> TASK
  TASK -- prompt + context --> PROV -- raw text --> RUN
  RUN -- parse + validate --> PLN & DET & PR
  RUN -- proposals --> APP
  APP -- approve --> FX[Apply: freeze plan & move stock ·<br/>outbox message · cancel/expire order]
  APP -- reject + reason --> LOG[(AgentRun log ·<br/>Failures · Evals)]
  RUN --> LOG
  FX --> DB
```

**How the agent, rules, data and people interact**

1. **Data in.** Orders arrive from imports or the manual form. Manual, B2B and form
   orders go through `Orders::Place`: priced, cut-off checked and **capacity checked
   before they're confirmed**. Shopify orders were already accepted by Shopify, so
   they're recorded as-is and any over-capacity shows up as an anomaly.
2. **Rules compute.** The Planner, pricing, capacity and anomaly detectors are plain,
   deterministic Ruby. They are the source of truth for everything below.
3. **The agent proposes.** A task builds a prompt and a JSON context from the data.
   The provider returns raw text, as an LLM would.
4. **Rules validate.** The text is parsed and checked against the rules: recomputed
   churns, prices and dates against the order, verified anomaly claims. Malformed
   output, rule violations and provider errors/timeouts are retried, with the errors
   fed back. If every attempt fails, the run falls back to the rules-only answer and is
   flagged for a person.
5. **People decide.** Anything that changes production or reaches a customer waits in
   **Approvals**. Approving applies it in a transaction; rejecting requires a reason,
   which is logged.
6. **Two numbers summarise the agent** (Dashboard and Agent Runs):
   - **First try:** how often its first answer passes every rule, i.e. how good it is
     on its own.
   - **Approved by people:** how often a person approves what reaches them, i.e.
     whether valid answers are also useful.

   "Valid after retries" isn't a headline: with retries and a rules fallback it's
   near 100% by design.
7. **Everything is observable.** Each run records its inputs, prompt, every attempt
   (latency, raw output, injected fault, rule errors), notes, proposals and decisions.
   **Agent Runs**, **Needs attention** and **Evals** show it. Status streams into the
   page over Turbo Streams while the run works in a background job.

---

## 2023 original vs. 2026 rebuild

| | **2023: what I actually ran** | **2026: this rebuild** |
|---|---|---|
| Order intake | Google Forms (Mar–Aug 2023), then Shopify via Zapier (Aug 2023–Jan 2024); manual and B2B orders typed into tabs | Shopify CSV/JSON and Google Form CSV importers (idempotent, bad rows reported), plus a manual/B2B form with a live quote |
| Source of truth | ~36 Google Sheets tabs joined by formulas, `QUERY` and `FILTER` | SQLite with real models; one `Order` table for every channel |
| Pricing & promos | Formulas per tab, promo type encoded as the sign of a number, public codes hardcoded into formulas | `Pricing::Quote`, `PromoCheck` (explicit percent/fixed), `DeliveryFee`, `Bundle`, all tested against the original formulas |
| Capacity | "Order Dates" tab: a date dropped off the form once slabs ≥ max | Checked **before** confirmation, across every channel, per slot and per week's churns |
| Production | A separate "Butter Calculator" sheet with pack counts retyped by hand | Planner computed from orders: recipes, churn batches, carried-over butter, purchasing |
| Customer messages | Zapier emails built from sheet formulas; WhatsApp links | Agent drafts based on the same templates; rules check facts; human approves; in-app outbox |
| Checking for problems | By eye, in the sheet | Agent scan plus deterministic detectors; actions approved by a person |
| Payments | PayNow screenshot, marked "Paid" by hand | Still manual (Mark paid). PayNow deadline tracked and chased; reconciliation is not built |
| AI | None | **Simulated.** A deterministic mock behind a real provider interface; no model calls |

---

## Guardrails

| Guardrail | Failure it prevents | Origin |
|---|---|---|
| Capacity checked **before** an order is confirmed, for every channel (`Orders::Place`, `Production::Capacity`) | Overselling a delivery date | **2023.** 18 of 20 active dates were oversold, by up to +85 slabs, because manual/B2B orders bypassed the form, the last-minute form wasn't counted, and dates closed only after the fact |
| Over-capacity only with a recorded reason, only for manual/B2B | Silent overrides | **2023.** Typed-in orders landed on full dates with no trace |
| Delivery fee is part of the total | Under-charging | **2023.** The forms-era sheet computed the fee but never added it: about $7.7k uncollected |
| Promo type is an explicit `percent` / `fixed` field | A typo turning 10% into ×10 or 90% off | **2023.** `>0` multiplied and `<0` subtracted |
| Promo caps count orders from every channel | Reusing one-per-customer codes | **2023.** The cap counted one form's responses, or a deleted tab, so every code stayed "Valid" |
| One canonical promo code; no hardcoded codes | Codes that can never work | **2023.** The emails said `BFSSS23` but the lookup held `BOUSS23` (0 redemptions) |
| Invalid bundle sizes are rejected | $0 orders | **2023.** Non-menu sizes priced as `FALSE` |
| Order numbers assigned once | Renumbering and ID collisions | **2023.** IDs were row counts plus hardcoded offsets |
| Status is an enum; the PayNow deadline is tracked, flagged and chased | Unpaid orders lingering, typos dropping orders from totals | **2023.** Free-text status; the D+1 deadline existed only in the email text |
| Slots are typed dates, not label strings | Broken joins when a time window changes | **2023.** `"Friday 12 May 2023 (12pm-6pm)"` was the join key |
| Production computed from orders, with leftover butter tracked | Retyping errors, wasted butter | **2023.** The calculator's pack counts were retyped (`=90+53`) and its leftover was never tracked |
| Every agent output is parsed and validated before use | Acting on malformed or invented output | New (agent) |
| Rules recompute the plan's churns and capacity; the buffer is capped at 10% per SKU | An over-capacity or under-producing plan | New (agent) |
| Every price and date in a message must match the order; the order number and name are required; no placeholders | Wrong amounts or dates sent to customers | New (agent) |
| No refunds, credits, vouchers or free items in agent drafts | The agent making commitments only a person should | New (agent) |
| Anomaly claims verified by detectors; misses added by rules | Hallucinated or missed problems | New (agent) |
| Retries with error feedback, backoff on provider errors and timeouts, rules-only fallback flagged for a person | A flaky model blocking operations | New (agent) |
| Human approval for anything customer-facing or production-changing; rejection needs a reason | Unreviewed changes; no audit trail | New (agent) |
| Customer details masked by default, revealed per order on request (logged), filtered from logs; the agent sees first names and opaque IDs only | Contact details spreading across screens, logs and model prompts | **2023.** Customer data was copied into 10+ tabs, WhatsApp links and HTML emails |
| Approvals applied in a transaction; a new plan proposal supersedes older pending ones | Half-applied or stale decisions | New (agent) |
| Turbo broadcasts render in background jobs | A view error failing an agent run | New (found while building) |

---

## Evals

`bin/rails evals:run` runs **27 fixed cases** against the mock provider. Each case
scripts what the provider does on each attempt (behave, or inject a specific fault)
and states what the rules must conclude: the final status, how many faulty attempts
were caught, and a check on the result. Each case runs in its own rolled-back
transaction against a known world, so evals never touch real data. They also run in
CI and in the test suite, and the **Evals** page can run them in the background.

Latest results:

| Task | Cases | Passed | What's covered |
|---|---|---|---|
| Production plan | 10 | 10 | Bounded buffer for trending flavours; no buffer when flat; caught: over-capacity, under-production, wrong churn arithmetic, invented SKU, malformed JSON, timeout + provider error; rules-only fallback; refusing an approved week |
| Customer message | 11 | 11 | Confirmation, delivery and pickup reminders, payment chaser; caught: wrong price, wrong date, missing order number, unfilled placeholder, promised refund; no reminder for unpaid orders; template fallback |
| Anomaly scan | 6 | 6 | Clean week; all six planted problems found; invented order number caught; false positive dropped; miss added by rules; mislabelled finding replaced |
| **Total** | **27** | **27** | **22 / 22 injected faults caught by the rules (100%)**, ~20 ms per case |

<details><summary>Full output</summary>

```
plan-01   Trending Kombu gets a bounded buffer                       succeeded, 0 caught        PASS
plan-02   Flat demand: no buffer                                     succeeded, 0 caught        PASS
plan-03   Over-capacity plan is caught                               succeeded, 1 caught        PASS
plan-04   Under-production is caught                                 succeeded, 1 caught        PASS
plan-05   Wrong churn arithmetic is caught                           succeeded, 1 caught        PASS
plan-06   Invented SKU is caught                                     succeeded, 1 caught        PASS
plan-07   Malformed JSON is caught                                   succeeded, 1 caught        PASS
plan-08   Timeout and provider error are retried                     succeeded, 2 caught        PASS
plan-09   Persistent faults fall back to the rules                   fallback, 3 caught         PASS
plan-10   An approved week can't be re-proposed                      failed, 3 caught           PASS
msg-01    Confirmation with PayNow deadline                          succeeded, 0 caught        PASS
msg-02    Delivery reminder with date and postcode                   succeeded, 0 caught        PASS
msg-03    Pickup reminder with the pickup address                    succeeded, 0 caught        PASS
msg-04    Payment chaser for an overdue order                        succeeded, 0 caught        PASS
msg-05    Wrong price is caught                                      succeeded, 1 caught        PASS
msg-06    Wrong date is caught                                       succeeded, 1 caught        PASS
msg-07    Missing order number is caught                             succeeded, 1 caught        PASS
msg-08    Unfilled placeholder is caught                             succeeded, 1 caught        PASS
msg-09    Promised refund is caught                                  succeeded, 1 caught        PASS
msg-10    No reminder for an unpaid order                            failed, 3 caught           PASS
msg-11    Persistent malformed output falls back to the template     fallback, 3 caught         PASS
anom-01   A clean week has no findings                               succeeded, 0 caught        PASS
anom-02   Finds every planted problem                                succeeded, 0 caught        PASS
anom-03   Invented order number is caught                            succeeded, 1 caught        PASS
anom-04   False positive is dropped by the rules                     succeeded, 0 caught        PASS
anom-05   A miss is added by the rules                               succeeded, 0 caught        PASS
anom-06   A mislabelled finding is dropped and the real one added    succeeded, 0 caught        PASS

Passed 27/27 · production_plan 10/10 · customer_message 11/11 · anomaly_scan 6/6
Injected faults caught by the rules: 22/22 (100.0%)
```
</details>

**What the evals measure, and what they don't.** They show that the validation,
retry and fallback machinery catches every fault class the mock can produce. They do
not measure the quality of a real model. With a real provider, the same cases become a
regression suite (does it pass on the first try, and does it ever slip past the
rules?), and the rejection reasons people log in Approvals become new cases.

---

## Plugging in a real LLM

The interface is one method
([`app/services/agent/provider.rb`](app/services/agent/provider.rb)):

```ruby
# Returns Agent::Provider::Response(raw: String, latency_ms: Integer, meta: Hash)
def propose(task:, prompt:, context:, attempt:, feedback: [])
```

1. Add a provider class implementing `#propose`. Send `prompt` as the system/user
   message with `context` as JSON, and on retries include `feedback` (the rule errors
   from the previous attempt). Return the model's text unchanged. Raise
   `Agent::Provider::Timeout` or `Agent::Provider::Error` on transport problems so the
   runner retries with backoff.
2. Register it in `Agent::Provider.build` and set `provider:` in `config/agent.yml`.
   Keep the key in credentials, not in the repo.
3. Change nothing else. Parsing, validation, retries, fallback, approvals, logging and
   evals already treat the output as untrusted text.

**Shopify:** a live webhook would plug in at `Imports::ShopifyJson`. Add
`POST /webhooks/shopify/orders`, verify the `X-Shopify-Hmac-Sha256` header, then call
`Imports::ShopifyJson.call(request.raw_post)`. The JSON adapter already reads the
orders/create shape, including the delivery-date note attribute.

---

## What's not production-ready yet

- **Real LLM provider.** Only the mock exists. A real one also needs cost and rate
  limits, prompt/version tracking per run, and PII minimisation in the context it sends.
- **Auth and roles.** There are no logins; every decision is recorded as "Ops (demo
  user)". It needs accounts, roles (who may approve production vs. messages) and
  per-user audit.
- **Live Shopify webhooks.** Imports are file-based (see above). Webhooks would also
  need retries, idempotency keys and syncing capacity back to Shopify's slot limits.
- **PayNow reconciliation.** Payments are still marked by hand. It would need bank
  statement or API matching against order references.
- **Sending messages.** The outbox is in-app only. Real email/WhatsApp needs a provider,
  templates approved for the channel, and bounce/reply handling.
- **Inventory.** Ingredient stock is a static on-hand figure. Goods received,
  consumption and wastage aren't modelled; butter lots are.
- **Deployment.** It's set up for local use (SQLite, in-process jobs in development).
  The Rails defaults for production (Solid Queue/Cable/Cache, Dockerfile) are present
  but not configured or tested for a real deployment.

---

## Repo tour

| Path | What's there |
|---|---|
| `app/services/production/` | `Planner`, `BillOfMaterials`, `Demand`, `Capacity`, `ButterStock`, `Calendar`, `Settings` |
| `app/services/pricing/` | `Quote`, `DeliveryFee`, `PromoCheck`, `Bundle` |
| `app/services/orders/place.rb` | One path for placing orders: price → cut-off → capacity → save |
| `app/services/imports/` | Shopify CSV/JSON and Google Form CSV importers |
| `app/services/agent/` | `Provider`, `MockProvider`, `Runner`, `Decision`, `Batch`, `tasks/`, `mock/` |
| `app/services/anomalies/detectors.rb` | The six deterministic anomaly checks |
| `app/services/evals/` | Eval world, 27 cases, suite |
| `app/services/demo/` | Synthetic data generator and sample import files |
| `config/catalog.yml` · `production.yml` · `agent.yml` | Recipes and SKUs · calendar and yields · agent settings |
| `docs/original-system.md` | The 2023 system reverse-engineered: tab map, rules, metrics, 22 bugs |
| `scripts/explore/` | Read-only, PII-redacting scripts used for that analysis |

Stack: Rails 8.1, Ruby 4.0, SQLite, Hotwire (Turbo Frames and Streams, Stimulus) and
Tailwind CSS 4, with no Node and no runtime dependencies beyond Rails defaults (plus
`csv`).

---

## Data and privacy

The original workbook holds real customer names, emails, phone numbers and addresses.
It stayed in a git-ignored `private/` folder. The exploration scripts print only headers,
formulas and aggregates; redact emails, phones, the UEN and Sheets' cached
`DUMMYFUNCTION` values; and never write to disk. `bin/check-staged` blocks commits that
stage spreadsheets, keys, `.env` files or databases.

Everything in this repo (seeds, fixtures, sample files, screenshots) is synthetic:
`example.com` emails, `+65 0000` numbers and fictional business details.

The app treats customer details as sensitive anyway:

- **Masked by default.** Lists, approval previews, messages and agent proposal
  summaries show `Tanya S.` and `ta•••@example.com`.
- **Revealed on request.** Full contact details appear only on an order page, after
  *Show contact details*, and each reveal is logged.
- **Kept out of logs.** Names, emails, phones, postcodes and search terms are filtered
  from request logs.
- **Minimised for the agent.** It gets only what a task needs: a first name for
  messages, and opaque customer IDs for anomaly scans.
