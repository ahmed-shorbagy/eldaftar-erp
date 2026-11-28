-- Owner answer of 2026-11-27 (C6, ADR 0056 decision 1): «لو بالسالب هتظهرله
-- رسالة إن هو في حاجة كذا كذا بالسالب وهو يدوس تخطي عشان يقفل اليوم عادي».
--
-- Until now a day closed only when the count equalled the book, and nothing
-- below zero can be counted, so a day with a balance below zero never closed
-- (ADR 0051). Now:
--
-- 1. `get_closing_below_zero_v1()` lists what is below zero: each cash method,
--    each stock line by item and karat, each scrap karat, with its figure.
-- 2. `close_daily_ledger_day_v3` takes the count and the list the owner was
--    shown and skipped. A balance below zero is left out of the comparison;
--    everything else must equal the book as before. The close moves no
--    balance and records no correction: the next day opens with the same
--    figures. The audit event keeps the skipped list.
-- 3. A list that no longer matches the book is refused with
--    `below_zero_changed`, so he is shown the new list before anything closes.
-- 4. `close_daily_ledger_from_staff_v2` does the same for a count submitted
--    by «فريق عد التقفيل». The employee's count form is unchanged.
--
-- `close_daily_ledger_day_v2` and `close_daily_ledger_from_staff_v1` are not
-- touched: an older build is answered `count_mismatch` as before.

begin;

create function private.closing_below_zero(p_shop uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $fn$
  select jsonb_build_object(
    'cash', coalesce((
      select jsonb_agg(jsonb_build_object(
        'method', balance.method_code,
        'piastres', balance.amount::text
      ) order by pg_catalog.array_position(
        array['cash', 'instant_transfer', 'wallet', 'card'], balance.method_code
      ))
      from public.ledger_account_balances as balance
      where balance.shop_id = p_shop and balance.account_kind = 'cash_method'
        and balance.amount < 0
    ), '[]'::jsonb),
    'stock', coalesce((
      select jsonb_agg(jsonb_build_object(
        'item_name', line.item_name,
        'category', line.category_code,
        'karat', line.karat,
        'milligrams', line.milligrams::text,
        'count', line.piece_count::text
      ) order by line.category_code, line.karat, line.item_name)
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
        having coalesce(sum(movement.delta_milligrams), 0) < 0
          or coalesce(sum(movement.delta_count), 0) < 0
      ) as line
    ), '[]'::jsonb),
    'scrap', coalesce((
      select jsonb_agg(jsonb_build_object(
        'karat', balance.karat,
        'milligrams', balance.amount::text
      ) order by balance.karat)
      from public.ledger_account_balances as balance
      where balance.shop_id = p_shop and balance.account_kind = 'scrap_metal'
        and balance.amount < 0
    ), '[]'::jsonb)
  );
$fn$;

-- The count against the book, with the balances below zero left out. A cash
-- method or a scrap karat below zero is not compared. A stock line below zero
-- is taken out of its category and karat, and the count of that category and
-- karat is compared with what is left.
create function private.closing_counts_match_v3(
  p_counts jsonb, p_book jsonb, p_below jsonb
) returns boolean
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  v_cash jsonb;
  v_scrap jsonb;
  v_stock jsonb;
begin
  if jsonb_typeof(p_counts) is distinct from 'object'
    or jsonb_typeof(p_counts -> 'cash') is distinct from 'object'
    or jsonb_typeof(p_counts -> 'scrap') is distinct from 'array' then
    raise exception 'invalid_input';
  end if;
  select coalesce(jsonb_object_agg(entry.key, case
      when exists (
        select 1 from jsonb_array_elements(p_below -> 'cash') as skipped
        where skipped ->> 'method' = entry.key
      ) then p_book -> 'cash' -> entry.key
      else entry.value end), '{}'::jsonb)
    into v_cash
  from jsonb_each(p_counts -> 'cash') as entry;
  select coalesce(jsonb_agg(case
      when exists (
        select 1 from jsonb_array_elements(p_below -> 'scrap') as skipped
        where skipped -> 'karat' = item.value -> 'karat'
      ) then (
        select book.value from jsonb_array_elements(p_book -> 'scrap') as book
        where book.value -> 'karat' = item.value -> 'karat'
      )
      else item.value end order by item.position), '[]'::jsonb)
    into v_scrap
  from jsonb_array_elements(p_counts -> 'scrap') with ordinality as item(value, position);
  select coalesce(jsonb_agg(jsonb_build_object(
      'category', bucket.value -> 'category',
      'karat', bucket.value -> 'karat',
      'milligrams', ((bucket.value ->> 'milligrams')::numeric - coalesce((
        select sum((line.value ->> 'milligrams')::numeric)
        from jsonb_array_elements(p_below -> 'stock') as line
        where line.value -> 'category' = bucket.value -> 'category'
          and line.value -> 'karat' = bucket.value -> 'karat'), 0))::text,
      'count', ((bucket.value ->> 'count')::numeric - coalesce((
        select sum((line.value ->> 'count')::numeric)
        from jsonb_array_elements(p_below -> 'stock') as line
        where line.value -> 'category' = bucket.value -> 'category'
          and line.value -> 'karat' = bucket.value -> 'karat'), 0))::text
    ) order by bucket.position), '[]'::jsonb)
    into v_stock
  from jsonb_array_elements(p_book -> 'stock') with ordinality as bucket(value, position);
  return private.closing_counts_match_v2(
    p_counts || jsonb_build_object('cash', v_cash, 'scrap', v_scrap),
    p_book || jsonb_build_object('stock', v_stock)
  );
exception when invalid_text_representation or numeric_value_out_of_range then
  raise exception 'invalid_input';
end;
$fn$;

revoke all on function private.closing_below_zero(uuid),
  private.closing_counts_match_v3(jsonb, jsonb, jsonb)
  from public, anon, authenticated;

create function public.get_closing_below_zero_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
begin
  -- No grant is declared: whoever may close the day reads this, and only he.
  v_shop := private.opening_require_reader_shop();
  return jsonb_build_object('ok', true,
    'below_zero', private.closing_below_zero(v_shop));
end;
$fn$;

create function public.close_daily_ledger_day_v3(
  p_idempotency_key uuid, p_day_id uuid,
  p_expected_version bigint, p_counts jsonb, p_below_zero jsonb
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
  v_below jsonb;
  v_actor uuid;
  v_at timestamptz;
  v_sequence bigint;
  v_op uuid;
begin
  if auth.uid() is null then raise exception 'unauthenticated'; end if;
  if p_idempotency_key is null or p_day_id is null
    or p_expected_version is null or p_counts is null
    or jsonb_typeof(p_counts) <> 'object'
    or p_below_zero is null or jsonb_typeof(p_below_zero) <> 'object'
    or p_below_zero - 'cash' - 'stock' - 'scrap' <> '{}'::jsonb
    or jsonb_typeof(p_below_zero -> 'cash') is distinct from 'array'
    or jsonb_typeof(p_below_zero -> 'stock') is distinct from 'array'
    or jsonb_typeof(p_below_zero -> 'scrap') is distinct from 'array' then
    raise exception 'invalid_input';
  end if;
  v_shop := private.opening_require_reader_shop();
  perform 1 from public.shops as shop where shop.id = v_shop for update;
  if private.opening_require_reader_shop() is distinct from v_shop then
    raise exception 'forbidden';
  end if;
  v_payload := jsonb_build_object('version', 3, 'kind', 'close_day',
    'day_id', p_day_id, 'expected_version', p_expected_version,
    'counts', p_counts, 'below_zero', p_below_zero);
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
  -- What he skipped must be what is below zero now.
  v_below := private.closing_below_zero(v_shop);
  if v_below is distinct from p_below_zero then
    raise exception 'below_zero_changed';
  end if;
  v_actual := private.daily_ledger_count_snapshot(v_shop);
  if not private.closing_counts_match_v3(p_counts, v_actual, v_below) then
    return jsonb_build_object('ok', false, 'reason', 'count_mismatch',
      'day_version', v_day.day_version, 'expected_counts', v_actual);
  end if;
  v_actor := auth.uid();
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
  ) values (v_shop, v_actor, 'business_day_closed', v_op, v_at,
    jsonb_build_object('business_day_id', p_day_id, 'count_observations', p_counts,
      'book_counts', v_actual, 'below_zero_skipped', v_below));
  insert into public.financial_outbox (
    shop_id, operation_id, event_type, created_at
  ) values (v_shop, v_op, 'business_day_closed', v_at);
  insert into public.financial_command_requests (
    shop_id, idempotency_key, payload_canonical, payload_sha256,
    operation_id, created_at
  ) values (v_shop, p_idempotency_key, v_payload, v_hash, v_op, v_at);
  return jsonb_build_object('ok', true, 'operation_id', v_op,
    'day_version', v_day.day_version + 1, 'replayed', false);
end;
$fn$;

create function public.close_daily_ledger_from_staff_v2(
  p_key uuid, p_task_id uuid, p_cash jsonb, p_below_zero jsonb
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_task public.closing_count_tasks%rowtype;
  v_counts jsonb;
  v_result jsonb;
begin
  perform private.closing_actor_v1();
  v_shop := private.opening_require_reader_shop();
  perform 1 from public.shops where id = v_shop for update;
  select * into v_task from public.closing_count_tasks
  where shop_id = v_shop and id = p_task_id and state in ('submitted', 'closed')
  for update;
  if not found then raise exception 'task_unavailable'; end if;
  v_counts := jsonb_build_object('version', 2, 'cash', p_cash,
    'stock', v_task.observations -> 'stock',
    'scrap', (
      select coalesce(jsonb_agg(item order by (item ->> 'karat')::integer), '[]'::jsonb)
      from jsonb_array_elements(v_task.observations -> 'scrap') as item
    ));
  v_result := public.close_daily_ledger_day_v3(
    p_key, v_task.business_day_id, v_task.day_version, v_counts, p_below_zero
  );
  if v_result ->> 'ok' = 'true' and v_task.state = 'submitted' then
    update public.closing_count_tasks
    set state = 'closed', closed_operation_id = (v_result ->> 'operation_id')::uuid
    where id = p_task_id;
    insert into public.closing_delegation_audit (
      shop_id, actor_user_id, action, staff_id, task_id, operation_id
    ) values (
      v_shop, auth.uid(), 'owner_closed', v_task.staff_id, p_task_id,
      (v_result ->> 'operation_id')::uuid
    );
  end if;
  return v_result;
end;
$fn$;

revoke all on function public.get_closing_below_zero_v1(),
  public.close_daily_ledger_day_v3(uuid, uuid, bigint, jsonb, jsonb),
  public.close_daily_ledger_from_staff_v2(uuid, uuid, jsonb, jsonb)
  from public, anon;
grant execute on function public.get_closing_below_zero_v1(),
  public.close_daily_ledger_day_v3(uuid, uuid, bigint, jsonb, jsonb),
  public.close_daily_ledger_from_staff_v2(uuid, uuid, jsonb, jsonb)
  to authenticated;

notify pgrst, 'reload schema';

commit;
