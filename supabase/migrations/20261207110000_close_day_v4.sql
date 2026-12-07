-- «تقفيل اليومية», the owner's notes supplied on 2026-12-07 (ADR 0058,
-- decisions 10 to 14; plan M3).
--
-- A4 «يفرق 5 مللي فوق و5 مللي تحت عشان حسب الموازين … تتعمله تمام بس
--    متتغيرش من الجرد»: a typed weight within 0.05 g (50 mg) of the book,
--    above or below, is accepted; nothing moves, and the close records what
--    he typed beside the book figure. Per item and karat for items, per karat
--    for scrap. Counts of pieces and cash stay exact.
-- A5 «يوجد عيار 14 و22»: an item row may name karat 14 or 22 even when the
--    book holds nothing there; such a bucket is a book of zero.
-- A6 «المفروض يظهر الأنواع اللي أنا مدخلها»: bars and coins are counted by
--    item and compared item by item.
-- B7 «يدوس تخطي ومع قفل اليوم»: a close without a count. No comparison, no
--    balance moves, recorded as skipped with who and when.
--
-- New: `get_closing_book_v1()` (the bars and coins to count and the book by
-- item) and `close_daily_ledger_day_v4(key, day, version, close)`.
-- `close` is {mode, counts, below_zero, task_id}:
--   mode 'count': counts {cash, stock, scrap}, below_zero as
--     `get_closing_below_zero_v1` lists it now (empty lists when nothing is
--     below zero), task_id null or a member count task sent for review.
--   mode 'skip':  counts, below_zero and task_id null.
-- `task_id` names a count an employee sent that did not match (plan A7,
-- 20261207110100_member_closing_count): the owner or partner reviews it,
-- sends his own figures, and the task is closed with the day. The
-- comparison does not depend on who counted.
--
-- The older close commands (v1, v2, v3 and both staff closes) are not
-- touched: installed builds are answered as before.

begin;

-- Every item line of the shop's own stock, bars, coins and items, by item
-- name, category and karat (the naming of `private.closing_below_zero`).
create function private.closing_book_items(p_shop uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(jsonb_agg(jsonb_build_object(
      'item_name', line.item_name,
      'category', line.category_code,
      'karat', line.karat,
      'milligrams', line.milligrams::text,
      'count', line.piece_count::text
    ) order by line.category_code, line.karat, line.item_name), '[]'::jsonb)
  from (
    select coalesce(denomination.label, coin.label,
        private.canonical_jewelry_name(product.name)) as item_name,
      lot.category_code, lot.karat,
      coalesce(sum(movement.delta_milligrams), 0)::bigint as milligrams,
      coalesce(sum(movement.delta_count), 0)::bigint as piece_count
    from public.inventory_lots as lot
    join public.inventory_products as product
      on product.shop_id = lot.shop_id and product.id = lot.product_id
    left join public.bullion_denominations as denomination
      on denomination.shop_id = lot.shop_id and denomination.id = lot.denomination_id
    left join public.coin_types as coin
      on coin.shop_id = lot.shop_id and coin.id = lot.coin_type_id
    join public.inventory_lot_movements as movement
      on movement.shop_id = lot.shop_id and movement.lot_id = lot.id
    where lot.shop_id = p_shop and lot.stock_class = 'owned_available'
      and lot.category_code <> 'scrap'
    group by 1, 2, 3
  ) as line;
$fn$;

-- The count against the book, rule by rule. Returns {match, differences}:
-- `differences` are the weights accepted within the tolerance that are not
-- equal to the book, for the audit.
create function private.closing_counts_match_v4(
  p_counts jsonb, p_book jsonb, p_items jsonb, p_below jsonb
) returns jsonb
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  c_tolerance constant numeric := 50;
  v_row jsonb;
  v_key record;
  v_differences jsonb := '[]'::jsonb;
  v_book numeric;
  v_typed numeric;
  v_counted numeric;
  v_name text;
begin
  if jsonb_typeof(p_counts) is distinct from 'object'
    or p_counts - 'cash' - 'stock' - 'scrap' <> '{}'::jsonb
    or jsonb_typeof(p_counts -> 'cash') is distinct from 'object'
    or jsonb_typeof(p_counts -> 'stock') is distinct from 'array'
    or jsonb_typeof(p_counts -> 'scrap') is distinct from 'array'
    or jsonb_array_length(p_counts -> 'stock') > 400 then
    raise exception 'invalid_input';
  end if;

  -- Cash: the book's methods, each exact; a method below zero is not counted.
  if (select coalesce(array_agg(key order by key), '{}') from jsonb_object_keys(p_counts -> 'cash') as key)
    is distinct from
    (select coalesce(array_agg(key order by key), '{}') from jsonb_object_keys(p_book -> 'cash') as key) then
    raise exception 'invalid_input';
  end if;
  for v_key in select entry.key, entry.value from jsonb_each(p_counts -> 'cash') as entry loop
    if jsonb_typeof(v_key.value) is distinct from 'string'
      or (v_key.value #>> '{}') !~ '^(0|[1-9][0-9]{0,18})$' then
      raise exception 'invalid_input';
    end if;
    if exists (select 1 from jsonb_array_elements(p_below -> 'cash') as line
      where line ->> 'method' = v_key.key) then
      continue;
    end if;
    if (v_key.value #>> '{}') is distinct from (p_book -> 'cash' ->> v_key.key) then
      return jsonb_build_object('match', false, 'differences', '[]'::jsonb);
    end if;
  end loop;

  -- Scrap: one row per karat of the book, within the tolerance.
  if jsonb_array_length(p_counts -> 'scrap') <> jsonb_array_length(p_book -> 'scrap')
    or exists (select 1 from jsonb_array_elements(p_counts -> 'scrap') as item
      group by item -> 'karat' having count(*) > 1) then
    raise exception 'invalid_input';
  end if;
  for v_row in select value from jsonb_array_elements(p_counts -> 'scrap') loop
    if jsonb_typeof(v_row) is distinct from 'object'
      or v_row - 'karat' - 'milligrams' <> '{}'::jsonb
      or jsonb_typeof(v_row -> 'karat') is distinct from 'number'
      or jsonb_typeof(v_row -> 'milligrams') is distinct from 'string'
      or (v_row ->> 'milligrams') !~ '^(0|[1-9][0-9]{0,18})$' then
      raise exception 'invalid_input';
    end if;
    select (book ->> 'milligrams')::numeric into v_book
    from jsonb_array_elements(p_book -> 'scrap') as book
    where book -> 'karat' = v_row -> 'karat';
    if not found then raise exception 'invalid_input'; end if;
    if exists (select 1 from jsonb_array_elements(p_below -> 'scrap') as line
      where line -> 'karat' = v_row -> 'karat') then
      continue;
    end if;
    v_typed := (v_row ->> 'milligrams')::numeric;
    if abs(v_typed - v_book) > c_tolerance then
      return jsonb_build_object('match', false, 'differences', '[]'::jsonb);
    end if;
    if v_typed <> v_book then
      v_differences := v_differences || jsonb_build_object('category', 'scrap',
        'item_name', null, 'karat', v_row -> 'karat',
        'typed_milligrams', v_typed::text, 'book_milligrams', v_book::text);
    end if;
  end loop;

  -- Item rows: shape.
  for v_row in select value from jsonb_array_elements(p_counts -> 'stock') loop
    if jsonb_typeof(v_row) is distinct from 'object'
      or v_row - 'item_name' - 'category' - 'karat' - 'count' - 'milligrams' <> '{}'::jsonb
      or not v_row ?& array['item_name', 'category', 'karat', 'count', 'milligrams']
      or jsonb_typeof(v_row -> 'item_name') is distinct from 'string'
      or length(btrim(v_row ->> 'item_name')) not between 1 and 120
      or (v_row ->> 'item_name') ~ '[[:cntrl:]]'
      or jsonb_typeof(v_row -> 'category') is distinct from 'string'
      or (v_row ->> 'category') not in ('worked_jewelry', 'bullion', 'coin')
      or jsonb_typeof(v_row -> 'karat') is distinct from 'number'
      or (v_row ->> 'karat') not in ('14', '18', '21', '22', '24')
      or jsonb_typeof(v_row -> 'count') is distinct from 'string'
      or (v_row ->> 'count') !~ '^(0|[1-9][0-9]{0,18})$'
      or (v_row -> 'milligrams' <> 'null'::jsonb and (
        jsonb_typeof(v_row -> 'milligrams') is distinct from 'string'
        or (v_row ->> 'milligrams') !~ '^(0|[1-9][0-9]{0,18})$'
        or ((v_row ->> 'count') = '0') <> ((v_row ->> 'milligrams') = '0')
        -- A bar or a coin is counted, not weighed.
        or (v_row ->> 'category') <> 'worked_jewelry'
      )) then
      raise exception 'invalid_input';
    end if;
  end loop;
  if exists (select 1 from jsonb_array_elements(p_counts -> 'stock') as item
    group by item -> 'category', item -> 'karat',
      case when item ->> 'category' = 'worked_jewelry'
        then private.canonical_jewelry_name(item ->> 'item_name')
        else btrim(item ->> 'item_name') end
    having count(*) > 1) then
    raise exception 'invalid_input';
  end if;

  -- Items: the pieces of each karat, as before, without the lines below zero.
  for v_key in
    select distinct (bucket ->> 'karat')::integer as karat
    from (
      select value as bucket from jsonb_array_elements(p_book -> 'stock')
      where value ->> 'category' = 'worked_jewelry'
      union all
      select value from jsonb_array_elements(p_counts -> 'stock')
      where value ->> 'category' = 'worked_jewelry'
    ) as source
  loop
    select coalesce(sum((book ->> 'count')::numeric), 0) into v_book
    from jsonb_array_elements(p_book -> 'stock') as book
    where book ->> 'category' = 'worked_jewelry' and (book ->> 'karat')::integer = v_key.karat;
    v_book := v_book - coalesce((select sum((line ->> 'count')::numeric)
      from jsonb_array_elements(p_below -> 'stock') as line
      where line ->> 'category' = 'worked_jewelry' and (line ->> 'karat')::integer = v_key.karat), 0);
    select coalesce(sum((item ->> 'count')::numeric), 0) into v_counted
    from jsonb_array_elements(p_counts -> 'stock') as item
    where item ->> 'category' = 'worked_jewelry' and (item ->> 'karat')::integer = v_key.karat;
    if v_counted <> v_book then
      return jsonb_build_object('match', false, 'differences', '[]'::jsonb);
    end if;
  end loop;

  -- Items: each weight typed, against that item's book weight.
  for v_row in select value from jsonb_array_elements(p_counts -> 'stock')
    where value ->> 'category' = 'worked_jewelry' and value -> 'milligrams' <> 'null'::jsonb
  loop
    v_name := private.canonical_jewelry_name(v_row ->> 'item_name');
    if exists (select 1 from jsonb_array_elements(p_below -> 'stock') as line
      where line ->> 'category' = 'worked_jewelry' and line -> 'karat' = v_row -> 'karat'
        and private.canonical_jewelry_name(line ->> 'item_name') = v_name) then
      continue;
    end if;
    select coalesce(sum((item ->> 'milligrams')::numeric), 0) into v_book
    from jsonb_array_elements(p_items) as item
    where item ->> 'category' = 'worked_jewelry' and item -> 'karat' = v_row -> 'karat'
      and private.canonical_jewelry_name(item ->> 'item_name') = v_name;
    v_typed := (v_row ->> 'milligrams')::numeric;
    if abs(v_typed - v_book) > c_tolerance then
      return jsonb_build_object('match', false, 'differences', '[]'::jsonb);
    end if;
    if v_typed <> v_book then
      v_differences := v_differences || jsonb_build_object('category', 'worked_jewelry',
        'item_name', v_name, 'karat', v_row -> 'karat',
        'typed_milligrams', v_typed::text, 'book_milligrams', v_book::text);
    end if;
  end loop;

  -- Bars and coins: each item's count, exact. An item below zero is not
  -- counted.
  for v_key in
    select distinct source.category, source.karat, source.item_name
    from (
      select value ->> 'category' as category, (value ->> 'karat')::integer as karat,
        btrim(value ->> 'item_name') as item_name
      from jsonb_array_elements(p_items)
      where value ->> 'category' in ('bullion', 'coin')
      union
      select value ->> 'category', (value ->> 'karat')::integer, btrim(value ->> 'item_name')
      from jsonb_array_elements(p_counts -> 'stock')
      where value ->> 'category' in ('bullion', 'coin')
    ) as source
  loop
    if exists (select 1 from jsonb_array_elements(p_below -> 'stock') as line
      where line ->> 'category' = v_key.category and (line ->> 'karat')::integer = v_key.karat
        and btrim(line ->> 'item_name') = v_key.item_name) then
      continue;
    end if;
    select coalesce(sum((item ->> 'count')::numeric), 0) into v_book
    from jsonb_array_elements(p_items) as item
    where item ->> 'category' = v_key.category and (item ->> 'karat')::integer = v_key.karat
      and btrim(item ->> 'item_name') = v_key.item_name;
    select coalesce(sum((item ->> 'count')::numeric), 0) into v_counted
    from jsonb_array_elements(p_counts -> 'stock') as item
    where item ->> 'category' = v_key.category and (item ->> 'karat')::integer = v_key.karat
      and btrim(item ->> 'item_name') = v_key.item_name;
    if v_counted <> v_book then
      return jsonb_build_object('match', false, 'differences', '[]'::jsonb);
    end if;
  end loop;

  return jsonb_build_object('match', true, 'differences', v_differences);
exception when invalid_text_representation or numeric_value_out_of_range then
  raise exception 'invalid_input';
end;
$fn$;

revoke all on function private.closing_book_items(uuid),
  private.closing_counts_match_v4(jsonb, jsonb, jsonb, jsonb)
  from public, anon, authenticated;

-- The bars and coins to count, and the book by item. Whoever may close the
-- day reads it: the owner, or a partner holding «تقفيل اليومية».
create function private.get_closing_book_v1_impl()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_items jsonb;
begin
  v_shop := private.opening_require_reader_shop();
  v_items := private.closing_book_items(v_shop);
  return jsonb_build_object('ok', true,
    -- Every active bar and coin, and any other that holds stock, lightest
    -- first (owner note A10.3).
    'pieces', coalesce((
      select jsonb_agg(jsonb_build_object(
          'item_name', piece.item_name, 'category', piece.category,
          'karat', piece.karat,
          'nominal_milligrams', piece.nominal::text,
          'milligrams', coalesce(piece.milligrams, 0)::text,
          'count', coalesce(piece.piece_count, 0)::text)
        order by case piece.category when 'coin' then 0 else 1 end,
          piece.nominal nulls last, piece.item_name, piece.karat)
      from (
        select coalesce(listed.item_name, held.item_name) as item_name,
          coalesce(listed.category, held.category) as category,
          coalesce(listed.karat, held.karat) as karat,
          coalesce(listed.nominal, (
            select denomination.nominal_milligrams from public.bullion_denominations as denomination
            where denomination.shop_id = v_shop and denomination.label = held.item_name
              and held.category = 'bullion'
            union all
            select coin.nominal_milligrams from public.coin_types as coin
            where coin.shop_id = v_shop and coin.label = held.item_name
              and held.category = 'coin'
            limit 1)) as nominal,
          held.milligrams, held.piece_count
        from (
          select denomination.label as item_name, 'bullion'::text as category,
            24 as karat, denomination.nominal_milligrams as nominal
          from public.bullion_denominations as denomination
          where denomination.shop_id = v_shop and denomination.active
          union all
          select coin.label, 'coin', 21, coin.nominal_milligrams
          from public.coin_types as coin
          where coin.shop_id = v_shop and coin.active
        ) as listed
        full join (
          select item ->> 'item_name' as item_name, item ->> 'category' as category,
            (item ->> 'karat')::integer as karat,
            (item ->> 'milligrams')::bigint as milligrams,
            (item ->> 'count')::bigint as piece_count
          from jsonb_array_elements(v_items) as item
          where item ->> 'category' in ('bullion', 'coin')
            and ((item ->> 'count')::bigint <> 0 or (item ->> 'milligrams')::bigint <> 0)
        ) as held
          on held.item_name = listed.item_name and held.category = listed.category
            and held.karat = listed.karat
      ) as piece
    ), '[]'::jsonb),
    'items', coalesce((
      select jsonb_agg(item)
      from jsonb_array_elements(v_items) as item
      where item ->> 'category' = 'worked_jewelry'
        and ((item ->> 'count')::bigint <> 0 or (item ->> 'milligrams')::bigint <> 0)
    ), '[]'::jsonb));
end;
$fn$;

create function private.close_daily_ledger_day_v4_impl(
  p_idempotency_key uuid, p_day_id uuid,
  p_expected_version bigint, p_close jsonb
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_day public.business_days%rowtype;
  v_request public.financial_command_requests%rowtype;
  v_payload jsonb;
  v_hash bytea;
  v_actual jsonb;
  v_items jsonb;
  v_below jsonb;
  v_match jsonb;
  v_skip boolean;
  v_actor uuid;
  v_at timestamptz;
  v_sequence bigint;
  v_op uuid;
  v_details jsonb;
begin
  if auth.uid() is null then raise exception 'unauthenticated'; end if;
  if p_idempotency_key is null or p_day_id is null
    or p_expected_version is null or p_close is null
    or jsonb_typeof(p_close) <> 'object'
    or p_close - 'mode' - 'counts' - 'below_zero' - 'task_id' <> '{}'::jsonb
    or not p_close ?& array['mode', 'counts', 'below_zero', 'task_id']
    or p_close ->> 'mode' is null or p_close ->> 'mode' not in ('count', 'skip')
    or (p_close -> 'task_id' <> 'null'::jsonb and (
      jsonb_typeof(p_close -> 'task_id') <> 'string'
      or (p_close ->> 'task_id') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')) then
    raise exception 'invalid_input';
  end if;
  v_skip := p_close ->> 'mode' = 'skip';
  if v_skip then
    if p_close -> 'counts' <> 'null'::jsonb or p_close -> 'below_zero' <> 'null'::jsonb
      or p_close -> 'task_id' <> 'null'::jsonb then
      raise exception 'invalid_input';
    end if;
  elsif jsonb_typeof(p_close -> 'counts') is distinct from 'object'
    or jsonb_typeof(p_close -> 'below_zero') is distinct from 'object'
    or (p_close -> 'below_zero') - 'cash' - 'stock' - 'scrap' <> '{}'::jsonb
    or jsonb_typeof(p_close -> 'below_zero' -> 'cash') is distinct from 'array'
    or jsonb_typeof(p_close -> 'below_zero' -> 'stock') is distinct from 'array'
    or jsonb_typeof(p_close -> 'below_zero' -> 'scrap') is distinct from 'array' then
    raise exception 'invalid_input';
  end if;
  v_shop := private.opening_require_reader_shop();
  perform 1 from public.shops as shop where shop.id = v_shop for update;
  if private.opening_require_reader_shop() is distinct from v_shop then
    raise exception 'forbidden';
  end if;
  v_payload := jsonb_build_object('version', 4, 'kind', 'close_day',
    'day_id', p_day_id, 'expected_version', p_expected_version,
    'close', p_close);
  v_hash := extensions.digest(convert_to(v_payload::text, 'UTF8'), 'sha256');
  select request.* into v_request from public.financial_command_requests as request
  where request.shop_id = v_shop and request.idempotency_key = p_idempotency_key
  for update;
  if found then
    if v_request.payload_canonical = v_payload and v_request.payload_sha256 = v_hash then
      return jsonb_build_object('ok', true,
        'operation_id', v_request.operation_id, 'replayed', true);
    end if;
    raise exception 'payload_mismatch';
  end if;
  if not private.can_write_shop(v_shop) then raise exception 'shop_not_active'; end if;
  select day.* into v_day from public.business_days as day
  where day.shop_id = v_shop and day.id = p_day_id for update;
  if v_day.id is null or v_day.status <> 'open' then
    raise exception 'day_closed';
  end if;
  if v_day.day_version <> p_expected_version then
    raise exception 'stale_day';
  end if;
  -- A count an employee sent for review (plan A7), reviewed here by whoever
  -- may close the day.
  if p_close -> 'task_id' <> 'null'::jsonb then
    perform private.member_count_task_for_review(
      v_shop, p_day_id, (p_close ->> 'task_id')::uuid);
  end if;
  v_actual := private.daily_ledger_count_snapshot(v_shop);
  v_actor := auth.uid();
  if v_skip then
    v_details := jsonb_build_object('business_day_id', p_day_id, 'close_version', 4,
      'count_skipped', true, 'closed_by', v_actor, 'book_counts', v_actual);
  else
    v_below := private.closing_below_zero(v_shop);
    if v_below is distinct from p_close -> 'below_zero' then
      raise exception 'below_zero_changed';
    end if;
    v_items := private.closing_book_items(v_shop);
    v_match := private.closing_counts_match_v4(p_close -> 'counts', v_actual, v_items, v_below);
    if v_match ->> 'match' <> 'true' then
      return jsonb_build_object('ok', false, 'reason', 'count_mismatch',
        'day_version', v_day.day_version, 'expected_counts', v_actual);
    end if;
    v_details := jsonb_build_object('business_day_id', p_day_id, 'close_version', 4,
      'count_skipped', false, 'counted_by', v_actor, 'confirmed_by', v_actor,
      'count_observations', p_close -> 'counts', 'book_counts', v_actual,
      'book_items', v_items, 'below_zero_skipped', v_below,
      'accepted_differences', v_match -> 'differences');
  end if;
  v_at := pg_catalog.clock_timestamp();
  select coalesce(max(operation.shop_sequence), 0) + 1 into v_sequence
  from public.financial_operations as operation where operation.shop_id = v_shop;
  insert into public.financial_operations (
    shop_id, shop_sequence, kind, business_day_id, actor_user_id, created_at
  ) values (v_shop, v_sequence, 'close_day', p_day_id, v_actor, v_at)
  returning id into v_op;
  insert into public.financial_operation_details (
    operation_id, shop_id, payload, created_at
  ) values (v_op, v_shop, v_payload, v_at);
  update public.business_days set status = 'closed', closed_at = v_at,
    day_version = day_version + 1 where id = p_day_id;
  insert into public.financial_audit_events (
    shop_id, actor_user_id, action, operation_id, created_at, details
  ) values (v_shop, v_actor, 'business_day_closed', v_op, v_at, v_details);
  insert into public.financial_outbox (
    shop_id, operation_id, event_type, created_at
  ) values (v_shop, v_op, 'business_day_closed', v_at);
  insert into public.financial_command_requests (
    shop_id, idempotency_key, payload_canonical, payload_sha256,
    operation_id, created_at
  ) values (v_shop, p_idempotency_key, v_payload, v_hash, v_op, v_at);
  if p_close -> 'task_id' <> 'null'::jsonb then
    perform private.member_count_task_closed(
      (p_close ->> 'task_id')::uuid, v_op, v_actor, v_at);
  end if;
  return jsonb_build_object('ok', true, 'operation_id', v_op,
    'day_version', v_day.day_version + 1, 'replayed', false,
    'count_skipped', v_skip,
    'accepted_differences', coalesce(v_match -> 'differences', '[]'::jsonb));
end;
$fn$;

revoke all on function private.get_closing_book_v1_impl(),
  private.close_daily_ledger_day_v4_impl(uuid, uuid, bigint, jsonb)
  from public, anon, authenticated;

-- The page of ADR 0056: the owner, or a partner holding «تقفيل اليومية».
-- An employee never holds it.
create function public.get_closing_book_v1()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission(
    private.first_held_permission(array['day_close']::text[]));
  v_result jsonb;
begin
  v_result := private.get_closing_book_v1_impl();
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

create function public.close_daily_ledger_day_v4(
  p_idempotency_key uuid, p_day_id uuid,
  p_expected_version bigint, p_close jsonb
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission(
    private.first_held_permission(array['day_close']::text[]));
  v_result jsonb;
begin
  v_result := private.close_daily_ledger_day_v4_impl(
    p_idempotency_key, p_day_id, p_expected_version, p_close);
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

revoke all on function public.get_closing_book_v1(),
  public.close_daily_ledger_day_v4(uuid, uuid, bigint, jsonb)
  from public, anon;
grant execute on function public.get_closing_book_v1(),
  public.close_daily_ledger_day_v4(uuid, uuid, bigint, jsonb)
  to authenticated;

notify pgrst, 'reload schema';

commit;
