begin isolation level read committed;

do $$
declare
    n integer;
    x record;
    customer_key bigint;
    address_key bigint;
    employee_key bigint;
    balance_key bigint;
    movement_key bigint;
    order_key bigint;
    reservation_key bigint;
    shipment_key bigint;
    warehouse_keys bigint[] := '{}';
    order_keys bigint[] := '{}';
    sku text;
    demo_time timestamp := localtimestamp;
begin
    if exists (
        select 1 from product where manufacturersku like 'S10-FILL-SKU-%'
    ) then
        raise exception 'The S10-FILL sample data is already present';
    end if;

    insert into employee (employeename)
    values ('S10 Demo Order Coordinator')
    returning employeeid into employee_key;

    -- Create five warehouse and product records for the reports.
    for n in 1..5 loop
        insert into warehouse (warehousename, warehouselocation)
        values ('S10-FILL-W' || n,
                (array['Louisville, KY','Dallas, TX','Atlanta, GA','Chicago, IL','Phoenix, AZ'])[n])
        returning warehouseid into balance_key;
        warehouse_keys[n] := balance_key;

        insert into product (manufacturersku, productmodel, productdescription, unitofmeasure)
        values ('S10-FILL-SKU-' || n,
                'Breaker ' || (array['10A','16A','20A','25A','32A'])[n],
                'Date history test fixture', 'PC');
    end loop;

    -- Create six customers, each with one order line.
    for n in 1..6 loop
        insert into customer (customername)
        values ('S10 Demo ' || (array['Controls','Automation','Panel Works',
                'Electric Supply','Switchgear','Industrial'])[n])
        returning customerid into customer_key;

        insert into customer_address (customerid, addressline1, city, stateorregion, postalcode, country)
        values (customer_key, (100 + n) || ' Market St', 'Louisville', 'KY', '40202', 'US')
        returning addressid into address_key;

        call record_customer_order(customer_key, address_key, address_key,
            'S10-FILL-PO-' || n, current_date - 2, current_date + 7, true, 'USD', 'Net 30',
            jsonb_build_array(jsonb_build_object(
                'item_number', '10', 'sku', 'S10-FILL-SKU-' || least(n, 5),
                'quantity', (array[20,18,14,12,9,10])[n],
                'unit_price', 20 + n * 5)),
            order_key);
        order_keys[n] := order_key;
    end loop;

    -- Each row receives stock and posts one dispatch from that warehouse.
    for x in select * from (values
        (1,1,30,7), (1,2,22,5), (2,2,24,9), (2,3,17,7),
        (3,3,18,6), (4,4,20,12), (5,5,17,9)
    ) as v(po, warehouse_no, received, shipped) loop
        sku := 'S10-FILL-SKU-' || x.po;

        insert into inventory_balance (manufacturersku, warehouseid, quantityonhand)
        values (sku, warehouse_keys[x.warehouse_no], x.received)
        returning inventorybalanceid into balance_key;

        insert into stock_movement (inventorybalanceid, movementdatetime, movementtype, quantity)
        values (balance_key, demo_time, 'receipt', x.received)
        returning stockmovementid into movement_key;

        insert into receipt_movement (stockmovementid, receiptreferencenumber)
        values (movement_key, 'S10-FILL-REC-' || x.po || '-' || x.warehouse_no);

        insert into reservation (orderlineid, inventorybalanceid, reservedquantity)
        select orderlineid, balance_key, x.shipped
        from order_line where salesorderid = order_keys[x.po]
        returning reservationid into reservation_key;

        shipment_key := nextval('shipment_seq');
        call record_partial_shipment(order_keys[x.po], warehouse_keys[x.warehouse_no],
            demo_time, 'Carrier A', 'S10-FILL-TRK-' || x.po || '-' || x.warehouse_no,
            jsonb_build_array(jsonb_build_object(
                'reservation_id', reservation_key, 'quantity', x.shipped,
                'outbound_scan', 'S10-FILL-SCAN-' || x.po || '-' || x.warehouse_no)),
            shipment_key);
    end loop;

    -- The reductions stay at or above shipped quantity and require no releases.
    insert into order_line_amendment
        (orderlineid, employeeid, amendmentnumber, acceptedat, revisedorderedquantity, reason)
    select ol.orderlineid, employee_key, 1, demo_time, v.qty, v.reason
    from (values
        (1,18,'Customer reduced remaining demand'),
        (2,16,'Customer accepted shipped quantity'),
        (3,11,'Customer reduced remaining demand'),
        (4,14,'Customer added two units'),
        (6,12,'Customer increased order before dispatch')
    ) as v(po, qty, reason)
    join order_line ol on ol.salesorderid = order_keys[v.po];
end;
$$;

commit;







----------------------------------------------------------
-- Test 1: dynamically identify the existing order and retain its initial date.
do $$
declare
    v_customer_id bigint;
    v_order_id bigint;
    v_initial_date date;
begin
    select customerid into strict v_customer_id
    from customer where customername = 'S10 Demo Industrial';
    select salesorderid, requesteddeliverydate into strict v_order_id, v_initial_date
    from sales_order
    where customerid = v_customer_id and customerpurchaseordernumber = 'S10-FILL-PO-6';
    perform set_config('portfolio.history_test_order_id', v_order_id::text, false);
    perform set_config('portfolio.history_test_initial_date', v_initial_date::text, false);
    if exists (select 1 from sales_order_date_history where salesorderid = v_order_id) then
        raise exception 'TEST FAILED: initial history is not empty';
    end if;
end;
$$;
select salesorderid, customerid, customerpurchaseordernumber, orderdate, requesteddeliverydate
from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;

-- Test 2: committed date change.
begin;
update sales_order set requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 4
where salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 1
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 4
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
commit;
select * from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint order by deliverydatehistoryid;

-- Test 3: committed date change.
begin;
update sales_order set requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
where salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
commit;
select * from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint order by deliverydatehistoryid;

-- Test 4: same-value update.
begin;
update sales_order set requesteddeliverydate = requesteddeliverydate where salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
commit;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;

-- Test 5: unrelated attribute update, then restore payment terms.
begin;
update sales_order set agreedpaymentterms = 'Net 45' where salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 45') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
rollback;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;

-- Test 6: date change and transactional rollback.
begin;
update sales_order set requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 5 where salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 3
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 5
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;
select * from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint order by deliverydatehistoryid;
rollback;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;

-- Test 7: expected history modification rejection.
do $$
declare
    v_history_id bigint;
begin
    select deliverydatehistoryid into strict v_history_id
    from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
    order by deliverydatehistoryid limit 1;
    begin
        update sales_order_date_history set changedat = changedat + interval '1 second' where deliverydatehistoryid = v_history_id;
        raise exception 'TEST FAILED: History modification was permitted.';
    exception when sqlstate 'PZ037' then
        raise notice 'TEST PASSED: History modification was rejected.';
    end;
end;
$$;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;

-- Test 8: expected history deletion rejection.
do $$
declare
    v_history_id bigint;
begin
    select deliverydatehistoryid into strict v_history_id
    from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
    order by deliverydatehistoryid limit 1;
    begin
        delete from sales_order_date_history where deliverydatehistoryid = v_history_id;
        raise exception 'TEST FAILED: History deletion was permitted.';
    exception when sqlstate 'PZ037' then
        raise notice 'TEST PASSED: History deletion was rejected.';
    end;
end;
$$;
do $$
begin
    if (select count(*) from sales_order_date_history where salesorderid = current_setting('portfolio.history_test_order_id')::bigint) <> 2
       or not exists (select 1 from sales_order where salesorderid = current_setting('portfolio.history_test_order_id')::bigint
           and requesteddeliverydate = current_setting('portfolio.history_test_initial_date')::date + 2
           and agreedpaymentterms = 'Net 30') then
        raise exception 'TEST FAILED: unexpected order or history state';
    end if;
end;
$$;

-- Test 9: final date chain and order verification.
do $$
declare
    v_initial date := current_setting('portfolio.history_test_initial_date')::date;
    v_order_id bigint := current_setting('portfolio.history_test_order_id')::bigint;
begin
    if (select count(*) from sales_order_date_history where salesorderid = v_order_id) <> 2
       or not exists (select 1 from sales_order where salesorderid = v_order_id
                      and requesteddeliverydate = v_initial + 2)
       or not exists (select 1 from sales_order_date_history where salesorderid = v_order_id
        and oldrequesteddeliverydate = v_initial and newrequesteddeliverydate = v_initial + 4)
       or not exists (select 1 from sales_order_date_history where salesorderid = v_order_id
        and oldrequesteddeliverydate = v_initial + 4 and newrequesteddeliverydate = v_initial + 2) then
        raise exception 'TEST FAILED: incorrect history date chain';
    end if;
end;
$$;
select c.customername, so.salesorderid, so.customerpurchaseordernumber,
       so.requesteddeliverydate as current_requested_date,
       h.deliverydatehistoryid, h.oldrequesteddeliverydate, h.newrequesteddeliverydate, h.changedat
from sales_order so join customer c using (customerid)
join sales_order_date_history h using (salesorderid)
where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint
order by h.deliverydatehistoryid;
select so.requesteddeliverydate, so.agreedpaymentterms,
       (select count(*) from sales_order_date_history h where h.salesorderid = so.salesorderid) as history_record_count
from sales_order so where so.salesorderid = current_setting('portfolio.history_test_order_id')::bigint;

select event_object_table, trigger_name, action_timing, event_manipulation, action_orientation
from information_schema.triggers
where trigger_schema = current_schema()
  and trigger_name in ('trg_sales_order_date_history', 'trg_protect_sales_order_date_history')
order by trigger_name, event_manipulation;


