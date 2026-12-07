-- Hosted check for account deletion and account reset (ADR 0059; migration
-- 20261207150000_shop_account_removal; owner notes A2.1 to A2.3 and B5
-- supplied on 2026-12-07).
--
-- Run the whole file as ONE statement batch against the development project.
-- It registers two throw-away shops with made-up emails, gives them data,
-- deletes one and resets the other, and ends with `raise exception 'RESULT ok
-- …'`, so every change rolls back. No shop of the owner and not «ahmed» is
-- changed: «ahmed» is only counted, before and after, to show it is untouched.
-- A failed expectation arrives as `FAIL …`.
--
-- The password step is the Edge Function's (`shop-account-action`, tested in
-- its Deno tests); here the service functions are called as the function
-- calls them, and their grants are checked.

create function pg_temp.try(p_sql text) returns text language plpgsql as $fn$
declare v jsonb;
begin
  execute p_sql into v;
  return coalesce(v::text, 'null');
exception when others then
  return 'ERR ' || sqlerrm;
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

create function pg_temp.user(p_label text) returns uuid language plpgsql as $fn$
declare v_user uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (v_user, '00000000-0000-0000-0000-000000000000', 'authenticated',
    'authenticated', 'm8-' || p_label || '-' || v_user || '@example.test', now(), now());
  return v_user;
end;
$fn$;

-- A registered shop with an active period, as the app's registration makes it.
create function pg_temp.shop(p_email text, p_phone text) returns uuid language plpgsql as $fn$
declare
  v_registration record;
  v_shop uuid;
begin
  select * into v_registration from public.begin_owner_registration(
    gen_random_uuid(), 'مالك تجريبي', 'محل تجريبي', p_email, p_phone, 'EG-GZ');
  insert into auth.users (id, email, phone, is_anonymous)
  values (v_registration.reserved_user_id, v_registration.email, v_registration.auth_phone, false);
  v_shop := public.complete_owner_registration(v_registration.request_key);
  insert into public.shop_entitlements (shop_id, starts_at, expires_at)
  values (v_shop, now() - interval '1 day', now() + interval '30 days')
  on conflict (shop_id) do update set starts_at = excluded.starts_at, expires_at = excluded.expires_at;
  return v_shop;
end;
$fn$;

create function pg_temp.owner_of(p_shop uuid) returns uuid language sql as $fn$
  select user_id from public.shop_memberships where shop_id = p_shop and role = 'owner';
$fn$;

-- Rows of a shop across every listed table.
create function pg_temp.rows_of(p_shop uuid) returns bigint language plpgsql as $fn$
declare v_table record; v_n bigint; v_sum bigint := 0;
begin
  for v_table in select table_name, delete_filter from private.shop_data_tables loop
    execute format('select count(*) from %s where %s', v_table.table_name::regclass, v_table.delete_filter)
      into v_n using p_shop;
    v_sum := v_sum + v_n;
  end loop;
  return v_sum + (select count(*) from public.shops where id = p_shop);
end;
$fn$;

-- Every uuid column of public, private and auth that holds the id.
create function pg_temp.mentions(p_id uuid) returns text language plpgsql as $fn$
declare v_col record; v_n bigint; v_found text := '';
begin
  for v_col in
    select c.table_schema, c.table_name, c.column_name
    from information_schema.columns as c
    join information_schema.tables as t
      on t.table_schema = c.table_schema and t.table_name = c.table_name and t.table_type = 'BASE TABLE'
    where c.table_schema in ('public', 'private', 'auth') and c.data_type = 'uuid'
  loop
    execute format('select count(*) from %I.%I where %I = $1', v_col.table_schema, v_col.table_name, v_col.column_name)
      into v_n using p_id;
    if v_n > 0 then
      v_found := v_found || v_col.table_schema || '.' || v_col.table_name || '.' || v_col.column_name || ' ';
    end if;
  end loop;
  return nullif(v_found, '');
end;
$fn$;

do $test$
declare
  v_ahmed constant uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_ahmed_rows bigint := pg_temp.rows_of(v_ahmed);
  v_tag text := substr(gen_random_uuid()::text, 1, 8);
  v_email_a text := 'm8-delete-' || v_tag || '@example.test';
  v_email_b text := 'm8-reset-' || v_tag || '@example.test';
  v_shop_a uuid;
  v_shop_b uuid;
  v_owner_a uuid;
  v_owner_b uuid;
  v_partner uuid := pg_temp.user('partner');
  v_admin uuid := pg_temp.user('admin');
  v_plain uuid := pg_temp.user('plain');
  v_key uuid := gen_random_uuid();
  v_r jsonb;
  v_request uuid;
  v_t text;
  v_rows_b_kept bigint;
  v_period text;
  v_rerun jsonb;
begin
  insert into public.platform_admins (user_id) values (v_admin);

  v_shop_a := pg_temp.shop(v_email_a, '0101' || lpad((random() * 9999999)::int::text, 7, '0'));
  v_shop_b := pg_temp.shop(v_email_b, '0111' || lpad((random() * 9999999)::int::text, 7, '0'));
  v_owner_a := pg_temp.owner_of(v_shop_a);
  v_owner_b := pg_temp.owner_of(v_shop_b);
  insert into public.shop_memberships (shop_id, user_id, role) values (v_shop_a, v_partner, 'partner');

  -- Data in both shops: an opening with cash, stock and scrap, a renamed
  -- payment method, an invoice logo and a note image in the R2 registry.
  foreach v_request in array array[v_shop_a, v_shop_b] loop
    perform pg_temp.act_as(pg_temp.owner_of(v_request));
    v_r := public.confirm_opening_balances(gen_random_uuid(),
      '{"version":1,"cash":{"cash":"1000000","instant_transfer":"0","wallet":"25000","card":"0"},"stock":[{"category":"worked_jewelry","karat":21,"milligrams":"5000","count":"2"}],"scrap":[{"karat":21,"milligrams":"2000"}]}'::jsonb);
    perform pg_temp.expect('opening', v_r ->> 'ok', 'true');
    update public.ledger_accounts set display_label_ar = 'خزنة المحل'
    where shop_id = v_request and account_kind = 'cash_method' and method_code = 'cash';
    insert into public.r2_media_objects (object_key, shop_id, kind, mime, byte_size, sha256, width, height, uploaded_by, verified_at)
    values ('invoice-logo/' || v_request || '/' || repeat('a', 64) || '.png', v_request, 'invoice_logo',
      'image/png', 100, repeat('a', 64), 10, 10, pg_temp.owner_of(v_request), now()),
      ('note-image/' || v_request || '/' || gen_random_uuid() || '/' || gen_random_uuid() || '.jpg', v_request,
      'note_image', 'image/jpeg', 100, repeat('b', 64), null, null, pg_temp.owner_of(v_request), now());
  end loop;

  -- The guard: no shop-scoped table is missing from the list.
  perform pg_temp.expect('every shop table is listed',
    (select coalesce(string_agg(name, ', '), 'none') from private.shop_scoped_tables_unlisted()), 'none');

  -- Clients cannot call the executor.
  perform pg_temp.expect('executor not for signed-in users',
    has_function_privilege('authenticated', 'public.service_run_shop_account_request_v1(uuid,uuid)', 'execute')::text, 'false');
  perform pg_temp.expect('executor not for anon',
    has_function_privilege('anon', 'public.service_run_shop_account_request_v1(uuid,uuid)', 'execute')::text, 'false');
  perform pg_temp.expect('start not for signed-in users',
    has_function_privilege('authenticated', 'public.service_open_admin_shop_account_request_v1(uuid,uuid,text,uuid)', 'execute')::text, 'false');
  perform pg_temp.expect('finish not for signed-in users',
    has_function_privilege('authenticated', 'public.service_finish_shop_account_request_v1(uuid)', 'execute')::text, 'false');
  perform pg_temp.expect('requests table closed',
    has_table_privilege('authenticated', 'public.shop_account_requests', 'select')::text, 'false');

  -- A partner and a plain user cannot ask; a bad kind is refused.
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner asks',
    pg_temp.try(format('select public.request_shop_account_action_v1(%L, %L)', 'delete', gen_random_uuid())),
    'ERR forbidden');
  perform pg_temp.act_as(v_plain);
  perform pg_temp.expect('a stranger asks',
    pg_temp.try(format('select public.request_shop_account_action_v1(%L, %L)', 'delete', gen_random_uuid())),
    'ERR forbidden');
  perform pg_temp.act_as(v_owner_a);
  perform pg_temp.expect('a bad kind',
    pg_temp.try(format('select public.request_shop_account_action_v1(%L, %L)', 'wipe', gen_random_uuid())),
    'ERR invalid_input');

  -- The owner asks; nothing is removed. A retry is the same request; a second
  -- open request is refused.
  perform pg_temp.expect('no request yet', pg_temp.try('select public.get_shop_account_request_v1()'), 'null');
  v_r := public.request_shop_account_action_v1('delete', v_key);
  perform pg_temp.expect('asked', v_r ->> 'status', 'pending');
  perform pg_temp.expect('asked once', v_r ->> 'replayed', 'false');
  perform pg_temp.expect('replayed',
    (public.request_shop_account_action_v1('delete', v_key)) ->> 'replayed', 'true');
  perform pg_temp.expect('same key, other kind',
    pg_temp.try(format('select public.request_shop_account_action_v1(%L, %L)', 'reset', v_key)),
    'ERR request_key_reused');
  perform pg_temp.expect('a second open request',
    pg_temp.try(format('select public.request_shop_account_action_v1(%L, %L)', 'reset', gen_random_uuid())),
    'ERR request_open');
  perform pg_temp.expect('nothing removed on asking',
    (select count(*)::text from public.financial_operations where shop_id = v_shop_a), '1');

  -- He cancels, asks again; the admin refuses with a reason he then sees.
  v_request := (v_r ->> 'id')::uuid;
  perform pg_temp.expect('cancelled',
    (public.cancel_shop_account_request_v1(v_request)) ->> 'status', 'cancelled');
  -- One transaction gives every request the same now(); in use each request is
  -- its own transaction. Age the earlier ones so «the latest» is the next one.
  update public.shop_account_requests set requested_at = requested_at - interval '2 minutes'
  where id = v_request;
  v_r := public.request_shop_account_action_v1('delete', gen_random_uuid());
  v_request := (v_r ->> 'id')::uuid;

  perform pg_temp.act_as(v_plain);
  perform pg_temp.expect('a stranger lists',
    pg_temp.try('select public.admin_list_shop_account_requests_v1()'), 'ERR forbidden');
  perform pg_temp.expect('a stranger refuses',
    pg_temp.try(format('select public.admin_reject_shop_account_request_v1(%L, %L)', v_request, 'ليس الآن')),
    'ERR forbidden');
  perform pg_temp.act_as(v_admin);
  perform pg_temp.expect('listed for the admin',
    (select count(*)::text from jsonb_array_elements(public.admin_list_shop_account_requests_v1() -> 'rows') as row
     where row ->> 'id' = v_request::text and row ->> 'kind' = 'delete' and row ->> 'shop_id' = v_shop_a::text), '1');
  perform pg_temp.expect('a short reason',
    pg_temp.try(format('select public.admin_reject_shop_account_request_v1(%L, %L)', v_request, ' ا ')),
    'ERR invalid_reason');
  v_r := public.admin_reject_shop_account_request_v1(v_request, 'راجعني بالتليفون أولاً');
  perform pg_temp.expect('refused', v_r ->> 'status', 'rejected');
  perform pg_temp.expect('refusal recorded',
    (select count(*)::text from public.platform_admin_audit_events
     where action = 'shop_account_request_rejected' and actor_user_id = v_admin and target = v_shop_a::text), '1');
  perform pg_temp.act_as(v_owner_a);
  v_r := public.get_shop_account_request_v1();
  perform pg_temp.expect('he sees the reason', v_r ->> 'reject_reason', 'راجعني بالتليفون أولاً');
  perform pg_temp.expect('a refused request cannot be cancelled',
    pg_temp.try(format('select public.cancel_shop_account_request_v1(%L)', v_request)), 'ERR request_decided');
  update public.shop_account_requests set requested_at = requested_at - interval '1 minute'
  where id = v_request;

  -- He asks again; the admin approves (the Edge Function calls the executor
  -- after the password). A non-admin id is refused first.
  v_request := ((public.request_shop_account_action_v1('delete', gen_random_uuid())) ->> 'id')::uuid;
  perform pg_temp.expect('not an admin',
    pg_temp.try(format('select public.service_run_shop_account_request_v1(%L, %L)', v_request, v_plain)),
    'ERR forbidden');
  v_r := public.service_run_shop_account_request_v1(v_request, v_admin);
  perform pg_temp.expect('deletion ran', v_r ->> 'stage', 'media');
  perform pg_temp.expect('two media keys to remove',
    jsonb_array_length(v_r -> 'media_keys')::text, '2');
  perform pg_temp.expect('his sign-in removed',
    (select count(*)::text from auth.users where id in (v_owner_a, v_partner)), '0');
  -- Stopped before the media: running again only returns what is left.
  v_rerun := public.service_run_shop_account_request_v1(v_request, v_admin);
  perform pg_temp.expect('resumed', v_rerun ->> 'stage', 'media');
  perform pg_temp.expect('resumed with the keys', (v_rerun -> 'media_keys')::text, (v_r -> 'media_keys')::text);
  perform pg_temp.expect('finished',
    (public.service_finish_shop_account_request_v1(v_request)) ->> 'status', 'done');
  perform pg_temp.expect('finished twice',
    (public.service_finish_shop_account_request_v1(v_request)) ->> 'status', 'done');
  perform pg_temp.expect('nothing holds the shop id', pg_temp.mentions(v_shop_a), null);
  perform pg_temp.expect('nothing holds the owner id', pg_temp.mentions(v_owner_a), null);
  perform pg_temp.expect('deletion recorded',
    (select (details ->> 'shop_name') || '/' || (details ->> 'sign_ins_removed') || '/' || (details -> 'rows' ->> 'public.financial_operations')
     from public.platform_admin_audit_events
     where action = 'shop_deleted' and target = v_shop_a::text and actor_user_id = v_admin), 'محل تجريبي/2/1');
  -- His email registers again.
  perform pg_temp.expect('the email registers again',
    pg_temp.try(format('select to_jsonb(r.email) from public.begin_owner_registration(%L, %L, %L, %L, %L, %L) as r',
      gen_random_uuid(), 'مالك جديد', 'محل جديد', v_email_a, '0122' || lpad((random() * 9999999)::int::text, 7, '0'), 'EG-GZ')),
    to_jsonb(v_email_a)::text);

  -- The admin resets the other shop from the panel.
  v_period := (select starts_at::text || expires_at::text from public.shop_entitlements where shop_id = v_shop_b);
  v_request := public.service_open_admin_shop_account_request_v1(v_admin, v_shop_b, 'reset', v_key);
  perform pg_temp.expect('the same key is the same request',
    public.service_open_admin_shop_account_request_v1(v_admin, v_shop_b, 'reset', v_key)::text, v_request::text);
  perform pg_temp.expect('an unknown shop',
    pg_temp.try(format('select to_jsonb(public.service_open_admin_shop_account_request_v1(%L, %L, %L, %L))',
      v_admin, gen_random_uuid(), 'reset', gen_random_uuid())), 'ERR not_found');
  perform pg_temp.act_as(v_owner_b);
  perform pg_temp.expect('the owner cannot ask while it is open',
    pg_temp.try(format('select public.request_shop_account_action_v1(%L, %L)', 'delete', gen_random_uuid())),
    'ERR request_open');
  v_r := public.service_run_shop_account_request_v1(v_request, v_admin);
  perform pg_temp.expect('reset removes only the note image', jsonb_array_length(v_r -> 'media_keys')::text, '1');
  perform public.service_finish_shop_account_request_v1(v_request);
  perform pg_temp.expect('reset recorded',
    (select count(*)::text from public.platform_admin_audit_events
     where action = 'shop_reset' and target = v_shop_b::text and details ->> 'origin' = 'admin'), '1');
  -- As newly registered: the ledger is not opened; the shop, its owner, its
  -- period, its renamed payment method, logo and coins stay.
  perform pg_temp.act_as(v_owner_b);
  perform pg_temp.expect('ledger empty', public.get_daily_ledger_home_v2() ->> 'state', 'uninitialized');
  perform pg_temp.expect('no operations',
    (select count(*)::text from public.financial_operations where shop_id = v_shop_b), '0');
  perform pg_temp.expect('no balances',
    (select count(*)::text from public.journal_postings where shop_id = v_shop_b), '0');
  perform pg_temp.expect('owner kept', (pg_temp.owner_of(v_shop_b) = v_owner_b)::text, 'true');
  perform pg_temp.expect('period kept',
    (select starts_at::text || expires_at::text from public.shop_entitlements where shop_id = v_shop_b), v_period);
  -- The four payment methods stay, with their names; no other account does.
  perform pg_temp.expect('payment methods kept',
    (select count(*) filter (where account_kind = 'cash_method')::text || '/'
       || count(*) filter (where account_kind <> 'cash_method')::text
     from public.ledger_accounts where shop_id = v_shop_b), '4/0');
  perform pg_temp.expect('renamed method kept',
    (select display_label_ar from public.ledger_accounts
     where shop_id = v_shop_b and account_kind = 'cash_method' and method_code = 'cash'), 'خزنة المحل');
  perform pg_temp.expect('logo kept',
    (select count(*)::text from public.r2_media_objects where shop_id = v_shop_b and kind = 'invoice_logo'), '1');
  perform pg_temp.expect('coins kept',
    (select (count(*) > 0)::text from public.coin_types where shop_id = v_shop_b), 'true');
  perform pg_temp.expect('he sees the reset done',
    (public.get_shop_account_request_v1()) ->> 'status', 'done');
  -- The ledger opens again, with the kept method name.
  -- The executor ends with `set constraints all immediate`, which lasts for its
  -- transaction. In use the opening is its own request, with the journal
  -- checks deferred as declared; here it shares the test's one transaction.
  set constraints all deferred;
  v_r := public.confirm_opening_balances(gen_random_uuid(),
    '{"version":1,"cash":{"cash":"500","instant_transfer":"0","wallet":"0","card":"0"},"stock":[],"scrap":[]}'::jsonb);
  perform pg_temp.expect('opens again', v_r ->> 'ok', 'true');
  -- The test never commits, so run the deferred journal checks now.
  set constraints all immediate;
  perform pg_temp.expect('kept name after opening',
    (select display_label_ar from public.ledger_accounts
     where shop_id = v_shop_b and account_kind = 'cash_method' and method_code = 'cash'), 'خزنة المحل');

  -- «ahmed» is untouched.
  perform pg_temp.expect('another shop untouched', pg_temp.rows_of(v_ahmed)::text, v_ahmed_rows::text);
  -- Outside the executor the append-only rules hold.
  perform pg_temp.expect('no purge marker left',
    (select count(*)::text from private.active_shop_purges), '0');
  perform pg_temp.expect('append-only holds outside a purge',
    pg_temp.try(format('delete from public.financial_audit_events where shop_id = %L returning 1', v_ahmed)),
    case when exists (select 1 from public.financial_audit_events where shop_id = v_ahmed)
      then 'ERR audit_append_only' else 'null' end);

  raise exception 'RESULT ok: deleted and reset two made-up shops; «ahmed» rows % unchanged', v_ahmed_rows;
end;
$test$;
