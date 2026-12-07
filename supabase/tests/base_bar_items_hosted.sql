-- Hosted check for the base bar items up to 100 grams (owner note A10 of
-- 2026-12-07, ADR 0058, migration 20261207100000_base_bar_items_to_100).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back and the result
-- arrives in the error text. A failed expectation arrives as `FAIL …`.
--
-- It writes only to the development test shop «ahmed» (it needs an open day).
-- Other shops are only read.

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
  v_bars bigint[] := array[250, 500, 1000, 2500, 5000, 10000, 20000, 31100,
    50000, 100000]::bigint[];
  v_before integer;
  v_coins_before integer;
begin
  -- 1. Every shop holds a row for each of the ten weights, active or deleted.
  perform pg_temp.expect('shops missing a base bar', (
    select count(*)::text
    from public.shops as shop
    cross join unnest(v_bars) as bar(mg)
    where not exists (
      select 1 from public.bullion_denominations as item
      where item.shop_id = shop.id and item.nominal_milligrams = bar.mg)), '0');

  -- 2. A seeded bar carries the name the form shows.
  perform pg_temp.expect('the test shop''s new base bars', (
    select string_agg(label || '=' || nominal_milligrams, ',' order by nominal_milligrams)
    from public.bullion_denominations
    where shop_id = v_shop
      and nominal_milligrams in (2500, 5000, 10000, 20000, 31100, 50000, 100000)),
    '2.50 جرام=2500,5.00 جرام=5000,10.00 جرام=10000,20.00 جرام=20000,'
      || '31.10 جرام=31100,50.00 جرام=50000,100.00 جرام=100000');

  -- 3. He deletes the 50 in «الجرد الفوري»; seeding again adds nothing and the
  -- 50 stays deleted.
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform pg_temp.act_as(v_owner);
  v_state := public.get_daily_ledger_day_state();
  if v_state ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  perform public.save_inventory_item_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'inventory_item',
    'expected_day_id', v_state ->> 'business_day_id',
    'expected_day_version', v_state ->> 'day_version',
    'action', 'delete', 'item_kind', 'bullion',
    'name', '50.00 جرام', 'nominal_milligrams', null));
  perform pg_temp.expect('the 50 is deleted',
    (select active::text from public.bullion_denominations
      where shop_id = v_shop and nominal_milligrams = 50000), 'false');
  select count(*) into v_before
  from public.bullion_denominations where shop_id = v_shop;
  select count(*) into v_coins_before
  from public.coin_types where shop_id = v_shop;
  perform private.seed_base_piece_items(v_shop);
  perform pg_temp.expect('seeding again adds no bar',
    (select count(*)::text from public.bullion_denominations
      where shop_id = v_shop), v_before::text);
  perform pg_temp.expect('seeding again adds no coin',
    (select count(*)::text from public.coin_types
      where shop_id = v_shop), v_coins_before::text);
  perform pg_temp.expect('a deleted base bar stays deleted',
    (select active::text from public.bullion_denominations
      where shop_id = v_shop and nominal_milligrams = 50000), 'false');

  -- 4. A new shop gets the list through the trigger, which calls the function.
  perform pg_temp.expect('the new-shop trigger is on', (
    select tgenabled::text from pg_trigger
    where tgname = 'shops_seed_base_piece_items'
      and tgrelid = 'public.shops'::regclass), 'O');
  perform pg_temp.expect('the function lists the 100',
    (pg_get_functiondef('private.seed_base_piece_items(uuid)'::regprocedure)
      like '%100.00 جرام%')::text, 'true');
  perform pg_temp.expect('no client can call the seed', (
    select string_agg(role_name, ',')
    from unnest(array['anon', 'authenticated']) as role_name
    where has_function_privilege(role_name,
      'private.seed_base_piece_items(uuid)', 'execute')), null);

  raise exception 'RESULT ok: ten base bars in every shop, named as the form, a deleted one stays deleted, new shops seeded';
end;
$check$;
