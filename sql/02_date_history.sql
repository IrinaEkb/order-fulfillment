create or replace function record_sales_order_date_history()
returns trigger language plpgsql as $$
begin
    if old.requesteddeliverydate is distinct from new.requesteddeliverydate then
        insert into sales_order_date_history
            (salesorderid, oldrequesteddeliverydate, newrequesteddeliverydate)
        values (new.salesorderid, old.requesteddeliverydate, new.requesteddeliverydate);
    end if;
    return new;
end;
$$;

create trigger trg_sales_order_date_history
after update on sales_order
for each row execute function record_sales_order_date_history();

create or replace function protect_sales_order_date_history()
returns trigger language plpgsql as $$
begin
    raise exception 'Requested delivery date history records cannot be modified or deleted.'
        using errcode = 'PZ037';
end;
$$;

create trigger trg_protect_sales_order_date_history
before update or delete on sales_order_date_history
for each row execute function protect_sales_order_date_history();
