SELECT v.customername AS customer, v.customerpurchaseordernumber AS purchase_order,
       p.productmodel AS product, v.requesteddeliverydate AS requested_delivery,
       ol.expectedshipmentdate AS expected_ship, i.nextfollowupdate AS next_follow_up,
       v.outstanding_quantity::int AS units,
       round(v.outstanding_quantity * ol.agreednetunitprice, 2) AS open_usd
FROM v_order_line_shipping_status v
JOIN order_line ol USING (orderlineid)
JOIN product p ON p.manufacturersku = v.manufacturersku
LEFT JOIN LATERAL (
    SELECT min(nextfollowupdate) AS nextfollowupdate
    FROM fulfillment_issue WHERE orderlineid = v.orderlineid AND issuestatus = 'open'
) i ON true
WHERE v.outstanding_quantity > 0 AND v.customerpurchaseordernumber LIKE 'PO-%'
ORDER BY next_follow_up, open_usd DESC, purchase_order;
