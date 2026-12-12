SELECT
    w.warehousename,
    COUNT(*) AS delivered_shipments,
    COUNT(*) FILTER (
        WHERE sl.actualdeliverydate
            <= ol.confirmeddeliverydate
    ) AS on_time_shipments,
    COUNT(*) FILTER (
        WHERE sl.actualdeliverydate
            > ol.confirmeddeliverydate
    ) AS late_shipments,
    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE sl.actualdeliverydate
                <= ol.confirmeddeliverydate
        ) / COUNT(*), 2
    ) AS on_time_percentage,
    ROUND(
        AVG(
            sl.actualdeliverydate
            - ol.confirmeddeliverydate
        ) FILTER (
            WHERE sl.actualdeliverydate
                > ol.confirmeddeliverydate
        ), 2
    ) AS average_days_late
FROM shipment_line sl
JOIN shipment s USING (shipmentid)
JOIN sales_order so USING (salesorderid)
JOIN warehouse w USING (warehouseid)
JOIN reservation r USING (reservationid)
JOIN order_line ol USING (orderlineid)
WHERE so.customerpurchaseordernumber LIKE 'PO-%'
  AND sl.actualdeliverydate IS NOT NULL
  AND ol.confirmeddeliverydate IS NOT NULL
GROUP BY w.warehousename
ORDER BY w.warehousename;
