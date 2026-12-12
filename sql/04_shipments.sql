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
