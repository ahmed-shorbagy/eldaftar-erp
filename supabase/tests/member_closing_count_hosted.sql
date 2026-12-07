-- Hosted check for the closing count given to an employee (owner note A7 of
-- 2026-12-07; ADR 0058 decision 15; migration
-- 20261207110100_member_closing_count).
--
-- Run the whole file as ONE statement batch against the development project.
-- It acts in the development test shop «ahmed» (it needs an open day), makes
-- its own employee and partners, and ends with `raise exception 'RESULT ok …'`,
-- so every change rolls back. A failed expectation arrives as `FAIL …`.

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
  v_employee uuid;
  v_partner uuid;
  v_paged uuid;
  v_state jsonb;
  v_book jsonb;
  v_below jsonb;
  v_closing jsonb;
  v_counts jsonb;
  v_wrong jsonb;
  v_r jsonb;
  v_key uuid;
  v_task uuid;
  v_form jsonb;
  v_op uuid;
begin
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform pg_temp.act_as(v_owner);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  v_employee := pg_temp.member(v_shop, 'employee', 'أحمد اختبار العد');
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  values (v_shop, v_employee, 'sale', v_owner), (v_shop, v_employee, 'purchase', v_owner);
  v_partner := pg_temp.member(v_shop, 'partner', 'شريك بلا التقفيل');
  v_paged := pg_temp.member(v_shop, 'partner', 'شريك بالتقفيل');
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  values (v_shop, v_paged, 'day_close', v_owner);

  v_state := public.get_daily_ledger_day_state();
  v_book := v_state -> 'counts';
  v_below := public.get_closing_below_zero_v1() -> 'below_zero';
  v_closing := public.get_closing_book_v1();
  v_counts := pg_temp.right_count(v_book, v_below, v_closing, '[]');
  v_wrong := pg_temp.with_rows(v_counts, '[{"item_name":"خواتم","category":"worked_jewelry","karat":21,"count":"0","milligrams":null},{"item_name":"صنف زائد في العد","category":"worked_jewelry","karat":18,"count":"3","milligrams":null}]');

  -- Who may give the count.
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner without «تقفيل اليومية» cannot give the count',
    pg_temp.refused(format('select public.mutate_member_count_v1(gen_random_uuid(), ''assign'', %L, null)', v_employee)),
    'forbidden');
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('an employee cannot give the count',
    pg_temp.refused(format('select public.mutate_member_count_v1(gen_random_uuid(), ''assign'', %L, null)', v_employee)),
    'forbidden');
  perform pg_temp.expect('an employee does not list the counts',
    pg_temp.refused('select public.list_member_counts_v1()'), 'forbidden');
  perform pg_temp.expect('with no task his form is empty',
    public.get_my_member_count_v1() ->> 'state', 'none');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('a partner is not an employee to tick',
    pg_temp.refused(format('select public.mutate_member_count_v1(gen_random_uuid(), ''assign'', %L, null)', v_partner)),
    'not_employee');

  -- Ticked by the owner; a count that does not match goes to him for review.
  v_key := gen_random_uuid();
  v_r := public.mutate_member_count_v1(v_key, 'assign', v_employee, null);
  v_task := (v_r ->> 'task_id')::uuid;
  perform pg_temp.expect('the employee is given the form', v_r ->> 'state', 'assigned');
  perform pg_temp.expect('a retry gives the same task',
    public.mutate_member_count_v1(v_key, 'assign', v_employee, null) ->> 'task_id', v_task::text);
  perform pg_temp.expect('the closing page shows him ticked',
    (select member -> 'task' ->> 'state' from jsonb_array_elements(public.list_member_counts_v1() -> 'members') as member
      where member ->> 'user_id' = v_employee::text), 'assigned');
  perform pg_temp.act_as(v_employee);
  v_form := public.get_my_member_count_v1();
  perform pg_temp.expect('his app shows the form', v_form ->> 'task_id', v_task::text);
  perform pg_temp.expect('the form holds no figure',
    (v_form::text like '%milligrams%' or v_form::text like '%"count"%'
      or v_form::text like '%piastres%')::text, 'false');
  perform pg_temp.expect('the form lists bars and coins by item',
    (jsonb_array_length(v_form -> 'pieces') = jsonb_array_length(v_closing -> 'pieces'))::text, 'true');
  perform pg_temp.expect('he still cannot close the day',
    pg_temp.refused(format('select pg_temp.close(gen_random_uuid(), %L::jsonb)',
      '{"mode":"skip","counts":null,"below_zero":null,"task_id":null}')), 'forbidden');
  perform pg_temp.expect('he does not read the book',
    pg_temp.refused('select public.get_closing_book_v1()'), 'forbidden');
  v_key := gen_random_uuid();
  v_r := public.submit_member_count_v1(v_key, v_task,
    jsonb_build_object('stock', v_wrong -> 'stock', 'scrap', v_wrong -> 'scrap'));
  perform pg_temp.flush();
  perform pg_temp.expect('a count that does not match closes nothing', v_r ->> 'closed', 'false');
  perform pg_temp.expect('and tells him no figure', (v_r - 'ok' - 'task_id' - 'closed' - 'replayed')::text, '{}');
  perform pg_temp.expect('a retry answers the same',
    public.submit_member_count_v1(v_key, v_task,
      jsonb_build_object('stock', v_wrong -> 'stock', 'scrap', v_wrong -> 'scrap')) ->> 'replayed', 'true');
  perform pg_temp.expect('sending it ends his form', public.get_my_member_count_v1() ->> 'state', 'none');
  perform pg_temp.expect('he cannot send it twice',
    pg_temp.refused(format('select public.submit_member_count_v1(gen_random_uuid(), %L, %L::jsonb)', v_task,
      jsonb_build_object('stock', v_counts -> 'stock', 'scrap', v_counts -> 'scrap'))), 'task_unavailable');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('the day is still open', public.get_daily_ledger_day_state() ->> 'state', 'open');
  perform pg_temp.expect('the owner sees the count for review',
    (select (member -> 'task' ->> 'state') || '/' || (member -> 'task' -> 'observations' -> 'stock' -> -1 ->> 'item_name')
      from jsonb_array_elements(public.list_member_counts_v1() -> 'members') as member
      where member ->> 'user_id' = v_employee::text), 'for_review/صنف زائد في العد');
  v_state := public.get_daily_ledger_day_state();
  v_r := pg_temp.close(gen_random_uuid(), pg_temp.counted(v_counts, v_below)
    || jsonb_build_object('task_id', v_task));
  perform pg_temp.expect('the owner closes after review', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the task is closed by the review',
    (select state || '/' || closed_by from public.member_count_tasks where id = v_task),
    'closed/' || v_owner);
  perform pg_temp.expect('the review is recorded',
    (select string_agg(action, ',' order by id) from public.member_count_task_events where task_id = v_task),
    'assigned,sent_for_review,closed_by_review');

  -- A count that matches closes the day at once: the employee counted, the
  -- partner who ticked him authorised it.
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  perform pg_temp.act_as(v_paged);
  v_task := (public.mutate_member_count_v1(gen_random_uuid(), 'assign', v_employee, null) ->> 'task_id')::uuid;
  perform pg_temp.act_as(v_employee);
  v_r := public.submit_member_count_v1(gen_random_uuid(), v_task,
    jsonb_build_object('stock', v_counts -> 'stock', 'scrap', v_counts -> 'scrap'));
  perform pg_temp.flush();
  perform pg_temp.expect('a count that matches closes the day', v_r ->> 'closed', 'true');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('the day is closed', public.get_daily_ledger_day_state() ->> 'state', 'closed');
  select closed_operation_id into v_op from public.member_count_tasks where id = v_task;
  perform pg_temp.expect('the close names the counter and who authorised it',
    (select (details ->> 'counted_by') || '/' || (details ->> 'authorised_by') || '/'
        || (details ->> 'cash_counted') || '/' || actor_user_id
      from public.financial_audit_events where operation_id = v_op),
    v_employee || '/' || v_paged || '/false/' || v_employee);
  perform pg_temp.expect('the balances are as they were',
    private.daily_ledger_count_snapshot(v_shop)::text, v_book::text);

  -- The other three endings: unticked, the four hours, the day changing.
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  v_task := (public.mutate_member_count_v1(gen_random_uuid(), 'assign', v_employee, null) ->> 'task_id')::uuid;
  perform public.mutate_member_count_v1(gen_random_uuid(), 'revoke', null, v_task);
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('unticked, the form goes', public.get_my_member_count_v1() ->> 'state', 'none');
  perform pg_temp.expect('and cannot be sent',
    pg_temp.refused(format('select public.submit_member_count_v1(gen_random_uuid(), %L, %L::jsonb)', v_task,
      jsonb_build_object('stock', v_counts -> 'stock', 'scrap', v_counts -> 'scrap'))), 'task_unavailable');
  perform pg_temp.act_as(v_owner);
  v_task := (public.mutate_member_count_v1(gen_random_uuid(), 'assign', v_employee, null) ->> 'task_id')::uuid;
  -- Four hours pass: both of today's tasks move back, the unticked one first,
  -- so the page still shows the latest one.
  update public.member_count_tasks
  set assigned_at = assigned_at - interval '6 hours', expires_at = expires_at - interval '6 hours'
  where member_user_id = v_employee and state = 'revoked'
    and business_day_id = (select business_day_id from public.member_count_tasks where id = v_task);
  update public.member_count_tasks
  set assigned_at = assigned_at - interval '5 hours', expires_at = expires_at - interval '5 hours'
  where id = v_task;
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('after four hours the form goes', public.get_my_member_count_v1() ->> 'state', 'none');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('and the page says it expired',
    (select member -> 'task' ->> 'state' from jsonb_array_elements(public.list_member_counts_v1() -> 'members') as member
      where member ->> 'user_id' = v_employee::text), 'expired');
  v_task := (public.mutate_member_count_v1(gen_random_uuid(), 'assign', v_employee, null) ->> 'task_id')::uuid;
  perform pg_temp.close(gen_random_uuid(), '{"mode":"skip","counts":null,"below_zero":null,"task_id":null}');
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('when the day changes the form goes', public.get_my_member_count_v1() ->> 'state', 'none');
  perform pg_temp.expect('and cannot be sent',
    pg_temp.refused(format('select public.submit_member_count_v1(gen_random_uuid(), %L, %L::jsonb)', v_task,
      jsonb_build_object('stock', v_counts -> 'stock', 'scrap', v_counts -> 'scrap'))), 'task_unavailable');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('a closed day gives no form',
    pg_temp.refused(format('select public.mutate_member_count_v1(gen_random_uuid(), ''assign'', %L, null)', v_employee)),
    'day_closed');
  perform public.open_daily_ledger_day(gen_random_uuid());
  perform pg_temp.flush();
  perform private.assert_shop_lots(v_shop);

  raise exception 'RESULT ok: the count given to an employee; a count that does not match goes to the owner and is closed after review; a count that matches closes the day with the counter and the authoriser; no figure reaches him; the four endings; access';
end;
$check$;
