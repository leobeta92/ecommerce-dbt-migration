# E-commerce Analytics: Legacy SQL → dbt Migration

A dbt project that rebuilds a DTC e-commerce company's order reporting layer in BigQuery. It replaces a set of hand-run `CREATE OR REPLACE` / `MERGE` / `UPDATE` scripts with a tested, documented, layered dbt DAG that produces a single analysis-ready table, **`fct_orders`** (one row per order), used by marketing and inventory stakeholders in self-service BI (Looker Studio).

> **Showcase repository.** This is a sanitized excerpt of a production project, shared to show modeling approach, conventions, and business logic. It is not the full codebase and is not meant to be cloned or run: some upstream models are omitted, and project IDs, domains, and identifying details have been replaced with placeholders. No data is included.

## The business problem

The company replatformed from **BigCommerce to Shopify**. That left order history split across two systems with different schemas, different URL structures, and different definitions of things like "discount" and "subtotal." On top of that:

- **Attribution lived in scripts.** Channel attribution was assigned by an `UPDATE` statement run against a table populated by a separate `MERGE` from GA4. Logic was duplicated, order-dependent, and hard to audit.
- **GA4's default channel groups didn't fit the business.** Customer-service-placed orders were landing in *Direct*, Shopping/PMax campaigns weren't separated from Search, and campaign traffic that lost its UTM parameters was indistinguishable from true direct traffic.
- **Metric definitions weren't written down.** "Revenue" meant different things depending on who wrote the query.

The goal of the migration: one table, one set of definitions, continuous across both platforms, with tests that catch regressions.

## What this project does

- **Unifies BigCommerce history and live Shopify orders** into a single order grain with consistent metric definitions (subtotal with/without discounts, shipping, tax, refunds, COGS).
- **Owns channel attribution** with a custom rule set (14 channels) applied to every source/medium/campaign/landing-page combination ever seen on the site, instead of GA4's built-in groupings. Notable rules:
  - *Store Order*: orders placed by customer service (draft orders, CS email, or a CS landing-page parameter), kept out of marketing channels.
  - *Paid Shopping* vs *Paid Search*: Shopping and Performance Max split out from text search, including `gad_source` clicks GA4 reports as direct.
  - *Direct – Lost Attribution*: sessions reported as direct whose landing page still carries query parameters, i.e. campaign traffic that lost its UTMs, tracked separately from true direct.
  - *AI Search/Chatbot*: referrals from ChatGPT, Claude, Perplexity, and Gemini.
- **Joins email subscription context from Klaviyo**, so each order shows whether the customer was already subscribed, subscribed that day, or unsubscribed at the time of purchase.
- **Adds analysis-ready segments**: AOV cohort, coupon vs. non-coupon order, free-shipping order, single-item ("standalone") order, and cleaned landing page / URL slug for comparing BigCommerce and Shopify pages year over year.

## Stack

| Layer | Tool |
|---|---|
| Warehouse | BigQuery |
| Transformation | dbt (developed on dbt Fusion 2.0 preview; tests use the `arguments:` syntax from dbt ≥ 1.10.5) |
| Shopify ingestion | Custom Python ELT on a daily GitHub Actions schedule (Shopify GraphQL API → BigQuery) |
| Email/CRM ingestion | Airbyte (Klaviyo profiles, landed as JSON) |
| Web analytics | GA4 BigQuery export (`events_*`) |
| Historical orders | Static BigCommerce tables in BigQuery |
| BI | Looker Studio |

## Lineage

```mermaid
flowchart LR
  subgraph Sources
    S1[(shopify.orders)]
    S2[(transactions.orders_table<br/>BigCommerce history)]
    S3[(klaviyo.profiles)]
    S4[(transactions.orders_attribution)]
    S5[(ga4 events_*)]
  end

  subgraph Staging
    stg_shop[stg_shopify__orders]
    stg_hist[stg_hist_transactions__orders]
    stg_kl[stg_klaviyo__profiles]
    stg_attr[stg_ga4__orders_attribution]
    stg_ev[stg_ga4__raw_events]
  end

  subgraph Intermediate
    int_shop[int_orders__shopify]
    int_hist[int_hist_transactions__orders]
    int_kl[int_klaviyo__profile_summaries]
    int_kl_d[int_klaviyo__profile_summaries_distinct]
    int_traffic[int_reference__traffic_attribution_unioned<br/><i>incremental</i>]
    int_chan[int_reference__traffic_attribution_unioned_w_channel]
    int_union[int_orders_unioned]
  end

  S1 --> stg_shop --> int_shop
  S2 --> stg_hist --> int_hist
  S3 --> stg_kl --> int_kl --> int_kl_d
  S4 --> stg_attr --> int_traffic
  S5 --> stg_ev --> int_traffic
  S2 -. full refresh only .-> int_traffic
  int_traffic --> int_chan

  int_shop --> int_union
  int_hist --> int_union
  int_kl_d --> int_union
  int_chan --> int_union
  int_union --> fct[fct_orders]
```

## Project structure

```
├── dbt_project.yml
├── models/
│   ├── sources.yml          # source definitions, PK tests, freshness checks
│   ├── staging/             # 1:1 with sources: renames, casts, JSON extraction, timezone conversion
│   ├── intermediate/        # business logic: metric definitions, attribution rules, dedup, union
│   └── marts/
│       ├── fct_orders.sql   # final table for BI
│       └── marts.yml        # column-level definitions and tests
└── original-sql/            # the legacy scripts this project replaces, kept for comparison
```

### Layer conventions

- **Staging** (views): one model per source table. Renaming to snake_case, casting, extracting Klaviyo JSON attributes, converting UTC timestamps to `America/New_York`. No joins, no business logic.
- **Intermediate**: where metric definitions live. Each platform's orders are shaped to a common schema before the union, so `int_orders_unioned` only has to stack them and enrich.
- **Marts** (tables): `fct_orders`, the only model stakeholders query.

## Key models

| Model | What it does |
|---|---|
| `int_orders__shopify` | Derives a normalized `order_status` from Shopify's separate financial/fulfillment/cancel fields; splits refunds into subtotal, shipping, and tax components; separates product discounts from shipping and free-gift discounts. |
| `int_hist_transactions__orders` | Re-derives BigCommerce totals so they match the Shopify definitions. |
| `int_reference__traffic_attribution_unioned` | **Incremental (merge)** table of every distinct source/medium/campaign/landing-page combination seen on the site. Daily runs scan a rolling 7-day GA4 window; a full refresh also backfills from BigCommerce history. |
| `int_reference__traffic_attribution_unioned_w_channel` | The channel attribution rule set, applied once per traffic combination rather than per order. Rule order matters: earlier `WHEN` clauses win. |
| `int_klaviyo__profile_summaries_distinct` | Collapses multiple Klaviyo profiles per email into one row for joining. |
| `int_orders_unioned` | Stacks both platforms, joins attribution and Klaviyo, builds landing-page cleanup and AOV cohorts. |
| `fct_orders` | Adds standalone-order flag and email status at the time of order. |

## Metric definitions

Full column documentation lives in [`models/marts/marts.yml`](models/marts/marts.yml) and in the generated dbt docs. The core revenue fields:

| Column | Definition |
|---|---|
| `sub_total_without_discounts` | Product revenue before product-level discounts |
| `sub_total_with_discounts` | Product revenue after product-level discounts (excludes shipping and free-gift discounts) |
| `shipping` | Shipping paid by the customer after shipping discounts |
| `total_value_ex_tax` | `sub_total_with_discounts + shipping`. Basis for AOV cohorts. |
| `total_refunds` | Subtotal refunds + shipping refunds |
| `cogs` | Σ(unit cost × quantity) from line items |

## Testing

- **Source tests**: `unique` / `not_null` on primary keys for Shopify and BigCommerce tables.
- **Source freshness**: `shopify.orders` warns after 24 hours and errors after 48, which catches a failed daily ingestion run.
- **Mart tests**: `order_id` unique and not null; `order_status` restricted to an accepted list spanning both platforms; conditional `accepted_values` tests confirming the derived flags (`free_shipping_order`, `standalone_order`) agree with the columns they're computed from.

## What's omitted from this excerpt

To keep the showcase focused on the order-reporting path, a few models from the production project are not included here, such as `int_shopify__orders_product_cogs` (line-item COGS, free-gift discounts, SKU and product lists), which `int_orders__shopify` references. Sources for products, variants, collections, and categories are declared in `sources.yml` because they feed models outside this excerpt.

## Legacy → dbt: what changed

| Before (`original-sql/`) | After |
|---|---|
| `orders_table.sql`: one `CREATE OR REPLACE` combining orders, attribution, COGS, and coupons | Split into staging → intermediate → mart, each step testable on its own |
| `ga4_merge.sql`: hand-run `MERGE` of a 2-day GA4 window | Incremental model with a rolling 7-day lookback to catch late-settling GA4 attribution |
| `update_attribution_table.sql`: `UPDATE ... SET channel_group = CASE` on new rows only | Rules live in one model and are reapplied to all history on every run, so a rule change no longer needs a backfill script |
| Definitions in people's heads | Column-level docs and tests in `marts.yml` |

## Roadmap

- [ ] Staging-layer documentation and tests (`_staging.yml`)
- [ ] Line-item and product/category marts using the Shopify product, variant, and collection sources already declared
- [ ] Unit tests for the channel attribution rules
- [ ] CI: `dbt build` on pull requests via GitHub Actions
