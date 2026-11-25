-- Hosted check for the owner answers of 2026-11-25 (ADR 0053, migration
-- 20261125100000_owner_answers_2026_11_25).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back and the result
-- arrives in the error text. A failed expectation arrives as `FAIL …`.
--
-- It uses the development test shop «ahmed» (it needs an open day) and the
-- one development shop that has an employee.

create function pg_temp.refused(p_sql text) returns text language plpgsql as $fn$
begin
  execute p_sql;
  return 'accepted';
exception when others then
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
end;
$fn$;

do $check$
declare
  v_shop uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_state jsonb;
  v_base jsonb;
  v_totals jsonb;
  v_staff_shop uuid;
  v_employee uuid;
  v_staff_owner uuid;
  v_before integer;
begin
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform pg_temp.act_as(v_owner);
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
  v_state := public.get_daily_ledger_day_state();
  if v_state ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  v_base := jsonb_build_object('version', 1, 'kind', 'inventory_item',
    'expected_day_id', v_state ->> 'business_day_id',
    'expected_day_version', v_state ->> 'day_version');

  -- 1. A coin item needs its weight.
  perform pg_temp.expect('coin without a weight', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"coin","name":"عملة بلا وزن","nominal_milligrams":null}')),
    'invalid_input');
  perform pg_temp.expect('coin with a weight', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"coin","name":"عملة بوزن","nominal_milligrams":"3210"}')),
    'accepted');

  -- 2. The base items: there once, and a deleted one stays deleted.
  perform pg_temp.expect('base bullion', (
    select string_agg(label || '=' || nominal_milligrams, ',' order by nominal_milligrams)
    from public.bullion_denominations
    where shop_id = v_shop and nominal_milligrams in (250, 500, 1000) and active),
    '0.25 جرام=250,0.50 جرام=500,1.00 جرام=1000');
  perform pg_temp.expect('base coins', (
    select string_agg(label || '=' || nominal_milligrams, ',' order by nominal_milligrams)
    from public.coin_types
    where shop_id = v_shop and nominal_milligrams in (1000, 2000, 4000, 8000) and active
      and label in ('ثمن جنيه', 'ربع جنيه', 'نصف جنيه', 'جنيه')),
    'ثمن جنيه=1000,ربع جنيه=2000,نصف جنيه=4000,جنيه=8000');
  perform public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"delete","item_kind":"coin","name":"ثمن جنيه","nominal_milligrams":null}');
  select count(*) into v_before from public.coin_types where shop_id = v_shop;
  perform private.seed_base_piece_items(v_shop);
  perform pg_temp.expect('seeding again adds nothing',
    (select count(*)::text from public.coin_types where shop_id = v_shop), v_before::text);
  perform pg_temp.expect('a deleted base item stays deleted',
    (select active::text from public.coin_types
      where shop_id = v_shop and label = 'ثمن جنيه'), 'false');

  -- 3. The totals say what was received from traders, and keep their shape.
  v_totals := public.get_inventory_totals_v1();
  perform pg_temp.expect('trader_received is a list',
    jsonb_typeof(v_totals -> 'trader_received'), 'array');
  perform pg_temp.expect('trader_received equals the receipts', (
    select coalesce(sum((row ->> 'milligrams')::bigint), 0)::text
    from jsonb_array_elements(v_totals -> 'trader_received') as row),
    (select coalesce(sum(milligrams), 0)::text from public.inventory_receipts
      where shop_id = v_shop and trader_id is not null));
  perform pg_temp.expect('the older keys are still there',
    (v_totals ?& array['ok', 'buckets', 'original_held_milligrams',
      'denomination_rows', 'coin_rows'])::text, 'true');

  -- 4. «سجل العمليات»: the words it had.
  perform pg_temp.expect('weight added',
    private.audit_trail_action_label('inventory_addition_confirmed'), 'إضافة مخزون');
  perform pg_temp.expect('weight deducted',
    private.audit_trail_action_label('inventory_removal_confirmed'), 'خصم مخزون');

  -- 5. An employee holds sale and purchase only, whatever rows he has.
  select membership.shop_id, membership.user_id into v_staff_shop, v_employee
  from public.shop_memberships as membership
  where membership.role = 'employee' and membership.revoked_at is null
  limit 1;
  if v_employee is null then
    raise exception 'FAIL development has no employee to check';
  end if;
  select membership.user_id into v_staff_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_staff_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  insert into public.shop_member_grants
  select (jsonb_populate_record(grant_row, jsonb_build_object(
    'permission', extra.permission, 'id', gen_random_uuid()))).*
  from (
    select grant_row from public.shop_member_grants as grant_row
    where grant_row.shop_id = v_staff_shop and grant_row.user_id = v_employee
    limit 1
  ) as source
  cross join (values ('sale'), ('purchase'), ('inventory'), ('expense'),
    ('reports'), ('invoice_send')) as extra(permission)
  where not exists (
    select 1 from public.shop_member_grants as held
    where held.shop_id = v_staff_shop and held.user_id = v_employee
      and held.permission = extra.permission);
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('employee grants', (
    select string_agg(permission, ',' order by permission)
    from unnest(array['sale', 'purchase', 'inventory', 'expense', 'reports',
      'invoice_send']) as permission
    where private.has_shop_permission(v_staff_shop, permission)),
    'purchase,sale');
  perform pg_temp.expect('employee still reads the ledger',
    private.has_shop_permission(v_staff_shop, 'ledger_read')::text, 'true');
  perform pg_temp.act_as(v_staff_owner);
  perform pg_temp.expect('owner holds every grant',
    private.has_shop_permission(v_staff_shop, 'inventory')::text, 'true');
  perform pg_temp.expect('the owner cannot give an employee the inventory', pg_temp.refused(format(
    'select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''sale'', ''inventory''])',
    v_employee)), 'invalid_input');
  perform pg_temp.expect('the owner can give an employee sale and purchase', pg_temp.refused(format(
    'select public.set_shop_staff_grants_v1(gen_random_uuid(), %L, array[''sale'', ''purchase''])',
    v_employee)), 'accepted');

  -- 6. The count task carries the added and deleted names.
  perform pg_temp.expect('count task item states', (
    position('item_states' in pg_get_functiondef('public.get_my_closing_task_v1()'::regprocedure)) > 0
  )::text, 'true');

  raise exception 'RESULT ok: coin weight, base items, trader weight, trail words, employee grants, count task';
end;
$check$;
