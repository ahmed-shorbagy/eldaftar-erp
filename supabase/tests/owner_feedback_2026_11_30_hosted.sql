-- Hosted check for the owner's notes of 2026-11-30 (ADR 0057; migration
-- 20261201100000_customer_names_any_script).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It acts as the owner of the
-- development test shop «ahmed» (it needs an open day) and ends with
-- `raise exception 'RESULT ok …'`, so every change rolls back and the result
-- arrives in the error text. A failed expectation arrives as `FAIL …`.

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

-- A sale from the daily ledger to a customer with this name and phone.
create function pg_temp.sale(p_name text, p_phone text)
returns uuid language plpgsql as $fn$
declare v_r jsonb;
begin
  v_r := public.post_daily_ledger_trade(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'sale', 'total_piastres', '1000',
    'tenders', '[{"method":"cash","piastres":"1000"}]'::jsonb,
    'items', jsonb_build_array(jsonb_build_object('category', 'worked_jewelry',
      'karat', 21, 'milligrams', '500', 'count', '1', 'item_name', 'خواتم',
      'line_price_piastres', null)),
    'description', '', 'customer_name', p_name, 'customer_phone', p_phone, 'note', ''));
  perform pg_temp.flush();
  return (v_r ->> 'operation_id')::uuid;
end;
$fn$;

-- The customer card as the list sends it, found by phone.
create function pg_temp.card(p_phone text, p_filter text default 'active')
returns jsonb language sql as $fn$
  select public.get_customer_list_v3(
    p_query => p_phone, p_sort => 'name', p_filter => p_filter,
    p_limit => 20, p_cursor => null
  ) #> '{items,0}';
$fn$;

create function pg_temp.headers(p_names boolean) returns void language sql as $fn$
  select set_config('request.headers', case when p_names
    then '{"x-eldafttar-signed-balances":"1","x-eldafttar-customer-names":"1"}'
    else '{"x-eldafttar-signed-balances":"1"}' end, true);
$fn$;

do $check$
declare
  v_shop uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_card jsonb;
  v_id uuid;
  v_r jsonb;
begin
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform pg_temp.headers(true);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  if exists (
    select 1 from public.customer_phones as phone
    where phone.shop_id = v_shop
      and phone.normalized_number in ('+201299990001', '+201299990002')
  ) then
    raise exception 'FAIL the test phones are already in the shop';
  end if;

  -- 1. «اسم العميل مش بيبان فوق الرقم»: the name typed on the sale, in
  -- Latin letters, is the name of the customer's file.
  perform pg_temp.sale('Nour', '01299990001');
  v_card := pg_temp.card('01299990001');
  perform pg_temp.expect('a Latin name is kept', v_card ->> 'display_name', 'Nour');
  perform pg_temp.expect('the number is under it',
    v_card #>> '{phones,0,normalized}', '+201299990001');

  -- 2. A build released before this change still opens the list.
  perform pg_temp.headers(false);
  perform pg_temp.expect('an older build reads the name with a prefix',
    pg_temp.card('01299990001') ->> 'display_name', 'عميل Nour');
  perform pg_temp.headers(true);

  -- 3. A sale with no name keeps the placeholder until a sale has one.
  perform pg_temp.sale('', '01299990002');
  perform pg_temp.expect('no name gives the placeholder',
    pg_temp.card('01299990002') ->> 'display_name', 'عميل 01299990002');
  perform pg_temp.sale('Mona', '01299990002');
  v_card := pg_temp.card('01299990002');
  v_id := (v_card ->> 'customer_id')::uuid;
  perform pg_temp.expect('the next named sale names the file',
    v_card ->> 'display_name', 'Mona');
  perform pg_temp.sale('Sara', '01299990002');
  perform pg_temp.expect('a named file is not renamed by a later sale',
    pg_temp.card('01299990002') ->> 'display_name', 'Mona');
  perform pg_temp.expect('the rename is in the history once',
    (select count(*)::text from public.customer_events as event
      where event.shop_id = v_shop and event.customer_id = v_id
        and event.event_type = 'edited' and event.payload ->> 'source' = 'auto'
        and event.payload #>> '{before,display_name}' = 'عميل 01299990002'), '1');

  -- 4. A file typed by hand accepts the same names and still needs a letter.
  v_r := public.post_customer_create_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'customer_create', 'display_name', 'Latin Name',
    'phones', '[]'::jsonb, 'is_vip', false, 'has_open_request', false));
  perform pg_temp.expect('a hand-typed Latin name is saved',
    v_r ->> 'display_name', 'Latin Name');
  perform pg_temp.expect('digits alone are not a name',
    pg_temp.refused(format(
      'select public.post_customer_create_v1(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('version', 1, 'kind', 'customer_create',
        'display_name', '0100 200', 'phones', '[]'::jsonb,
        'is_vip', false, 'has_open_request', false))), 'invalid_name');

  -- 5. The card's pill: one command registers the customer in the WhatsApp
  -- group, and the «جروب الواتساب» filter lists him.
  v_card := pg_temp.card('01299990001');
  v_id := (v_card ->> 'customer_id')::uuid;
  perform pg_temp.expect('not in the group at first',
    v_card ->> 'in_whatsapp_group', 'false');
  perform pg_temp.expect('the filter does not list him yet',
    (pg_temp.card('01299990001', 'whatsapp_group') is null)::text, 'true');
  v_r := public.post_customer_status_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'customer_status', 'customer_id', v_id,
    'expected_version', v_card ->> 'record_version',
    'is_vip', (v_card ->> 'is_vip')::boolean,
    'has_open_request', (v_card ->> 'has_open_request')::boolean,
    'in_whatsapp_group', true));
  perform pg_temp.expect('the receipt says he is registered',
    v_r ->> 'in_whatsapp_group', 'true');
  v_card := pg_temp.card('01299990001', 'whatsapp_group');
  perform pg_temp.expect('the filter lists him', v_card ->> 'display_name', 'Nour');
  v_r := public.post_customer_status_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'customer_status', 'customer_id', v_id,
    'expected_version', v_card ->> 'record_version',
    'is_vip', false, 'has_open_request', false, 'in_whatsapp_group', false));
  perform pg_temp.expect('a second tap takes him out',
    (pg_temp.card('01299990001', 'whatsapp_group') is null)::text, 'true');

  -- 6. Someone outside the shop changes nothing.
  perform set_config('request.jwt.claims',
    json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
  perform pg_temp.expect('a stranger does not switch the pill',
    pg_temp.refused(format(
      'select public.post_customer_status_v1(gen_random_uuid(), %L::jsonb)',
      jsonb_build_object('version', 1, 'kind', 'customer_status',
        'customer_id', v_id, 'expected_version', '99', 'is_vip', false,
        'has_open_request', false, 'in_whatsapp_group', true))), 'forbidden');

  raise exception 'RESULT ok: a Latin name is kept and read by older builds; a placeholder takes the next name once; hand-typed names; the WhatsApp-group pill and its filter; access';
end;
$check$;
