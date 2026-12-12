create sequence customer_seq;
create sequence customer_address_seq;

create sequence customer_product_reference_seq;
create sequence sales_order_date_history_seq;

create sequence sales_order_seq;
create sequence order_line_seq;
create sequence employee_seq;
create sequence order_line_amendment_seq;
create sequence warehouse_seq;
create sequence inventory_balance_seq;
create sequence reservation_seq;
create sequence stock_movement_seq;
create sequence reservation_release_seq;
create sequence shipment_seq;
create sequence shipment_line_seq;
create sequence delivery_update_seq;
create sequence fulfillment_issue_seq;
create sequence follow_up_activity_seq;
create sequence invoice_seq;
create sequence invoice_line_seq;

create table customer (
    customerid bigint default nextval('customer_seq') not null,
    customername varchar(160) not null,
    contactname varchar(160),
    contactemail varchar(254),
    contactphone varchar(30),
    constraint pk_customer primary key (customerid)
);

create table customer_address (
    addressid bigint default nextval('customer_address_seq') not null,
    customerid bigint not null,
    addressline1 varchar(200) not null,
    addressline2 varchar(200),
    city varchar(120) not null,
    stateorregion varchar(120) not null,
    postalcode varchar(80) not null,
    country varchar(120) not null,
    constraint pk_customer_address primary key (addressid),
    constraint uq_customer_address_owner_address unique (customerid, addressid),
    constraint fk_customer_address_customerid
        foreign key (customerid) references customer (customerid)
);

create table product (
    manufacturersku varchar(40) not null,
    productmodel varchar(160) not null,
    productdescription varchar(500) not null,
    unitofmeasure varchar(40) not null,
    constraint pk_product primary key (manufacturersku)
);

create table customer_product_reference (
    customerproductreferenceid bigint default nextval('customer_product_reference_seq') not null,
    customerproductcode varchar(80) not null,
    isactive boolean not null,
    customerid bigint not null,
    manufacturersku varchar(40) not null,
    constraint pk_customer_product_reference primary key (customerproductreferenceid),
    constraint uq_customer_product_reference_reference_sku unique (customerproductreferenceid, manufacturersku),
    constraint fk_customer_product_reference_customerid
        foreign key (customerid) references customer (customerid),
    constraint fk_customer_product_reference_manufacturersku
        foreign key (manufacturersku) references product (manufacturersku)
);

-- Keep one active version per customer and customer code.
create unique index ux_customer_product_reference_active_code
    on customer_product_reference (customerid, customerproductcode)
    where isactive = true;

create table sales_order (
    salesorderid bigint default nextval('sales_order_seq') not null,
    customerpurchaseordernumber varchar(80) not null,
    orderdate date not null,
    partialshipmentsallowed boolean not null,
    requesteddeliverydate date not null,
    currencycode character(3) not null,
    agreedpaymentterms varchar(200) not null,
    customerid bigint not null,
    deliveryaddressid bigint not null,
    billingaddressid bigint not null,
    constraint pk_sales_order primary key (salesorderid),
    constraint uq_sales_order_customer_po unique (customerid, customerpurchaseordernumber),
    constraint fk_sales_order_customerid
        foreign key (customerid) references customer (customerid),
    constraint fk_sales_order_deliveryaddressid
        foreign key (customerid, deliveryaddressid) references customer_address (customerid, addressid),
    constraint fk_sales_order_billingaddressid
        foreign key (customerid, billingaddressid) references customer_address (customerid, addressid)
);

create table sales_order_date_history (
    deliverydatehistoryid bigint default nextval('sales_order_date_history_seq') not null,
    salesorderid bigint not null,
    oldrequesteddeliverydate date not null,
    newrequesteddeliverydate date not null,
    changedat timestamp not null default clock_timestamp(),
    constraint pk_sales_order_date_history primary key (deliverydatehistoryid),
    constraint fk_sales_order_date_history_salesorderid
        foreign key (salesorderid) references sales_order (salesorderid),
    constraint ck_sales_order_date_history_date_change
        check (oldrequesteddeliverydate <> newrequesteddeliverydate)
);

create table order_line (
    orderlineid bigint default nextval('order_line_seq') not null,
    customeritemnumber varchar(80) not null,
    orderedquantity numeric(18,6) not null,
    agreednetunitprice numeric(18,6) not null,
    confirmeddeliverydate date,
    expectedshipmentdate date,
    salesorderid bigint not null,
    manufacturersku varchar(40) not null,
    customerproductreferenceid bigint,
    constraint pk_order_line primary key (orderlineid),
    constraint uq_order_line_order_item unique (salesorderid, customeritemnumber),
    constraint fk_order_line_salesorderid
        foreign key (salesorderid) references sales_order (salesorderid),
    constraint fk_order_line_manufacturersku
        foreign key (manufacturersku) references product (manufacturersku),
    constraint fk_order_line_customerproductreferenceid
        foreign key (customerproductreferenceid, manufacturersku) references customer_product_reference (customerproductreferenceid, manufacturersku),
    constraint ck_order_line_quantity check (orderedquantity > 0)
);

create table employee (
    employeeid bigint default nextval('employee_seq') not null,
    employeename varchar(160) not null,
    constraint pk_employee primary key (employeeid)
);

create table order_line_amendment (
    orderlineamendmentid bigint default nextval('order_line_amendment_seq') not null,
    amendmentnumber integer not null,
    acceptedat timestamp not null,
    revisedorderedquantity numeric(18,6) not null,
    reason varchar(2000) not null,
    orderlineid bigint not null,
    employeeid bigint not null,
    constraint pk_order_line_amendment primary key (orderlineamendmentid),
    constraint uq_order_line_amendment_line_number unique (orderlineid, amendmentnumber),
    constraint fk_order_line_amendment_orderlineid
        foreign key (orderlineid) references order_line (orderlineid),
    constraint fk_order_line_amendment_employeeid
        foreign key (employeeid) references employee (employeeid),
    constraint ck_order_line_amendment_number check (amendmentnumber > 0),
    constraint ck_order_line_amendment_quantity check (revisedorderedquantity >= 0)
);

create table warehouse (
    warehouseid bigint default nextval('warehouse_seq') not null,
    warehousename varchar(160) not null,
    warehouselocation varchar(200) not null,
    constraint pk_warehouse primary key (warehouseid)
);

create table inventory_balance (
    inventorybalanceid bigint default nextval('inventory_balance_seq') not null,
    quantityonhand numeric(18,6) not null,
    manufacturersku varchar(40) not null,
    warehouseid bigint not null,
    constraint pk_inventory_balance primary key (inventorybalanceid),
    constraint uq_inventory_balance_sku_warehouse unique (manufacturersku, warehouseid),
    constraint fk_inventory_balance_manufacturersku
        foreign key (manufacturersku) references product (manufacturersku),
    constraint fk_inventory_balance_warehouseid
        foreign key (warehouseid) references warehouse (warehouseid),
    constraint ck_inventory_balance_quantity check (quantityonhand >= 0)
);

create table reservation (
    reservationid bigint default nextval('reservation_seq') not null,
    reservedquantity numeric(18,6) not null,
    orderlineid bigint not null,
    inventorybalanceid bigint not null,
    constraint pk_reservation primary key (reservationid),
    constraint fk_reservation_orderlineid
        foreign key (orderlineid) references order_line (orderlineid),
    constraint fk_reservation_inventorybalanceid
        foreign key (inventorybalanceid) references inventory_balance (inventorybalanceid),
    constraint ck_reservation_quantity check (reservedquantity > 0)
);

create table stock_movement (
    stockmovementid bigint default nextval('stock_movement_seq') not null,
    inventorybalanceid bigint not null,
    movementdatetime timestamp not null,
    movementtype varchar(30) not null,
    quantity numeric(18,6) not null,
    constraint pk_stock_movement primary key (stockmovementid),
    constraint fk_stock_movement_inventorybalanceid
        foreign key (inventorybalanceid) references inventory_balance (inventorybalanceid),
    constraint ck_stock_movement_type check (movementtype in ('receipt', 'dispatch')),
    constraint ck_stock_movement_quantity check (quantity > 0)
);

create table receipt_movement (
    stockmovementid bigint not null,
    receiptreferencenumber varchar(120) not null,
    constraint pk_receipt_movement primary key (stockmovementid),
    constraint fk_receipt_movement_stockmovementid
        foreign key (stockmovementid) references stock_movement (stockmovementid)
);

create table dispatch_movement (
    stockmovementid bigint not null,
    outboundscanreference varchar(120) not null,
    constraint pk_dispatch_movement primary key (stockmovementid),
    constraint fk_dispatch_movement_stockmovementid
        foreign key (stockmovementid) references stock_movement (stockmovementid)
);

create table reservation_release (
    reservationreleaseid bigint default nextval('reservation_release_seq') not null,
    reservationid bigint not null,
    orderlineamendmentid bigint not null,
    releasedquantity numeric(18,6) not null,
    releasedat timestamp not null,
    constraint pk_reservation_release primary key (reservationreleaseid),
    constraint fk_reservation_release_reservationid
        foreign key (reservationid) references reservation (reservationid),
    constraint fk_reservation_release_orderlineamendmentid
        foreign key (orderlineamendmentid) references order_line_amendment (orderlineamendmentid),
    constraint ck_reservation_release_quantity check (releasedquantity > 0)
);

create table shipment (
    shipmentid bigint default nextval('shipment_seq') not null,
    salesorderid bigint not null,
    warehouseid bigint not null,
    actualdispatchdate date not null,
    carriername varchar(120) not null,
    trackingreference varchar(120),
    constraint pk_shipment primary key (shipmentid),
    constraint fk_shipment_salesorderid
        foreign key (salesorderid) references sales_order (salesorderid),
    constraint fk_shipment_warehouseid
        foreign key (warehouseid) references warehouse (warehouseid)
);

create table shipment_line (
    shipmentlineid bigint default nextval('shipment_line_seq') not null,
    shipmentid bigint not null,
    reservationid bigint not null,
    stockmovementid bigint not null,
    dispatchedquantity numeric(18,6) not null,
    receivedquantity numeric(18,6),
    actualdeliverydate date,
    proofofdeliveryreference varchar(120),
    constraint pk_shipment_line primary key (shipmentlineid),
    constraint uq_shipment_line_stockmovementid unique (stockmovementid),
    constraint fk_shipment_line_shipmentid
        foreign key (shipmentid) references shipment (shipmentid),
    constraint fk_shipment_line_reservationid
        foreign key (reservationid) references reservation (reservationid),
    constraint fk_shipment_line_stockmovementid
        foreign key (stockmovementid) references stock_movement (stockmovementid),
    constraint ck_shipment_line_dispatch_quantity check (dispatchedquantity > 0),
    constraint ck_shipment_line_received_quantity check (receivedquantity between 0 and dispatchedquantity)
);

create table delivery_update (
    deliveryupdateid bigint default nextval('delivery_update_seq') not null,
    shipmentid bigint not null,
    eventoccurredat timestamp not null,
    recordedat timestamp not null,
    deliverystatus varchar(30) not null,
    updatedetails varchar(2000),
    estimatedarrivaldate date,
    constraint pk_delivery_update primary key (deliveryupdateid),
    constraint fk_delivery_update_shipmentid
        foreign key (shipmentid) references shipment (shipmentid)
);

create table fulfillment_issue (
    issueid bigint default nextval('fulfillment_issue_seq') not null,
    orderlineid bigint,
    shipmentid bigint,
    responsibleemployeeid bigint not null,
    issuedescription varchar(2000) not null,
    issuestatus varchar(30) not null,
    nextfollowupdate date,
    resolutionnotes varchar(2000),
    constraint pk_fulfillment_issue primary key (issueid),
    constraint fk_fulfillment_issue_orderlineid
        foreign key (orderlineid) references order_line (orderlineid),
    constraint fk_fulfillment_issue_shipmentid
        foreign key (shipmentid) references shipment (shipmentid),
    constraint fk_fulfillment_issue_responsibleemployeeid
        foreign key (responsibleemployeeid) references employee (employeeid),
    constraint ck_fulfillment_issue_target check ((orderlineid is not null and shipmentid is null)
            or (orderlineid is null and shipmentid is not null))
);

create table follow_up_activity (
    followupactivityid bigint default nextval('follow_up_activity_seq') not null,
    issueid bigint not null,
    employeeid bigint not null,
    activitydatetime timestamp not null,
    activitynotes varchar(2000) not null,
    revisedexpectation varchar(2000),
    constraint pk_follow_up_activity primary key (followupactivityid),
    constraint fk_follow_up_activity_issueid
        foreign key (issueid) references fulfillment_issue (issueid),
    constraint fk_follow_up_activity_employeeid
        foreign key (employeeid) references employee (employeeid)
);

create table invoice (
    invoiceid bigint default nextval('invoice_seq') not null,
    shipmentid bigint not null,
    invoicedate date not null,
    duedate date not null,
    invoicecurrencycode character(3) not null,
    constraint pk_invoice primary key (invoiceid),
    constraint uq_invoice_shipmentid unique (shipmentid),
    constraint fk_invoice_shipmentid
        foreign key (shipmentid) references shipment (shipmentid)
);

create table invoice_line (
    invoicelineid bigint default nextval('invoice_line_seq') not null,
    invoiceid bigint not null,
    shipmentlineid bigint not null,
    billedquantity numeric(18,6) not null,
    billedunitprice numeric(18,6) not null,
    constraint pk_invoice_line primary key (invoicelineid),
    constraint uq_invoice_line_shipmentlineid unique (shipmentlineid),
    constraint fk_invoice_line_invoiceid
        foreign key (invoiceid) references invoice (invoiceid),
    constraint fk_invoice_line_shipmentlineid
        foreign key (shipmentlineid) references shipment_line (shipmentlineid),
    constraint ck_invoice_line_quantity check (billedquantity > 0)
);
