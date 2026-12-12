create index ix_customer_product_reference_customerid
    on customer_product_reference (customerid);
create index ix_customer_product_reference_manufacturersku
    on customer_product_reference (manufacturersku);

create index ix_sales_order_delivery_address
    on sales_order (customerid, deliveryaddressid);
create index ix_sales_order_billing_address
    on sales_order (customerid, billingaddressid);

create index ix_order_line_manufacturersku
    on order_line (manufacturersku);
create index ix_order_line_customer_product
    on order_line (customerproductreferenceid, manufacturersku);
create index ix_order_line_amendment_employeeid
    on order_line_amendment (employeeid);

create index ix_inventory_balance_warehouseid
    on inventory_balance (warehouseid);
create index ix_reservation_orderlineid
    on reservation (orderlineid);
create index ix_reservation_inventorybalanceid
    on reservation (inventorybalanceid);
create index ix_stock_movement_inventorybalanceid
    on stock_movement (inventorybalanceid);

create index ix_reservation_release_reservationid
    on reservation_release (reservationid);
create index ix_reservation_release_orderlineamendmentid
    on reservation_release (orderlineamendmentid);

create index ix_shipment_salesorderid
    on shipment (salesorderid);
create index ix_shipment_warehouseid
    on shipment (warehouseid);
create index ix_shipment_line_shipmentid
    on shipment_line (shipmentid);
create index ix_shipment_line_reservationid
    on shipment_line (reservationid);

create index ix_delivery_update_shipmentid
    on delivery_update (shipmentid);
create index ix_fulfillment_issue_orderlineid
    on fulfillment_issue (orderlineid);
create index ix_fulfillment_issue_shipmentid
    on fulfillment_issue (shipmentid);
create index ix_fulfillment_issue_responsibleemployeeid
    on fulfillment_issue (responsibleemployeeid);
create index ix_follow_up_activity_issueid
    on follow_up_activity (issueid);
create index ix_follow_up_activity_employeeid
    on follow_up_activity (employeeid);
create index ix_invoice_line_invoiceid
    on invoice_line (invoiceid);

-- Additional query-driven indexes on columns outside the PKs and FKs.
create index ix_stock_movement_movementdatetime
    on stock_movement (movementdatetime);       -- Query 2 daily range

create index ix_warehouse_warehousename
    on warehouse (warehousename);               -- Queries 1 and 2 display order

create index ix_sales_order_requesteddeliverydate
    on sales_order (requesteddeliverydate);     -- Query 3 worklist order

create index ix_sales_order_date_history_salesorderid
    on sales_order_date_history (salesorderid);
