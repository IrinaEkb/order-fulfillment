-- Manual two-session exercise. Start from a fresh run.sql without test.sql.
-- SET search_path = fulfillment, pg_catalog; in both sessions.
-- Run tests/fixtures.sql once in A, then tests/helper.sql in both sessions.
-- Execute individual blocks manually. For the final same-ID scenario use
-- a separate fresh build with test.sql, loading helper.sql in each session.
/*
-- TEST A: INDEPENDENT AND COMPETING SHIPMENTS
-- A1: Run in session A. Leave the transaction open.
begin;
select set_config('portfolio.final29_dispatch', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[20], array['TEST-ORDER-SCAN-A'],
    current_setting('portfolio.final29_dispatch')::bigint);

-- B1: Run in session B while A is open. Dallas should finish immediately.
begin;
set local lock_timeout = '3s';
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-B', array[17], array['TEST-ORDER-SCAN-B'], current_setting('portfolio.new_dispatch_id')::bigint);
commit;

-- B2: Run in session B while A is still open. This call should wait.
begin;
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-C', array[13], array['TEST-ORDER-SCAN-C'], current_setting('portfolio.new_dispatch_id')::bigint);

-- A2: While B2 is waiting, run this query in A, capture the result, then commit A.
select pid, wait_event_type, wait_event, pg_blocking_pids(pid) as blockers
from pg_stat_activity where pid <> pg_backend_pid() and query like 'call pg_temp.post_test_dispatch%';
commit;

-- B3: When B2 returns, commit session B.
commit;

-- TEST B: DUPLICATE ID WITH A CHANGED SCAN
-- Run the call in session A. Expect an already-posted shipment ID error.
begin;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[20], array['TEST-ORDER-RESCAN-A'],
    current_setting('portfolio.final29_dispatch')::bigint);
-- After the error, run ROLLBACK separately.
rollback;

-- TEST C: RESERVATION QUANTITY
-- A has 25 reserved pieces left, so dispatching 26 must fail.
begin;
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[26], array['TEST-ORDER-OVER-RES'], current_setting('portfolio.new_dispatch_id')::bigint);
-- After the error, run ROLLBACK separately.
rollback;

-- TEST D: INVENTORY QUANTITY
-- Simulate a stock shortage on the test SKU only. ROLLBACK restores the test balance.
begin;
update inventory_balance set quantityonhand = 4
where manufacturersku = 'TEST-ORDER-TEST-SKU'
  and warehouseid = (select warehouseid from warehouse where warehousename = 'WH-01' order by warehouseid limit 1);
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[5], array['TEST-ORDER-OVER-STOCK'], current_setting('portfolio.new_dispatch_id')::bigint);
-- After the error, run ROLLBACK separately.
rollback;

-- TEST E: ATOMIC ROLLBACK
-- The first line passes, then the combined 26 exceeds the 25 pieces still reserved.
begin;
select set_config('portfolio.new_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[7,19],
    array['TEST-ORDER-ROLLBACK-1','TEST-ORDER-ROLLBACK-2'], current_setting('portfolio.new_dispatch_id')::bigint);
-- After the error, run ROLLBACK separately.
rollback;


-- OPTIONAL SAME-ID CONCURRENCY TEST
-- Run after the successful demonstration. Install the temporary helper in session B.
-- Session A: run the following block and leave the transaction open.
begin isolation level read committed;
select set_config('portfolio.concurrent_dispatch_id', nextval('shipment_seq')::text, false) as dispatch_id;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[6], array['TEST-ORDER-RACE-A'],
    current_setting('portfolio.concurrent_dispatch_id')::bigint);

-- Session B: replace <id_from_session_a> with A's returned ID and execute.
-- This call should wait while A's transaction is open.
begin isolation level read committed;
call pg_temp.post_test_dispatch('TEST-ORDER-A', array[6], array['TEST-ORDER-RACE-B'],
    <id_from_session_a>);

-- Session A: commit. Session B should receive an already-posted error.
commit;

-- Session B: roll back the rejected retry.
rollback;

-- Session A: verify one shipment, one line, and one 6-unit deduction.
select s.shipmentid, count(sl.shipmentlineid) as shipment_lines,
       sum(sl.dispatchedquantity) as dispatched_quantity,
       min(ib.quantityonhand) as final_on_hand
from shipment s join shipment_line sl using (shipmentid)
join reservation r using (reservationid)
join inventory_balance ib using (inventorybalanceid)
where s.shipmentid = current_setting('portfolio.concurrent_dispatch_id')::bigint
group by s.shipmentid;
-- Expected after the standard demo and this test: 1 line, 6 dispatched, 51 on hand.
*/
