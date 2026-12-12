-- PostgreSQL setup for DataGrip, pgAdmin and psql. Execute the entire file once.
-- Run once in an empty demo database.
BEGIN;
CREATE SCHEMA fulfillment;
SET search_path = fulfillment, pg_catalog;

-- Source: order-fulfillment-analytics/sql/01_schema.sql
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

-- Source: order-fulfillment-analytics/sql/02_date_history.sql
create or replace function record_sales_order_date_history()
returns trigger language plpgsql as $$
begin
    if old.requesteddeliverydate is distinct from new.requesteddeliverydate then
        insert into sales_order_date_history
            (salesorderid, oldrequesteddeliverydate, newrequesteddeliverydate)
        values (new.salesorderid, old.requesteddeliverydate, new.requesteddeliverydate);
    end if;
    return new;
end;
$$;

create trigger trg_sales_order_date_history
after update on sales_order
for each row execute function record_sales_order_date_history();

create or replace function protect_sales_order_date_history()
returns trigger language plpgsql as $$
begin
    raise exception 'Requested delivery date history records cannot be modified or deleted.'
        using errcode = 'PZ037';
end;
$$;

create trigger trg_protect_sales_order_date_history
before update or delete on sales_order_date_history
for each row execute function protect_sales_order_date_history();

-- Source: order-fulfillment-analytics/sql/03_orders.sql
create or replace procedure record_customer_order(
    p_customer_id bigint, p_delivery_address_id bigint, p_billing_address_id bigint,
    p_po varchar, p_order_date date, p_requested_delivery date,
    p_allow_partial boolean, p_currency varchar, p_payment_terms varchar,
    p_lines jsonb, inout p_order_id bigint
)
language plpgsql
as $$
declare
    item record;
    v_reference_id bigint;
    v_uom varchar;
begin
    -- Require at least one submitted line so the header cannot stand on its own.
    if jsonb_typeof(p_lines) is distinct from 'array' then
        raise exception 'Supply the order lines as a JSON array';
    end if;
    if jsonb_array_length(p_lines) = 0 then
        raise exception 'A confirmed order requires at least one line';
    end if;
    -- Require a usable customer PO and the three-character currency agreed on the order.
    if nullif(btrim(p_po), '') is null or char_length(trim(p_currency)) is distinct from 3 then
        raise exception 'Supply a purchase order number and a three-character currency';
    end if;

    -- Save the agreement while constraints reject duplicate POs and addresses owned by another customer.
    insert into sales_order (
        customerid, deliveryaddressid, billingaddressid, customerpurchaseordernumber,
        orderdate, requesteddeliverydate, partialshipmentsallowed, currencycode, agreedpaymentterms
    ) values (
        p_customer_id, p_delivery_address_id, p_billing_address_id, p_po,
        p_order_date, p_requested_delivery, p_allow_partial, trim(p_currency), p_payment_terms
    ) returning salesorderid into p_order_id;

    for item in select * from jsonb_to_recordset(p_lines) as x(
        item_number varchar, sku varchar, customer_code varchar, quantity numeric,
        unit_price numeric, confirmed_delivery date, expected_shipment date
    ) loop
        -- Look up the product unit so a SKU sold by the piece cannot be ordered in fractions.
        select unitofmeasure into strict v_uom from product where manufacturersku = item.sku;
        if item.quantity is null or item.quantity <= 0
           or item.quantity::text in ('NaN', 'Infinity', '-Infinity')
           or item.quantity <> round(item.quantity, 6)
           or (v_uom = 'PC' and item.quantity <> trunc(item.quantity))
           or item.unit_price is null or item.unit_price < 0
           or item.unit_price::text in ('NaN', 'Infinity', '-Infinity') then
            raise exception 'Invalid quantity or agreed unit price on item %', item.item_number;
        end if;
        -- Clear the previous line mapping before checking this line for an active customer code.
        v_reference_id := null;
        if item.customer_code is not null then
            select customerproductreferenceid into strict v_reference_id
            from customer_product_reference
            where customerid = p_customer_id and manufacturersku = item.sku
              and customerproductcode = item.customer_code and isactive
            for share;
        end if;

        -- Preserve the accepted quantity and price under the generated order ID.
        insert into order_line (
            salesorderid, customeritemnumber, manufacturersku, customerproductreferenceid,
            orderedquantity, agreednetunitprice, confirmeddeliverydate, expectedshipmentdate
        ) values (
            p_order_id, item.item_number, item.sku, v_reference_id,
            item.quantity, item.unit_price, item.confirmed_delivery, item.expected_shipment
        );
    end loop;
end;
$$;

-- Shipment IDs must be allocated with nextval('shipment_seq') before the first CALL.
-- Reuse the same ID for all retries of the same physical dispatch.
-- Every reservation, release or amendment writer must lock its sales_order first.
-- Writers touching inventory must then lock the affected inventory rows in ascending ID order.

-- Source: order-fulfillment-analytics/sql/04_shipments.sql
create or replace procedure record_partial_shipment(
    p_order_id bigint, p_warehouse_id bigint, p_dispatched_at timestamp,
    p_carrier varchar, p_tracking_reference varchar, p_lines jsonb,
    inout p_shipment_id bigint
)
language plpgsql
as $$
declare
    item record;
    v_allow_partial boolean;
    v_line_id bigint;
    v_balance_id bigint;
    v_reserved numeric;
    v_agreed numeric;
    v_ordered numeric;
    v_on_hand numeric;
    v_uom varchar;
    v_released numeric;
    v_consumed numeric;
    v_dispatched numeric;
    v_movement_id bigint;
    v_scan_lock bigint;
begin
    -- Require at least one submitted line so the header cannot stand on its own.
    if jsonb_typeof(p_lines) is distinct from 'array' then
        raise exception 'Supply the shipment lines as a JSON array';
    end if;
    if jsonb_array_length(p_lines) = 0 then
        raise exception 'A shipment requires at least one line';
    end if;

    -- The warehouse allocates this sequence ID once per physical dispatch and reuses it on retry.
    if p_shipment_id is null or p_shipment_id <= 0 then
        raise exception 'Supply the shipment ID allocated from shipment_seq before the first attempt';
    end if;
    if current_setting('transaction_isolation') <> 'read committed' then
        raise exception 'Run shipment posting at READ COMMITTED isolation';
    end if;

    -- Serialize all dispatches and quantity changes for this order, including across warehouses.
    select partialshipmentsallowed into strict v_allow_partial
    from sales_order where salesorderid = p_order_id
    for no key update;

    -- Claim this dispatch ID before touching inventory, so a retry fails even with a new scan.
    insert into shipment (shipmentid, salesorderid, warehouseid, actualdispatchdate, carriername, trackingreference)
    values (p_shipment_id, p_order_id, p_warehouse_id, p_dispatched_at::date, p_carrier, p_tracking_reference)
    on conflict (shipmentid) do nothing;
    if not found then
        raise exception 'Shipment ID % is already posted', p_shipment_id;
    end if;

    -- Lock only the inventory rows requested by these reservations, in ascending ID order.
    perform ib.inventorybalanceid
    from inventory_balance ib
    where ib.inventorybalanceid in (
        select r.inventorybalanceid
        from jsonb_to_recordset(p_lines) as x(reservation_id bigint)
        join reservation r on r.reservationid = x.reservation_id
        join order_line ol on ol.orderlineid = r.orderlineid
        where ol.salesorderid = p_order_id
          and ib.warehouseid = p_warehouse_id and ib.manufacturersku = ol.manufacturersku
    )
    order by ib.inventorybalanceid
    for no key update;

    -- Keep scan replay protection across orders without locking an entire warehouse.
    for v_scan_lock in
        select distinct hashtextextended(
            'portfolio.dispatch-scan:' || p_warehouse_id || ':' || x.outbound_scan, 0
        )
        from jsonb_to_recordset(p_lines) as x(outbound_scan varchar)
        where x.outbound_scan is not null
        order by 1
    loop
        perform pg_advisory_xact_lock(v_scan_lock);
    end loop;

    for item in select * from jsonb_to_recordset(p_lines) as x(
        reservation_id bigint, quantity numeric, outbound_scan varchar
    ) loop
        -- Reject a reservation for another order, another warehouse, or a different SKU.
        select ol.orderlineid, ib.inventorybalanceid, r.reservedquantity,
               ol.orderedquantity, ib.quantityonhand, p.unitofmeasure
        into strict v_line_id, v_balance_id, v_reserved, v_ordered, v_on_hand, v_uom
        from reservation r
        join order_line ol using (orderlineid)
        join inventory_balance ib using (inventorybalanceid)
        join product p on p.manufacturersku = ol.manufacturersku
        where r.reservationid = item.reservation_id and ol.salesorderid = p_order_id
          and ib.warehouseid = p_warehouse_id and ib.manufacturersku = ol.manufacturersku;

        -- Reject invalid quantities before they can reach the inventory calculation.
        if item.quantity is null or item.quantity <= 0
           or item.quantity::text in ('NaN', 'Infinity', '-Infinity')
           or item.quantity <> round(item.quantity, 6)
           or (v_uom = 'PC' and item.quantity <> trunc(item.quantity)) then
            raise exception 'Invalid shipment quantity for reservation %', item.reservation_id;
        end if;
        -- Treat a repeated scan at this warehouse as a replay to avoid a second stock deduction.
        if nullif(btrim(item.outbound_scan), '') is null or exists (
            select 1 from dispatch_movement dm
            join stock_movement sm using (stockmovementid)
            join inventory_balance ib using (inventorybalanceid)
            where ib.warehouseid = p_warehouse_id and dm.outboundscanreference = item.outbound_scan
        ) then
            raise exception 'Missing or already posted outbound scan: %', item.outbound_scan;
        end if;

        -- Use the last accepted change in the numbered amendment history.
        select coalesce((
            select revisedorderedquantity from order_line_amendment
            where orderlineid = v_line_id
            order by amendmentnumber desc limit 1
        ), v_ordered) into v_agreed;
        -- Subtract released and shipped pieces and count order dispatches across all warehouses.
        select coalesce(sum(releasedquantity), 0) into v_released
        from reservation_release where reservationid = item.reservation_id;
        select coalesce(sum(dispatchedquantity), 0) into v_consumed
        from shipment_line where reservationid = item.reservation_id;
        select coalesce(sum(sl.dispatchedquantity), 0) into v_dispatched
        from shipment_line sl join reservation r using (reservationid)
        where r.orderlineid = v_line_id;

        -- Earlier lines in this call already reduce the applicable limits, so split lines cannot bypass them.
        if item.quantity > v_reserved - v_released - v_consumed
           or item.quantity > v_agreed - v_dispatched or item.quantity > v_on_hand then
            raise exception 'Dispatch exceeds active reservation, outstanding order quantity, or on-hand stock';
        end if;

        -- Record one physical event and reuse its generated ID for the subtype and shipment line.
        insert into stock_movement (inventorybalanceid, movementdatetime, movementtype, quantity)
        values (v_balance_id, p_dispatched_at, 'dispatch', item.quantity)
        returning stockmovementid into v_movement_id;
        insert into dispatch_movement (stockmovementid, outboundscanreference)
        values (v_movement_id, item.outbound_scan);
        insert into shipment_line (shipmentid, reservationid, stockmovementid, dispatchedquantity)
        values (p_shipment_id, item.reservation_id, v_movement_id, item.quantity);
        -- Deduct stock once and let the shipment line record the reservation consumption.
        update inventory_balance set quantityonhand = quantityonhand - item.quantity
        where inventorybalanceid = v_balance_id;
    end loop;

    -- If the customer requires one dispatch, reject a second shipment or any line left outstanding.
    if not v_allow_partial and (
        exists (select 1 from shipment where salesorderid = p_order_id
                and shipmentid <> p_shipment_id)
        or exists (
            select 1 from order_line ol
            where ol.salesorderid = p_order_id and coalesce((
                select a.revisedorderedquantity from order_line_amendment a
                where a.orderlineid = ol.orderlineid
                order by a.amendmentnumber desc limit 1
            ), ol.orderedquantity) <> coalesce((
                select sum(sl.dispatchedquantity) from shipment_line sl
                join reservation r using (reservationid)
                where r.orderlineid = ol.orderlineid
            ), 0)
        )
    ) then
        raise exception 'This order requires one complete shipment from one warehouse';
    end if;
end;
$$;

-- Source: order-fulfillment-analytics/sql/05_indexes.sql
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

-- Source: order-fulfillment-analytics/sql/06_line_status.sql
-- Create a reusable view of ordered, agreed, shipped, and outstanding quantities.
create or replace view v_order_line_shipping_status as
with dispatched as (
    select r.orderlineid, sum(sl.dispatchedquantity) as units_shipped
    from reservation r
    join shipment_line sl using (reservationid)
    group by r.orderlineid
), quantities as (
    select c.customername, so.salesorderid, so.customerpurchaseordernumber,
           ol.orderlineid, ol.customeritemnumber, ol.manufacturersku,
           so.requesteddeliverydate, ol.orderedquantity as original_quantity,
           coalesce((
               select a.revisedorderedquantity
               from order_line_amendment a
               where a.orderlineid = ol.orderlineid
               order by a.amendmentnumber desc
               limit 1
           ), ol.orderedquantity) as agreed_quantity,
           coalesce(d.units_shipped, 0) as units_shipped
    from order_line ol
    join sales_order so using (salesorderid)
    join customer c using (customerid)
    left join dispatched d using (orderlineid)
)
select quantities.*, agreed_quantity - units_shipped as outstanding_quantity
from quantities;

-- Source: order-fulfillment-analytics/data/seed.sql
do $$
declare
    v_month date;
    b record;
    v_month_sizes integer[] := array[6,7,8,8,9,10];
    v_full_sizes integer[] := array[5,5,5,5,5,5];
    v_partial_sizes integer[] := array[1,1,2,2,3,3];
    v_warehouses bigint[] := array[]::bigint[];
    v_customers bigint[] := array[]::bigint[];
    v_addresses bigint[] := array[]::bigint[];
    v_employees bigint[] := array[]::bigint[];
    v_warehouse bigint;
    v_customer bigint;
    v_address bigint;
    v_employee bigint;
    v_order bigint;
    v_line bigint;
    v_balance bigint;
    v_reservation bigint;
    v_movement bigint;
    v_shipment bigint;
    v_shipmentline bigint;
    v_invoice bigint;
    v_issue bigint;
    v_sku varchar;
    v_po varchar;
    v_order_date date;
    v_due date;
    v_dispatch date;
    v_delivered date;
    v_price numeric;
    v_qty integer;
    v_ship_qty integer;
    v_part_qty integer;
    v_batches integer;
    v_status text;
    v_delay integer;
    v_counter integer := 0;
    v_windex integer;
    v_sku_index integer;
    v_customer_index integer;
    v_names text[] := array['Louisville Distribution','Dallas Distribution','Atlanta Distribution'];
    v_locations text[] := array['Louisville, KY','Dallas, TX','Atlanta, GA'];
    v_models text[] := array['Miniature breaker 10A','Miniature breaker 16A','Miniature breaker 20A','Miniature breaker 32A','Contactor 9A','Contactor 18A','Contactor 25A','Motor starter 16A','Terminal block 4mm','Auxiliary contact','Industrial relay 24V','Surge protector Type 2'];
    v_prices numeric[] := array[12.50,15.75,18.40,24.80,48.00,64.50,82.00,110.00,4.20,9.80,27.50,95.00];
    v_firms text[] := array['Apex Panel Integration','Bluegrass Industrial Supply','Cedar Valley Controls','Delta Electrical Services','Evergreen Automation','Frontier Machine Works','Granite Power Systems','Harbor Equipment Group','Ironwood Electrical Distribution','Juniper Process Systems','Keystone Switchgear','Lakeview Facility Solutions'];
    v_cities text[] := array['Louisville','Lexington','Cincinnati','Indianapolis','Nashville','Columbus','Dallas','Fort Worth','Atlanta','Marietta','Birmingham','Charlotte'];
    v_states text[] := array['KY','KY','OH','IN','TN','OH','TX','TX','GA','GA','AL','NC'];
    v_zips text[] := array['40202','40507','45202','46204','37201','43215','75201','76102','30303','30060','35203','28202'];
begin
    if exists (select 1 from sales_order where customerpurchaseordernumber like 'PO-%') then
        raise exception 'sample cohort already exists; run the complete rebuild instead of repeating this append block.';
    end if;

    for k in 1..3 loop
        insert into warehouse(warehousename,warehouselocation)
        values (v_names[k],v_locations[k]) returning warehouseid into v_warehouse;
        v_warehouses := array_append(v_warehouses,v_warehouse);
        insert into employee(employeename) values ('Logistics Coordinator '||k)
        returning employeeid into v_employee;
        v_employees := array_append(v_employees,v_employee);
    end loop;
    for k in 1..12 loop
        insert into customer(customername,contactname,contactemail)
        values (v_firms[k],'Purchasing Department','purchasing'||k||'@example.com')
        returning customerid into v_customer;
        v_customers := array_append(v_customers,v_customer);
        insert into customer_address(customerid,addressline1,city,stateorregion,postalcode,country)
        values (v_customer,(100+15*k)||' Industrial Park Drive',v_cities[k],v_states[k],v_zips[k],'USA')
        returning addressid into v_address;
        v_addresses := array_append(v_addresses,v_address);
        v_sku := 'SKU-'||lpad(k::text,2,'0');
        insert into product(manufacturersku,productmodel,productdescription,unitofmeasure)
        values(v_sku,v_models[k],'Synthetic industrial electrical component: '||v_models[k],'PC');
        for w in 1..3 loop
            insert into inventory_balance(manufacturersku,warehouseid,quantityonhand)
            values(v_sku,v_warehouses[w],0);
        end loop;
    end loop;

    -- Regular products have a modest opening safety-stock receipt.
    -- SKU 11 and 12 are supply-constrained and receive only allocated units.
    for b in select * from inventory_balance where manufacturersku like 'SKU-%'
            and manufacturersku not in ('SKU-11','SKU-12') order by inventorybalanceid loop
        v_part_qty := 8 + (b.inventorybalanceid % 17)::integer;
        insert into stock_movement(inventorybalanceid,movementdatetime,movementtype,quantity)
        values(b.inventorybalanceid,(date_trunc('month',date '2026-12-11')::date - interval '6 months')::date + time '07:00',
               'receipt',v_part_qty) returning stockmovementid into v_movement;
        insert into receipt_movement values(v_movement,'PO-OPEN-'||v_movement);
        update inventory_balance set quantityonhand=quantityonhand+v_part_qty where inventorybalanceid=b.inventorybalanceid;
    end loop;

    for m in 1..6 loop
        v_month := (date_trunc('month',date '2026-12-11')::date - make_interval(months=>7-m))::date;
        for j in 1..v_month_sizes[m] loop
            v_counter := v_counter + 1;
            v_po := 'PO-'||to_char(v_month,'YYYYMM')||'-'||lpad(j::text,2,'0');
            v_order_date := v_month + (2+j);
            v_due := v_order_date + 7;
            v_customer_index := 1+mod(v_counter*5,12);
            v_customer := v_customers[v_customer_index];
            v_address := v_addresses[v_customer_index];
            v_windex := 1+mod(v_counter,3);
            v_employee := v_employees[v_windex];
            v_qty := 24+mod(v_counter*17,97);
            if j <= v_full_sizes[m] then
                v_status := 'full'; v_ship_qty := v_qty;
                v_sku_index := 1+mod(v_counter*7,10);
            elsif j <= v_full_sizes[m]+v_partial_sizes[m] then
                v_status := 'partial'; v_ship_qty := greatest(1, v_qty*(45+mod(v_counter*11,35))/100);
                v_sku_index := 11+mod(v_counter,2);
            else
                v_status := 'unshipped'; v_ship_qty := 0;
                v_sku_index := 11+mod(v_counter,2);
            end if;
            v_sku := 'SKU-'||lpad(v_sku_index::text,2,'0');
            v_price := v_prices[v_sku_index];
            -- Every month has one fully shipped order split across two warehouses.
            v_batches := case when v_status='unshipped' then 0 when j=2 then 2 else 1 end;
            v_order := null;
            call record_customer_order(v_customer,v_address,v_address,v_po,v_order_date,v_due,
                (v_status<>'full' or v_batches=2 or mod(v_counter,4)=0),'USD','Net 30',
                jsonb_build_array(jsonb_build_object('item_number','10','sku',v_sku,'quantity',v_qty,'unit_price',v_price,
                    'confirmed_delivery',case when v_status='unshipped' then null else v_due end,
                    'expected_shipment',case when v_status='full' then v_order_date+3 else date '2026-12-11'+7+mod(v_counter,8) end)),
                v_order);
            select orderlineid into strict v_line from order_line where salesorderid=v_order and customeritemnumber='10';

            for s in 1..v_batches loop
                v_windex := 1+mod(v_counter+s-1,3);
                v_warehouse := v_warehouses[v_windex];
                v_part_qty := case when v_batches=1 then v_ship_qty when s=1 then v_ship_qty*60/100 else v_ship_qty-v_ship_qty*60/100 end;
                v_dispatch := v_order_date+2+s;
                -- Distinct warehouse service patterns, not equal proportions.
                v_delay := case
                    when v_windex=1 then case when mod(v_counter+s,5)=0 then 1+mod(v_counter,3) else -mod(v_counter,3) end
                    when v_windex=2 then case when mod(v_counter/3+s,3)=0 then 2+mod(v_counter,4) else -mod(v_counter,2) end
                    else case when mod(v_counter+s,4) in (0,1) then 2+mod(v_counter,5) else -mod(v_counter,2) end
                end;
                v_delivered := greatest(v_dispatch+1,v_due+v_delay);
                -- Receipt is posted before dispatch; the procedure consumes the reservation
                -- and reduces the balance exactly once.
                select inventorybalanceid into strict v_balance from inventory_balance
                where manufacturersku=v_sku and warehouseid=v_warehouse for update;
                insert into stock_movement(inventorybalanceid,movementdatetime,movementtype,quantity)
                values(v_balance,(v_dispatch-1)+time '08:00','receipt',v_part_qty)
                returning stockmovementid into v_movement;
                insert into receipt_movement values(v_movement,'PO-REC-'||v_po||'-'||s);
                update inventory_balance set quantityonhand=quantityonhand+v_part_qty where inventorybalanceid=v_balance;
                insert into reservation(orderlineid,inventorybalanceid,reservedquantity)
                values(v_line,v_balance,v_part_qty) returning reservationid into v_reservation;
                v_shipment := nextval('shipment_seq');
                call record_partial_shipment(v_order,v_warehouse,v_dispatch+time '10:00',
                    (array['Carrier A','Carrier B','Regional LTL'])[v_windex],
                    'PO-TRK-'||v_po||'-'||s,
                    jsonb_build_array(jsonb_build_object('reservation_id',v_reservation,'quantity',v_part_qty,'outbound_scan','PO-SCAN-'||v_po||'-'||s)),
                    v_shipment);
                select shipmentlineid into strict v_shipmentline from shipment_line where shipmentid=v_shipment;
                insert into delivery_update(shipmentid,eventoccurredat,recordedat,deliverystatus,updatedetails,estimatedarrivaldate)
                values(v_shipment,v_dispatch+time '14:00',v_dispatch+time '14:15','in transit','Carrier collected shipment.',v_due);
                if v_delivered>v_due then
                    insert into delivery_update(shipmentid,eventoccurredat,recordedat,deliverystatus,updatedetails,estimatedarrivaldate)
                    values(v_shipment,v_due+time '09:00',v_due+time '09:15','delayed','Carrier revised arrival after transit delay.',v_delivered);
                    insert into fulfillment_issue(shipmentid,responsibleemployeeid,issuedescription,issuestatus,resolutionnotes)
                    values(v_shipment,v_employees[v_windex],'Carrier transit delay','resolved','Delivery confirmed; customer notified.')
                    returning issueid into v_issue;
                    insert into follow_up_activity(issueid,employeeid,activitydatetime,activitynotes,revisedexpectation)
                    values(v_issue,v_employees[v_windex],v_due+time '10:00','Contacted carrier and informed customer.',v_delivered::text),
                          (v_issue,v_employees[v_windex],v_delivered+time '16:00','Confirmed proof of delivery; closed issue.',null);
                end if;
                update shipment_line set receivedquantity=v_part_qty,actualdeliverydate=v_delivered,
                    proofofdeliveryreference='PO-POD-'||v_po||'-'||s where shipmentlineid=v_shipmentline;
                insert into delivery_update(shipmentid,eventoccurredat,recordedat,deliverystatus,updatedetails,estimatedarrivaldate)
                values(v_shipment,v_delivered+time '15:00',v_delivered+time '15:15','delivered','Full shipment quantity received.',v_delivered);
                -- Bill only the dispatched units; same agreed unit price and currency.
                insert into invoice(shipmentid,invoicedate,duedate,invoicecurrencycode)
                values(v_shipment,v_dispatch,v_dispatch+30,'USD') returning invoiceid into v_invoice;
                insert into invoice_line(invoiceid,shipmentlineid,billedquantity,billedunitprice)
                values(v_invoice,v_shipmentline,v_part_qty,v_price);
            end loop;
            if v_status<>'full' then
                insert into fulfillment_issue(orderlineid,responsibleemployeeid,issuedescription,issuestatus,nextfollowupdate)
                values(v_line,v_employee,'Supplier allocation shortage: '||(v_qty-v_ship_qty)||' units outstanding.',
                       'open',date '2026-12-11'+1+mod(v_counter,4)) returning issueid into v_issue;
                insert into follow_up_activity(issueid,employeeid,activitydatetime,activitynotes,revisedexpectation)
                values(v_issue,v_employee,v_order_date+time '11:00','Requested allocation from supplier; confirmed shortage.',null),
                      (v_issue,v_employee,(date '2026-12-11'-1)+time '08:00','Reviewed outstanding quantity and requested replenishment.',(date '2026-12-11'+7+mod(v_counter,8))::text);
            end if;
        end loop;
    end loop;
end;
$$;

-- Source: order-fulfillment-analytics/tests/reconcile.sql
do $$
begin
    if (select count(*) from sales_order where customerpurchaseordernumber like 'PO-%') <> 48
       or (select count(*) from shipment s join sales_order so using(salesorderid)
           where so.customerpurchaseordernumber like 'PO-%') <> 48
        then
        raise exception 'verification failed: cohort count';
    end if;
    if exists (
        select 1 from inventory_balance ib
        left join stock_movement sm using(inventorybalanceid)
        where ib.manufacturersku like 'SKU-%'
        group by ib.inventorybalanceid,ib.quantityonhand
        having ib.quantityonhand <> coalesce(sum(case when sm.movementtype='receipt' then sm.quantity
                                                      when sm.movementtype='dispatch' then -sm.quantity end),0)
    ) or exists (
        select 1 from reservation r join order_line ol using(orderlineid)
        join sales_order so using(salesorderid)
        left join shipment_line sl using(reservationid)
        where so.customerpurchaseordernumber like 'PO-%'
        group by r.reservationid,r.reservedquantity
        having coalesce(sum(sl.dispatchedquantity),0) <> r.reservedquantity
    ) or exists (
        select 1 from shipment_line sl join shipment s using(shipmentid)
        join sales_order so using(salesorderid)
        join reservation r using(reservationid) join order_line ol using(orderlineid)
        join inventory_balance ib using(inventorybalanceid)
        join stock_movement sm using(stockmovementid)
        where so.customerpurchaseordernumber like 'PO-%'
          and (ol.salesorderid <> so.salesorderid or ib.warehouseid <> s.warehouseid
               or ib.manufacturersku <> ol.manufacturersku or sm.inventorybalanceid <> ib.inventorybalanceid
               or sm.movementtype <> 'dispatch' or sm.quantity <> sl.dispatchedquantity
               or sl.actualdeliverydate < s.actualdispatchdate or s.actualdispatchdate < so.orderdate
               or sl.actualdeliverydate > date '2026-12-11' or sl.receivedquantity <> sl.dispatchedquantity)
    ) then
        raise exception 'verification failed: inventory, reservation, shipment or delivery mismatch';
    end if;
    if exists (
        select 1 from v_order_line_shipping_status v join sales_order so using(salesorderid)
        where so.customerpurchaseordernumber like 'PO-%' and v.units_shipped>v.agreed_quantity
    ) or exists (
        select 1 from invoice_line il join invoice i using(invoiceid)
        join shipment_line sl using(shipmentlineid) join shipment s on s.shipmentid=sl.shipmentid
        join sales_order so on so.salesorderid=s.salesorderid
        join reservation r using(reservationid) join order_line ol using(orderlineid)
        where so.customerpurchaseordernumber like 'PO-%'
          and (i.shipmentid<>sl.shipmentid or il.billedquantity<>sl.dispatchedquantity
            or il.billedunitprice<>ol.agreednetunitprice or i.invoicecurrencycode<>so.currencycode
            or i.invoicedate<s.actualdispatchdate or i.duedate<i.invoicedate)
    ) then
        raise exception 'verification failed: overshipment or invoicing mismatch';
    end if;
    raise notice 'verification passed: reconciliation.';
end;
$$;
COMMIT;

-- Source: order-fulfillment-analytics/reports/01_business_overview.sql
WITH order_totals AS (
    SELECT
        so.salesorderid,
        so.customerid,
        so.orderdate,
        SUM(v.agreed_quantity) AS agreed_units,
        SUM(v.units_shipped) AS shipped_units
    FROM v_order_line_shipping_status v
    JOIN sales_order so
        ON v.salesorderid = so.salesorderid
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
    GROUP BY so.salesorderid,
             so.customerid,
             so.orderdate
),
order_kpis AS (
    SELECT
        DATE_TRUNC('month', MIN(orderdate))::date
            AS period_start,
        (DATE_TRUNC('month', MAX(orderdate))
            + INTERVAL '1 month - 1 day')::date
            AS period_end,
        date '2026-12-11' AS report_date,
        COUNT(*) AS total_orders,
        COUNT(DISTINCT customerid) AS total_customers,
        COUNT(*) FILTER (
            WHERE shipped_units = agreed_units
        ) AS fully_shipped_orders,
        COUNT(*) FILTER (
            WHERE shipped_units > 0
              AND shipped_units < agreed_units
        ) AS partially_shipped_orders,
        COUNT(*) FILTER (
            WHERE shipped_units = 0
        ) AS unshipped_orders,
        COUNT(*) FILTER (
            WHERE shipped_units < agreed_units
        ) AS open_orders,
        ROUND(
            100.0 * COUNT(*) FILTER (
                WHERE shipped_units = agreed_units
            ) / NULLIF(COUNT(*), 0), 2
        ) AS fulfillment_rate,
        SUM(agreed_units) AS total_ordered_units,
        SUM(shipped_units) AS total_shipped_units,
        SUM(agreed_units - shipped_units)
            AS outstanding_units
    FROM order_totals
),
product_kpis AS (
    SELECT
        COUNT(DISTINCT v.manufacturersku)
            AS total_products,
        ROUND(SUM(
            v.agreed_quantity * ol.agreednetunitprice
        ), 2) AS total_order_value,
        ROUND(SUM(
            v.outstanding_quantity * ol.agreednetunitprice
        ), 2) AS outstanding_order_value
    FROM v_order_line_shipping_status v
    JOIN order_line ol
        ON v.orderlineid = ol.orderlineid
    JOIN sales_order so
        ON v.salesorderid = so.salesorderid
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
),
delivery_kpis AS (
    SELECT
        COUNT(DISTINCT s.warehouseid)
            AS total_warehouses,
        STRING_AGG(
            DISTINCT w.warehouselocation, '; '
        ) AS warehouse_locations,
        COUNT(*) AS delivered_shipments,
        COUNT(*) FILTER (
            WHERE sl.actualdeliverydate
                <= ol.confirmeddeliverydate
        ) AS on_time_shipments,
        COUNT(*) FILTER (
            WHERE sl.actualdeliverydate
                > ol.confirmeddeliverydate
        ) AS late_shipments,
        ROUND(
            100.0 * COUNT(*) FILTER (
                WHERE sl.actualdeliverydate
                    <= ol.confirmeddeliverydate
            ) / NULLIF(COUNT(*), 0), 2
        ) AS on_time_delivery_rate,
        ROUND(
            AVG(
                sl.actualdeliverydate
                - ol.confirmeddeliverydate
            ) FILTER (
                WHERE sl.actualdeliverydate
                    > ol.confirmeddeliverydate
            ), 2
        ) AS average_days_late
    FROM shipment_line sl
    JOIN shipment s
        ON sl.shipmentid = s.shipmentid
    JOIN sales_order so
        ON s.salesorderid = so.salesorderid
    JOIN warehouse w
        ON s.warehouseid = w.warehouseid
    JOIN reservation r
        ON sl.reservationid = r.reservationid
    JOIN order_line ol
        ON r.orderlineid = ol.orderlineid
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
      AND sl.actualdeliverydate IS NOT NULL
      AND ol.confirmeddeliverydate IS NOT NULL
)
SELECT *
FROM order_kpis
CROSS JOIN product_kpis
CROSS JOIN delivery_kpis;
