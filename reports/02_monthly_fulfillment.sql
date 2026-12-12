WITH order_totals AS (
    SELECT
        salesorderid,
        DATE_TRUNC('month', so.orderdate)::date
            AS order_month,
        SUM(v.agreed_quantity) AS agreed_units,
        SUM(v.units_shipped) AS shipped_units
    FROM v_order_line_shipping_status v
    JOIN sales_order so USING (salesorderid)
    WHERE so.customerpurchaseordernumber LIKE 'PO-%'
    GROUP BY salesorderid,
             DATE_TRUNC('month', so.orderdate)::date
),
statuses AS (
    SELECT
        order_month,
        CASE
            WHEN shipped_units = 0
                THEN 'Unshipped'
            WHEN shipped_units = agreed_units
                THEN 'Fully shipped'
            ELSE 'Partially shipped'
        END AS fulfillment_status
    FROM order_totals
),
counts AS (
    SELECT
        order_month,
        fulfillment_status,
        COUNT(*) AS order_count
    FROM statuses
    GROUP BY order_month, fulfillment_status
)
SELECT
    order_month,
    fulfillment_status,
    order_count,
    SUM(order_count) OVER (
        PARTITION BY order_month
    ) AS monthly_orders,
    ROUND(
        100.0 * order_count /
        SUM(order_count) OVER (
            PARTITION BY order_month
        ), 2
    ) AS fulfillment_percentage
FROM counts
ORDER BY order_month, fulfillment_status;
