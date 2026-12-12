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
