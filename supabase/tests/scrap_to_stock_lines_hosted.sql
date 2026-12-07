-- Hosted check for «تحويل الكسر إلى مخزون» by the shop's items, the owner's
-- note A1 supplied on 2026-12-07 (ADR 0058 decision 17; migration
-- 20261207120100_scrap_to_stock_lines).
--
-- Run the whole file as ONE statement batch against the development project.
-- It acts as the owner of the development test shop «ahmed» (it needs an
-- open day and the base bar items of 10 and 50 grams) and ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back. A failed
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

create function pg_temp.try(p_sql text) returns text language plpgsql as $fn$
declare v jsonb;
begin
  execute p_sql into v;
  perform pg_temp.flush();
  return coalesce(v::text, 'null');
exception when others then
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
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
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
end;
$fn$;

create function pg_temp.balance(p_shop uuid, p_kind text, p_category text, p_karat integer)
returns bigint language sql as $fn$
  select coalesce(sum(amount), 0)::bigint from public.ledger_account_balances
  where shop_id = p_shop and account_kind = p_kind and karat = p_karat
    and (p_category is null or category_code = p_category);
$fn$;

-- What the shop holds of one bar item, from its lots: weight/count.
create function pg_temp.held(p_shop uuid, p_item uuid) returns text language sql as $fn$
  select coalesce(sum(remaining.milligrams), 0)::text || '/' || coalesce(sum(remaining.piece_count), 0)::text
  from public.inventory_lots as lot
  cross join lateral private.lot_remaining(lot.id) as remaining
  where lot.shop_id = p_shop and lot.denomination_id = p_item;
$fn$;

create function pg_temp.move(p_lines jsonb, p_note text default '') returns jsonb
language sql as $fn$
  select jsonb_build_object('version', 2, 'kind', 'scrap_to_stock', 'category', 'bullion',
    'karat', 24, 'lines', p_lines, 'note', p_note,
    'expected_day_id', day.state ->> 'business_day_id',
    'expected_day_version', day.state ->> 'day_version')
  from (select public.get_daily_ledger_day_state() as state) as day;
$fn$;

create function pg_temp.line(p_item uuid, p_count integer, p_mg bigint) returns jsonb
language sql as $fn$
  select jsonb_build_object('item_id', p_item, 'count', p_count::text, 'milligrams', p_mg::text);
$fn$;

do $test$
declare
  v_shop constant uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_partner uuid;
  v_ten uuid;
  v_fifty uuid;
  v_key uuid := gen_random_uuid();
  v_payload jsonb;
  v_t text;
  v_op uuid;
  v_scrap0 bigint;
  v_bars0 bigint;
  v_count0 bigint;
  v_ten0 text;
  v_fifty0 text;
  v_read jsonb;
begin
  select membership.user_id into v_owner from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner';
  perform pg_temp.act_as(v_owner);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  select id into v_ten from public.bullion_denominations
  where shop_id = v_shop and active and nominal_milligrams = 10000 order by created_at limit 1;
  select id into v_fifty from public.bullion_denominations
  where shop_id = v_shop and active and nominal_milligrams = 50000 order by created_at limit 1;
  if v_ten is null or v_fifty is null then
    raise exception 'FAIL the test shop has no active bar items of 10 and 50 grams';
  end if;
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24);
  v_bars0 := pg_temp.balance(v_shop, 'saleable_metal', 'bullion', 24);
  v_count0 := pg_temp.balance(v_shop, 'saleable_count', 'bullion', 24);
  v_ten0 := pg_temp.held(v_shop, v_ten);
  v_fifty0 := pg_temp.held(v_shop, v_fifty);

  -- His example: 100 g of scrap 24 into two bars of 50.
  v_payload := pg_temp.move(jsonb_build_array(pg_temp.line(v_fifty, 2, 100000)));
  v_t := pg_temp.try(format('select public.post_scrap_to_stock_v2(%L::uuid, %L::jsonb)', v_key, v_payload));
  if v_t like 'ERR%' then raise exception 'FAIL 100 g into two of 50: %', v_t; end if;
  v_op := (v_t::jsonb ->> 'operation_id')::uuid;
  perform pg_temp.expect('scrap 24 loses 100.00 g',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24) - v_scrap0)::text, '-100000');
  perform pg_temp.expect('the bars gain 100.00 g',
    (pg_temp.balance(v_shop, 'saleable_metal', 'bullion', 24) - v_bars0)::text, '100000');
  perform pg_temp.expect('and two pieces',
    (pg_temp.balance(v_shop, 'saleable_count', 'bullion', 24) - v_count0)::text, '2');
  perform pg_temp.expect('the 50 g item holds two more',
    pg_temp.held(v_shop, v_fifty),
    ((split_part(v_fifty0, '/', 1)::bigint + 100000)::text || '/'
      || (split_part(v_fifty0, '/', 2)::bigint + 2)::text));
  perform private.assert_shop_lots(v_shop);
  perform pg_temp.expect('a retry is the same move',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(%L::uuid, %L::jsonb)', v_key, v_payload))::jsonb
      ->> 'operation_id', v_op::text);
  perform pg_temp.expect('the retry moved nothing',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24) - v_scrap0)::text, '-100000');
  perform pg_temp.expect('the same key with another move is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(%L::uuid, %L::jsonb)', v_key,
      pg_temp.move(jsonb_build_array(pg_temp.line(v_fifty, 1, 50000))))), 'ERR payload_mismatch');

  -- What installed builds read: the first command's fields, with the totals.
  v_read := public.get_daily_ledger_operation(v_op) -> 'payload';
  perform pg_temp.expect('the operation reads as one move of 100.00 g',
    v_read ->> 'milligrams' || '/' || (v_read ->> 'count') || '/' || (v_read ->> 'category'),
    '100000/2/bullion');
  perform pg_temp.expect('named by its item', v_read ->> 'item_name',
    (select label from public.bullion_denominations where id = v_fifty));
  v_t := pg_temp.try('select public.get_daily_ledger_v2()');
  if v_t like 'ERR%' then raise exception 'FAIL the day read: %', v_t; end if;
  v_t := pg_temp.try('select public.get_daily_ledger_home_v2()');
  if v_t like 'ERR%' then raise exception 'FAIL the home read: %', v_t; end if;

  -- 100 g into one of 50 and five of 10, in one operation.
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24);
  v_ten0 := pg_temp.held(v_shop, v_ten);
  v_t := pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
    pg_temp.move(jsonb_build_array(pg_temp.line(v_fifty, 1, 50000), pg_temp.line(v_ten, 5, 50000)))));
  if v_t like 'ERR%' then raise exception 'FAIL 50 and five of 10: %', v_t; end if;
  v_op := (v_t::jsonb ->> 'operation_id')::uuid;
  perform pg_temp.expect('one operation for both lines',
    (select count(*)::text from public.financial_operations where id = v_op), '1');
  perform pg_temp.expect('scrap 24 loses 100.00 g once',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24) - v_scrap0)::text, '-100000');
  perform pg_temp.expect('the 10 g item holds five more',
    pg_temp.held(v_shop, v_ten),
    ((split_part(v_ten0, '/', 1)::bigint + 50000)::text || '/'
      || (split_part(v_ten0, '/', 2)::bigint + 5)::text));
  perform pg_temp.expect('the operation is named «سبائك»',
    public.get_daily_ledger_operation(v_op) -> 'payload' ->> 'item_name', 'سبائك');
  perform private.assert_shop_lots(v_shop);

  -- More than the scrap holds: taken below zero, as «بيع كسر» (ADR 0051).
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24);
  v_t := pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
    pg_temp.move(jsonb_build_array(pg_temp.line(v_fifty,
      (greatest(v_scrap0, 0) / 50000 + 2)::integer,
      (greatest(v_scrap0, 0) / 50000 + 2) * 50000)))));
  if v_t like 'ERR%' then raise exception 'FAIL more than the scrap holds: %', v_t; end if;
  perform pg_temp.expect('scrap 24 goes below zero',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 24) < 0)::text, 'true');
  perform private.assert_shop_lots(v_shop);

  -- Refusals.
  perform pg_temp.expect('a weight he was not shown is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      pg_temp.move(jsonb_build_array(pg_temp.line(v_fifty, 2, 99000))))), 'ERR item_changed');
  perform pg_temp.expect('the same item twice is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      pg_temp.move(jsonb_build_array(pg_temp.line(v_ten, 1, 10000), pg_temp.line(v_ten, 1, 10000))))),
    'ERR invalid_input');
  perform pg_temp.expect('an item of another shop is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      pg_temp.move(jsonb_build_array(pg_temp.line(gen_random_uuid(), 1, 10000))))),
    'ERR item_unavailable');
  perform pg_temp.expect('a count of zero is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      pg_temp.move(jsonb_build_array(pg_temp.line(v_ten, 0, 0))))), 'ERR invalid_input');
  perform pg_temp.expect('a stale day is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      jsonb_set(pg_temp.move(jsonb_build_array(pg_temp.line(v_ten, 1, 10000))),
        '{expected_day_version}', '"1"'))), 'ERR stale_day');
  perform pg_temp.expect('jewelry is not a target here',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      jsonb_set(pg_temp.move(jsonb_build_array(pg_temp.line(v_ten, 1, 10000))),
        '{category}', '"worked_jewelry"'))), 'ERR invalid_input');

  -- A partner without «inventory» is refused; the first command is unchanged.
  v_partner := gen_random_uuid();
  insert into auth.users (id, instance_id, aud, role, phone, raw_user_meta_data, created_at, updated_at)
  values (v_partner, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    '2019' || lpad((floor(random() * 1e8))::bigint::text, 8, '0'),
    jsonb_build_object('display_name', 'شريك اختبار'), now(), now());
  insert into public.shop_memberships (shop_id, user_id, role) values (v_shop, v_partner, 'partner');
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_partner, array['sale']);
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner without «inventory» is refused',
    pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
      pg_temp.move(jsonb_build_array(pg_temp.line(v_ten, 1, 10000))))), 'ERR forbidden');
  perform pg_temp.act_as(v_owner);
  v_t := pg_temp.try(format('select public.post_daily_ledger_scrap_to_stock(gen_random_uuid(), %L::jsonb)',
    jsonb_build_object('version', 1, 'kind', 'scrap_to_stock', 'category', 'bullion', 'karat', 24,
      'milligrams', '10000', 'count', '1', 'item_name', 'سبائك', 'note', '')));
  if v_t like 'ERR%' then raise exception 'FAIL the first command: %', v_t; end if;
  perform private.assert_shop_lots(v_shop);

  raise exception 'RESULT ok: 100 g into two of 50 and into 50 and five of 10, one operation each; lots by item; retry and mismatch; read by installed builds; below zero; item_changed, duplicate, foreign item, zero, stale day, jewelry; partner without the grant; first command unchanged';
end;
$test$;
