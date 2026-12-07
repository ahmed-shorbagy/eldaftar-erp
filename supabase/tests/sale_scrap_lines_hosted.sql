-- Hosted check for «كسر» in a sale, the owner's note B1 supplied on
-- 2026-12-07 (ADR 0058 decision 16; migration 20261207120000_sale_scrap_lines).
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

-- Runs p_sql; answers its result, or the error. The scrap setting is cleared
-- after a failure, as the end of the request would clear it.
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
  perform set_config('eldaftar.sale_scrap_lines', '', true);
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

create function pg_temp.cash(p_shop uuid) returns bigint language sql as $fn$
  select coalesce(sum(amount), 0)::bigint from public.ledger_account_balances
  where shop_id = p_shop and account_kind = 'cash_method' and method_code = 'cash';
$fn$;

create function pg_temp.sale(p_ring_mg text, p_scrap_mg text, p_total text) returns jsonb
language sql as $fn$
  select jsonb_build_object('version', 1, 'kind', 'sale', 'total_piastres', p_total,
    'tenders', jsonb_build_array(jsonb_build_object('method', 'cash', 'piastres', p_total)),
    'items', jsonb_build_array(
      jsonb_build_object('category', 'worked_jewelry', 'karat', 21, 'milligrams', p_ring_mg,
        'count', '1', 'item_name', 'خواتم', 'line_price_piastres', null),
      jsonb_build_object('category', 'scrap', 'karat', 21, 'milligrams', p_scrap_mg,
        'count', null, 'item_name', 'كسر عيار 21', 'line_price_piastres', null)),
    'description', '', 'customer_name', '', 'customer_phone', '', 'note', '');
$fn$;

do $test$
declare
  v_shop constant uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_employee uuid;
  v_r jsonb;
  v_t text;
  v_sale uuid;
  v_key uuid := gen_random_uuid();
  v_review jsonb;
  v_scrap0 bigint;
  v_ring0 bigint;
  v_count0 bigint;
  v_cash0 bigint;
  v_day jsonb;
begin
  select membership.user_id into v_owner from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner';
  perform pg_temp.act_as(v_owner);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21);
  v_ring0 := pg_temp.balance(v_shop, 'saleable_metal', 'worked_jewelry', 21);
  v_count0 := pg_temp.balance(v_shop, 'saleable_count', 'worked_jewelry', 21);
  v_cash0 := pg_temp.cash(v_shop);

  -- Installed builds: every command they call still refuses scrap in a sale.
  perform pg_temp.expect('the first sale command refuses scrap',
    pg_temp.try(format('select public.post_daily_ledger_trade(gen_random_uuid(), %L::jsonb)',
      pg_temp.sale('5000', '3000', '800000'))), 'ERR invalid_input');
  perform pg_temp.expect('the new command takes only a sale',
    pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
      jsonb_set(pg_temp.sale('5000', '3000', '800000'), '{kind}', '"scrap_sale"'))),
    'ERR invalid_input');

  -- A ring of 5.00 g and 3.00 g of scrap 21 in one sale, for 8,000.
  v_t := pg_temp.try(format('select public.post_daily_ledger_trade_v3(%L::uuid, %L::jsonb)',
    v_key, pg_temp.sale('5000', '3000', '800000')));
  if v_t like 'ERR%' then raise exception 'FAIL the sale with scrap: %', v_t; end if;
  v_sale := (v_t::jsonb ->> 'operation_id')::uuid;
  perform pg_temp.expect('the setting is off after the command',
    coalesce(current_setting('eldaftar.sale_scrap_lines', true), ''), '');
  perform pg_temp.expect('one operation of kind sale',
    (select kind from public.financial_operations where id = v_sale), 'sale');
  perform pg_temp.expect('scrap 21 loses 3.00 g once',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) - v_scrap0)::text, '-3000');
  perform pg_temp.expect('the rings lose 5.00 g once',
    (pg_temp.balance(v_shop, 'saleable_metal', 'worked_jewelry', 21) - v_ring0)::text, '-5000');
  perform pg_temp.expect('and one piece',
    (pg_temp.balance(v_shop, 'saleable_count', 'worked_jewelry', 21) - v_count0)::text, '-1');
  perform pg_temp.expect('the cash gains 8,000 once',
    (pg_temp.cash(v_shop) - v_cash0)::text, '800000');
  perform private.assert_shop_lots(v_shop);
  perform pg_temp.expect('a retry is the same sale',
    pg_temp.try(format('select public.post_daily_ledger_trade_v3(%L::uuid, %L::jsonb)',
      v_key, pg_temp.sale('5000', '3000', '800000')))::jsonb ->> 'operation_id', v_sale::text);
  perform pg_temp.expect('the same key with another sale is refused',
    pg_temp.try(format('select public.post_daily_ledger_trade_v3(%L::uuid, %L::jsonb)',
      v_key, pg_temp.sale('5000', '2000', '800000'))), 'ERR payload_mismatch');
  perform pg_temp.expect('a retry moved nothing',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) - v_scrap0)::text, '-3000');
  perform pg_temp.expect('after the setting, the first command still refuses',
    pg_temp.try(format('select public.post_daily_ledger_trade(gen_random_uuid(), %L::jsonb)',
      pg_temp.sale('5000', '3000', '800000'))), 'ERR invalid_input');

  -- The reads of installed builds hold the day: the operation and the day.
  perform pg_temp.expect('the operation read keeps the scrap line',
    (public.get_daily_ledger_operation(v_sale) -> 'payload' -> 'items' -> 1 ->> 'category'), 'scrap');
  v_t := pg_temp.try('select public.get_daily_ledger_v2()');
  if v_t like 'ERR%' then raise exception 'FAIL the day read: %', v_t; end if;
  v_t := pg_temp.try('select public.get_daily_ledger()');
  if v_t like 'ERR%' then raise exception 'FAIL the first day read: %', v_t; end if;
  v_t := pg_temp.try('select public.get_daily_ledger_home_v2()');
  if v_t like 'ERR%' then raise exception 'FAIL the home read: %', v_t; end if;

  -- An employee with the sale grant may sell scrap this way.
  v_employee := gen_random_uuid();
  insert into auth.users (id, instance_id, aud, role, phone, raw_user_meta_data, created_at, updated_at)
  values (v_employee, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    '2019' || lpad((floor(random() * 1e8))::bigint::text, 8, '0'),
    jsonb_build_object('display_name', 'موظف اختبار'), now(), now());
  insert into public.shop_memberships (shop_id, user_id, role) values (v_shop, v_employee, 'employee');
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('an employee without the sale grant is refused',
    pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
      pg_temp.sale('1000', '1000', '200000'))), 'ERR forbidden');
  perform pg_temp.act_as(v_owner);
  perform public.set_shop_staff_grants_v1(gen_random_uuid(), v_employee, array['sale']);
  perform pg_temp.act_as(v_employee);
  v_t := pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
    pg_temp.sale('1000', '1000', '200000')));
  if v_t like 'ERR%' then raise exception 'FAIL an employee''s sale with scrap: %', v_t; end if;
  perform pg_temp.act_as(v_owner);
  v_scrap0 := v_scrap0 - 1000;
  v_ring0 := v_ring0 - 1000;
  v_count0 := v_count0 - 1;
  v_cash0 := v_cash0 + 200000;

  -- Edit: the old review refuses; the new one takes 2.00 g of scrap instead.
  perform pg_temp.expect('the old edit refuses a sale with scrap',
    pg_temp.try(format('select public.review_ledger_trade_change_v1(%L::uuid, ''edit'', %L::jsonb)',
      v_sale, pg_temp.sale('5000', '2000', '700000'))), 'ERR invalid_input');
  v_review := public.review_ledger_trade_change_v2(v_sale, 'edit', pg_temp.sale('5000', '2000', '700000'));
  perform pg_temp.expect('the setting is off after the review',
    coalesce(current_setting('eldaftar.sale_scrap_lines', true), ''), '');
  v_r := public.post_ledger_trade_change_v2(gen_random_uuid(), v_sale, 'edit',
    pg_temp.sale('5000', '2000', '700000'),
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  perform pg_temp.expect('the edit is accepted', v_r ->> 'ok', 'true');
  v_sale := coalesce((v_r ->> 'replacement_operation_id')::uuid, v_sale);
  perform pg_temp.expect('after the edit scrap 21 is 2.00 g down',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) - v_scrap0)::text, '-2000');
  perform pg_temp.expect('and the cash 7,000 up',
    (pg_temp.cash(v_shop) - v_cash0)::text, '700000');
  perform private.assert_shop_lots(v_shop);

  -- A linked return of 1.00 g of the scrap line puts it back in scrap.
  v_day := public.get_daily_ledger_day_state();
  v_t := pg_temp.try(format('select public.post_linked_return_v1(gen_random_uuid(), %L::jsonb)',
    jsonb_build_object('version', 1, 'kind', 'sale_return', 'original_operation_id', v_sale,
      'expected_day_id', v_day ->> 'business_day_id', 'expected_day_version', v_day ->> 'day_version',
      'note', '', 'items', jsonb_build_array(jsonb_build_object('item_index', '1',
        'milligrams', '1000', 'count', null)),
      'consideration_piastres', '100000',
      'tenders', jsonb_build_array(jsonb_build_object('method', 'cash', 'piastres', '100000')))));
  if v_t like 'ERR%' then raise exception 'FAIL the return of scrap: %', v_t; end if;
  perform pg_temp.expect('the return puts 1.00 g back in scrap',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) - v_scrap0)::text, '-1000');
  perform pg_temp.expect('and pays 1,000 back',
    (pg_temp.cash(v_shop) - v_cash0)::text, '600000');
  perform private.assert_shop_lots(v_shop);

  -- A sale with a return cannot be deleted, as before.
  perform pg_temp.expect('a sale with a return is not deleted',
    pg_temp.try(format('select public.review_ledger_trade_change_v2(%L::uuid, ''delete'', null)', v_sale)),
    'ERR trade_has_followups');

  -- Delete a fresh one: the reversal puts the scrap and the cash back.
  v_t := pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
    pg_temp.sale('5000', '3000', '800000')));
  v_sale := (v_t::jsonb ->> 'operation_id')::uuid;
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21);
  v_cash0 := pg_temp.cash(v_shop);
  v_review := public.review_ledger_trade_change_v2(v_sale, 'delete', null);
  v_r := public.post_ledger_trade_change_v2(gen_random_uuid(), v_sale, 'delete', null,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  perform pg_temp.expect('the delete is accepted', v_r ->> 'ok', 'true');
  perform pg_temp.expect('a delete puts the 3.00 g back',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) - v_scrap0)::text, '3000');
  perform pg_temp.expect('and takes the 8,000 back',
    (pg_temp.cash(v_shop) - v_cash0)::text, '-800000');
  perform private.assert_shop_lots(v_shop);

  -- An installed build deletes through the v1 commands: the server computes
  -- the reversal, so the scrap comes back there too.
  v_t := pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
    pg_temp.sale('5000', '2000', '700000')));
  v_sale := (v_t::jsonb ->> 'operation_id')::uuid;
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21);
  v_review := public.review_ledger_trade_change_v1(v_sale, 'delete', null);
  v_r := public.post_ledger_trade_change_v1(gen_random_uuid(), v_sale, 'delete', null,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  perform pg_temp.expect('the v1 delete is accepted', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the v1 delete puts the 2.00 g back',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) - v_scrap0)::text, '2000');
  perform private.assert_shop_lots(v_shop);

  -- Scrap below zero: more than the shop holds is sold all the same.
  v_scrap0 := pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21);
  v_t := pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
    pg_temp.sale('1000', (greatest(v_scrap0, 0) + 5000)::text, '900000')));
  if v_t like 'ERR%' then raise exception 'FAIL scrap below zero: %', v_t; end if;
  perform pg_temp.expect('scrap 21 goes below zero',
    (pg_temp.balance(v_shop, 'scrap_metal', 'scrap', 21) < 0)::text, 'true');
  perform private.assert_shop_lots(v_shop);

  raise exception 'RESULT ok: a sale with scrap moves each balance once; retry and mismatch; older commands refuse; reads hold; employee; edit through v2 only; linked return puts scrap back; delete through v2 and v1; below zero';
end;
$test$;
