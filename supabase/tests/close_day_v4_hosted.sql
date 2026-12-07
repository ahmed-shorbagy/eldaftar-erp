-- Hosted check for «تقفيل اليومية» of the owner's notes supplied on
-- 2026-12-07 (ADR 0058 decisions 10 to 14; migration
-- 20261207110000_close_day_v4): the scale tolerance of 0.05 g (A4), karats
-- 14 and 22 (A5), bars and coins by item (A6) and the close without a count
-- (B7).
--
-- Run the whole file as ONE statement batch against the development project.
-- It acts as the owner of the development test shop «ahmed» (it needs an
-- open day) and ends with `raise exception 'RESULT ok …'`, so every change
-- rolls back. A failed expectation arrives as `FAIL …`.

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

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $fn$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
end;
$fn$;

create function pg_temp.member(p_shop uuid, p_role text, p_name text) returns uuid
language plpgsql as $fn$
declare v_user uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, phone, raw_user_meta_data,
    created_at, updated_at)
  values (v_user, '00000000-0000-0000-0000-000000000000', 'authenticated',
    'authenticated', '2019' || lpad((floor(random() * 1e8))::bigint::text, 8, '0'),
    jsonb_build_object('display_name', p_name), now(), now());
  insert into public.shop_memberships (shop_id, user_id, role)
  values (p_shop, v_user, p_role);
  return v_user;
end;
$fn$;

create function pg_temp.anchor(p_kind text) returns jsonb language sql as $fn$
  select jsonb_build_object('version', 1, 'kind', p_kind,
    'expected_day_id', day.state ->> 'business_day_id',
    'expected_day_version', day.state ->> 'day_version')
  from (select public.get_daily_ledger_day_state() as state) as day;
$fn$;

create function pg_temp.add(
  p_category text, p_karat integer, p_mg bigint, p_count bigint, p_name text,
  p_item uuid default null
) returns void language plpgsql as $fn$
begin
  perform public.post_inventory_addition_v1(gen_random_uuid(),
    pg_temp.anchor('inventory_addition') || jsonb_build_object('reason', 'إضافة وزنة',
      'lines', jsonb_build_array(jsonb_build_object('item_name', p_name,
        'category', p_category, 'karat', p_karat, 'milligrams', p_mg::text,
        'count', case when p_category = 'scrap' then null else p_count::text end,
        'denomination_id', case when p_category = 'bullion' then p_item end,
        'coin_type_id', case when p_category = 'coin' then p_item end))));
  perform pg_temp.flush();
end;
$fn$;

create function pg_temp.cell(p_name text, p_karat integer) returns text language sql as $fn$
  select coalesce((
    select (cell ->> 'milligrams') || '/' || (cell ->> 'count')
    from pg_catalog.jsonb_array_elements(public.get_inventory_item_grid_v1() -> 'rows') as cell
    where cell ->> 'item_name' = p_name and (cell ->> 'karat')::int = p_karat), '0/0');
$fn$;

-- A count that is right without p_rows: the book's cash and scrap, each karat
-- of items as one row less the pieces of p_rows, each bar and coin by item,
-- nothing below zero counted. pg_temp.with_rows adds the rows.
create function pg_temp.right_count(p_book jsonb, p_below jsonb, p_closing jsonb, p_rows jsonb)
returns jsonb language sql as $fn$
  select jsonb_build_object(
    'cash', (select jsonb_object_agg(method, case
        when exists (select 1 from jsonb_array_elements(p_below -> 'cash') as line
          where line ->> 'method' = method) then '0' else amount end)
      from jsonb_each_text(p_book -> 'cash') as cash(method, amount)),
    'stock', coalesce((select jsonb_agg(jsonb_build_object(
        'item_name', 'صنف عدّ إجمالي', 'category', 'worked_jewelry',
        'karat', (row ->> 'karat')::int,
        'count', ((row ->> 'count')::numeric
          - coalesce((select sum((line ->> 'count')::numeric)
            from jsonb_array_elements(p_below -> 'stock') as line
            where line ->> 'category' = 'worked_jewelry' and line -> 'karat' = row -> 'karat'), 0)
          - coalesce((select sum((extra ->> 'count')::numeric)
            from jsonb_array_elements(p_rows) as extra
            where extra ->> 'category' = 'worked_jewelry' and extra -> 'karat' = row -> 'karat'), 0)
          )::text,
        'milligrams', null))
      from jsonb_array_elements(p_book -> 'stock') as row
      where row ->> 'category' = 'worked_jewelry'), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object(
        'item_name', piece ->> 'item_name', 'category', piece ->> 'category',
        'karat', (piece ->> 'karat')::int, 'count', piece ->> 'count', 'milligrams', null))
      from jsonb_array_elements(p_closing -> 'pieces') as piece
      where not exists (select 1 from jsonb_array_elements(p_below -> 'stock') as line
        where line ->> 'item_name' = piece ->> 'item_name'
          and line ->> 'category' = piece ->> 'category'
          and line -> 'karat' = piece -> 'karat')), '[]'::jsonb),
    'scrap', (select coalesce(jsonb_agg(case
        when exists (select 1 from jsonb_array_elements(p_below -> 'scrap') as line
          where line -> 'karat' = row -> 'karat')
        then jsonb_build_object('karat', row -> 'karat', 'milligrams', '0')
        else row end), '[]'::jsonb)
      from jsonb_array_elements(p_book -> 'scrap') as row));
$fn$;

create function pg_temp.with_rows(p_base jsonb, p_rows jsonb) returns jsonb language sql as $fn$
  select jsonb_set(p_base, '{stock}', (p_base -> 'stock') || p_rows);
$fn$;

create function pg_temp.close(p_key uuid, p_close jsonb) returns jsonb language plpgsql as $fn$
declare v_state jsonb := public.get_daily_ledger_day_state(); v_r jsonb;
begin
  v_r := public.close_daily_ledger_day_v4(p_key, (v_state ->> 'business_day_id')::uuid,
    (v_state ->> 'day_version')::bigint, p_close);
  perform pg_temp.flush();
  return v_r;
end;
$fn$;

create function pg_temp.counted(p_counts jsonb, p_below jsonb) returns jsonb language sql as $fn$
  select jsonb_build_object('mode', 'count', 'counts', p_counts,
    'below_zero', p_below, 'task_id', null);
$fn$;

do $check$
declare
  v_shop uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_state jsonb;
  v_book jsonb;
  v_below jsonb;
  v_closing jsonb;
  v_counts jsonb;
  v_rows jsonb;
  v_base jsonb;
  v_r jsonb;
  v_key uuid;
  v_postings bigint;
  v_bar7 uuid;
  v_bar9 uuid;
  v_scrap_karat integer;
  v_scrap_mg bigint;
  v_partner uuid;
  v_employee uuid;
  v_day uuid;
begin
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform pg_temp.act_as(v_owner);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;

  -- His example: rings of 1.10 g (A4); one item at 22 (A5); two bar items (A6).
  perform pg_temp.add('worked_jewelry', 18, 1100, 1, 'خواتم اختبار الميزان');
  perform pg_temp.add('worked_jewelry', 22, 2000, 1, 'خواتم اختبار الميزان');
  insert into public.bullion_denominations (shop_id, label, nominal_milligrams)
  values (v_shop, '7.00 جرام اختبار', 7000) returning id into v_bar7;
  insert into public.bullion_denominations (shop_id, label, nominal_milligrams)
  values (v_shop, '9.00 جرام اختبار', 9000) returning id into v_bar9;
  perform pg_temp.add('bullion', 24, 7000, 1, '7.00 جرام اختبار', v_bar7);
  perform pg_temp.add('bullion', 24, 9000, 1, '9.00 جرام اختبار', v_bar9);
  insert into public.bullion_denominations (shop_id, label, nominal_milligrams)
  values (v_shop, '8.00 جرام اختبار بلا مخزون', 8000);
  perform pg_temp.add('scrap', 21, 5000, null, 'كسر');

  v_state := public.get_daily_ledger_day_state();
  v_book := v_state -> 'counts';
  v_below := public.get_closing_below_zero_v1() -> 'below_zero';
  v_closing := public.get_closing_book_v1();
  perform pg_temp.expect('the book read answers', v_closing ->> 'ok', 'true');
  perform pg_temp.expect('a bar item with stock is listed with its count',
    (select piece ->> 'count' from jsonb_array_elements(v_closing -> 'pieces') as piece
      where piece ->> 'item_name' = '7.00 جرام اختبار'), '1');
  perform pg_temp.expect('an active bar with no stock is listed at zero',
    (select (piece ->> 'count') || '/' || (piece ->> 'nominal_milligrams')
      from jsonb_array_elements(v_closing -> 'pieces') as piece
      where piece ->> 'item_name' = '8.00 جرام اختبار بلا مخزون'), '0/8000');
  perform pg_temp.expect('bars run from the lightest to the heaviest',
    (select string_agg(piece ->> 'item_name', ',' order by position)
      from jsonb_array_elements(v_closing -> 'pieces') with ordinality as p(piece, position)
      where piece ->> 'item_name' like '%اختبار%'),
    '7.00 جرام اختبار,8.00 جرام اختبار بلا مخزون,9.00 جرام اختبار');
  perform pg_temp.expect('the book by item holds his rings',
    (select (item ->> 'milligrams') || '/' || (item ->> 'count')
      from jsonb_array_elements(v_closing -> 'items') as item
      where item ->> 'item_name' = 'خواتم اختبار الميزان' and (item ->> 'karat')::int = 18),
    '1100/1');

  select (row ->> 'karat')::int, (row ->> 'milligrams')::bigint
    into v_scrap_karat, v_scrap_mg
  from jsonb_array_elements(v_book -> 'scrap') as row
  where (row ->> 'milligrams')::bigint >= 0 order by (row ->> 'karat')::int limit 1;

  v_rows := '[{"item_name":"خواتم اختبار الميزان","category":"worked_jewelry","karat":18,"count":"1","milligrams":"1100"},
    {"item_name":"خواتم اختبار الميزان","category":"worked_jewelry","karat":22,"count":"1","milligrams":null},
    {"item_name":"خواتم اختبار الميزان","category":"worked_jewelry","karat":14,"count":"0","milligrams":null}]';
  v_base := pg_temp.right_count(v_book, v_below, v_closing, v_rows);
  v_counts := pg_temp.with_rows(v_base, v_rows);
  select count(*) into v_postings from public.journal_postings where shop_id = v_shop;

  -- A4: 1.10 against 1.04 and 1.16 is refused.
  perform pg_temp.expect('1.04 against 1.10 is refused',
    pg_temp.close(gen_random_uuid(), pg_temp.counted(
      pg_temp.with_rows(v_base, jsonb_build_array(jsonb_set(v_rows -> 0, '{milligrams}', '"1040"'), v_rows -> 1, v_rows -> 2)),
      v_below)) ->> 'reason', 'count_mismatch');
  perform pg_temp.expect('1.16 against 1.10 is refused',
    pg_temp.close(gen_random_uuid(), pg_temp.counted(
      pg_temp.with_rows(v_base, jsonb_build_array(jsonb_set(v_rows -> 0, '{milligrams}', '"1160"'), v_rows -> 1, v_rows -> 2)),
      v_below)) ->> 'reason', 'count_mismatch');
  -- A5: the 22 left out while the book holds one there is refused.
  perform pg_temp.expect('22 left out is refused',
    pg_temp.close(gen_random_uuid(), pg_temp.counted(
      pg_temp.with_rows(v_base, jsonb_build_array(v_rows -> 0, v_rows -> 2)),
      v_below)) ->> 'reason', 'count_mismatch');
  -- A6: bars right in total and wrong by item are refused.
  perform pg_temp.expect('bars right in total, wrong by item, are refused',
    pg_temp.close(gen_random_uuid(), pg_temp.counted(
      jsonb_set(v_counts, '{stock}', (select jsonb_agg(case
          when row ->> 'item_name' = '7.00 جرام اختبار' then jsonb_set(row, '{count}', '"2"')
          when row ->> 'item_name' = '9.00 جرام اختبار' then jsonb_set(row, '{count}', '"0"')
          else row end)
        from jsonb_array_elements(v_counts -> 'stock') as row)),
      v_below)) ->> 'reason', 'count_mismatch');
  -- Scrap: 0.05 g over is accepted below; 0.051 is refused.
  if v_scrap_karat is not null then
    perform pg_temp.expect('scrap 0.051 g over is refused',
      pg_temp.close(gen_random_uuid(), pg_temp.counted(
        jsonb_set(v_counts, '{scrap}', (select jsonb_agg(case
            when (row ->> 'karat')::int = v_scrap_karat
            then jsonb_set(row, '{milligrams}', to_jsonb((v_scrap_mg + 51)::text)) else row end)
          from jsonb_array_elements(v_counts -> 'scrap') as row)),
        v_below)) ->> 'reason', 'count_mismatch');
  end if;
  -- Shapes the command refuses.
  perform pg_temp.expect('a bar with a weight is refused',
    pg_temp.refused(format('select pg_temp.close(gen_random_uuid(), %L::jsonb)',
      pg_temp.counted(jsonb_set(v_counts, '{stock}', (v_counts -> 'stock') || jsonb_build_array(
        jsonb_build_object('item_name', 'سبيكة', 'category', 'bullion', 'karat', 24,
          'count', '1', 'milligrams', '1000'))), v_below))), 'invalid_input');
  perform pg_temp.expect('a skip that carries a count is refused',
    pg_temp.refused(format('select pg_temp.close(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('mode', 'skip', 'counts', v_counts, 'below_zero', null, 'task_id', null))),
    'invalid_input');
  perform pg_temp.expect('a task that does not exist is refused',
    pg_temp.refused(format('select pg_temp.close(gen_random_uuid(), %L::jsonb)',
      pg_temp.counted(v_counts, v_below) || jsonb_build_object('task_id', gen_random_uuid()))),
    'task_unavailable');
  perform pg_temp.expect('the day is still open',
    public.get_daily_ledger_day_state() ->> 'state', 'open');
  perform pg_temp.expect('the version did not move',
    public.get_daily_ledger_day_state() ->> 'day_version', v_state ->> 'day_version');

  -- A4: 1.15 is accepted, and the book keeps 1.10.
  v_counts := pg_temp.with_rows(v_base, jsonb_build_array(
    jsonb_set(v_rows -> 0, '{milligrams}', '"1150"'), v_rows -> 1, v_rows -> 2));
  if v_scrap_karat is not null then
    v_counts := jsonb_set(v_counts, '{scrap}', (select jsonb_agg(case
        when (row ->> 'karat')::int = v_scrap_karat
        then jsonb_set(row, '{milligrams}', to_jsonb((v_scrap_mg + 50)::text)) else row end)
      from jsonb_array_elements(v_counts -> 'scrap') as row));
  end if;
  v_key := gen_random_uuid();
  v_r := pg_temp.close(v_key, pg_temp.counted(v_counts, v_below));
  perform pg_temp.expect('1.15 against 1.10 closes the day', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the day is closed',
    (select status from public.business_days where id = (v_state ->> 'business_day_id')::uuid), 'closed');
  perform pg_temp.expect('a retry is the same close',
    public.close_daily_ledger_day_v4(v_key, (v_state ->> 'business_day_id')::uuid,
      (v_state ->> 'day_version')::bigint, pg_temp.counted(v_counts, v_below)) ->> 'replayed', 'true');
  perform pg_temp.expect('the same key with another count is refused',
    pg_temp.refused(format(
      'select public.close_daily_ledger_day_v4(%L, %L, %L, %L::jsonb)', v_key,
      v_state ->> 'business_day_id', v_state ->> 'day_version',
      jsonb_build_object('mode', 'skip', 'counts', null, 'below_zero', null, 'task_id', null))),
    'payload_mismatch');
  perform pg_temp.expect('no correction is recorded',
    (select count(*)::text from public.journal_postings where shop_id = v_shop), v_postings::text);
  perform pg_temp.expect('the book keeps 1.10', pg_temp.cell('خواتم اختبار الميزان', 18), '1100/1');
  perform pg_temp.expect('the balances are as they were',
    private.daily_ledger_count_snapshot(v_shop)::text, v_book::text);
  perform pg_temp.expect('the close records what he typed beside the book',
    (select diff ->> 'typed_milligrams' || '/' || (diff ->> 'book_milligrams')
      from public.financial_audit_events as event,
        jsonb_array_elements(event.details -> 'accepted_differences') as diff
      where event.operation_id = (v_r ->> 'operation_id')::uuid
        and diff ->> 'item_name' = 'خواتم اختبار الميزان'), '1150/1100');
  if v_scrap_karat is not null then
    perform pg_temp.expect('and the scrap difference',
      (select diff ->> 'typed_milligrams'
        from public.financial_audit_events as event,
          jsonb_array_elements(event.details -> 'accepted_differences') as diff
        where event.operation_id = (v_r ->> 'operation_id')::uuid
          and diff ->> 'category' = 'scrap'), (v_scrap_mg + 50)::text);
  end if;
  perform pg_temp.expect('the close names who counted and who confirmed',
    (select (details ->> 'counted_by') || '/' || (details ->> 'confirmed_by') || '/' || (details ->> 'count_skipped')
      from public.financial_audit_events where operation_id = (v_r ->> 'operation_id')::uuid),
    v_owner || '/' || v_owner || '/false');

  -- A4 again on the next day: 1.05 is accepted too.
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  v_state := public.get_daily_ledger_day_state();
  perform pg_temp.expect('the next day opens with the same balances',
    (v_state -> 'counts')::text, v_book::text);
  v_counts := jsonb_set(v_counts, '{stock}', (pg_temp.with_rows(v_base, jsonb_build_array(
    jsonb_set(v_rows -> 0, '{milligrams}', '"1050"'), v_rows -> 1, v_rows -> 2))) -> 'stock');
  perform pg_temp.expect('1.05 against 1.10 closes the day',
    pg_temp.close(gen_random_uuid(), pg_temp.counted(v_counts, v_below)) ->> 'ok', 'true');

  -- B7: closing without the count, by a partner holding «تقفيل اليومية».
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  v_state := public.get_daily_ledger_day_state();
  v_day := (v_state ->> 'business_day_id')::uuid;
  v_partner := pg_temp.member(v_shop, 'partner', 'شريك اختبار التقفيل');
  v_employee := pg_temp.member(v_shop, 'employee', 'موظف اختبار التقفيل');
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  values (v_shop, v_employee, 'sale', v_owner);
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner without the page does not read the book',
    pg_temp.refused('select public.get_closing_book_v1()'), 'forbidden');
  perform pg_temp.expect('a partner without the page does not close',
    pg_temp.refused(format('select pg_temp.close(gen_random_uuid(), %L::jsonb)',
      '{"mode":"skip","counts":null,"below_zero":null,"task_id":null}')), 'forbidden');
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('an employee does not read the book',
    pg_temp.refused('select public.get_closing_book_v1()'), 'forbidden');
  perform pg_temp.expect('an employee does not close',
    pg_temp.refused(format('select pg_temp.close(gen_random_uuid(), %L::jsonb)',
      '{"mode":"skip","counts":null,"below_zero":null,"task_id":null}')), 'forbidden');
  perform pg_temp.act_as(gen_random_uuid());
  perform pg_temp.expect('a stranger does not read the book',
    pg_temp.refused('select public.get_closing_book_v1()'), 'forbidden');
  perform pg_temp.act_as(v_owner);
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  values (v_shop, v_partner, 'day_close', v_owner);
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner holding the page reads the book',
    public.get_closing_book_v1() ->> 'ok', 'true');
  select count(*) into v_postings from public.journal_postings where shop_id = v_shop;
  v_r := pg_temp.close(gen_random_uuid(),
    '{"mode":"skip","counts":null,"below_zero":null,"task_id":null}');
  perform pg_temp.expect('«تخطي وتقفيل اليوم» closes the day', v_r ->> 'ok', 'true');
  perform pg_temp.expect('and says the count was skipped', v_r ->> 'count_skipped', 'true');
  perform pg_temp.expect('the day is closed',
    (select status from public.business_days where id = v_day), 'closed');
  perform pg_temp.expect('nothing moves',
    (select count(*)::text from public.journal_postings where shop_id = v_shop), v_postings::text);
  perform pg_temp.expect('it is recorded as closed without a count, by whom',
    (select (details ->> 'count_skipped') || '/' || (details ->> 'closed_by') || '/' || actor_user_id
      from public.financial_audit_events where operation_id = (v_r ->> 'operation_id')::uuid),
    'true/' || v_partner || '/' || v_partner);
  perform pg_temp.act_as(v_owner);
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  perform pg_temp.expect('the next day opens with the same figures',
    (public.get_daily_ledger_day_state() -> 'counts')::text, v_book::text);
  perform private.assert_shop_lots(v_shop);

  raise exception 'RESULT ok: tolerance 1.10 against 1.05/1.15 accepted and 1.04/1.16 refused, the book unchanged and the difference recorded; scrap ±0.05; 22 counted; bars by item; skip by a partner with the page; access';
end;
$check$;
