\ir fixtures.sql
\ir helper.sql
begin isolation level read committed;
select set_config('portfolio.final29_dispatch', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[20], array['TEST-ORDER-SCAN-A'],
    current_setting('portfolio.final29_dispatch')::bigint);
commit;

begin isolation level read committed;
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-B', array[17], array['TEST-ORDER-SCAN-B'], current_setting('portfolio.new_dispatch_id')::bigint);
commit;

begin isolation level read committed;
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-C', array[13], array['TEST-ORDER-SCAN-C'], current_setting('portfolio.new_dispatch_id')::bigint);
commit;

-- FINAL EVIDENCE
-- Expect WH-01 = 57, Dallas = 53, and exactly the three successful dispatches.
select w.warehousename, ib.quantityonhand,
       count(dm.stockmovementid) as dispatch_movements,
       sum(sm.quantity) filter (where dm.stockmovementid is not null) as quantity_dispatched,
       count(distinct sl.shipmentid) as shipments,
       count(sl.shipmentlineid) as shipment_lines
from inventory_balance ib join warehouse w using (warehouseid)
left join stock_movement sm using (inventorybalanceid)
left join dispatch_movement dm on dm.stockmovementid = sm.stockmovementid
left join shipment_line sl on sl.stockmovementid = sm.stockmovementid
where ib.manufacturersku = 'TEST-ORDER-TEST-SKU'
group by w.warehousename, ib.quantityonhand order by w.warehousename;

-- Verify the confirmed order and derive outstanding quantity across shipments.
select so.customerpurchaseordernumber, ol.orderedquantity,
       coalesce(sum(sl.dispatchedquantity), 0) as total_dispatched,
       coalesce((
           select a.revisedorderedquantity from order_line_amendment a
           where a.orderlineid = ol.orderlineid order by a.amendmentnumber desc limit 1
       ), ol.orderedquantity) - coalesce(sum(sl.dispatchedquantity), 0) as outstanding_quantity
from sales_order so join order_line ol using (salesorderid)
left join reservation r using (orderlineid)
left join shipment_line sl using (reservationid)
where so.customerpurchaseordernumber in ('TEST-ORDER-A','TEST-ORDER-B','TEST-ORDER-C')
  and ol.manufacturersku = 'TEST-ORDER-TEST-SKU'
group by so.customerpurchaseordernumber, ol.orderlineid
order by so.customerpurchaseordernumber;

select salesorderid, customerpurchaseordernumber, customerid, deliveryaddressid
from sales_order
where customerpurchaseordernumber in ('TEST-ORDER-A','TEST-ORDER-B','TEST-ORDER-C')
  and exists (select 1 from order_line ol
      where ol.salesorderid = sales_order.salesorderid
        and ol.manufacturersku = 'TEST-ORDER-TEST-SKU')
order by customerpurchaseordernumber;
