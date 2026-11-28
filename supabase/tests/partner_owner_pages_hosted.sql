-- Hosted check for edit and delete as a grant and for the owner's pages a
-- partner may hold (ADR 0056 decisions 4 and 5; migrations
-- 20261127110000_trade_change_and_staff_page,
-- 20261127110100_partner_owner_pages and 20261127110200_closing_correction_page).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It acts in the development test
-- shop «ahmed» (it needs an open day), creates two partners and two employees
-- inside the batch, and ends with `raise exception 'RESULT ok …'`, so every
-- change rolls back and the result arrives in the error text. A failed
-- expectation arrives as `FAIL …`.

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

-- The error a call ends with, 'accepted' when it returns.
create function pg_temp.refused(p_sql text) returns text language plpgsql as $fn$
begin
  perform set_config('app.required_shop_permission', '', true);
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

-- Whether the gate let the caller through: anything but a refusal of the
-- caller means it did (the empty payloads fail later, on their contents).
create function pg_temp.gate(p_sql text) returns text language plpgsql as $fn$
declare v_error text := pg_temp.refused(p_sql);
begin
  return case when v_error in ('forbidden', 'unauthorized') then 'forbidden' else 'accepted' end;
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

-- A member of the shop, created inside the batch.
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

create function pg_temp.trade_payload(p_kind text, p_mg bigint) returns jsonb
language sql as $fn$
  select jsonb_build_object(
    'version', 1, 'kind', p_kind, 'total_piastres', '1000',
    'tenders', '[{"method":"cash","piastres":"1000"}]'::jsonb,
    -- A purchase of jewelry is recorded as scrap (purchase_jewelry_is_scrap).
    'items', jsonb_build_array(case when p_kind = 'purchase' then
      jsonb_build_object('category', 'scrap', 'karat', 21, 'milligrams', p_mg::text,
        'count', null, 'item_name', 'كسر', 'line_price_piastres', null)
    else
      jsonb_build_object('category', 'worked_jewelry', 'karat', 21,
        'milligrams', p_mg::text, 'count', '1', 'item_name', 'صنف اختبار الصلاحيات',
        'line_price_piastres', null)
    end),
    'description', '', 'customer_name', '', 'customer_phone', '', 'note', '');
$fn$;

create function pg_temp.trade(p_kind text, p_mg bigint) returns uuid
language plpgsql as $fn$
declare v_r jsonb;
begin
  perform set_config('app.required_shop_permission', '', true);
  v_r := public.post_daily_ledger_trade(gen_random_uuid(), pg_temp.trade_payload(p_kind, p_mg));
  perform pg_temp.flush();
  return (v_r ->> 'operation_id')::uuid;
end;
$fn$;

-- An edit or a delete, reviewed then posted, as the current caller.
create function pg_temp.change(p_operation uuid, p_action text, p_new jsonb)
returns text language plpgsql as $fn$
declare v_review jsonb; v_r jsonb;
begin
  perform set_config('app.required_shop_permission', '', true);
  v_review := public.review_ledger_trade_change_v1(p_operation, p_action, p_new);
  v_r := public.post_ledger_trade_change_v1(gen_random_uuid(), p_operation, p_action, p_new,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  return 'accepted';
exception when others then
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
  return sqlerrm;
end;
$fn$;

-- One call per new page. The gate answers before the payload is looked at.
create function pg_temp.owner_page_calls() returns table(page text, call text)
language sql as $fn$
  values
    ('day_close', 'select public.get_closing_below_zero_v1()'),
    ('day_close', 'select public.close_daily_ledger_day_v3(gen_random_uuid(), gen_random_uuid(), 1, ''{}''::jsonb, ''{"cash":[],"stock":[],"scrap":[]}''::jsonb)'),
    ('day_close', 'select public.close_daily_ledger_day_v2(gen_random_uuid(), gen_random_uuid(), 1, ''{}''::jsonb)'),
    ('day_close', 'select public.close_daily_ledger_from_staff_v2(gen_random_uuid(), gen_random_uuid(), ''{}''::jsonb, ''{}''::jsonb)'),
    ('day_close', 'select public.list_closing_staff_v1()'),
    ('day_close', 'select public.mutate_closing_delegation_v1(gen_random_uuid(), ''none'', null, null, null)'),
    ('day_close', 'select public.begin_closing_staff_creation_v1(gen_random_uuid(), '''', '''', '''')'),
    ('staff', 'select public.list_shop_staff_v1()'),
    ('staff', 'select public.set_shop_staff_pages_v2(gen_random_uuid(), gen_random_uuid(), array[]::text[])'),
    ('shop_profile', 'select public.get_shop_profile_v1()'),
    ('shop_logo', 'select public.get_shop_image_v1()'),
    ('shop_logo', 'select public.record_shop_image_v1(''x'', ''x'', ''x'', 1, 1, 1)'),
    ('payment_methods', 'select public.list_shop_payment_methods_v1()'),
    ('payment_methods', 'select public.save_shop_payment_methods_v1(gen_random_uuid(), ''[{},{},{},{}]''::jsonb)'),
    ('invoice_appearance', 'select public.review_invoice_appearance_v1(''{}''::jsonb)'),
    ('invoice_appearance', 'select public.post_invoice_appearance_v1(gen_random_uuid(), ''{}''::jsonb)'),
    ('invoice_appearance', 'select public.confirm_invoice_logo_v2(''x'')'),
    ('invoice_message', 'select public.review_invoice_message_v1(''{}''::jsonb)'),
    ('invoice_message', 'select public.post_invoice_message_v1(gen_random_uuid(), ''{}''::jsonb)'),
    ('subscription', 'select public.redeem_subscription_code(gen_random_uuid(), ''x'')'),
    ('broadcasts', 'select public.list_my_broadcasts_v1()'),
    ('support', 'select public.list_my_support_inquiries_v1(null, null, 5)');
$fn$;

do $check$
declare
  v_shop uuid;
  v_owner uuid;
  v_p uuid;
  v_q uuid;
  v_e uuid;
  v_f uuid;
  v_call record;
  v_row record;
  v_op_e uuid;
  v_op_e2 uuid;
  v_op_f uuid;
  v_op_pur uuid;
  v_op_exp uuid;
  v_note uuid;
  v_audits bigint;
  v_phone text;
  v_owner_auth_phone text;
  v_name text;
  v_key uuid := gen_random_uuid();
  v_sha text := repeat('a', 64);
  v_day uuid;
  v_img uuid := gen_random_uuid();
  v_img_owner uuid := gen_random_uuid();
begin
  select shop.id into v_shop from public.shops as shop where shop.name = 'ahmed';
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  if v_owner is null then
    raise exception 'FAIL the test shop «ahmed» has no owner';
  end if;
  v_p := pg_temp.member(v_shop, 'partner', 'شريك اختبار أ');
  v_q := pg_temp.member(v_shop, 'partner', 'شريك اختبار ب');
  v_e := pg_temp.member(v_shop, 'employee', 'موظف اختبار أ');
  v_f := pg_temp.member(v_shop, 'employee', 'موظف اختبار ب');

  perform pg_temp.act_as(v_owner);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_e, array['sale', 'purchase']);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_f, array['sale']);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_p, array['sale']);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_q, array['reports']);

  -- Stock to sell from, the owner's purchase and expense.
  perform public.post_inventory_addition_v1(gen_random_uuid(),
    jsonb_build_object('version', 1, 'kind', 'inventory_addition',
      'expected_day_id', public.get_daily_ledger_day_state() ->> 'business_day_id',
      'expected_day_version', public.get_daily_ledger_day_state() ->> 'day_version',
      'reason', 'إضافة وزنة',
      'lines', jsonb_build_array(jsonb_build_object('item_name', 'صنف اختبار الصلاحيات',
        'category', 'worked_jewelry', 'karat', 21, 'milligrams', '20000', 'count', '10',
        'denomination_id', null, 'coin_type_id', null))));
  perform pg_temp.flush();
  v_op_pur := pg_temp.trade('purchase', 1000);
  v_op_exp := (public.post_daily_ledger_trade(gen_random_uuid(),
    '{"version":1,"kind":"expense","total_piastres":"500","tenders":[{"method":"cash","piastres":"500"}],"items":[],"description":"مصروف اختبار","customer_name":"","customer_phone":"","note":""}'::jsonb
  ) ->> 'operation_id')::uuid;
  perform pg_temp.flush();

  perform pg_temp.act_as(v_e);
  v_op_e := pg_temp.trade('sale', 1000);
  v_op_e2 := pg_temp.trade('sale', 1000);
  perform pg_temp.act_as(v_f);
  v_op_f := pg_temp.trade('sale', 1000);

  ---------------------------------------------------------------------------
  -- Item 4: «تعديل أو مسح العمليات».
  ---------------------------------------------------------------------------
  perform pg_temp.act_as(v_e);
  perform pg_temp.expect('an employee without the grant does not delete his sale',
    pg_temp.change(v_op_e, 'delete', null), 'forbidden');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('an employee is given the grant',
    public.set_shop_staff_pages_v2(gen_random_uuid(), v_e, array['trade_change']) ->> 'pages',
    '["trade_change"]');
  perform pg_temp.expect('an employee is never given a page (guard 5)',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[''trade_change'', ''day_close''])', v_e)),
    'invalid_input');
  perform pg_temp.act_as(v_e);
  select * into v_row from public.list_my_shop_accounts();
  perform pg_temp.expect('the employee reads his grant in pages', v_row.pages::text, '{trade_change}');
  perform pg_temp.expect('the employee grants keep the six values', v_row.grants::text, '{purchase,sale}');
  perform pg_temp.expect('an employee with the grant deletes his own sale',
    pg_temp.change(v_op_e, 'delete', null), 'accepted');
  perform pg_temp.expect('the delete is audited under the employee',
    (select (actor_user_id = v_e and action = 'trade_deleted'
        and created_at <= clock_timestamp())::text
      from public.ledger_trade_change_audits
      where shop_id = v_shop and source_operation_id = v_op_e), 'true');
  perform pg_temp.expect('the employee edits his own sale',
    pg_temp.change(v_op_e2, 'edit', pg_temp.trade_payload('sale', 2000)), 'accepted');
  perform pg_temp.expect('the edit is audited under the employee',
    (select (actor_user_id = v_e and action = 'trade_edited')::text
      from public.ledger_trade_change_audits
      where shop_id = v_shop and source_operation_id = v_op_e2), 'true');
  perform pg_temp.expect('the employee does not change another employee''s sale',
    pg_temp.change(v_op_f, 'delete', null), 'forbidden');
  perform pg_temp.expect('the employee does not change the owner''s purchase',
    pg_temp.change(v_op_pur, 'delete', null), 'forbidden');
  perform pg_temp.expect('the employee does not change an expense',
    pg_temp.change(v_op_exp, 'delete', null), 'forbidden');
  perform pg_temp.expect('the grant declaration is restored',
    coalesce(current_setting('app.required_shop_permission', true), ''), '');

  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('a partner without the grant does not change a sale',
    pg_temp.change(v_op_f, 'delete', null), 'forbidden');
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_p, array['trade_change']);
  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('a partner with the grant and «البيع» does not change a purchase',
    pg_temp.change(v_op_pur, 'delete', null), 'forbidden');
  perform pg_temp.expect('a partner with the grant and «البيع» does not change an expense',
    pg_temp.change(v_op_exp, 'delete', null), 'forbidden');
  perform pg_temp.expect('a partner with the grant and «البيع» deletes another member''s sale',
    pg_temp.change(v_op_f, 'delete', null), 'accepted');
  perform pg_temp.expect('the partner''s delete is his own in the audit',
    (select actor_user_id::text from public.ledger_trade_change_audits
      where shop_id = v_shop and source_operation_id = v_op_f), v_p::text);
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_p, array['sale', 'purchase', 'expense']);
  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('with «المصروفات» the partner deletes an expense',
    pg_temp.change(v_op_exp, 'delete', null), 'accepted');
  perform pg_temp.expect('with «الشراء» the partner edits a purchase',
    pg_temp.change(v_op_pur, 'edit', pg_temp.trade_payload('purchase', 1500)), 'accepted');
  -- A note stays the owner's (C5 speaks of operations only).
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_p, array['trade_change', 'daily_notes']);
  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('a partner with the grant and «الملاحظات» does not change a note',
    pg_temp.gate('select public.post_daily_note_change_v1(gen_random_uuid(), gen_random_uuid(), ''edit'', ''x'')'),
    'forbidden');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('the owner still changes an operation',
    (pg_temp.change(v_op_e2, 'delete', null) in ('accepted', 'operation_replaced', 'trade_inactive'))::text, 'true');

  ---------------------------------------------------------------------------
  -- Item 5: the owner's pages.
  ---------------------------------------------------------------------------
  perform pg_temp.act_as(v_owner);
  for v_call in select * from pg_temp.owner_page_calls() loop
    perform pg_temp.expect('owner ' || v_call.call, pg_temp.gate(v_call.call), 'accepted');
  end loop;

  -- A partner with none of them.
  perform pg_temp.act_as(v_q);
  perform pg_temp.expect('a partner without «تقفيل اليومية» makes no count correction',
    pg_temp.gate(format('select public.post_ledger_correction_v1(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('version', 1, 'kind', 'ledger_correction',
        'expected_day_id', public.get_daily_ledger_day_state() ->> 'business_day_id',
        'expected_day_version', '0', 'reason', 'تسوية فرق', 'counted', '{}'::jsonb))),
    'forbidden');
  for v_call in select * from pg_temp.owner_page_calls() loop
    perform pg_temp.expect('partner without the pages ' || v_call.call,
      pg_temp.gate(v_call.call), 'forbidden');
  end loop;

  -- An employee, even with the rows written behind the server's back.
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  select v_shop, v_f, page, v_owner from unnest(private.owner_page_grants()) as page;
  perform pg_temp.act_as(v_f);
  for v_call in select * from pg_temp.owner_page_calls() loop
    perform pg_temp.expect('employee ' || v_call.call, pg_temp.gate(v_call.call), 'forbidden');
  end loop;
  select * into v_row from public.list_my_shop_accounts();
  perform pg_temp.expect('the employee reads none of the pages', v_row.pages::text, '{}');
  perform pg_temp.expect('the employee does not hold «تقفيل اليومية»',
    private.has_shop_permission(v_shop, 'day_close')::text, 'false');
  delete from public.shop_member_grants
  where shop_id = v_shop and user_id = v_f and permission = any (private.owner_page_grants());

  -- Two pages open those two only.
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_q, array['day_close', 'shop_profile']);
  perform pg_temp.act_as(v_q);
  for v_call in select * from pg_temp.owner_page_calls() loop
    perform pg_temp.expect('partner with two pages ' || v_call.call, pg_temp.gate(v_call.call),
      case when v_call.page in ('day_close', 'shop_profile') then 'accepted' else 'forbidden' end);
  end loop;
  perform pg_temp.expect('the closing screen reads the item grid',
    pg_temp.gate('select public.get_inventory_item_grid_v1()'), 'accepted');
  -- «مراجعة تسوية فرق الجرد» on the closing screen (migration 20261127110200):
  -- the gate lets him through, the stale day stops it.
  perform pg_temp.expect('the closing page opens the count correction',
    pg_temp.refused(format('select public.post_ledger_correction_v1(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('version', 1, 'kind', 'ledger_correction',
        'expected_day_id', public.get_daily_ledger_day_state() ->> 'business_day_id',
        'expected_day_version', '0', 'reason', 'تسوية فرق', 'counted', '{}'::jsonb))),
    'stale_day');
  perform pg_temp.expect('the closing page does not open «الجرد الفوري» totals',
    pg_temp.gate('select public.get_inventory_totals_v1(null, null)'), 'forbidden');
  select * into v_row from public.list_my_shop_accounts();
  perform pg_temp.expect('the partner reads his two pages', v_row.pages::text, '{day_close,shop_profile}');

  -- «بيانات المتجر»: the name, never the owner's phone or name (guard 1).
  select shop.phone, shop.owner_display_name into v_phone, v_name
  from public.shops as shop where shop.id = v_shop;
  select identity.phone into v_owner_auth_phone from auth.users as identity where identity.id = v_owner;
  perform pg_temp.expect('a partner renames the shop',
    pg_temp.refused(format('select public.update_shop_profile_v1(gen_random_uuid(), %L, %L, %L)',
      'ahmed اختبار', v_name, v_phone)), 'accepted');
  perform pg_temp.expect('the name changed', (select name from public.shops where id = v_shop), 'ahmed اختبار');
  perform pg_temp.expect('the owner''s sign-in phone did not move',
    (select phone from auth.users where id = v_owner), v_owner_auth_phone);
  perform pg_temp.expect('the partner''s own phone did not move',
    ((select phone from auth.users where id = v_q) like '2019%')::text, 'true');
  perform pg_temp.expect('a partner does not change the shop phone',
    pg_temp.refused(format('select public.update_shop_profile_v1(gen_random_uuid(), %L, %L, %L)',
      'ahmed', v_name, '+201099999999')), 'owner_field_forbidden');
  perform pg_temp.expect('a partner does not change the owner''s name',
    pg_temp.refused(format('select public.update_shop_profile_v1(gen_random_uuid(), %L, %L, %L)',
      'ahmed', 'اسم آخر', v_phone)), 'owner_field_forbidden');

  -- Every page.
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_q, private.owner_page_grants());
  perform pg_temp.act_as(v_q);
  for v_call in select * from pg_temp.owner_page_calls() loop
    perform pg_temp.expect('partner with every page ' || v_call.call, pg_temp.gate(v_call.call), 'accepted');
  end loop;
  perform pg_temp.expect('a code is redeemed for the shop, refused only on the code',
    (select status from public.redeem_subscription_code(gen_random_uuid(), 'x')), 'invalid_code');
  perform pg_temp.expect('a wrapper restores the declared grant',
    coalesce(current_setting('app.required_shop_permission', true), ''), '');
  -- The older command keeps the new pages.
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v1(gen_random_uuid(), v_q, array['customers']);
  perform pg_temp.expect('an older build saving the six pages keeps the new ones',
    (select (member -> 'pages')::text
     from jsonb_array_elements(public.list_shop_staff_v1() -> 'members') as member
     where member ->> 'user_id' = v_q::text),
    '["broadcasts", "customers", "day_close", "invoice_appearance", "invoice_message", "payment_methods", "shop_logo", "shop_profile", "staff", "subscription", "support"]');

  ---------------------------------------------------------------------------
  -- The guards, for a partner holding «الموظفون والصلاحيات».
  ---------------------------------------------------------------------------
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_p, array['sale', 'purchase']);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_p, array['staff', 'customers', 'trade_change']);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_q, array['reports']);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_q, array['debts']);
  select count(*) into v_audits from public.shop_member_grant_audits
  where shop_id = v_shop and actor_user_id = v_p;
  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('the partner lists the staff',
    pg_temp.refused('select public.list_shop_staff_v1()'), 'accepted');
  perform pg_temp.expect('the owner is not in the list',
    (select count(*)::text from jsonb_array_elements(public.list_shop_staff_v1() -> 'members') as member
     where member ->> 'user_id' = v_owner::text), '0');
  -- 1. Never the owner.
  perform pg_temp.expect('guard 1: the owner''s grants',
    pg_temp.refused(format('select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''sale''])', v_owner)),
    'target_staff_unavailable');
  perform pg_temp.expect('guard 1: the owner''s pages',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[]::text[])', v_owner)),
    'target_staff_unavailable');
  perform pg_temp.expect('guard 1: revoking the owner',
    pg_temp.refused(format('select public.revoke_shop_staff_v1(gen_random_uuid(), %L)', v_owner)),
    'target_staff_unavailable');
  perform pg_temp.expect('guard 1: a second owner',
    pg_temp.refused(format('select public.begin_shop_staff_creation_v1(gen_random_uuid(), ''مالك'', ''201012345678'', ''owner'', array[''sale''], %L)', v_sha)),
    'invalid_input');
  -- 2. Never himself.
  perform pg_temp.expect('guard 2: his own grants',
    pg_temp.refused(format('select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''sale'', ''purchase''])', v_p)),
    'forbidden');
  perform pg_temp.expect('guard 2: his own pages',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[''staff'', ''customers'', ''trade_change''])', v_p)),
    'forbidden');
  perform pg_temp.expect('guard 2: his old six pages',
    pg_temp.refused(format('select public.set_shop_staff_pages_v1(gen_random_uuid(), %L, array[''customers''])', v_p)),
    'forbidden');
  perform pg_temp.expect('guard 2: revoking himself',
    pg_temp.refused(format('select public.revoke_shop_staff_v1(gen_random_uuid(), %L)', v_p)),
    'forbidden');
  -- 3. Only what he holds; what he does not hold stays.
  perform pg_temp.expect('guard 3: giving a grant he does not hold',
    pg_temp.refused(format('select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''reports'', ''inventory''])', v_q)),
    'grant_not_held');
  perform pg_temp.expect('guard 3: removing a grant he does not hold',
    pg_temp.refused(format('select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''sale''])', v_q)),
    'grant_not_held');
  perform pg_temp.expect('guard 3: adding a grant he holds, keeping one he does not',
    pg_temp.refused(format('select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''reports'', ''sale''])', v_q)),
    'accepted');
  perform pg_temp.expect('guard 3: giving a page he does not hold',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[''debts'', ''repairs''])', v_q)),
    'grant_not_held');
  perform pg_temp.expect('guard 3: removing a page he does not hold',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[]::text[])', v_q)),
    'grant_not_held');
  perform pg_temp.expect('guard 3: giving pages he holds, keeping one he does not',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[''debts'', ''customers'', ''trade_change''])', v_q)),
    'accepted');
  perform pg_temp.expect('guard 3: the same through the older command',
    pg_temp.refused(format('select public.set_shop_staff_pages_v1(gen_random_uuid(), %L, array[''customers''])', v_q)),
    'grant_not_held');
  perform pg_temp.expect('guard 3: creating a member with a grant he does not hold',
    pg_temp.refused(format('select public.begin_shop_staff_creation_v1(gen_random_uuid(), ''عضو'', ''201012345679'', ''partner'', array[''inventory''], %L)', v_sha)),
    'grant_not_held');
  perform pg_temp.expect('guard 3: creating a member with grants he holds',
    pg_temp.refused(format('select public.begin_shop_staff_creation_v1(%L, ''عضو'', ''201012345679'', ''employee'', array[''sale''], %L)', v_key, v_sha)),
    'accepted');
  -- The Edge Function's completion passes the creator's gate and stops on the
  -- missing Auth user only.
  perform pg_temp.expect('the completion accepts the partner who created it',
    pg_temp.refused(format('select public.complete_shop_staff_creation_v1(%L, %L)', v_p, v_key)),
    'identity_missing');
  -- 4. «الموظفون والصلاحيات» is the owner's to give or remove.
  perform pg_temp.expect('guard 4: giving «الموظفون والصلاحيات»',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[''debts'', ''customers'', ''trade_change'', ''staff''])', v_q)),
    'grant_not_held');
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_q, array['debts', 'staff']);
  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('guard 4: removing «الموظفون والصلاحيات»',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[''debts''])', v_q)),
    'grant_not_held');
  perform pg_temp.expect('guard 4: revoking a member who holds it',
    pg_temp.refused(format('select public.revoke_shop_staff_v1(gen_random_uuid(), %L)', v_q)),
    'grant_not_held');
  -- A member whose grants he all holds can be revoked.
  perform pg_temp.expect('the partner revokes an employee whose grants he holds',
    pg_temp.refused(format('select public.revoke_shop_staff_v1(gen_random_uuid(), %L)', v_f)),
    'accepted');
  perform pg_temp.expect('the partner takes from an employee the edit grant he holds',
    pg_temp.refused(format('select public.set_shop_staff_pages_v2(gen_random_uuid(), %L, array[]::text[])', v_e)),
    'accepted');
  -- 6. Every change is his own in the audit.
  perform pg_temp.expect('guard 6: the partner''s changes are audited under him',
    ((select count(*) from public.shop_member_grant_audits
      where shop_id = v_shop and actor_user_id = v_p) - v_audits)::text, '4');
  perform pg_temp.expect('guard 6: the revoke is his',
    (select actor_user_id::text from public.shop_member_grant_audits
      where shop_id = v_shop and subject_user_id = v_f and action = 'staff_revoked'), v_p::text);
  -- A partner without «الموظفون والصلاحيات» cannot complete a creation.
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_p, array['customers']);
  perform pg_temp.expect('the completion refuses a partner who lost the page',
    pg_temp.refused(format('select public.complete_shop_staff_creation_v1(%L, %L)', v_p, v_key)),
    'forbidden');

  ---------------------------------------------------------------------------
  -- Media: the same check as r2-media (service-role functions).
  ---------------------------------------------------------------------------
  perform pg_temp.expect('a partner without «لوجو المحل» records no shop image',
    pg_temp.refused(format('select public.record_r2_media_object_v1(%L, %L, ''shop_image'', ''x.bin'', 10, %L, ''AA=='')', v_q, v_shop, v_sha)),
    'forbidden');
  perform pg_temp.expect('a partner without «الملاحظات» records no note image',
    pg_temp.refused(format('select public.record_r2_media_object_v1(%L, %L, ''note_image'', ''x.bin'', 10, %L, null)', v_q, v_shop, v_sha)),
    'forbidden');
  perform pg_temp.expect('a partner without «التقارير» records no report PDF',
    pg_temp.refused(format('select public.record_report_pdf_object_v1(%L, %L, ''x'', 10, %L)', v_p, v_shop, v_sha)),
    'forbidden');
  perform public.set_shop_staff_pages_v2(gen_random_uuid(), v_q,
    array['staff', 'shop_logo', 'invoice_appearance', 'daily_notes']);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_q, array['reports']);
  perform pg_temp.expect('with «لوجو المحل» the shop image passes the gate',
    pg_temp.refused(format('select public.record_r2_media_object_v1(%L, %L, ''shop_image'', ''x.bin'', 10, %L, ''AA=='')', v_q, v_shop, v_sha)),
    'media_rejected');
  perform pg_temp.expect('with «مظهر الفاتورة» the invoice logo passes the gate',
    pg_temp.refused(format('select public.record_r2_media_object_v1(%L, %L, ''invoice_logo'', ''x.bin'', 10, %L, ''AA=='')', v_q, v_shop, v_sha)),
    'media_rejected');
  perform pg_temp.expect('with «الملاحظات» the note image passes the gate',
    pg_temp.refused(format('select public.record_r2_media_object_v1(%L, %L, ''note_image'', ''x.bin'', 10, %L, null)', v_q, v_shop, v_sha)),
    'media_rejected');
  perform pg_temp.expect('with «التقارير» the report PDF passes the gate',
    pg_temp.refused(format('select public.record_report_pdf_object_v1(%L, %L, ''x'', 10, %L)', v_q, v_shop, v_sha)),
    'media_rejected');
  perform pg_temp.expect('an employee records no media',
    pg_temp.refused(format('select public.record_r2_media_object_v1(%L, %L, ''note_image'', ''x.bin'', 10, %L, null)', v_e, v_shop, v_sha)),
    'forbidden');
  perform pg_temp.act_as(v_q);
  perform pg_temp.expect('with «الملاحظات» a note image is read',
    pg_temp.gate(format('select public.note_image_readable_v1(%L)', 'note-image/' || v_shop || '/x/y.jpg')),
    'accepted');
  -- He adds a note with the image he uploaded and reads it back; an image
  -- another member uploaded is refused (checked on 2026-11-28).
  select day.id into v_day from public.business_days as day
  where day.shop_id = v_shop and day.status = 'open';
  perform public.record_r2_media_object_v1(v_q, v_shop, 'note_image',
    'note-image/' || v_shop || '/' || v_day || '/' || v_img || '.jpg', 10, v_sha, null);
  perform public.record_r2_media_object_v1(v_owner, v_shop, 'note_image',
    'note-image/' || v_shop || '/' || v_day || '/' || v_img_owner || '.jpg', 10, v_sha, null);
  perform pg_temp.expect('a partner with «الملاحظات» adds a note with his image',
    pg_temp.refused(format('select public.post_daily_note(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('version', 1, 'kind', 'daily_note', 'business_day_id', v_day::text,
        'text', 'ملاحظة اختبار', 'attachment', jsonb_build_object(
          'client_object_id', v_img::text, 'mime_type', 'image/jpeg',
          'byte_size', '10', 'extension', 'jpg'))::text)),
    'accepted');
  perform pg_temp.expect('the partner reads the image of his note',
    public.note_image_readable_v1(
      'note-image/' || v_shop || '/' || v_day || '/' || v_img || '.jpg')::text,
    'true');
  perform pg_temp.expect('a note does not take an image another member uploaded',
    pg_temp.refused(format('select public.post_daily_note(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('version', 1, 'kind', 'daily_note', 'business_day_id', v_day::text,
        'text', 'ملاحظة اختبار', 'attachment', jsonb_build_object(
          'client_object_id', v_img_owner::text, 'mime_type', 'image/jpeg',
          'byte_size', '10', 'extension', 'jpg'))::text)),
    'attachment_rejected');
  perform pg_temp.act_as(v_p);
  perform pg_temp.expect('without «الملاحظات» a note image is not read',
    pg_temp.gate(format('select public.note_image_readable_v1(%L)', 'note-image/' || v_shop || '/x/y.jpg')),
    'forbidden');

  -- A stranger opens nothing.
  perform pg_temp.act_as(gen_random_uuid());
  perform pg_temp.expect('a stranger does not change an operation',
    pg_temp.change(v_op_pur, 'delete', null), 'forbidden');
  perform pg_temp.expect('a stranger does not list the staff',
    pg_temp.gate('select public.list_shop_staff_v1()'), 'forbidden');
  perform pg_temp.act_as(v_owner);
  perform private.assert_shop_lots(v_shop);

  raise exception 'RESULT ok: edit and delete by grant for employee and partner, notes owner-only; the ten owner pages for owner, partner by page, employee refused; guards 1 to 6; profile phone kept; media by page; partner note with image';
end;
$check$;
