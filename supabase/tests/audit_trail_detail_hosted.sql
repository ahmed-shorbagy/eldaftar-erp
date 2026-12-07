-- Hosted check for the detail line of «سجل العمليات», the owner's note B3.1
-- supplied on 2026-12-07 (ADR 0058 decision 19; migration
-- 20261207130000_audit_trail_detail, and 20261207130100_audit_trail_opening_detail
-- for the opening line).
--
-- Run the whole file as ONE statement batch against the development project.
-- It acts as the owner of the development test shop «ahmed» (it needs an
-- open day), makes known operations, reads them back through
-- `list_shop_audit_trail_v2`, and ends with `raise exception 'RESULT ok …'`,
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

create function pg_temp.member(p_shop uuid, p_role text) returns uuid
language plpgsql as $fn$
declare v_user uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, phone, raw_user_meta_data,
    created_at, updated_at)
  values (v_user, '00000000-0000-0000-0000-000000000000', 'authenticated',
    'authenticated', '2019' || lpad((floor(random() * 1e8))::bigint::text, 8, '0'),
    jsonb_build_object('display_name', 'عضو اختبار'), now(), now());
  insert into public.shop_memberships (shop_id, user_id, role)
  values (p_shop, v_user, p_role);
  return v_user;
end;
$fn$;

-- A sale of a ring and scrap 21 with a made-up customer, phone and note,
-- none of which may reach the detail.
create function pg_temp.sale(p_scrap_mg text, p_total text) returns jsonb
language sql as $fn$
  select jsonb_build_object('version', 1, 'kind', 'sale', 'total_piastres', p_total,
    'tenders', jsonb_build_array(jsonb_build_object('method', 'cash', 'piastres', p_total)),
    'items', jsonb_build_array(
      jsonb_build_object('category', 'worked_jewelry', 'karat', 21, 'milligrams', '5000',
        'count', '1', 'item_name', 'خواتم', 'line_price_piastres', null),
      jsonb_build_object('category', 'scrap', 'karat', 21, 'milligrams', p_scrap_mg,
        'count', null, 'item_name', 'كسر عيار 21', 'line_price_piastres', null)),
    'description', 'وصف اختبار خاص', 'customer_name', 'عميل اختبار خاص',
    'customer_phone', '01099999999', 'note', 'ملاحظة اختبار خاصة');
$fn$;

-- The detail of the entry of p_action on p_operation, read through v2.
create function pg_temp.detail(p_operation uuid, p_action text) returns text
language sql as $fn$
  select entry.value ->> 'detail'
  from jsonb_array_elements(
    public.list_shop_audit_trail_v2(null, null, null, 50) -> 'entries') as entry(value)
  where entry.value ->> 'operation_id' = p_operation::text
    and entry.value ->> 'action' = p_action;
$fn$;

do $test$
declare
  v_shop constant uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_partner uuid;
  v_employee uuid;
  v_cash text;
  v_card text;
  v_t text;
  v_sale uuid;
  v_op uuid;
  v_review jsonb;
  v_r jsonb;
  v_fifty uuid;
  v_fifty_label text;
  v_state jsonb;
  v_v1 jsonb;
  v_v2 jsonb;
  v_detail text;
  v_all text;
begin
  select membership.user_id into v_owner from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner';
  perform pg_temp.act_as(v_owner);
  if public.get_daily_ledger_day_state() ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  v_cash := private.cash_method_label(v_shop, 'cash');
  v_card := private.cash_method_label(v_shop, 'card');

  -- The formats: two decimals, grouped money, pieces in Arabic.
  perform pg_temp.expect('grams', private.audit_trail_grams('24745'), '24.75 جم');
  perform pg_temp.expect('grams round half away from zero',
    private.audit_trail_grams('1005'), '1.01 جم');
  perform pg_temp.expect('a negative weight', private.audit_trail_grams('-3000'), '−3.00 جم');
  perform pg_temp.expect('pounds', private.audit_trail_pounds('120000050'), '1,200,000.50');
  perform pg_temp.expect('whole pounds', private.audit_trail_pounds('800000'), '8,000');
  perform pg_temp.expect('three pieces', private.audit_trail_pieces('3'), '3 قطع');
  perform pg_temp.expect('his example line',
    private.audit_trail_line('{"item_name":"سلاسل","karat":21,"milligrams":"24750","count":"3"}'),
    'سلاسل عيار 21 · 24.75 جم · 3 قطع');

  -- A sale: its lines, its total and how it was paid.
  v_t := pg_temp.try(format('select public.post_daily_ledger_trade_v3(gen_random_uuid(), %L::jsonb)',
    pg_temp.sale('3000', '800000')));
  if v_t like 'ERR%' then raise exception 'FAIL the sale: %', v_t; end if;
  v_sale := (v_t::jsonb ->> 'operation_id')::uuid;
  perform pg_temp.expect('the sale',
    pg_temp.detail(v_sale, 'sale_confirmed'),
    'خواتم عيار 21 · 5.00 جم · قطعة، كسر عيار 21 · 3.00 جم · الإجمالي 8,000 · '
      || v_cash || ' 8,000');

  -- An edit: what it was and what it became.
  v_review := public.review_ledger_trade_change_v2(v_sale, 'edit', pg_temp.sale('2000', '700000'));
  v_r := public.post_ledger_trade_change_v2(gen_random_uuid(), v_sale, 'edit',
    pg_temp.sale('2000', '700000'),
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  perform pg_temp.expect('the edit', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the edit says what it was and what it became',
    pg_temp.detail(v_sale, 'trade_edited'),
    'كان: خواتم عيار 21 · 5.00 جم · قطعة، كسر عيار 21 · 3.00 جم · الإجمالي 8,000 · '
      || v_cash || ' 8,000 · وصار: خواتم عيار 21 · 5.00 جم · قطعة، كسر عيار 21 · 2.00 جم'
      || ' · الإجمالي 7,000 · ' || v_cash || ' 7,000');

  -- A transfer: both methods and the amount.
  v_t := pg_temp.try(format('select public.post_daily_ledger_cash_transfer(gen_random_uuid(), %L::jsonb)',
    '{"version":1,"kind":"cash_transfer","from_method":"cash","to_method":"card","amount_piastres":"100000","note":"ملاحظة اختبار خاصة"}'));
  if v_t like 'ERR%' then raise exception 'FAIL the transfer: %', v_t; end if;
  v_op := (v_t::jsonb ->> 'operation_id')::uuid;
  perform pg_temp.expect('the transfer', pg_temp.detail(v_op, 'cash_transfer_confirmed'),
    'من ' || v_cash || ' إلى ' || v_card || ' · 1,000');

  -- Scrap 24 into two bars of 50: the scrap and the items.
  select id, label into v_fifty, v_fifty_label from public.bullion_denominations
  where shop_id = v_shop and active and nominal_milligrams = 50000 order by created_at limit 1;
  if v_fifty is null then raise exception 'FAIL the test shop has no bar of 50 grams'; end if;
  v_state := public.get_daily_ledger_day_state();
  v_t := pg_temp.try(format('select public.post_scrap_to_stock_v2(gen_random_uuid(), %L::jsonb)',
    jsonb_build_object('version', 2, 'kind', 'scrap_to_stock', 'category', 'bullion', 'karat', 24,
      'lines', jsonb_build_array(jsonb_build_object('item_id', v_fifty, 'count', '2',
        'milligrams', '100000')),
      'note', '', 'expected_day_id', v_state ->> 'business_day_id',
      'expected_day_version', v_state ->> 'day_version')));
  if v_t like 'ERR%' then raise exception 'FAIL scrap to stock: %', v_t; end if;
  v_op := (v_t::jsonb ->> 'operation_id')::uuid;
  perform pg_temp.expect('scrap to stock', pg_temp.detail(v_op, 'scrap_to_stock_confirmed'),
    -- The karat is the move's, said once.
    'من كسر عيار 24 100.00 جم · إلى ' || v_fifty_label || ' · 100.00 جم · قطعتان');

  -- A daily note's text is never copied.
  select private.audit_trail_detail_v1(event.shop_id, event.action, event.operation_id, event.details)
    into v_detail
  from public.financial_audit_events as event
  where event.shop_id = v_shop and event.action like 'daily_note%' limit 1;
  perform pg_temp.expect('a daily note has no detail', v_detail, null);

  -- v2 is v1 plus the detail: the same entries, in the same order, and the
  -- same cursor.
  v_v1 := public.list_shop_audit_trail_v1(null, null, null, 5);
  v_v2 := public.list_shop_audit_trail_v2(null, null, null, 5);
  perform pg_temp.expect('the same entries',
    (select string_agg(value ->> 'id', ',' order by ordinality)
     from jsonb_array_elements(v_v1 -> 'entries') with ordinality),
    (select string_agg(value ->> 'id', ',' order by ordinality)
     from jsonb_array_elements(v_v2 -> 'entries') with ordinality));
  perform pg_temp.expect('v1 has no detail',
    (select count(*)::text from jsonb_array_elements(v_v1 -> 'entries') where value ? 'detail'), '0');
  perform pg_temp.expect('every v2 entry has a detail key',
    (select count(*)::text from jsonb_array_elements(v_v2 -> 'entries') where value ? 'detail'),
    jsonb_array_length(v_v2 -> 'entries')::text);
  perform pg_temp.expect('the same cursor',
    v_v1 ->> 'next_cursor_id', v_v2 ->> 'next_cursor_id');
  perform pg_temp.expect('the filter holds',
    (select count(*)::text from jsonb_array_elements(
      public.list_shop_audit_trail_v2('change', null, null, 50) -> 'entries')
     where value ->> 'action_family' <> 'change'), '0');

  -- «تخطي وتقفيل اليوم»: the close says the count was skipped.
  v_state := public.get_daily_ledger_day_state();
  v_r := public.close_daily_ledger_day_v4(gen_random_uuid(),
    (v_state ->> 'business_day_id')::uuid, (v_state ->> 'day_version')::bigint,
    '{"mode":"skip","counts":null,"below_zero":null,"task_id":null}');
  perform pg_temp.flush();
  perform pg_temp.expect('the skip', v_r ->> 'ok', 'true');
  perform pg_temp.expect('the close says it was skipped',
    pg_temp.detail((v_r ->> 'operation_id')::uuid, 'business_day_closed'),
    'قُفلت اليومية دون عدّ؛ بقيت الأرصدة كما هي');

  -- Nothing private in any detail of the shop.
  select string_agg(value ->> 'detail', ' | ') into v_all
  from jsonb_array_elements(public.list_shop_audit_trail_v2(null, null, null, 50) -> 'entries');
  if v_all like '%01099999999%' or v_all like '%عميل اختبار خاص%'
    or v_all like '%ملاحظة اختبار خاصة%' or v_all like '%وصف اختبار خاص%' then
    raise exception 'FAIL a detail copies a phone, a name, a note or a description';
  end if;
  if v_all ~ '01[0-9]{9}' then
    raise exception 'FAIL a detail holds something shaped like a phone number';
  end if;

  -- Access is v1's: a partner without the page and an employee are refused;
  -- a partner holding the page reads.
  v_partner := pg_temp.member(v_shop, 'partner');
  v_employee := pg_temp.member(v_shop, 'employee');
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner without the page',
    pg_temp.try('select public.list_shop_audit_trail_v2()'), 'ERR forbidden');
  perform pg_temp.act_as(v_employee);
  perform pg_temp.expect('an employee',
    pg_temp.try('select public.list_shop_audit_trail_v2()'), 'ERR forbidden');
  perform pg_temp.act_as(v_owner);
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  values (v_shop, v_partner, 'audit_trail', v_owner);
  perform pg_temp.act_as(v_partner);
  perform pg_temp.expect('a partner holding the page',
    ((public.list_shop_audit_trail_v2(null, null, null, 1) -> 'entries' -> 0) ? 'detail')::text,
    'true');

  -- An opening keeps no payload: its detail is read from its own journal
  -- postings (stock and scrap in grams, cash in pounds), and an opening with
  -- no postings (all zero) says nothing. Checked against every opening on the
  -- database without printing any figure.
  if exists (
    select 1
    from public.financial_audit_events as event
    cross join lateral (
      select
        sum(posting.amount) filter (where account.account_kind = 'saleable_metal') as stock,
        sum(posting.amount) filter (where account.account_kind = 'scrap_metal') as scrap,
        sum(posting.amount) filter (where account.account_kind = 'cash_method') as cash
      from public.journal_postings as posting
      join public.ledger_accounts as account
        on account.shop_id = posting.shop_id and account.id = posting.account_id
      where posting.shop_id = event.shop_id and posting.operation_id = event.operation_id
    ) as figures
    where event.action = 'opening_balances_confirmed'
      and private.audit_trail_detail_v1(event.shop_id, event.action,
        event.operation_id, event.details) is distinct from nullif(
        concat_ws(' · ',
          'مخزون ' || private.audit_trail_grams(figures.stock::text),
          'كسر ' || private.audit_trail_grams(figures.scrap::text),
          'نقدية ' || private.audit_trail_pounds(figures.cash::text)), '')
  ) then
    raise exception 'FAIL an opening detail does not match its journal postings';
  end if;

  raise exception 'RESULT ok: formats; a sale, an edit (was and became), a transfer, scrap into two bars, a skipped close; a daily note copies nothing; every opening matches its postings; v2 is v1 plus the detail with the same order, cursor and filter; nothing private; access as v1';
end;
$test$;
