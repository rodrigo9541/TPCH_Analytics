# tpch_analytics

A dbt project built on Snowflake's built-in TPC-H sample dataset. It transforms raw supply-chain order data into a set of clean, documented, and tested models ready for BI dashboards.

---

## Table of Contents

- [Project Overview](#project-overview)
- [Data Source](#data-source)
- [Project Structure](#project-structure)
- [Model Layers](#model-layers)
  - [Staging](#staging)
  - [Intermediate](#intermediate)
  - [Marts](#marts)
- [Materializations](#materializations)
- [Macros](#macros)
- [Tests](#tests)
- [Packages](#packages)
- [Setup & Usage](#setup--usage)
- [Design Decisions](#design-decisions)

---

## Project Overview

This project demonstrates a production-style dbt project layout using the TPC-H benchmark dataset available natively in Snowflake (`SNOWFLAKE_SAMPLE_DATA.TPCH_SF1`). No data loading is required.

The end result is a set of fact and dimension tables inside a dedicated `ANALYTICS` database that can be connected directly to a BI tool (Tableau, Looker, Power BI, etc.) for:

- Order volume and revenue reporting
- Customer lifetime value analysis
- Geographic (nation/region) revenue trends over time
- Supplier analysis

---

## Data Source

| Database | Schema | Description |
|---|---|---|
| `SNOWFLAKE_SAMPLE_DATA` | `TPCH_SF1` | TPC-H benchmark at scale factor 1 (~1 GB) |

### Source Tables Used

| Table | Description | Rows (approx.) |
|---|---|---|
| `ORDERS` | Customer order headers | 1.5 million |
| `LINEITEM` | Individual line items per order | 6 million |
| `CUSTOMER` | Customer master data | 150,000 |
| `SUPPLIER` | Supplier master data | 10,000 |
| `NATION` | Nation reference | 25 |
| `REGION` | Region reference | 5 |

---

## Project Structure

```
tpch_analytics/
├── dbt_project.yml               # Project config, materializations, schema assignments
├── packages.yml                  # External package dependencies
│
├── macros/
│   ├── calculate_line_revenue.sql  # Reusable revenue formula (price × (1 - discount))
│   └── generate_schema_name.sql    # Overrides default schema naming behaviour
│
├── models/
│   ├── staging/
│   │   └── tpch/
│   │       ├── _tpch__sources.yml      # Source definitions and source tests
│   │       ├── _tpch__models.yml       # Staging model docs and tests
│   │       ├── stg_tpch__orders.sql
│   │       ├── stg_tpch__lineitems.sql
│   │       ├── stg_tpch__customers.sql
│   │       ├── stg_tpch__suppliers.sql
│   │       ├── stg_tpch__nations.sql
│   │       └── stg_tpch__regions.sql
│   │
│   ├── intermediate/
│   │   ├── _int__models.yml
│   │   ├── int_order_items_enriched.sql      # Line items joined to order headers
│   │   └── int_customer_order_summary.sql    # Customer-level order aggregation
│   │
│   └── marts/
│       ├── core/
│       │   ├── _core__models.yml
│       │   ├── dim_customers.sql     # Customer dimension with lifetime metrics
│       │   ├── dim_suppliers.sql     # Supplier dimension with geography
│       │   └── fct_orders.sql        # Order-grain fact table
│       └── finance/
│           ├── _finance__models.yml
│           └── fct_revenue_by_nation.sql   # Monthly revenue by nation/region
│
└── tests/
    └── assert_positive_order_revenue.sql   # Singular test: no order has ≤ 0 revenue
```

---

## Model Layers

### Staging

**Location:** `models/staging/tpch/`  
**Materialization:** `view`  
**Target schema:** `ANALYTICS.STAGING`

Staging models are the single point of contact with the raw source. Each model maps 1:1 to a source table and does only two things:

1. Rename columns from the cryptic TPC-H convention (e.g. `o_orderkey`) to readable snake_case (`order_key`).
2. Cast types where needed.

No business logic, no joins, no filtering. This keeps the source interface clean and makes it easy to swap out the underlying source later without touching downstream models.

| Model | Source Table | Purpose |
|---|---|---|
| `stg_tpch__orders` | `ORDERS` | Order headers |
| `stg_tpch__lineitems` | `LINEITEM` | Line items |
| `stg_tpch__customers` | `CUSTOMER` | Customer records |
| `stg_tpch__suppliers` | `SUPPLIER` | Supplier records |
| `stg_tpch__nations` | `NATION` | Nation lookup |
| `stg_tpch__regions` | `REGION` | Region lookup |

---

### Intermediate

**Location:** `models/intermediate/`  
**Materialization:** `ephemeral`  
**Target schema:** N/A (compiled as CTEs inline)

Intermediate models handle complex joins and transformations that would otherwise be duplicated across multiple mart models. They are ephemeral — meaning they are never written to the database, but are inlined as CTEs wherever they are referenced.

| Model | Description |
|---|---|
| `int_order_items_enriched` | Joins `stg_tpch__lineitems` to `stg_tpch__orders`. Applies the `calculate_line_revenue` macro to compute line-level revenue and revenue-with-tax. |
| `int_customer_order_summary` | Aggregates `int_order_items_enriched` to the customer level. Joins nations for geography. Used by `dim_customers` to populate lifetime metrics without repeating the aggregation logic. |

---

### Marts

**Location:** `models/marts/`  
**Materialization:** `table`  
**Target schemas:** `ANALYTICS.CORE`, `ANALYTICS.FINANCE`

Mart models are the BI-facing layer. They are wide, denormalized, and optimized for query speed. All mart tables carry a surrogate key generated via `dbt_utils.generate_surrogate_key`.

#### core/

| Model | Grain | Description |
|---|---|---|
| `dim_customers` | One row per customer | Customer attributes enriched with nation, region, and lifetime order/revenue metrics. |
| `dim_suppliers` | One row per supplier | Supplier attributes enriched with nation and region. |
| `fct_orders` | One row per order | Order-level revenue, quantity, and line item count. Joins to `dim_customers` via `customer_key`. |

#### finance/

| Model | Grain | Description |
|---|---|---|
| `fct_revenue_by_nation` | One row per nation per month | Monthly aggregation of orders, revenue, and quantity by nation and region. Designed for time-series geographic dashboards. |

---

## Materializations

| Layer | Materialization | Rationale |
|---|---|---|
| Staging | `view` | Always reflects the latest source data. No storage cost. Renaming columns is cheap to re-run. |
| Intermediate | `ephemeral` | Reusable logic without creating unnecessary objects in the database. The SQL is inlined as a CTE in the final query. |
| Marts | `table` | BI tools query these frequently. Materializing as tables avoids re-scanning millions of raw source rows on every dashboard load. |

---

## Macros

### `calculate_line_revenue(extended_price, discount_percentage)`

**File:** `macros/calculate_line_revenue.sql`

Encapsulates the TPC-H line revenue formula so it is defined once and reused consistently across intermediate and mart models.

```sql
(extended_price * (1 - discount_percentage))
```

**Why a macro?** If the discount formula changes (e.g. rounding rules, currency conversion), there is a single place to update it rather than hunting across multiple models.

---

### `generate_schema_name(custom_schema_name, node)`

**File:** `macros/generate_schema_name.sql`

Overrides dbt's default schema naming behaviour. By default, dbt prefixes custom schemas with the target schema (e.g. `DEV_staging`). This override drops the prefix so schemas are named exactly as specified in `dbt_project.yml` (e.g. `STAGING`, `CORE`, `FINANCE`).

```
Default dbt behaviour:  ANALYTICS.DEV_staging
With this macro:        ANALYTICS.STAGING
```

This keeps schema names environment-agnostic and clean for BI tool connections.

---

## Tests

Tests are defined in two places:

### Generic tests (YAML)

Defined inline on model and source YAML files using the `data_tests:` key. Covers:

| Test | Applied to |
|---|---|
| `unique` | All primary keys across sources, staging, and mart models |
| `not_null` | All primary and foreign keys, required metric columns |
| `accepted_values` | `order_status` (valid values: `O`, `F`, `P`) |
| `relationships` | `fct_orders.customer_key` → `dim_customers.customer_key` |

### Singular test

**File:** `tests/assert_positive_order_revenue.sql`

Returns rows from `fct_orders` where `total_revenue <= 0`. The test passes when zero rows are returned. This guards against broken discount logic producing nonsensical revenue figures.

---

## Packages

**File:** `packages.yml`

| Package | Version | Usage |
|---|---|---|
| `dbt-labs/dbt_utils` | `>=1.0.0, <2.0.0` | `generate_surrogate_key` macro used to produce consistent surrogate keys on all dimension and fact tables |

Install packages before running the project:

```bash
dbt deps
```

---

## Setup & Usage

### Prerequisites

- Python 3.8+
- Snowflake account (free trial works)
- dbt-snowflake installed

```bash
pip install dbt-snowflake
```

### Connection configuration

The Snowflake connection is defined in `~/.dbt/profiles.yml`:

```yaml
tpch_analytics:
  target: dev
  outputs:
    dev:
      type: snowflake
      account: <your-account-identifier>   # e.g. guxsemq-zr62140
      user: <your-username>
      password: <your-password>
      role: ACCOUNTADMIN
      warehouse: COMPUTE_WH
      database: ANALYTICS
      schema: DEV
      threads: 4
```

### One-time Snowflake setup

Create the target database before running dbt:

```sql
CREATE DATABASE IF NOT EXISTS ANALYTICS;
```

### Running the project

```bash
# Navigate to the project directory
cd E:\tpch_analytics

# Install packages
dbt deps

# Verify Snowflake connection
dbt debug

# Build all models
dbt run

# Run all tests
dbt test

# Build and test in one command
dbt build

# Generate and serve documentation
dbt docs generate
dbt docs serve
```

### Running specific layers

```bash
# Staging models only
dbt run --select staging

# Marts only
dbt run --select marts

# Single model and all its upstream dependencies
dbt run --select +fct_orders
```

---

## Design Decisions

**Staging models are views, not tables.**  
Staging only renames columns — it adds no value to cache that. Views stay fresh automatically and cost nothing to store.

**Intermediate models are ephemeral.**  
`int_order_items_enriched` is referenced by both `fct_orders` and `fct_revenue_by_nation`. Making it ephemeral avoids writing an intermediate table to the database while still avoiding SQL duplication. The tradeoff is that the CTE gets compiled into every model that references it — acceptable at this scale.

**Surrogate keys on all mart models.**  
Natural keys from TPC-H are integers, which could collide if the source ever changes or multiple sources are combined. Hashed surrogate keys (`dbt_utils.generate_surrogate_key`) are stable and work across any BI tool join.

**Separate schemas per mart domain.**  
`CORE` contains entities relevant to any analyst (customers, suppliers, orders). `FINANCE` contains revenue-specific aggregations. This separation makes it easy to grant narrow permissions — a finance analyst can be given access to `ANALYTICS.FINANCE` without exposing raw customer data.

**Custom `generate_schema_name` macro.**  
dbt's default behaviour appends the target schema as a prefix (`DEV_staging`), which is noisy in a single-environment setup. The override makes schemas predictable and clean (`STAGING`, `CORE`, `FINANCE`) regardless of the target name in `profiles.yml`.
