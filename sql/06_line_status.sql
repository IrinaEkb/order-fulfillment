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
