-- Hosted check for the owner's answers of 2026-11-27 (ADR 0056; migrations
-- 20261127100000_addition_fills_shortfall, 20261127100100_close_day_below_zero,
-- 20261127100200_trader_weight_after_payback, 20261127100300_trader_payment
-- and its two rounding steps, 20261127100400 and 20261127100500).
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

-- One cell of the item table: 'milligrams/count', '0/0' when absent.
create function pg_temp.cell(p_name text, p_karat integer) returns text language sql as $fn$
  select coalesce((
    select (cell ->> 'milligrams') || '/' || (cell ->> 'count')
    from pg_catalog.jsonb_array_elements(public.get_inventory_item_grid_v1() -> 'rows') as cell
    where cell ->> 'item_name' = p_name and (cell ->> 'karat')::int = p_karat), '0/0');
$fn$;

create function pg_temp.trade_payload(
  p_kind text, p_category text, p_karat integer, p_mg bigint, p_count bigint, p_name text
) returns jsonb language sql as $fn$
  select jsonb_build_object(
    'version', 1, 'kind', p_kind, 'total_piastres', '1000',
    'tenders', '[{"method":"cash","piastres":"1000"}]'::jsonb,
    'items', jsonb_build_array(jsonb_build_object('category', p_category, 'karat', p_karat,
      'milligrams', p_mg::text, 'count', p_count::text, 'item_name', p_name,
      'line_price_piastres', null)),
    'description', '', 'customer_name', '', 'customer_phone', '', 'note', '');
$fn$;

-- A sale or a purchase from the daily ledger.
create function pg_temp.trade(
  p_kind text, p_category text, p_karat integer, p_mg bigint, p_count bigint, p_name text
) returns uuid language plpgsql as $fn$
declare v_r jsonb;
begin
  v_r := public.post_daily_ledger_trade(gen_random_uuid(),
    pg_temp.trade_payload(p_kind, p_category, p_karat, p_mg, p_count, p_name));
  perform pg_temp.flush();
  return (v_r ->> 'operation_id')::uuid;
end;
$fn$;

-- An edit or a delete of an operation; returns the operation that stands.
create function pg_temp.change(p_operation uuid, p_action text, p_new jsonb)
returns uuid language plpgsql as $fn$
declare v_review jsonb; v_r jsonb;
begin
  v_review := public.review_ledger_trade_change_v1(p_operation, p_action, p_new);
  v_r := public.post_ledger_trade_change_v1(gen_random_uuid(), p_operation, p_action, p_new,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  return coalesce((v_r ->> 'replacement_operation_id')::uuid, p_operation);
end;
$fn$;

-- «إضافة أو تعديل وزنة»: an addition carries the item, a deduction names it.
create function pg_temp.stock(
  p_add boolean, p_category text, p_karat integer, p_mg bigint, p_count bigint,
  p_name text, p_item uuid default null
) returns void language plpgsql as $fn$
begin
  if p_add then
    perform public.post_inventory_addition_v1(gen_random_uuid(),
      pg_temp.anchor('inventory_addition') || jsonb_build_object('reason', 'إضافة وزنة',
        'lines', jsonb_build_array(jsonb_build_object('item_name', p_name,
          'category', p_category, 'karat', p_karat, 'milligrams', p_mg::text,
          'count', case when p_category = 'scrap' then null else p_count::text end,
          'denomination_id', case when p_category = 'bullion' then p_item end,
          'coin_type_id', case when p_category = 'coin' then p_item end))));
  else
    perform public.post_inventory_removal_v1(gen_random_uuid(),
      pg_temp.anchor('inventory_removal') || jsonb_build_object('reason', 'خصم وزنة',
        'lines', jsonb_build_array(jsonb_build_object('item_name', p_name,
          'category', p_category, 'karat', p_karat, 'milligrams', p_mg::text,
          'count', case when p_category = 'scrap' then null else p_count::text end))));
  end if;
  perform pg_temp.flush();
end;
$fn$;

-- A balance of the books: a cash method or a scrap karat.
create function pg_temp.book(p_shop uuid, p_kind text, p_method text, p_karat integer)
returns bigint language sql as $fn$
  select coalesce(sum(balance.amount), 0)::bigint
  from public.ledger_account_balances as balance
  where balance.shop_id = p_shop and balance.account_kind = p_kind
    and (p_method is null or balance.method_code = p_method)
    and (p_karat is null or balance.karat = p_karat);
$fn$;

-- What a count that is right would hold: every balance that is not below
-- zero as the book has it, zero where the book is below zero, and each stock
-- bucket without its lines below zero.
create function pg_temp.right_count(p_book jsonb, p_below jsonb) returns jsonb
language sql as $fn$
  select jsonb_build_object('version', 2,
    'cash', (select jsonb_object_agg(method, case when amount::numeric < 0 then '0' else amount end)
      from jsonb_each_text(p_book -> 'cash') as cash(method, amount)),
    'stock', (select coalesce(jsonb_agg(jsonb_build_object(
        'item_name', case row ->> 'category' when 'worked_jewelry' then 'خواتم'
          when 'coin' then 'جنيهات' else 'سبائك' end,
        'category', row ->> 'category', 'karat', (row ->> 'karat')::int,
        'count', ((row ->> 'count')::numeric - coalesce((
          select sum((line ->> 'count')::numeric)
          from jsonb_array_elements(p_below -> 'stock') as line
          where line -> 'category' = row -> 'category'
            and line -> 'karat' = row -> 'karat'), 0))::text,
        'milligrams', null)), '[]'::jsonb)
      from jsonb_array_elements(p_book -> 'stock') as row),
    'scrap', (select coalesce(jsonb_agg(case when (row ->> 'milligrams')::numeric < 0
        then jsonb_set(row, '{milligrams}', '"0"') else row end), '[]'::jsonb)
      from jsonb_array_elements(p_book -> 'scrap') as row));
$fn$;

-- A total of the inventory page by karat: `trader_weight` or `trader_received`.
create function pg_temp.tw(p_key text, p_karat integer) returns bigint language sql as $fn$
  select coalesce((select (cell ->> 'milligrams')::bigint
    from jsonb_array_elements(public.get_inventory_totals_v1() -> p_key) as cell
    where (cell ->> 'karat')::int = p_karat), 0);
$fn$;

-- A weight of items of 21 received from a trader, as «استلام ذهب» records it.
create function pg_temp.receive(p_trader uuid, p_mg bigint, p_count bigint)
returns uuid language plpgsql as $fn$
declare v_r jsonb;
begin
  v_r := public.post_inventory_receipt_v1(gen_random_uuid(),
    pg_temp.anchor('inventory_receipt') || jsonb_build_object(
      'owner_kind', 'trader', 'trader_id', p_trader,
      'counterparty_name', 'الحاج حسين اختبار', 'product_name', 'وزنة',
      'category', 'worked_jewelry', 'karat', 21,
      'milligrams', p_mg::text, 'count', p_count::text,
      'recognition', 'custody', 'denomination_id', null,
      'coin_type_id', null, 'note', ''));
  perform pg_temp.flush();
  return (select receipt.id from public.inventory_receipts as receipt
    where receipt.operation_id = (v_r ->> 'operation_id')::uuid);
end;
$fn$;

-- «تسديد»: 'ok', or the refusal.
create function pg_temp.pay(p_trader uuid, p_lines jsonb, p_tenders jsonb)
returns text language plpgsql as $fn$
begin
  perform public.post_trader_payment_v1(gen_random_uuid(),
    pg_temp.anchor('trader_payment') || jsonb_build_object(
      'trader_id', p_trader, 'lines', p_lines, 'tenders', p_tenders));
  perform pg_temp.flush();
  return 'ok';
exception when others then
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
  return sqlerrm;
end;
$fn$;

do $check$
declare
  v_shop uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_member uuid;
  v_op uuid;
  v_r jsonb;
  v_state jsonb;
  v_book jsonb;
  v_below jsonb;
  v_counts jsonb;
  v_key uuid;
  v_amount bigint;
  v_mg bigint;
  v_postings bigint;
  v_staff uuid;
  v_task uuid;
  v_trader uuid;
  v_receipt uuid;
  v_obligation uuid;
  v_lot uuid;
  v_pay jsonb;
  v_rings text;
  v_base_w bigint;
  v_base_r bigint;
  v_partner uuid := gen_random_uuid();
  v_employee uuid := gen_random_uuid();
  v_declared text;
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

  -- 1. C3: «بعت 5 جرام خواتم وهو مفيش … زودت 10 جرام … يبقى 5 جرام».
  perform pg_temp.stock(false, 'worked_jewelry', 18, 5000, 1, 'صنف سالب أ');
  perform pg_temp.expect('a deduction below zero', pg_temp.cell('صنف سالب أ', 18), '-5000/-1');
  perform pg_temp.stock(true, 'worked_jewelry', 18, 10000, 2, 'صنف سالب أ');
  perform pg_temp.expect('−5 g then +10 g is 5 g, −1 then +2 is 1',
    pg_temp.cell('صنف سالب أ', 18), '5000/1');
  perform pg_temp.expect('the stock behind it is 5 g and one piece',
    (select string_agg(remaining.milligrams || '/' || remaining.piece_count, ','
        order by lot.created_at, lot.id)
      from public.inventory_lots as lot
      join public.inventory_products as product on product.id = lot.product_id
      cross join lateral private.lot_remaining(lot.id) as remaining
      where lot.shop_id = v_shop and product.name = 'صنف سالب أ'),
    '0/0,5000/1');
  perform pg_temp.trade('sale', 'worked_jewelry', 18, 4000, 1, 'صنف سالب أ');
  perform pg_temp.expect('the one piece left is the last piece',
    pg_temp.cell('صنف سالب أ', 18), '0/0');
  perform pg_temp.stock(false, 'worked_jewelry', 18, 5000, 1, 'صنف سالب ب');
  perform pg_temp.stock(true, 'worked_jewelry', 18, 10000, 2, 'صنف سالب ب');
  perform pg_temp.trade('sale', 'worked_jewelry', 18, 8000, 2, 'صنف سالب ب');
  perform pg_temp.expect('two pieces sold from a balance of one take 8 g, not 10',
    pg_temp.cell('صنف سالب ب', 18), '-3000/-1');
  perform pg_temp.stock(false, 'worked_jewelry', 18, 5000, 1, 'صنف سالب ج');
  perform pg_temp.stock(true, 'worked_jewelry', 18, 3000, 1, 'صنف سالب ج');
  perform pg_temp.expect('a smaller addition leaves the rest below zero',
    pg_temp.cell('صنف سالب ج', 18), '-2000/0');
  v_op := pg_temp.trade('sale', 'worked_jewelry', 18, 5000, 1, 'صنف سالب د');
  perform pg_temp.change(v_op, 'edit',
    pg_temp.trade_payload('sale', 'worked_jewelry', 18, 9000, 1, 'صنف سالب د'));
  perform pg_temp.expect('a sale below zero edited to 9 g leaves −9 g',
    pg_temp.cell('صنف سالب د', 18), '-9000/-1');
  -- An older build (no header) adding to an item below zero fills it too.
  perform set_config('request.headers', '{}', true);
  perform pg_temp.stock(true, 'worked_jewelry', 18, 12000, 2, 'صنف سالب د');
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
  perform pg_temp.expect('an addition without the header fills it',
    pg_temp.cell('صنف سالب د', 18), '3000/1');
  perform private.assert_shop_lots(v_shop);

  -- 2. C6: closing with balances below zero.
  perform pg_temp.stock(false, 'worked_jewelry', 18, 5000, 1, 'خواتم اختبار التقفيل');
  v_amount := pg_temp.book(v_shop, 'cash_method', 'instant_transfer', null);
  perform public.post_daily_ledger_trade(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'expense',
    'total_piastres', (greatest(v_amount, 0) + 100000)::text,
    'tenders', jsonb_build_array(jsonb_build_object('method', 'instant_transfer',
      'piastres', (greatest(v_amount, 0) + 100000)::text)),
    'items', '[]'::jsonb, 'description', 'مصروف اختبار', 'customer_name', '',
    'customer_phone', '', 'note', ''));
  perform pg_temp.flush();
  v_amount := pg_temp.book(v_shop, 'cash_method', 'instant_transfer', null);
  v_mg := pg_temp.book(v_shop, 'scrap_metal', null, 21);
  perform pg_temp.stock(false, 'scrap', 21, greatest(v_mg, 0) + 3000, null, 'كسر');
  v_mg := pg_temp.book(v_shop, 'scrap_metal', null, 21);
  v_state := public.get_daily_ledger_day_state();
  v_book := v_state -> 'counts';
  v_below := public.get_closing_below_zero_v1() -> 'below_zero';
  perform pg_temp.expect('the cash method below zero is listed with its figure',
    (select line ->> 'piastres' from jsonb_array_elements(v_below -> 'cash') as line
      where line ->> 'method' = 'instant_transfer'), v_amount::text);
  perform pg_temp.expect('the stock line below zero is listed by item and karat',
    (select (line ->> 'milligrams') || '/' || (line ->> 'count')
      from jsonb_array_elements(v_below -> 'stock') as line
      where line ->> 'item_name' = 'خواتم اختبار التقفيل' and (line ->> 'karat')::int = 18
        and line ->> 'category' = 'worked_jewelry'), '-5000/-1');
  perform pg_temp.expect('the scrap karat below zero is listed',
    (select line ->> 'milligrams' from jsonb_array_elements(v_below -> 'scrap') as line
      where (line ->> 'karat')::int = 21), v_mg::text);
  perform pg_temp.expect('a balance that is not below zero is not listed',
    (select count(*)::text from jsonb_array_elements(v_below -> 'cash') as line
      where (line ->> 'piastres')::numeric >= 0), '0');
  v_counts := pg_temp.right_count(v_book, v_below);
  -- An older build cannot close it.
  v_r := public.close_daily_ledger_day_v2(gen_random_uuid(),
    (v_state ->> 'business_day_id')::uuid, (v_state ->> 'day_version')::bigint, v_counts);
  perform pg_temp.expect('the old close still answers count_mismatch',
    v_r ->> 'reason', 'count_mismatch');
  -- «تخطي» must be for the list as it is now.
  perform pg_temp.expect('a list that is not the current one is refused',
    pg_temp.refused(format(
      'select public.close_daily_ledger_day_v3(gen_random_uuid(), %L, %L, %L::jsonb, %L::jsonb)',
      v_state ->> 'business_day_id', v_state ->> 'day_version', v_counts,
      '{"cash":[],"stock":[],"scrap":[]}')), 'below_zero_changed');
  perform pg_temp.expect('a list of another shape is refused',
    pg_temp.refused(format(
      'select public.close_daily_ledger_day_v3(gen_random_uuid(), %L, %L, %L::jsonb, %L::jsonb)',
      v_state ->> 'business_day_id', v_state ->> 'day_version', v_counts,
      '{"cash":[]}')), 'invalid_input');
  -- What is not below zero must still equal the book.
  v_r := public.close_daily_ledger_day_v3(gen_random_uuid(),
    (v_state ->> 'business_day_id')::uuid, (v_state ->> 'day_version')::bigint,
    jsonb_set(v_counts, '{cash,card}',
      to_jsonb((greatest((v_book -> 'cash' ->> 'card')::numeric, 0) + 1)::text)),
    v_below);
  perform pg_temp.expect('a difference elsewhere still stops the close',
    v_r ->> 'reason', 'count_mismatch');
  perform pg_temp.expect('the day is still open',
    public.get_daily_ledger_day_state() ->> 'state', 'open');
  select count(*) into v_postings from public.journal_postings where shop_id = v_shop;
  v_key := gen_random_uuid();
  v_r := public.close_daily_ledger_day_v3(v_key,
    (v_state ->> 'business_day_id')::uuid, (v_state ->> 'day_version')::bigint,
    v_counts, v_below);
  perform pg_temp.flush();
  perform pg_temp.expect('«تخطي» closes the day', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the day is closed',
    (select status from public.business_days
      where id = (v_state ->> 'business_day_id')::uuid), 'closed');
  perform pg_temp.expect('a retry is the same close',
    public.close_daily_ledger_day_v3(v_key,
      (v_state ->> 'business_day_id')::uuid, (v_state ->> 'day_version')::bigint,
      v_counts, v_below) ->> 'replayed', 'true');
  perform pg_temp.expect('no correction is recorded',
    (select count(*)::text from public.journal_postings where shop_id = v_shop),
    v_postings::text);
  perform pg_temp.expect('the balances are as they were',
    private.daily_ledger_count_snapshot(v_shop)::text, v_book::text);
  perform pg_temp.expect('the close keeps what was skipped',
    (select event.details -> 'below_zero_skipped' from public.financial_audit_events as event
      where event.operation_id = (v_r ->> 'operation_id')::uuid)::text, v_below::text);
  -- The next day opens with the same balances.
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  v_state := public.get_daily_ledger_day_state();
  perform pg_temp.expect('a new day is open', v_state ->> 'state', 'open');
  perform pg_temp.expect('the next day opens with the same balances',
    (v_state -> 'counts')::text, v_book::text);
  perform pg_temp.expect('and the same balances below zero',
    (public.get_closing_below_zero_v1() -> 'below_zero')::text, v_below::text);
  perform private.assert_shop_lots(v_shop);

  -- A count sent by «فريق عد التقفيل», closed by the owner with «تخطي».
  select account.id into v_staff from public.closing_staff_accounts as account
  where account.shop_id = v_shop limit 1;
  if v_staff is null then
    insert into public.closing_staff_accounts (shop_id, user_id, display_name, phone, created_by)
    values (v_shop, v_owner, 'عدّاد اختبار', '201000000000', v_owner)
    returning id into v_staff;
  end if;
  insert into public.closing_count_tasks (
    shop_id, staff_id, business_day_id, day_version, assigned_by, assigned_at,
    expires_at, state, observations, submitted_by, submitted_at
  ) values (
    v_shop, v_staff, (v_state ->> 'business_day_id')::uuid,
    (v_state ->> 'day_version')::bigint, v_owner, clock_timestamp(),
    clock_timestamp() + interval '1 hour', 'submitted',
    jsonb_build_object('stock', v_counts -> 'stock', 'scrap', v_counts -> 'scrap'),
    v_owner, clock_timestamp()
  ) returning id into v_task;
  v_r := public.close_daily_ledger_from_staff_v1(gen_random_uuid(), v_task, v_counts -> 'cash');
  perform pg_temp.expect('the old close of a sent count still answers count_mismatch',
    v_r ->> 'reason', 'count_mismatch');
  v_r := public.close_daily_ledger_from_staff_v2(gen_random_uuid(), v_task,
    v_counts -> 'cash', v_below);
  perform pg_temp.flush();
  perform pg_temp.expect('a sent count closes after «تخطي»', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the count task is closed',
    (select state from public.closing_count_tasks where id = v_task), 'closed');

  -- Decision 8 (the developer's decision of 2026-11-28 on note C2): the three
  -- buttons of «الجرد الفوري» are not locked on a closed day. Whoever holds
  -- them opens the new day when he confirms a change; an employee does not.
  insert into auth.users (id, instance_id, aud, role, phone, raw_user_meta_data,
    created_at, updated_at)
  select member.id, '00000000-0000-0000-0000-000000000000', 'authenticated',
    'authenticated', '2019' || lpad((floor(random() * 1e8))::bigint::text, 8, '0'),
    jsonb_build_object('display_name', member.name), now(), now()
  from (values (v_partner, 'شريك جرد اختبار'), (v_employee, 'موظف اختبار')) as member(id, name);
  insert into public.shop_memberships (shop_id, user_id, role)
  values (v_shop, v_partner, 'partner'), (v_shop, v_employee, 'employee');
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_partner, array['inventory']);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_employee, array['sale', 'purchase']);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_employee, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_employee::text, true);
  perform pg_temp.expect('an employee does not open the day from «الجرد الفوري»',
    pg_temp.refused(format('select public.open_day_for_inventory_v1(%L)', gen_random_uuid())),
    'forbidden');
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_partner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_partner::text, true);
  perform pg_temp.expect('«فتح يوم جديد» on the ledger stays with «تقفيل اليومية»',
    pg_temp.refused(format('select public.open_daily_ledger_day(%L)', gen_random_uuid())),
    'forbidden');
  v_key := gen_random_uuid();
  v_declared := coalesce(current_setting('app.required_shop_permission', true), '');
  v_r := public.open_day_for_inventory_v1(v_key);
  perform pg_temp.expect('the grant declaration is left as it was',
    coalesce(current_setting('app.required_shop_permission', true), ''), v_declared);
  perform pg_temp.expect('a partner holding «الجرد» opens the day for his change',
    v_r ->> 'ok', 'true');
  perform pg_temp.expect('the day he opened is the open day',
    public.get_daily_ledger_day_state() ->> 'business_day_id', v_r ->> 'business_day_id');
  perform pg_temp.expect('the opening is audited under his own account',
    (select event.actor_user_id::text from public.financial_audit_events as event
      where event.operation_id = (v_r ->> 'operation_id')::uuid
        and event.action = 'business_day_opened'), v_partner::text);
  perform pg_temp.expect('a retry is the same opening',
    public.open_day_for_inventory_v1(v_key) ->> 'replayed', 'true');
  perform pg_temp.expect('an open day is not opened again',
    pg_temp.refused(format('select public.open_day_for_inventory_v1(%L)', gen_random_uuid())),
    'day_not_closed');
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform pg_temp.expect('the owner finds the day open',
    public.get_daily_ledger_day_state() ->> 'state', 'open');
  perform pg_temp.flush();

  -- 3. C7: «أخدت من الحاج حسين 100 جرام وسددتله 50 جرام، المفروض بقى وزنة
  --    التجار تقل 50 جرام». 4. C4: the payment itself.
  v_base_w := pg_temp.tw('trader_weight', 21);
  v_base_r := pg_temp.tw('trader_received', 21);
  perform public.save_trader_v1(gen_random_uuid(), pg_temp.anchor('trader')
    || jsonb_build_object('display_name', 'الحاج حسين اختبار', 'phone', '',
      'note', '', 'active', true));
  select trader.id into v_trader from public.traders as trader
  where trader.shop_id = v_shop and trader.display_name = 'الحاج حسين اختبار';
  v_receipt := pg_temp.receive(v_trader, 100000, 20);
  perform pg_temp.expect('a weight received is in «وزنة التجار»',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '100000');
  perform public.post_ownership_transfer_v1(gen_random_uuid(),
    pg_temp.anchor('ownership_transfer') || jsonb_build_object(
      'receipt_id', v_receipt, 'milligrams', '100000', 'count', '20',
      'reason', 'إضافة إلى المخزون', 'obligation_karat', 21,
      'obligation_milligrams', '100000',
      'lines', '[{"item_name":"خواتم","milligrams":"50000","count":"10"},
                 {"item_name":"حلقان","milligrams":"50000","count":"10"}]'::jsonb));
  perform pg_temp.flush();
  perform pg_temp.expect('adding it to stock does not pay it back',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '100000');
  perform pg_temp.expect('nothing is paid before a payment',
    pg_temp.pay(v_trader, '[]', '[]'), 'invalid_input');
  v_mg := pg_temp.book(v_shop, 'scrap_metal', null, 21);
  v_rings := pg_temp.cell('خواتم', 21);
  v_key := gen_random_uuid();
  v_pay := pg_temp.anchor('trader_payment') || jsonb_build_object(
    'trader_id', v_trader,
    'lines', '[{"item_name":"كسر","category":"scrap","karat":21,"milligrams":"30000","count":null},
               {"item_name":"خواتم","category":"worked_jewelry","karat":21,"milligrams":"20000","count":"4"}]'::jsonb,
    'tenders', '[]'::jsonb);
  v_r := public.post_trader_payment_v1(v_key, v_pay);
  perform pg_temp.flush();
  perform pg_temp.expect('100 g taken and 50 g paid back leave 50 g',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '50000');
  perform pg_temp.expect('what was received is still 100 g for older builds',
    (pg_temp.tw('trader_received', 21) - v_base_r)::text, '100000');
  perform pg_temp.expect('his account owes him 50 g',
    (select gold ->> 'remaining_milligrams'
      from jsonb_array_elements(public.get_trader_v1(v_trader) -> 'gold_remaining') as gold
      where (gold ->> 'karat')::int = 21), '50000');
  perform pg_temp.expect('the scrap left the shop',
    (pg_temp.book(v_shop, 'scrap_metal', null, 21) - v_mg)::text, '-30000');
  perform pg_temp.expect('the item left the shop, weight and pieces',
    pg_temp.cell('خواتم', 21),
    (split_part(v_rings, '/', 1)::bigint - 20000)::text || '/'
      || (split_part(v_rings, '/', 2)::bigint - 4)::text);
  perform pg_temp.expect('a retry is the same payment',
    public.post_trader_payment_v1(v_key, v_pay) ->> 'replayed', 'true');
  perform pg_temp.expect('and pays nothing twice',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '50000');
  -- Another karat counts as weight × karat ÷ 21: 10 g of 18 is 8.571 g of 21.
  perform pg_temp.expect('10 g of 18 is accepted',
    pg_temp.pay(v_trader,
      '[{"item_name":"كسر","category":"scrap","karat":18,"milligrams":"10000","count":null}]',
      '[]'), 'ok');
  perform pg_temp.expect('and takes 8.57 g off the weight owed in 21',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '41429');
  -- The existing «تسوية ذهب» takes «وزنة التجار» down too.
  select obligation.operation_id into v_obligation
  from public.gold_obligations as obligation
  where obligation.shop_id = v_shop and obligation.trader_id = v_trader;
  select lot.id into v_lot
  from public.inventory_lots as lot
  join public.inventory_products as product on product.id = lot.product_id
  cross join lateral private.lot_remaining(lot.id) as remaining
  where lot.shop_id = v_shop and lot.stock_class = 'owned_available'
    and lot.category_code = 'worked_jewelry' and lot.karat = 21
    and not lot.allows_negative and product.name = 'حلقان'
    and remaining.milligrams >= 50000 and remaining.piece_count >= 10
  order by lot.created_at desc limit 1;
  perform public.post_gold_obligation_settlement_v1(gen_random_uuid(),
    pg_temp.anchor('gold_obligation_settlement') || jsonb_build_object(
      'obligation_operation_id', v_obligation, 'reason', 'تسوية',
      'deliveries', jsonb_build_array(jsonb_build_object(
        'lot_id', v_lot, 'milligrams', '10000', 'count', '2'))));
  perform pg_temp.flush();
  perform pg_temp.expect('«تسوية ذهب» takes it down as well',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '31429');
  -- More than he is owed is refused; a hair of rounding is not.
  perform pg_temp.expect('more weight than he is owed',
    pg_temp.pay(v_trader,
      '[{"item_name":"كسر","category":"scrap","karat":21,"milligrams":"31440","count":null}]',
      '[]'), 'trader_weight_exceeded');
  perform pg_temp.expect('money when no money is owed',
    pg_temp.pay(v_trader, '[]', '[{"method":"cash","piastres":"100"}]'),
    'trader_money_exceeded');
  -- «لو أي حاجة زيرو وهو مفيش يتسلب عادي»: an item the shop has none of.
  perform pg_temp.expect('a payment from an item with no stock',
    pg_temp.pay(v_trader,
      '[{"item_name":"صنف تسديد غير موجود","category":"worked_jewelry","karat":21,"milligrams":"1000","count":"1"}]',
      '[]'), 'ok');
  perform pg_temp.expect('takes the item below zero',
    pg_temp.cell('صنف تسديد غير موجود', 21), '-1000/-1');
  perform set_config('request.headers', '{}', true);
  perform pg_temp.expect('an older build cannot take stock below zero by paying',
    pg_temp.pay(v_trader,
      '[{"item_name":"صنف تسديد آخر","category":"worked_jewelry","karat":21,"milligrams":"1000","count":"1"}]',
      '[]'), 'negative_owned_balance');
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
  -- Money he is owed: a second weight bought for money on credit.
  v_receipt := pg_temp.receive(v_trader, 10000, 2);
  perform pg_temp.expect('a received weight is counted until it is bought',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '40429');
  v_base_r := pg_temp.tw('trader_received', 21);
  perform public.post_ownership_transfer_v1(gen_random_uuid(),
    pg_temp.anchor('ownership_transfer') || jsonb_build_object(
      'receipt_id', v_receipt, 'milligrams', '10000', 'count', '2',
      'reason', 'شراء', 'price_piastres', '500000', 'tenders', '[]'::jsonb,
      'purchase_obligation_piastres', '500000'));
  perform pg_temp.flush();
  -- A weight bought for money is the shop's (C1; the developer's decision of
  -- 2026-11-28): it leaves «وزنة التجار» although its price is still owed.
  perform pg_temp.expect('a weight bought for money leaves «وزنة التجار»',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '30429');
  perform pg_temp.expect('an older build still reads everything received',
    (pg_temp.tw('trader_received', 21) - v_base_r)::text, '0');
  v_amount := pg_temp.book(v_shop, 'cash_method', 'instant_transfer', null);
  perform pg_temp.expect('cash is paid by method',
    pg_temp.pay(v_trader, '[]',
      '[{"method":"instant_transfer","piastres":"200000"}]'), 'ok');
  perform pg_temp.expect('the money owed goes down',
    public.get_trader_v1(v_trader) ->> 'cash_payable_remaining_piastres', '300000');
  perform pg_temp.expect('the cash method goes down, below zero if it must',
    (pg_temp.book(v_shop, 'cash_method', 'instant_transfer', null) - v_amount)::text,
    '-200000');
  perform pg_temp.expect('more money than he is owed',
    pg_temp.pay(v_trader, '[]', '[{"method":"cash","piastres":"300001"}]'),
    'trader_money_exceeded');
  perform pg_temp.expect('cash does not change the weight owed',
    (pg_temp.tw('trader_weight', 21) - v_base_w)::text, '30429');
  perform pg_temp.expect('a payment of another shape is refused',
    pg_temp.refused(format(
      'select public.post_trader_payment_v1(gen_random_uuid(), %L::jsonb)',
      pg_temp.anchor('trader_payment') || jsonb_build_object('trader_id', v_trader,
        'lines', '[]'::jsonb, 'tenders', '[]'::jsonb, 'price_per_gram', '1'))),
    'invalid_input');
  -- Where it shows: his account and «سجل العمليات», not the daily ledger.
  perform pg_temp.expect('his account lists the payments',
    (select count(*)::text
      from jsonb_array_elements(public.list_trader_activity_v1(v_trader, 50, null) -> 'items') as item
      where item ->> 'kind' = 'trader_payment'), '4');
  perform pg_temp.expect('«سجل العمليات» names it',
    (select entry ->> 'action_label'
      from jsonb_array_elements(
        public.list_shop_audit_trail_v1(null, null, null, 20) -> 'entries') as entry
      where entry ->> 'action' = 'trader_payment_confirmed' limit 1), 'تسديد تاجر');
  perform pg_temp.expect('it is not a line of the daily ledger',
    (select count(*)::text
      from jsonb_array_elements(public.get_daily_ledger_home_v2() -> 'feed') as line
      where line ->> 'kind' = 'trader_payment' and line ->> 'label_ar' is not null), '0');
  perform private.assert_shop_lots(v_shop);

  -- Only whoever may close the day reads the list or closes.
  select membership.user_id into v_member
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role in ('partner', 'employee')
    and membership.revoked_at is null
    -- Since ADR 0056 decision 5 a partner given «تقفيل اليومية» reads it.
    and not private.member_holds(v_shop, membership.user_id, 'day_close')
  limit 1;
  if v_member is not null then
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_member, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', v_member::text, true);
    perform pg_temp.expect('a member without «تقفيل اليومية» does not read the list',
      pg_temp.refused('select public.get_closing_below_zero_v1()'), 'forbidden');
  end if;
  -- «تسديد» is behind the page «الحسابات» (ADR 0055).
  select membership.user_id into v_member
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role in ('partner', 'employee')
    and membership.revoked_at is null
    and not exists (
      select 1 from public.shop_member_grants as grant_row
      where grant_row.shop_id = membership.shop_id
        and grant_row.user_id = membership.user_id
        and grant_row.permission = 'traders'
        and membership.role = 'partner')
  limit 1;
  if v_member is not null then
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_member, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', v_member::text, true);
    perform pg_temp.expect('a member without «الحسابات» does not pay a trader',
      pg_temp.pay(v_trader,
        '[{"item_name":"كسر","category":"scrap","karat":21,"milligrams":"1000","count":null}]',
        '[]'), 'forbidden');
  end if;
  perform set_config('request.jwt.claims',
    json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
  perform pg_temp.expect('a stranger does not read the list',
    pg_temp.refused('select public.get_closing_below_zero_v1()'), 'forbidden');
  perform pg_temp.expect('a stranger does not pay a trader',
    pg_temp.pay(v_trader,
      '[{"item_name":"كسر","category":"scrap","karat":21,"milligrams":"1000","count":null}]',
      '[]'), 'forbidden');
  perform pg_temp.expect('a stranger does not close',
    pg_temp.refused(format(
      'select public.close_daily_ledger_day_v3(gen_random_uuid(), %L, 1, %L::jsonb, %L::jsonb)',
      gen_random_uuid(), v_counts, v_below)), 'forbidden');
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_owner::text, true);

  raise exception 'RESULT ok: an addition against a balance below zero and the last piece; closing below zero after «تخطي», the next day and a sent count; the day opened from «الجرد الفوري»; «وزنة التجار» after paying back and after a purchase for money; the trader payment, its refusals and where it shows; access';
end;
$check$;
