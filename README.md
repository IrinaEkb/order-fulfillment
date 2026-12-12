# Order Fulfillment Database & Operations Analytics

<p align="center">
  <a href="docs/project-banner.svg">
    <img src="docs/project-banner.svg" alt="Order fulfillment PostgreSQL database project" width="100%">
  </a>
</p>

## Overview

This individual academic project designs a PostgreSQL database for a fictional electrical equipment distributor. The database supports the operational process from customer order entry through inventory reservation, partial shipment, delivery tracking, issue follow-up and invoicing.

The central goal was to build a reliable relational structure for a process in which one order can contain several products, inventory can be allocated from different warehouses and an order line can be fulfilled through multiple shipments. Tableau and SQL reports demonstrate how the resulting database can support daily order-management decisions.

All customers, orders, products, shipments and financial values in this repository are synthetic.

| Project scope | Implementation |
| --- | --- |
| Database model | 23 related PostgreSQL tables |
| Business rules | 37 documented rules reflected in relationships, constraints and transaction logic |
| Automation | 2 stored procedures, 2 trigger functions and 1 reporting view |
| Performance | 28 explicit indexes supporting joins and operational queries |
| Reporting | SQL KPI queries, a Tableau dashboard and a daily open-order worklist |

## What This Project Does

- Records customer orders with one or more order lines.
- Keeps requested, confirmed and expected dates at the appropriate business level.
- Reserves a specific product quantity from a specific warehouse inventory balance.
- Supports partial shipments and fulfillment from multiple warehouses.
- Records receipts and dispatches as auditable stock movements.
- Tracks delivery events, fulfillment issues, employee follow-ups and order-line amendments.
- Connects confirmed shipments with invoices and invoice lines.
- Calculates agreed, shipped and outstanding quantities without duplicating split shipments.
- Produces operational KPIs and a prioritized open-order worklist.

## System Architecture

The relational model is the core of the project. Procedures and triggers enforce multi-table business operations, while views and queries prepare consistent outputs for operations reporting.

<p align="center">
  <a href="docs/architecture.svg">
    <img src="docs/architecture.svg" alt="System architecture" width="88%">
  </a>
</p>

**Operational flow**

`Customer order → inventory reservation → stock movement → partial or complete shipment → delivery update → invoice`

## Database Design

I developed the model in two stages. The conceptual ERD defines business entities, relationships, cardinality and optionality. The physical ERD translates the design into PostgreSQL tables with data types, primary keys, foreign keys, unique constraints and checks.

<p align="center">
  <a href="docs/conceptual-erd.pdf">
    <img src="docs/conceptual-erd.png" alt="Conceptual ERD" width="47%">
  </a>
  <a href="docs/physical-erd.pdf">
    <img src="docs/physical-erd.png" alt="Physical ERD" width="47%">
  </a>
</p>

<p align="center"><em>Conceptual ERD and physical ERD. Click either preview to open the full-size PDF.</em></p>

### Key Design Decisions

| Design decision | Reason |
| --- | --- |
| Separate `sales_order` and `order_line` | Header-level customer and payment data is stored once while each product keeps its own quantity, price and delivery commitments. |
| Separate `inventory_balance` by product and warehouse | The same SKU can have different available quantities at different distribution centers. |
| Model `reservation` independently from `shipment_line` | Inventory can be reserved before dispatch and consumed through one or more partial shipments. |
| Use `stock_movement` with receipt and dispatch subtypes | Shared movement data is stored once while inbound and outbound references remain specific to their movement type. The specialization is total and disjoint. |
| Link a fulfillment issue to an order line or a shipment | The XOR rule distinguishes product-level shortages from shipment-level delivery problems. |
| Store amendments and reservation releases separately | Original order quantities remain traceable when an accepted amendment reduces a commitment. |
| Add an append-only delivery-date history | Every actual change preserves the old date, new date and timestamp. The history record participates in the same transaction as the order update. |
| Connect invoices to confirmed shipment lines | Billed quantity and agreed price can be reconciled against the dispatch that generated the invoice. |

The model is normalized through Third Normal Form. Most relations also satisfy Boyce-Codd Normal Form. The documented exception is `sales_order`, where a business dependency is retained to represent the order document accurately.

## Database Logic & Reliability

### Order Entry

[`record_customer_order`](sql/03_orders.sql) creates an order header and its lines as one transaction. It validates the customer, addresses, product references, quantities and prices before completing the order.

### Partial Shipment Posting

[`record_partial_shipment`](sql/04_shipments.sql) posts one or more shipment lines, creates dispatch movements and updates inventory and reservations. Row-level locks protect the selected reservation and inventory records. An advisory lock prevents simultaneous reuse of the same shipment identifier, and repeated posting is rejected to support idempotent processing.

### Requested Delivery Date History

[`02_date_history.sql`](sql/02_date_history.sql) records a history row only when the requested date actually changes. A second trigger prevents later updates or deletions from the history table. A rollback reverses both the order change and its history entry.

### Data Integrity

- Primary and foreign keys preserve entity and relationship integrity.
- Composite unique constraints prevent duplicate order items, inventory balances and customer product references.
- Check constraints reject invalid quantities and unchanged history dates.
- Controlled procedures prevent overshipment and inventory from falling below available stock.
- [`reconcile.sql`](tests/reconcile.sql) verifies inventory movements, reservation consumption, delivery records and invoicing consistency.
- [`05_indexes.sql`](sql/05_indexes.sql) adds foreign-key and query-driven indexes for operational access paths.

## Operations Reporting

The reporting layer uses the latest accepted quantity, sums dispatched units before joining order data and calculates the remaining commitment as agreed quantity minus shipped quantity. This prevents split shipments from duplicating order value.

<p align="center">
  <a href="tableau/dashboard.webp">
    <img src="tableau/dashboard.webp" alt="Order fulfillment and delivery performance dashboard" width="47%">
  </a>
  <a href="docs/daily-order-worklist.png">
    <img src="docs/daily-order-worklist.png" alt="Daily open-order worklist" width="47%">
  </a>
</p>

<p align="center"><em>Tableau performance dashboard and daily order worklist. Click either preview to open the full-size image.</em></p>

### Key Metrics

| Metric | Result |
| --- | ---: |
| Total orders | 48 |
| Fully shipped orders | 30 |
| Partially shipped orders | 12 |
| Unshipped orders | 6 |
| Fulfillment rate | 62.5% |
| Total order value | $157,681.20 |
| Outstanding order value | $43,140.00 |
| Outstanding units | 663 |
| On-time delivery rate | 62.5% |
| Average delay among late deliveries | 3.22 days |

### Selected Findings

- Eighteen orders still require shipment activity. Twelve are partially shipped and six have no dispatch.
- Surge protectors represent $35,055, or 81.3%, of outstanding order value. This makes supply confirmation for that product the largest backlog priority by value.
- The daily worklist identifies six relay orders requiring follow-up on December 12, covering 187 units and $5,142.50 in open value.
- Atlanta has the lowest on-time percentage in this synthetic sample. A next analysis would review its late shipments by carrier and route before assigning a cause.

The sample generator deliberately creates constrained products and varying delivery outcomes. These findings demonstrate the reporting workflow and do not represent actual company performance.

## Repository Structure

```text
order-fulfillment-analytics/
├── sql/
│   ├── 01_schema.sql              # 23 tables, sequences and constraints
│   ├── 02_date_history.sql        # history and protection triggers
│   ├── 03_orders.sql              # order-entry procedure
│   ├── 04_shipments.sql           # partial-shipment procedure
│   ├── 05_indexes.sql             # foreign-key and query indexes
│   └── 06_line_status.sql         # reusable fulfillment-status view
├── data/
│   └── seed.sql                   # synthetic portfolio dataset
├── reports/                       # KPI and operations queries
├── tests/                         # transaction, history and reconciliation tests
├── tableau/                       # workbook, CSV sources and dashboard preview
├── docs/                          # architecture, ERDs and worklist visual
├── run.sql                        # complete database build
├── test.sql                       # optional transaction tests
└── export.sql                     # refresh reporting CSV files
```

## Tech Stack

- PostgreSQL 16
- SQL and PL/pgSQL
- Crow's Foot data modeling
- DataGrip
- Tableau Public
- Git and GitHub

## How to Run

Tested with PostgreSQL 16.2. From the repository root, create an empty database and run the complete build.

```sh
createdb fulfillment_demo
psql -X -d fulfillment_demo -f run.sql
```

For DataGrip or pgAdmin, connect to an empty PostgreSQL database and execute the entire [run.sql](run.sql) file once. It creates the fulfillment schema and stops if it already exists. The files under sql/ and data/ are included in this script. Use reports/ for subsequent queries after setting the search path to fulfillment, pg_catalog.

The build creates the `fulfillment` schema, all tables, constraints, procedures, triggers, indexes, the reporting view and the synthetic dataset. It then runs reconciliation checks and returns the business overview KPI row.

To refresh the CSV files used by Tableau, run the following command.

```sh
psql -X -d fulfillment_demo -f export.sql
```

Optional transaction and date-history tests can be run once on a disposable build.

```sh
psql -X -d fulfillment_demo -f test.sql
```

The manual concurrency exercises in [`tests/concurrency.sql`](tests/concurrency.sql) use two database sessions. Some calls intentionally fail to verify overshipment, insufficient inventory, rollback and duplicate shipment protection.

## Project Scope

This was an individual project. I completed the business analysis, conceptual and physical data modeling, normalization, PostgreSQL implementation, transaction logic, testing, SQL reporting and Tableau visualization.

The repository describes a fictional business process and contains synthetic data only. It is not connected with or based on internal data from any employer or real company.
