-- Hosted check for the admin-panel requests A2.4 to A2.6 of the owner's notes
-- supplied on 2026-12-07 (ADR 0060; migration
-- 20261207140000_admin_dates_email_places).
--
-- Run the whole file as ONE statement batch against the development project.
-- It makes a throw-away platform admin and a throw-away ordinary user, changes
-- the subscription dates of the development test shop «ahmed», and ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back. A failed
-- expectation arrives as `FAIL …`. No figure of any other shop is printed.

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

create function pg_temp.user() returns uuid language plpgsql as $fn$
declare v_user uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (v_user, '00000000-0000-0000-0000-000000000000', 'authenticated',
    'authenticated', 'admin-test-' || v_user || '@example.test', now(), now());
  return v_user;
end;
$fn$;

do $test$
declare
  v_shop constant uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_admin uuid := pg_temp.user();
  v_plain uuid := pg_temp.user();
  v_owner uuid;
  v_key uuid := gen_random_uuid();
  v_starts timestamptz := date_trunc('second', now()) - interval '10 days';
  v_expires timestamptz := date_trunc('second', now()) + interval '33 days';
  v_old_expires timestamptz;
  v_r jsonb;
  v_t text;
  v_places jsonb;
  v_shops bigint;
  v_sum bigint;
begin
  insert into public.platform_admins (user_id, can_view_subscriber_contact)
  values (v_admin, true);
  select membership.user_id into v_owner from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner';
  select expires_at into v_old_expires from public.shop_entitlements where shop_id = v_shop;

  -- A non-admin is refused each of the three.
  perform pg_temp.act_as(v_plain);
  perform pg_temp.expect('dates, not an admin',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      v_shop, v_starts, v_expires, 'تمديد ثلاثة أيام', v_key)), 'ERR forbidden');
  perform pg_temp.expect('email, not an admin',
    pg_temp.try(format('select public.admin_get_subscriber_contact_v2(%L)', v_shop)),
    'ERR forbidden');
  perform pg_temp.expect('places, not an admin',
    pg_temp.try('select public.admin_get_place_figures_v1()'), 'ERR forbidden');
  -- The shop's own owner is not an admin either.
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('dates, the shop owner',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      v_shop, v_starts, v_expires, 'تمديد ثلاثة أيام', v_key)), 'ERR forbidden');

  perform pg_temp.act_as(v_admin);

  -- The dates: end before start, an empty reason, no key, an unknown shop.
  perform pg_temp.expect('end before start',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      v_shop, v_expires, v_starts, 'سبب', gen_random_uuid())), 'ERR invalid_dates');
  perform pg_temp.expect('end equal to start',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      v_shop, v_starts, v_starts, 'سبب', gen_random_uuid())), 'ERR invalid_dates');
  perform pg_temp.expect('a reason of spaces',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      v_shop, v_starts, v_expires, '   ', gen_random_uuid())), 'ERR invalid_reason');
  perform pg_temp.expect('no key',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, null)',
      v_shop, v_starts, v_expires, 'سبب')), 'ERR invalid_input');
  perform pg_temp.expect('an unknown shop',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      gen_random_uuid(), v_starts, v_expires, 'سبب', gen_random_uuid())), 'ERR not_found');

  -- The change is made, recorded with the old and the new dates, and seen by
  -- the shop's app.
  v_r := public.admin_set_subscription_dates_v1(v_shop, v_starts, v_expires,
    '  تمديد ثلاثة أيام  ', v_key);
  perform pg_temp.expect('changed', v_r ->> 'replayed', 'false');
  perform pg_temp.expect('the new end', (v_r ->> 'expires_at')::timestamptz::text, v_expires::text);
  perform pg_temp.expect('the old end', (v_r ->> 'previous_expires_at')::timestamptz::text,
    v_old_expires::text);
  perform pg_temp.expect('stored',
    (select (starts_at = v_starts and expires_at = v_expires)::text
     from public.shop_entitlements where shop_id = v_shop), 'true');
  perform pg_temp.expect('recorded once',
    (select count(*)::text from public.platform_admin_audit_events
     where action = 'subscription_dates_changed' and target = v_shop::text
       and actor_user_id = v_admin
       and details ->> 'reason' = 'تمديد ثلاثة أيام'
       and (details ->> 'previous_expires_at')::timestamptz is not distinct from v_old_expires
       and (details ->> 'expires_at')::timestamptz = v_expires), '1');
  perform pg_temp.act_as(v_owner);
  perform pg_temp.expect('the shop''s app sees it',
    (select (subscription_expires_at = v_expires and entitlement_status = 'active')::text
     from public.list_my_shop_accounts() where shop_id = v_shop), 'true');
  perform pg_temp.act_as(v_admin);

  -- A retry returns the first change; the same key with other dates is refused.
  v_r := public.admin_set_subscription_dates_v1(v_shop, v_starts, v_expires,
    'تمديد ثلاثة أيام', v_key);
  perform pg_temp.expect('replayed', v_r ->> 'replayed', 'true');
  perform pg_temp.expect('still recorded once',
    (select count(*)::text from public.platform_admin_audit_events
     where details ->> 'request_key' = v_key::text), '1');
  perform pg_temp.expect('the key with other dates',
    pg_temp.try(format('select public.admin_set_subscription_dates_v1(%L, %L, %L, %L, %L)',
      v_shop, v_starts, v_expires + interval '1 day', 'تمديد ثلاثة أيام', v_key)),
    'ERR request_key_reused');

  -- The admin audit log shows it under «subscription» with its shop.
  v_r := public.admin_list_audit_events_v1('subscription', null, null, 5);
  perform pg_temp.expect('in the audit log',
    (v_r -> 'rows' -> 0 ->> 'action') || ' ' || (v_r -> 'rows' -> 0 ->> 'shop_id'),
    'subscription_dates_changed ' || v_shop);
  perform pg_temp.expect('other families still read',
    (pg_temp.try('select public.admin_list_audit_events_v1(''codes'', null, null, 5)') like 'ERR%')::text,
    'false');

  -- The email with the phone, and the reveal is recorded.
  v_r := public.admin_get_subscriber_contact_v2(v_shop);
  perform pg_temp.expect('email key', (v_r ? 'email')::text, 'true');
  perform pg_temp.expect('email is the shop''s',
    v_r ->> 'email', (select nullif(btrim(email), '') from public.shops where id = v_shop));
  perform pg_temp.expect('v1 fields kept',
    (v_r ?& array['shop_id', 'phone', 'country_code', 'location_display_ar'])::text, 'true');
  perform pg_temp.expect('the reveal is recorded',
    (select count(*)::text from public.admin_subscriber_contact_reveals
     where shop_id = v_shop and admin_user_id = v_admin), '1');
  perform pg_temp.expect('v1 has no email',
    (public.admin_get_subscriber_contact_v1(v_shop) ? 'email')::text, 'false');
  -- Without the contact permission the email is refused like the phone.
  update public.platform_admins set can_view_subscriber_contact = false where user_id = v_admin;
  perform pg_temp.expect('email without the permission',
    pg_temp.try(format('select public.admin_get_subscriber_contact_v2(%L)', v_shop)),
    'ERR forbidden');

  -- The place figures: the forms of a governorate are one list.
  perform pg_temp.expect('ISO form', private.shop_governorate_code('EG-GZ', null), 'EG-GZ');
  perform pg_temp.expect('colon form', private.shop_governorate_code('EG:giza', null), 'EG-GZ');
  perform pg_temp.expect('colon form, spelled otherwise',
    private.shop_governorate_code('EG:Kafr El-Sheikh', null), 'EG-KFS');
  perform pg_temp.expect('Arabic name', private.shop_governorate_code('EG:البحيرة', null), 'EG-BH');
  perform pg_temp.expect('Arabic name in the region',
    private.shop_governorate_code(null, 'الإسكندرية'), 'EG-ALX');
  perform pg_temp.expect('unmatched', private.shop_governorate_code('EG:منطقة غير معروفة', null), null);

  -- Every shop is counted once: the governorates, the unmatched, the other
  -- countries and the unknown add up to the number of shops.
  v_places := public.admin_get_place_figures_v1();
  select count(*) into v_shops from public.shops;
  perform pg_temp.expect('total', v_places ->> 'total', v_shops::text);
  v_sum := (select coalesce(sum((value ->> 'shops')::bigint), 0) from jsonb_array_elements(v_places -> 'egypt'))
    + (v_places ->> 'egypt_unmatched')::bigint;
  perform pg_temp.expect('Egypt adds up', v_sum::text, v_places ->> 'egypt_total');
  v_sum := v_sum
    + (select coalesce(sum((value ->> 'shops')::bigint), 0) from jsonb_array_elements(v_places -> 'countries'))
    + (v_places ->> 'country_unknown')::bigint;
  perform pg_temp.expect('all add up', v_sum::text, v_shops::text);
  perform pg_temp.expect('no Egypt among the other countries',
    (select count(*)::text from jsonb_array_elements(v_places -> 'countries')
     where value ->> 'country_code' = 'EG'), '0');
  perform pg_temp.expect('no governorate with zero',
    (select count(*)::text from jsonb_array_elements(v_places -> 'egypt')
     where (value ->> 'shops')::bigint = 0), '0');

  raise exception 'RESULT ok: dates refused to a non-admin and the shop owner; end before start, empty reason, no key and unknown shop refused; changed, recorded with old and new and the reason, seen by the shop''s app; a retry replays and another change under the key is refused; in the admin log under subscription with its shop; email shown with the phone, reveal recorded, v1 unchanged, refused without the permission; four forms of a governorate read as one; every shop counted once (% shops)', v_shops;
end;
$test$;
