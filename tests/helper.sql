create or replace procedure pg_temp.post_test_dispatch(
    p_po text, p_quantities integer[], p_scans text[], p_dispatch_id bigint
)
language plpgsql
as $$
declare
    v_order bigint;
    v_warehouse bigint;
    v_reservation bigint;
    v_lines jsonb;
begin
    select so.salesorderid, ib.warehouseid, r.reservationid
    into strict v_order, v_warehouse, v_reservation
    from sales_order so join order_line ol using (salesorderid)
    join reservation r using (orderlineid)
    join inventory_balance ib using (inventorybalanceid)
    where so.customerpurchaseordernumber = p_po and ib.manufacturersku = 'TEST-ORDER-TEST-SKU';
    select jsonb_agg(jsonb_build_object('reservation_id', v_reservation,
               'quantity', q.quantity, 'outbound_scan', q.scan) order by q.ordinality)
    into v_lines
    from unnest(p_quantities, p_scans) with ordinality as q(quantity, scan, ordinality);
    call record_partial_shipment(v_order, v_warehouse, timestamp '2026-12-04 09:30',
        'Carrier A', p_scans[1], v_lines, p_dispatch_id);
end;
$$;
