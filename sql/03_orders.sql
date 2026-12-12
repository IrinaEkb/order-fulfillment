create or replace procedure record_customer_order(
    p_customer_id bigint, p_delivery_address_id bigint, p_billing_address_id bigint,
    p_po varchar, p_order_date date, p_requested_delivery date,
    p_allow_partial boolean, p_currency varchar, p_payment_terms varchar,
    p_lines jsonb, inout p_order_id bigint
)
language plpgsql
as $$
declare
    item record;
    v_reference_id bigint;
    v_uom varchar;
begin
    -- Require at least one submitted line so the header cannot stand on its own.
    if jsonb_typeof(p_lines) is distinct from 'array' then
        raise exception 'Supply the order lines as a JSON array';
    end if;
    if jsonb_array_length(p_lines) = 0 then
        raise exception 'A confirmed order requires at least one line';
    end if;
    -- Require a usable customer PO and the three-character currency agreed on the order.
    if nullif(btrim(p_po), '') is null or char_length(trim(p_currency)) is distinct from 3 then
        raise exception 'Supply a purchase order number and a three-character currency';
    end if;

    -- Save the agreement while constraints reject duplicate POs and addresses owned by another customer.
    insert into sales_order (
        customerid, deliveryaddressid, billingaddressid, customerpurchaseordernumber,
        orderdate, requesteddeliverydate, partialshipmentsallowed, currencycode, agreedpaymentterms
    ) values (
        p_customer_id, p_delivery_address_id, p_billing_address_id, p_po,
        p_order_date, p_requested_delivery, p_allow_partial, trim(p_currency), p_payment_terms
    ) returning salesorderid into p_order_id;

    for item in select * from jsonb_to_recordset(p_lines) as x(
        item_number varchar, sku varchar, customer_code varchar, quantity numeric,
        unit_price numeric, confirmed_delivery date, expected_shipment date
    ) loop
        -- Look up the product unit so a SKU sold by the piece cannot be ordered in fractions.
        select unitofmeasure into strict v_uom from product where manufacturersku = item.sku;
        if item.quantity is null or item.quantity <= 0
           or item.quantity::text in ('NaN', 'Infinity', '-Infinity')
           or item.quantity <> round(item.quantity, 6)
           or (v_uom = 'PC' and item.quantity <> trunc(item.quantity))
           or item.unit_price is null or item.unit_price < 0
           or item.unit_price::text in ('NaN', 'Infinity', '-Infinity') then
            raise exception 'Invalid quantity or agreed unit price on item %', item.item_number;
        end if;
        -- Clear the previous line mapping before checking this line for an active customer code.
        v_reference_id := null;
        if item.customer_code is not null then
            select customerproductreferenceid into strict v_reference_id
            from customer_product_reference
            where customerid = p_customer_id and manufacturersku = item.sku
              and customerproductcode = item.customer_code and isactive
            for share;
        end if;

        -- Preserve the accepted quantity and price under the generated order ID.
        insert into order_line (
            salesorderid, customeritemnumber, manufacturersku, customerproductreferenceid,
            orderedquantity, agreednetunitprice, confirmeddeliverydate, expectedshipmentdate
        ) values (
            p_order_id, item.item_number, item.sku, v_reference_id,
            item.quantity, item.unit_price, item.confirmed_delivery, item.expected_shipment
        );
    end loop;
end;
$$;

-- Shipment IDs must be allocated with nextval('shipment_seq') before the first CALL.
-- Reuse the same ID for all retries of the same physical dispatch.
-- Every reservation, release or amendment writer must lock its sales_order first.
-- Writers touching inventory must then lock the affected inventory rows in ascending ID order.
