WITH order_totals AS (
    SELECT
        so.salesorderid,
        so.customerid,
        so.orderdate,
        SUM(v.agreed_quantity) AS agreed_units,
        SUM(v.units_shipped) AS shipped_units
    FROM v_order_line_shipping_status v
    JOIN sales_order so
        ON v.salesorderid = so.salesorderid
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
    GROUP BY so.salesorderid,
             so.customerid,
             so.orderdate
),
order_kpis AS (
    SELECT
        DATE_TRUNC('month', MIN(orderdate))::date
            AS period_start,
        (DATE_TRUNC('month', MAX(orderdate))
            + INTERVAL '1 month - 1 day')::date
            AS period_end,
        date '2026-12-11' AS report_date,
        COUNT(*) AS total_orders,
        COUNT(DISTINCT customerid) AS total_customers,
        COUNT(*) FILTER (
            WHERE shipped_units = agreed_units
        ) AS fully_shipped_orders,
        COUNT(*) FILTER (
            WHERE shipped_units > 0
              AND shipped_units < agreed_units
        ) AS partially_shipped_orders,
        COUNT(*) FILTER (
            WHERE shipped_units = 0
        ) AS unshipped_orders,
        COUNT(*) FILTER (
            WHERE shipped_units < agreed_units
        ) AS open_orders,
        ROUND(
            100.0 * COUNT(*) FILTER (
                WHERE shipped_units = agreed_units
            ) / NULLIF(COUNT(*), 0), 2
        ) AS fulfillment_rate,
        SUM(agreed_units) AS total_ordered_units,
        SUM(shipped_units) AS total_shipped_units,
        SUM(agreed_units - shipped_units)
            AS outstanding_units
    FROM order_totals
),
product_kpis AS (
    SELECT
        COUNT(DISTINCT v.manufacturersku)
            AS total_products,
        ROUND(SUM(
            v.agreed_quantity * ol.agreednetunitprice
        ), 2) AS total_order_value,
        ROUND(SUM(
            v.outstanding_quantity * ol.agreednetunitprice
        ), 2) AS outstanding_order_value
    FROM v_order_line_shipping_status v
    JOIN order_line ol
        ON v.orderlineid = ol.orderlineid
    JOIN sales_order so
        ON v.salesorderid = so.salesorderid
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
),
delivery_kpis AS (
    SELECT
        COUNT(DISTINCT s.warehouseid)
            AS total_warehouses,
        STRING_AGG(
            DISTINCT w.warehouselocation, '; '
        ) AS warehouse_locations,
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
            ) / NULLIF(COUNT(*), 0), 2
        ) AS on_time_delivery_rate,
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
    JOIN shipment s
        ON sl.shipmentid = s.shipmentid
    JOIN sales_order so
        ON s.salesorderid = so.salesorderid
    JOIN warehouse w
        ON s.warehouseid = w.warehouseid
    JOIN reservation r
        ON sl.reservationid = r.reservationid
    JOIN order_line ol
        ON r.orderlineid = ol.orderlineid
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
      AND sl.actualdeliverydate IS NOT NULL
      AND ol.confirmeddeliverydate IS NOT NULL
)
SELECT *
FROM order_kpis
CROSS JOIN product_kpis
CROSS JOIN delivery_kpis;
