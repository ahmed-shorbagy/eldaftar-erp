-- Hosted check for the partner's pages (ADR 0055, migration
-- 20261125130000_partner_pages).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back and the result
-- arrives in the error text. A failed expectation arrives as `FAIL …`.
--
-- It uses the one development shop that has an employee. The employee is
-- checked first; then, inside the same rolled-back batch, his membership is
-- turned into a partner's to check the pages one by one.

-- Each probe starts as a fresh request does: with no grant declared. Some
-- older functions (get_inventory_item_grid_v1, list_inventory_lots_v1) declare
-- a grant without restoring it, which only matters inside one transaction.
create function pg_temp.outcome(p_sql text) returns text language plpgsql as $fn$
begin
  perform set_config('app.required_shop_permission', '', true);
  execute p_sql;
  return 'accepted';
exception when others then
  return case when sqlerrm = 'forbidden' then 'forbidden' else 'accepted' end;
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
end;
$fn$;

-- One read per page, and one command per page with an empty payload: the
-- gate answers `forbidden` before the payload is looked at, and anything else
-- means the gate let the caller through.
create function pg_temp.page_calls() returns table(page text, call text)
language sql as $fn$
  values
    ('customers', 'select public.get_customer_list_v3(null, null, null, 5, null)'),
    ('customers', 'select public.get_customer_overview_v1()'),
    ('customers', 'select public.post_customer_create_v1(gen_random_uuid(), ''{}''::jsonb)'),
    ('debts', 'select public.get_debt_list_v1(null, null, 5, null)'),
    ('debts', 'select public.post_debt_declare_v1(gen_random_uuid(), ''{}''::jsonb)'),
    ('repairs', 'select public.list_repairs_v1(null, null, 5, null)'),
    ('repairs', 'select public.post_repair_intake_v1(gen_random_uuid(), ''{}''::jsonb)'),
    ('traders', 'select public.search_traders_v1(null, 5, null)'),
    ('traders', 'select public.list_inventory_receipts_v1(null, null, null, 5, null)'),
    ('traders', 'select public.save_trader_v1(gen_random_uuid(), ''{"version":1,"kind":"trader"}''::jsonb)'),
    -- «تسديد» (ADR 0056 decision 6) is behind the same page.
    ('traders', 'select public.post_trader_payment_v1(gen_random_uuid(), ''{"version":1,"kind":"trader_payment","expected_day_id":"00000000-0000-4000-8000-000000000001","expected_day_version":"1","trader_id":"00000000-0000-4000-8000-000000000002","lines":[],"tenders":[{"method":"cash","piastres":"1"}]}''::jsonb)'),
    ('daily_notes', 'select public.list_daily_notes_date_v1(current_date, null, 5, null)'),
    ('daily_notes', 'select public.post_daily_note(gen_random_uuid(), ''{"version":1,"kind":"daily_note","business_day_id":"00000000-0000-4000-8000-000000000001","text":"x","attachment":null}''::jsonb)'),
    ('audit_trail', 'select public.list_shop_audit_trail_v1(null, null, null, 5)');
$fn$;

-- Rows a caller sees in a page's tables through row level security.
create function pg_temp.table_rows(p_table text) returns bigint language plpgsql as $fn$
declare
  v_count bigint;
begin
  execute 'set local role authenticated';
  execute format('select count(*) from public.%I', p_table) into v_count;
  execute 'reset role';
  return v_count;
end;
$fn$;

do $check$
declare
  v_shop uuid;
  v_owner uuid;
  v_member uuid;
  v_call record;
  v_row record;
  v_result jsonb;
  v_customers bigint;
  v_traders bigint;
begin
  select membership.shop_id, membership.user_id into v_shop, v_member
  from public.shop_memberships as membership
  where membership.role = 'employee' and membership.revoked_at is null
  limit 1;
  if v_member is null then
    raise exception 'FAIL no development shop has an employee';
  end if;
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  select count(*) into v_customers from public.customers where shop_id = v_shop;
  select count(*) into v_traders from public.traders where shop_id = v_shop;

  -- The owner opens every page.
  perform pg_temp.act_as(v_owner);
  for v_call in select * from pg_temp.page_calls() loop
    perform pg_temp.expect('owner ' || v_call.call, pg_temp.outcome(v_call.call), 'accepted');
  end loop;
  perform pg_temp.expect('owner customers rows', pg_temp.table_rows('customers')::text, v_customers::text);
  perform pg_temp.expect('a wrapper restores the declared grant',
    coalesce(current_setting('app.required_shop_permission', true), ''), '');

  -- An employee is refused every page, even with page rows written behind the
  -- server's back, and the owner cannot give him one.
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  select v_shop, v_member, page, v_owner
  from unnest(array['customers', 'debts', 'repairs', 'traders', 'daily_notes', 'audit_trail']) as page;
  perform pg_temp.act_as(v_member);
  for v_call in select * from pg_temp.page_calls() loop
    perform pg_temp.expect('employee ' || v_call.call, pg_temp.outcome(v_call.call), 'forbidden');
  end loop;
  perform pg_temp.expect('employee customers rows', pg_temp.table_rows('customers')::text, '0');
  perform pg_temp.expect('employee traders rows', pg_temp.table_rows('traders')::text, '0');
  select * into v_row from public.list_my_shop_accounts();
  perform pg_temp.expect('employee pages', v_row.pages::text, '{}');
  perform pg_temp.expect('employee grants keep ledger values only',
    (v_row.grants <@ private.ledger_grants())::text, 'true');
  perform pg_temp.expect('employee sale still works',
    private.has_shop_permission(v_shop, 'sale')::text,
    exists(select 1 from public.shop_member_grants where shop_id = v_shop
      and user_id = v_member and permission = 'sale')::text);
  perform pg_temp.expect('employee expense still refused',
    private.has_shop_permission(v_shop, 'expense')::text, 'false');
  perform pg_temp.act_as(v_owner);
  begin
    perform public.set_shop_staff_pages_v1(gen_random_uuid(), v_member, array['customers']);
    raise exception 'FAIL the owner gave an employee a page';
  exception when others then
    perform pg_temp.expect('employee page refusal', sqlerrm, 'invalid_input');
  end;
  delete from public.shop_member_grants
  where shop_id = v_shop and user_id = v_member
    and permission = any (private.partner_page_grants());

  -- The same person as a partner with no page.
  update public.shop_memberships set role = 'partner'
  where shop_id = v_shop and user_id = v_member;
  perform pg_temp.act_as(v_member);
  for v_call in select * from pg_temp.page_calls() loop
    perform pg_temp.expect('partner without pages ' || v_call.call,
      pg_temp.outcome(v_call.call), 'forbidden');
  end loop;
  perform pg_temp.expect('partner without pages customers rows',
    pg_temp.table_rows('customers')::text, '0');

  -- Two pages: those two open, the other four stay closed.
  perform pg_temp.act_as(v_owner);
  v_result := public.set_shop_staff_pages_v1(
    '00000000-0000-4000-8000-000000000055', v_member, array['traders', 'customers']
  );
  perform pg_temp.expect('pages saved', v_result ->> 'pages', '["customers", "traders"]');
  perform pg_temp.expect('pages replay',
    public.set_shop_staff_pages_v1(
      '00000000-0000-4000-8000-000000000055', v_member, array['customers', 'traders']
    ) ->> 'replayed', 'true');
  begin
    perform public.set_shop_staff_pages_v1(
      '00000000-0000-4000-8000-000000000055', v_member, array['debts']
    );
    raise exception 'FAIL a reused key with other pages was accepted';
  exception when others then
    perform pg_temp.expect('reused key', sqlerrm, 'payload_mismatch');
  end;
  begin
    perform public.set_shop_staff_pages_v1(gen_random_uuid(), v_member, array['staff']);
    raise exception 'FAIL an unknown page was accepted';
  exception when others then
    perform pg_temp.expect('unknown page', sqlerrm, 'invalid_input');
  end;
  -- An older owner build saving the six grants keeps the pages.
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_member, array['sale', 'reports']);
  perform pg_temp.expect('staff list grants and pages',
    (select (member -> 'grants')::text || ' ' || (member -> 'pages')::text
     from jsonb_array_elements(public.list_shop_staff_v1() -> 'members') as member
     where member ->> 'user_id' = v_member::text),
    '["reports", "sale"] ["customers", "traders"]');

  perform pg_temp.act_as(v_member);
  for v_call in select * from pg_temp.page_calls() loop
    perform pg_temp.expect('partner with two pages ' || v_call.call,
      pg_temp.outcome(v_call.call),
      case when v_call.page in ('customers', 'traders') then 'accepted' else 'forbidden' end);
  end loop;
  perform pg_temp.expect('partner customers rows', pg_temp.table_rows('customers')::text, v_customers::text);
  perform pg_temp.expect('partner traders rows', pg_temp.table_rows('traders')::text, v_traders::text);
  perform pg_temp.expect('partner shared item grid',
    pg_temp.outcome('select public.get_inventory_item_grid_v1()'), 'accepted');
  perform pg_temp.expect('partner inventory totals stay with the inventory grant',
    pg_temp.outcome('select public.get_inventory_totals_v1(null, null)'), 'forbidden');
  perform pg_temp.expect('partner edit of an operation needs «تعديل أو مسح العمليات» (ADR 0056)',
    pg_temp.outcome('select public.post_ledger_trade_change_v1(gen_random_uuid(), gen_random_uuid(), ''edit'', ''{}''::jsonb, gen_random_uuid(), 1, null, null)'),
    'forbidden');
  select * into v_row from public.list_my_shop_accounts();
  perform pg_temp.expect('partner account grants', v_row.grants::text, '{reports,sale}');
  perform pg_temp.expect('partner account pages', v_row.pages::text, '{customers,traders}');

  -- Every page.
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v1(gen_random_uuid(), v_member, private.partner_page_grants());
  perform pg_temp.act_as(v_member);
  for v_call in select * from pg_temp.page_calls() loop
    perform pg_temp.expect('partner with every page ' || v_call.call,
      pg_temp.outcome(v_call.call), 'accepted');
  end loop;
  perform pg_temp.expect('partner note change stays owner-only',
    pg_temp.outcome('select public.post_daily_note_change_v1(gen_random_uuid(), gen_random_uuid(), ''edit'', ''x'')'),
    'forbidden');
  perform pg_temp.expect('partner without «تقفيل اليومية» does not close (ADR 0056)',
    pg_temp.outcome('select public.close_daily_ledger_day_v2(gen_random_uuid(), gen_random_uuid(), 1, ''{}''::jsonb)'),
    'forbidden');
  -- Closing a day below zero (ADR 0056 decision 1) is the close: «تقفيل اليومية».
  perform pg_temp.expect('partner without «تقفيل اليومية» does not close below zero',
    pg_temp.outcome('select public.close_daily_ledger_day_v3(gen_random_uuid(), gen_random_uuid(), 1, ''{}''::jsonb, ''{"cash":[],"stock":[],"scrap":[]}''::jsonb)'),
    'forbidden');
  perform pg_temp.expect('partner without «تقفيل اليومية» does not read the balances below zero',
    pg_temp.outcome('select public.get_closing_below_zero_v1()'), 'forbidden');
  perform pg_temp.expect('partner without «الموظفون والصلاحيات» does not list the staff',
    pg_temp.outcome('select public.list_shop_staff_v1()'), 'forbidden');

  -- Taking pages away closes them again.
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v1(gen_random_uuid(), v_member, array[]::text[]);
  perform pg_temp.act_as(v_member);
  perform pg_temp.expect('partner after pages removed',
    pg_temp.outcome('select public.search_traders_v1(null, 5, null)'), 'forbidden');

  raise exception 'RESULT ok partner pages: employee refused, partner per page, every page, removal';
end;
$check$;
