-- 1 Which order lines shipped from more than one warehouse,
-- and how much did each warehouse ship?
with dispatched as (
    select r.orderlineid, s.warehouseid, sl.dispatchedquantity
    from shipment_line sl
    join reservation r using (reservationid)
    join shipment s using (shipmentid)
), split_lines as (
    select orderlineid
    from dispatched
    group by orderlineid
    having count(distinct warehouseid) > 1
)
select so.salesorderid, so.customerpurchaseordernumber,
       ol.customeritemnumber, ol.manufacturersku, w.warehousename,
       sum(d.dispatchedquantity) as units_shipped
from dispatched d
join split_lines using (orderlineid)
join order_line ol using (orderlineid)
join sales_order so using (salesorderid)
join warehouse w on w.warehouseid = d.warehouseid
group by so.salesorderid, so.customerpurchaseordernumber,
         ol.orderlineid, ol.customeritemnumber, ol.manufacturersku,
         w.warehouseid, w.warehousename
order by so.salesorderid, ol.customeritemnumber, w.warehousename;


-- 2 What stock moved in and out of each warehouse today, and what receipt or outbound scan identifies each movement?
select w.warehousename, p.manufacturersku, p.productmodel, sm.movementdatetime, sm.movementtype, sm.quantity,
       case sm.movementtype
           when 'receipt' then rm.receiptreferencenumber
           when 'dispatch' then dm.outboundscanreference
       end as movement_reference
from stock_movement sm
join inventory_balance ib using (inventorybalanceid)
join warehouse w using (warehouseid)
join product p using (manufacturersku)
left join receipt_movement rm using (stockmovementid)
left join dispatch_movement dm using (stockmovementid)
where sm.movementdatetime >= current_date and sm.movementdatetime < current_date + interval '1 day'
order by w.warehousename, sm.movementdatetime, sm.stockmovementid;
-- 3 Which customer order lines still have units to ship,
-- and how many are outstanding after amendments and partial shipments?
select customername, salesorderid, customerpurchaseordernumber, customeritemnumber,
       manufacturersku, requesteddeliverydate, original_quantity, agreed_quantity,
       units_shipped, outstanding_quantity
from v_order_line_shipping_status
where outstanding_quantity > 0
order by requesteddeliverydate, salesorderid, orderlineid;
