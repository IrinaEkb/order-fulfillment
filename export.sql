\set ON_ERROR_STOP on
\pset format csv
\pset footer off
SET search_path = fulfillment, pg_catalog;
\o tableau/01_business_overview.csv
\ir reports/01_business_overview.sql
\o
\o tableau/02_monthly_fulfillment.csv
\ir reports/02_monthly_fulfillment.sql
\o
\o tableau/03_warehouse_delivery.csv
\ir reports/03_warehouse_delivery.sql
\o
\o tableau/04_open_orders.csv
\ir reports/04_open_orders.sql
\o
