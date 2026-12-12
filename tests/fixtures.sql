-- Create the sample orders, reservations and inventory for the transaction demonstration.
begin;
do $$
declare
    v_customer bigint;
    v_address bigint;
    v_louisville bigint;
    v_dallas bigint;
    v_balance bigint;
    v_movement bigint;
    v_order bigint;
    item record;
begin
    -- Look up an existing customer address, or create the test customer and address.
    select ca.customerid, ca.addressid into v_customer, v_address
    from customer_address ca
    order by exists (
        select 1 from sales_order so
        where so.customerid = ca.customerid and so.deliveryaddressid = ca.addressid
          and so.customerpurchaseordernumber = 'DEMO-PO-1001'
    ) desc, ca.addressid
    limit 1;
    if v_customer is null then
        insert into customer (customername) values ('Transaction Test Customer')
        returning customerid into v_customer;
        insert into customer_address (customerid, addressline1, city, stateorregion, postalcode, country)
        values (v_customer, '42 Test Parkway', 'Louisville', 'KY', '40202', 'US')
        returning addressid into v_address;
    end if;

    select warehouseid into v_louisville from warehouse
    where warehousename = 'WH-01' order by warehouseid limit 1;
    if v_louisville is null then
        insert into warehouse (warehousename, warehouselocation)
        values ('WH-01', 'Louisville, KY') returning warehouseid into v_louisville;
    end if;
    select warehouseid into v_dallas from warehouse where warehousename = 'Dallas' order by warehouseid limit 1;
    if v_dallas is null then
        insert into warehouse (warehousename, warehouselocation)
        values ('Dallas', 'Dallas, TX') returning warehouseid into v_dallas;
    end if;

    -- A separate test SKU shares the existing warehouse without touching its existing inventory.
    insert into product (manufacturersku, productmodel, productdescription, unitofmeasure)
    values ('TEST-ORDER-TEST-SKU', 'Test circuit breaker', 'Transaction and concurrency test fixture', 'PC');
    for item in select * from (values
        (v_louisville, 90, 'TEST-ORDER-RECEIPT-L'),
        (v_dallas, 70, 'TEST-ORDER-RECEIPT-D')
    ) as x(warehouse_id, quantity, receipt_ref) loop
        insert into inventory_balance (warehouseid, manufacturersku, quantityonhand)
        values (item.warehouse_id, 'TEST-ORDER-TEST-SKU', item.quantity) returning inventorybalanceid into v_balance;
        insert into stock_movement (inventorybalanceid, movementdatetime, movementtype, quantity)
        values (v_balance, timestamp '2026-12-03 08:00', 'receipt', item.quantity)
        returning stockmovementid into v_movement;
        insert into receipt_movement (stockmovementid, receiptreferencenumber)
        values (v_movement, item.receipt_ref);
    end loop;

    for item in select * from (values
        ('TEST-ORDER-A', v_louisville, 100, 45),
        ('TEST-ORDER-B', v_dallas,     83, 36),
        ('TEST-ORDER-C', v_louisville, 61, 30)
    ) as x(po, warehouse_id, ordered, reserved) loop
        call record_customer_order(v_customer, v_address, v_address, item.po,
            date '2026-12-03', date '2026-12-10', true, 'USD', 'Net 30',
            jsonb_build_array(jsonb_build_object('item_number', '10', 'sku', 'TEST-ORDER-TEST-SKU',
                'quantity', item.ordered, 'unit_price', 14.75)), v_order);
        insert into reservation (orderlineid, inventorybalanceid, reservedquantity)
        select ol.orderlineid, ib.inventorybalanceid, item.reserved
        from order_line ol join inventory_balance ib using (manufacturersku)
        where ol.salesorderid = v_order and ib.warehouseid = item.warehouse_id;
    end loop;
end;
$$;
commit;

