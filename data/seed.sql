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
