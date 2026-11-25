-- Hosted check for «إضافة إلى المخزون» by item (ADR 0054, migration
-- 20261125110000_trader_weight_by_item).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It acts as the owner of the
-- development test shop «ahmed» (it needs an open day) and ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back and the result
-- arrives in the error text. A failed expectation arrives as `FAIL …`.

create function pg_temp.flush() returns void language plpgsql as $fn$
begin
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg immediate;
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
end;
$fn$;

create function pg_temp.refused(p_sql text) returns text language plpgsql as $fn$
begin
  execute p_sql;
  perform pg_temp.flush();
  return 'accepted';
exception when others then
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
  return sqlerrm;
end;
$fn$;

create function pg_temp.expect(p_what text, p_got text, p_want text)
returns void language plpgsql as $fn$
begin
  if p_got is distinct from p_want then
    raise exception 'FAIL %: got %, wanted %', p_what, coalesce(p_got, 'null'), p_want;
  end if;
end;
$fn$;

create function pg_temp.anchor(p_kind text) returns jsonb language sql as $fn$
  select jsonb_build_object('version', 1, 'kind', p_kind,
    'expected_day_id', day.state ->> 'business_day_id',
    'expected_day_version', day.state ->> 'day_version')
  from (select public.get_daily_ledger_day_state() as state) as day;
$fn$;

-- The shop's own stock of one item in one karat: 'milligrams/count'.
create function pg_temp.owned(p_shop uuid, p_name text, p_karat integer)
returns text language sql as $fn$
  select coalesce(sum(movement.delta_milligrams), 0)::text || '/'
    || coalesce(sum(movement.delta_count), 0)::text
  from public.inventory_lots as lot
  join public.inventory_products as product
    on product.shop_id = lot.shop_id and product.id = lot.product_id
  join public.inventory_lot_movements as movement
    on movement.shop_id = lot.shop_id and movement.lot_id = lot.id
  where lot.shop_id = p_shop and lot.stock_class = 'owned_available'
    and lot.category_code = 'worked_jewelry' and lot.karat = p_karat
    and private.canonical_jewelry_name(product.name) = p_name;
$fn$;

-- A weight received from a trader, as «استلام ذهب» records it.
create function pg_temp.receive(
  p_trader uuid, p_name text, p_category text, p_karat integer,
  p_mg bigint, p_count bigint
) returns uuid language plpgsql as $fn$
declare v_r jsonb;
begin
  v_r := public.post_inventory_receipt_v1(gen_random_uuid(),
    pg_temp.anchor('inventory_receipt') || jsonb_build_object(
      'owner_kind', 'trader', 'trader_id', p_trader,
      'counterparty_name', p_name, 'product_name', 'وزنة',
      'category', p_category, 'karat', p_karat,
      'milligrams', p_mg::text, 'count', p_count::text,
      'recognition', 'custody', 'denomination_id', null,
      'coin_type_id', null, 'note', ''));
  perform pg_temp.flush();
  return (select receipt.id from public.inventory_receipts as receipt
    where receipt.operation_id = (v_r ->> 'operation_id')::uuid);
end;
$fn$;

-- The by-item request: totals, the weight owed, and the lines.
create function pg_temp.by_item(
  p_receipt uuid, p_karat integer, p_lines jsonb,
  p_mg bigint default null, p_count bigint default null,
  p_owed_karat integer default null, p_owed_mg bigint default null
) returns jsonb language sql as $fn$
  select pg_temp.anchor('ownership_transfer') || jsonb_build_object(
    'receipt_id', p_receipt,
    'milligrams', coalesce(p_mg, total.mg)::text,
    'count', coalesce(p_count, total.pieces)::text,
    'reason', 'إضافة إلى المخزون',
    'obligation_karat', coalesce(p_owed_karat, p_karat),
    'obligation_milligrams', coalesce(p_owed_mg, p_mg, total.mg)::text,
    'lines', p_lines)
  from (
    select sum((line ->> 'milligrams')::bigint)::bigint as mg,
      sum((line ->> 'count')::bigint)::bigint as pieces
    from jsonb_array_elements(p_lines) as line
  ) as total;
$fn$;

do $check$
declare
  v_shop uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_name text := 'تاجر اختبار الأصناف';
  v_trader uuid;
  v_receipt uuid;
  v_other uuid;
  v_bar uuid;
  v_key uuid := gen_random_uuid();
  v_payload jsonb;
  v_r jsonb;
  v_rings text;
  v_earrings text;
  v_chains text;
  v_two jsonb := '[{"item_name":"خواتم","milligrams":"50000","count":"10"},
                   {"item_name":"حلقان","milligrams":"30000","count":"6"}]';
begin
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;

  perform public.save_trader_v1(gen_random_uuid(), pg_temp.anchor('trader')
    || jsonb_build_object('display_name', v_name, 'phone', '', 'note', '', 'active', true));
  select trader.id into v_trader from public.traders as trader
  where trader.shop_id = v_shop and trader.display_name = v_name;
  -- 100.00 g, 20 pieces, karat 21.
  v_receipt := pg_temp.receive(v_trader, v_name, 'worked_jewelry', 21, 100000, 20);
  if v_receipt is null then raise exception 'FAIL the receipt was not found'; end if;
  perform pg_temp.expect('the weight waits to be added',
    public.get_trader_v1(v_trader) ->> 'pending_receipt_count', '1');
  v_rings := pg_temp.owned(v_shop, 'خواتم', 21);
  v_earrings := pg_temp.owned(v_shop, 'حلقان', 21);
  v_chains := pg_temp.owned(v_shop, 'سلاسل', 21);

  -- 1. What is refused, and nothing moves.
  perform pg_temp.expect('totals that are not the sum of the lines', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21, v_two, 90000, 16))), 'invalid_input');
  perform pg_temp.expect('owed in another karat', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21, v_two, null, null, 18))), 'invalid_input');
  perform pg_temp.expect('owed another weight', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21, v_two, null, null, 21, 70000))), 'invalid_input');
  perform pg_temp.expect('more than was received', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21,
      '[{"item_name":"خواتم","milligrams":"120000","count":"20"}]'))), 'already_allocated');
  perform pg_temp.expect('all the grams but not all the pieces', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21,
      '[{"item_name":"خواتم","milligrams":"100000","count":"19"}]'))), 'stock_pair_mismatch');
  perform pg_temp.expect('a line without a count', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    jsonb_set(pg_temp.by_item(v_receipt, 21, v_two), '{lines,0,count}', '"0"'))), 'invalid_input');
  perform pg_temp.expect('«كسر» is not an item', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21,
      '[{"item_name":"كسر","milligrams":"1000","count":"1"}]'))), 'invalid_input');
  perform pg_temp.expect('no lines', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    jsonb_set(pg_temp.by_item(v_receipt, 21, v_two), '{lines}', '[]'))), 'invalid_input');
  perform pg_temp.expect('nothing moved', pg_temp.owned(v_shop, 'خواتم', 21), v_rings);

  -- 2. 50 g of «خواتم» and 30 g of «حلقان» out of the 100 g.
  v_payload := pg_temp.by_item(v_receipt, 21, v_two);
  v_r := public.post_ownership_transfer_v1(v_key, v_payload);
  perform pg_temp.flush();
  perform pg_temp.expect('saved', v_r ->> 'ok', 'true');
  perform pg_temp.expect('«خواتم» grew',
    pg_temp.owned(v_shop, 'خواتم', 21),
    (split_part(v_rings, '/', 1)::bigint + 50000)::text || '/'
      || (split_part(v_rings, '/', 2)::bigint + 10)::text);
  perform pg_temp.expect('«حلقان» grew',
    pg_temp.owned(v_shop, 'حلقان', 21),
    (split_part(v_earrings, '/', 1)::bigint + 30000)::text || '/'
      || (split_part(v_earrings, '/', 2)::bigint + 6)::text);
  perform pg_temp.expect('nothing was added under the received name',
    pg_temp.owned(v_shop, 'وزنة', 21), '0/0');
  perform pg_temp.expect('20 g and 4 pieces are left', (
    select remaining.milligrams::text || '/' || remaining.piece_count::text
    from private.receipt_remaining(v_receipt) as remaining), '20000/4');
  perform pg_temp.expect('a part entered keeps the alert',
    public.get_trader_v1(v_trader) ->> 'pending_receipt_count', '1');
  perform pg_temp.expect('the trader is owed what was entered', (
    select obligation.karat::text || ':' || obligation.initial_milligrams::text
      || ':' || obligation.remaining_milligrams::text
    from public.gold_obligations as obligation
    where obligation.operation_id = (v_r ->> 'operation_id')::uuid
      and obligation.trader_id = v_trader), '21:80000:80000');
  perform pg_temp.expect('one row per item', (
    select count(*)::text from public.receipt_quantity_allocations as allocation
    where allocation.operation_id = (v_r ->> 'operation_id')::uuid), '2');
  -- The same request again is the same operation.
  perform pg_temp.expect('a retry is not a second addition',
    public.post_ownership_transfer_v1(v_key, v_payload) ->> 'replayed', 'true');
  perform pg_temp.expect('«خواتم» after the retry',
    pg_temp.owned(v_shop, 'خواتم', 21),
    (split_part(v_rings, '/', 1)::bigint + 50000)::text || '/'
      || (split_part(v_rings, '/', 2)::bigint + 10)::text);

  -- 3. The rest goes to «سلاسل», and the alert is done.
  v_r := public.post_ownership_transfer_v1(gen_random_uuid(), pg_temp.by_item(v_receipt, 21,
    '[{"item_name":"سلاسل","milligrams":"20000","count":"4"}]'));
  perform pg_temp.flush();
  perform pg_temp.expect('«سلاسل» grew',
    pg_temp.owned(v_shop, 'سلاسل', 21),
    (split_part(v_chains, '/', 1)::bigint + 20000)::text || '/'
      || (split_part(v_chains, '/', 2)::bigint + 4)::text);
  perform pg_temp.expect('the whole weight entered clears the alert',
    public.get_trader_v1(v_trader) ->> 'pending_receipt_count', '0');
  perform pg_temp.expect('nothing is left to enter', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_receipt, 21,
      '[{"item_name":"خواتم","milligrams":"1000","count":"1"}]'))), 'already_allocated');
  perform private.assert_shop_lots(v_shop);

  -- 4. The transfer without lines is as it was: stock under the received name.
  v_other := pg_temp.receive(v_trader, v_name, 'worked_jewelry', 18, 5000, 1);
  v_r := public.post_ownership_transfer_v1(gen_random_uuid(),
    pg_temp.by_item(v_other, 18, '[{"milligrams":"5000","count":"1"}]') - 'lines');
  perform pg_temp.flush();
  perform pg_temp.expect('without lines', v_r ->> 'ok', 'true');
  perform pg_temp.expect('under the received name',
    pg_temp.owned(v_shop, 'وزنة', 18), '5000/1');

  -- 5. Only a weight of items is entered by item.
  v_bar := pg_temp.receive(v_trader, v_name, 'bullion', 24, 1000, 1);
  perform pg_temp.expect('a bullion weight is not split by item', pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.by_item(v_bar, 24,
      '[{"item_name":"خواتم","milligrams":"1000","count":"1"}]'))), 'invalid_input');
  perform private.assert_shop_lots(v_shop);

  -- 6. Someone outside the shop cannot add.
  v_other := pg_temp.receive(v_trader, v_name, 'worked_jewelry', 21, 3000, 1);
  v_payload := pg_temp.by_item(v_other, 21,
    '[{"item_name":"خواتم","milligrams":"3000","count":"1"}]');
  perform set_config('request.jwt.claims',
    json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
  if pg_temp.refused(format(
    'select public.post_ownership_transfer_v1(gen_random_uuid(), %L::jsonb)',
    v_payload)) = 'accepted' then
    raise exception 'FAIL a stranger added a trader''s weight to stock';
  end if;

  raise exception 'RESULT ok: refusals, two items, a part keeps the alert, the rest clears it, retry, the plain transfer, access';
end;
$check$;
