-- The closing count given to an employee (owner note A7 of 2026-12-07;
-- ADR 0058 decision 15; plan decision 4 and question 4, answered by the
-- developer on 2026-12-07).
--
-- «يظهر أسماء الموظفين … تشيك بوكس … أحمد يظهرله في الموبايل الجدول ده»;
-- «مش عاوز … يكون عنده خاصية تقفيل اليومية».
--
-- 1. On «تقفيل اليومية» the owner, or a partner holding that page, ticks an
--    employee and sends the count form (`mutate_member_count_v1`, assign or
--    revoke). The task is for the open day only and lasts four hours.
-- 2. The employee's app reads the form (`get_my_member_count_v1`): item
--    names, bars and coins, scrap karats. No book figure, ever.
-- 3. He sends what he counted (`submit_member_count_v1`). The server
--    compares it with the book by the rules of `closing_counts_match_v4`.
--    A match closes the day at once, in the same transaction, with the
--    employee recorded as the one who counted and the giver of the task as
--    the one who authorised it. Cash is not part of his count and is
--    recorded as not counted (reading). A count that does not match closes
--    nothing and goes to the owner for review; the employee is told only
--    that it was sent.
-- 4. The owner sees each count (`list_member_counts_v1`) and closes after
--    review through `close_daily_ledger_day_v4` with the task's id.
-- 5. The task ends when it is sent, when it is unticked, when the day
--    changes, or after four hours. It is not a standing permission: an
--    employee still never holds «تقفيل اليومية».
--
-- New table, so the «فريق عد التقفيل» tables and the reads installed builds
-- make of them are untouched.

begin;

create table public.member_count_tasks (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops (id),
  member_user_id uuid not null references auth.users (id),
  business_day_id uuid not null references public.business_days (id),
  assigned_by uuid not null references auth.users (id),
  assigned_at timestamptz not null default pg_catalog.clock_timestamp(),
  expires_at timestamptz not null,
  state text not null default 'assigned'
    check (state in ('assigned', 'for_review', 'revoked', 'closed')),
  observations jsonb,
  submitted_at timestamptz,
  closed_operation_id uuid references public.financial_operations (id),
  closed_by uuid references auth.users (id),
  check (expires_at > assigned_at and expires_at <= assigned_at + interval '4 hours'),
  check ((state = 'for_review') <= (observations is not null and submitted_at is not null)),
  check ((state = 'closed') = (closed_operation_id is not null and closed_by is not null))
);
create unique index member_count_tasks_one_live
  on public.member_count_tasks (shop_id, member_user_id)
  where state = 'assigned';
create index member_count_tasks_shop_day
  on public.member_count_tasks (shop_id, business_day_id, assigned_at desc);
create index member_count_tasks_member on public.member_count_tasks (member_user_id);
create index member_count_tasks_assigned_by on public.member_count_tasks (assigned_by);
create index member_count_tasks_day on public.member_count_tasks (business_day_id);
create index member_count_tasks_operation on public.member_count_tasks (closed_operation_id);
create index member_count_tasks_closed_by on public.member_count_tasks (closed_by);

create table public.member_count_task_events (
  id bigint generated always as identity primary key,
  shop_id uuid not null references public.shops (id),
  task_id uuid not null references public.member_count_tasks (id),
  actor_user_id uuid not null references auth.users (id),
  action text not null check (action in (
    'assigned', 'revoked', 'closed_by_count', 'sent_for_review', 'closed_by_review')),
  operation_id uuid references public.financial_operations (id),
  created_at timestamptz not null default pg_catalog.clock_timestamp()
);
create index member_count_task_events_shop on public.member_count_task_events (shop_id, created_at desc);
create index member_count_task_events_task on public.member_count_task_events (task_id);
create index member_count_task_events_actor on public.member_count_task_events (actor_user_id);
create index member_count_task_events_operation on public.member_count_task_events (operation_id);

alter table public.member_count_tasks enable row level security;
alter table public.member_count_task_events enable row level security;
revoke all on public.member_count_tasks, public.member_count_task_events
  from public, anon, authenticated;

-- The open day of a shop, or null.
create function private.member_count_open_day(p_shop uuid)
returns public.business_days
language sql
stable
security definer
set search_path = ''
as $fn$
  select day.* from public.business_days as day
  where day.shop_id = p_shop
  order by day.opened_at desc, day.id desc
  limit 1;
$fn$;

-- Used by close_daily_ledger_day_v4: the task must be a count sent for
-- review on this day.
create function private.member_count_task_for_review(
  p_shop uuid, p_day uuid, p_task uuid
) returns void
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
begin
  perform 1 from public.member_count_tasks as task
  where task.shop_id = p_shop and task.id = p_task
    and task.business_day_id = p_day and task.state = 'for_review'
  for update;
  if not found then raise exception 'task_unavailable'; end if;
end;
$fn$;

create function private.member_count_task_closed(
  p_task uuid, p_operation uuid, p_actor uuid, p_at timestamptz
) returns void
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare v_shop uuid;
begin
  update public.member_count_tasks
  set state = 'closed', closed_operation_id = p_operation, closed_by = p_actor
  where id = p_task and state = 'for_review'
  returning shop_id into v_shop;
  if v_shop is null then raise exception 'task_unavailable'; end if;
  insert into public.member_count_task_events (
    shop_id, task_id, actor_user_id, action, operation_id, created_at
  ) values (v_shop, p_task, p_actor, 'closed_by_review', p_operation, p_at);
end;
$fn$;

-- The employee's shop, for the employee's own calls.
create function private.member_count_employee_shop()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare v_shop uuid;
begin
  if auth.uid() is null then raise exception 'unauthenticated'; end if;
  select membership.shop_id into v_shop
  from public.shop_memberships as membership
  where membership.user_id = auth.uid() and membership.role = 'employee'
    and membership.revoked_at is null;
  if v_shop is null then raise exception 'forbidden'; end if;
  if not private.is_active_shop_member(v_shop)
    or not exists (select 1 from public.shop_entitlements as entitlement
      where entitlement.shop_id = v_shop and entitlement.starts_at <= pg_catalog.now()) then
    raise exception 'shop_unavailable';
  end if;
  return v_shop;
end;
$fn$;

-- 1. Tick or untick an employee.
create function private.mutate_member_count_v1_impl(
  p_key uuid, p_action text, p_member uuid, p_task uuid
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_actor uuid := auth.uid();
  v_payload jsonb;
  v_prior private.closing_delegation_commands%rowtype;
  v_day public.business_days%rowtype;
  v_task public.member_count_tasks%rowtype;
  v_result jsonb;
  v_at timestamptz;
begin
  if p_key is null or p_action is null or p_action not in ('assign', 'revoke')
    or (p_action = 'assign' and (p_member is null or p_task is not null))
    or (p_action = 'revoke' and p_task is null) then
    raise exception 'invalid_input';
  end if;
  v_shop := private.opening_require_reader_shop();
  perform 1 from public.shops where id = v_shop for update;
  v_payload := jsonb_build_object('action', 'member_' || p_action,
    'member', p_member, 'task', p_task);
  select * into v_prior from private.closing_delegation_commands
  where shop_id = v_shop and key = p_key;
  if found then
    if v_prior.actor_user_id <> v_actor or v_prior.payload <> v_payload then
      raise exception 'payload_mismatch';
    end if;
    return v_prior.result || '{"replayed":true}'::jsonb;
  end if;
  if not private.can_write_shop(v_shop) then raise exception 'shop_not_active'; end if;
  v_at := pg_catalog.clock_timestamp();
  if p_action = 'assign' then
    if not exists (select 1 from public.shop_memberships as membership
      where membership.shop_id = v_shop and membership.user_id = p_member
        and membership.role = 'employee' and membership.revoked_at is null) then
      raise exception 'not_employee';
    end if;
    v_day := private.member_count_open_day(v_shop);
    if v_day.id is null or v_day.status <> 'open' then raise exception 'day_closed'; end if;
    -- A task given earlier and not used any more ends here.
    update public.member_count_tasks set state = 'revoked'
    where shop_id = v_shop and member_user_id = p_member and state = 'assigned'
      and (business_day_id <> v_day.id or expires_at <= v_at);
    select * into v_task from public.member_count_tasks
    where shop_id = v_shop and member_user_id = p_member and state = 'assigned'
    for update;
    if not found then
      insert into public.member_count_tasks (
        shop_id, member_user_id, business_day_id, assigned_by, assigned_at, expires_at
      ) values (v_shop, p_member, v_day.id, v_actor, v_at, v_at + interval '4 hours')
      returning * into v_task;
      insert into public.member_count_task_events (shop_id, task_id, actor_user_id, action, created_at)
      values (v_shop, v_task.id, v_actor, 'assigned', v_at);
    end if;
  else
    update public.member_count_tasks set state = 'revoked'
    where shop_id = v_shop and id = p_task and state = 'assigned'
    returning * into v_task;
    if v_task.id is null then raise exception 'task_unavailable'; end if;
    insert into public.member_count_task_events (shop_id, task_id, actor_user_id, action, created_at)
    values (v_shop, v_task.id, v_actor, 'revoked', v_at);
  end if;
  v_result := jsonb_build_object('ok', true, 'task_id', v_task.id,
    'state', v_task.state, 'replayed', false);
  insert into private.closing_delegation_commands (shop_id, actor_user_id, key, payload, result, created_at)
  values (v_shop, v_actor, p_key, v_payload, v_result, v_at);
  return v_result;
end;
$fn$;

-- 4. The shop's employees and the count of each on the open day.
create function private.list_member_counts_v1_impl()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_day public.business_days%rowtype;
  v_at timestamptz := pg_catalog.clock_timestamp();
begin
  v_shop := private.opening_require_reader_shop();
  v_day := private.member_count_open_day(v_shop);
  return jsonb_build_object('ok', true,
    'business_day_id', case when v_day.status = 'open' then v_day.id end,
    'server_now', v_at,
    'members', coalesce((
      select jsonb_agg(jsonb_build_object(
          'user_id', membership.user_id,
          'display_name', coalesce(nullif(btrim(identity.raw_user_meta_data ->> 'display_name'), ''), 'موظف'),
          'task', (
            select jsonb_build_object('task_id', task.id,
              'state', case when task.state = 'assigned' and task.expires_at <= v_at
                then 'expired' else task.state end,
              'assigned_at', task.assigned_at, 'expires_at', task.expires_at,
              'submitted_at', task.submitted_at,
              'observations', case when task.state = 'for_review' then task.observations end)
            from public.member_count_tasks as task
            where task.shop_id = v_shop and task.member_user_id = membership.user_id
              and v_day.status = 'open' and task.business_day_id = v_day.id
            order by task.assigned_at desc, task.id desc limit 1))
        order by identity.raw_user_meta_data ->> 'display_name', membership.user_id)
      from public.shop_memberships as membership
      join auth.users as identity on identity.id = membership.user_id
      where membership.shop_id = v_shop and membership.role = 'employee'
        and membership.revoked_at is null
    ), '[]'::jsonb));
end;
$fn$;

-- 2. The employee's form. Names only: never a quantity.
create function public.get_my_member_count_v1()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_day public.business_days%rowtype;
  v_task public.member_count_tasks%rowtype;
  v_at timestamptz := pg_catalog.clock_timestamp();
  v_items jsonb;
begin
  v_shop := private.member_count_employee_shop();
  v_day := private.member_count_open_day(v_shop);
  if v_day.id is null or v_day.status <> 'open' then
    return jsonb_build_object('state', 'none');
  end if;
  select * into v_task from public.member_count_tasks
  where shop_id = v_shop and member_user_id = auth.uid() and state = 'assigned'
    and business_day_id = v_day.id and expires_at > v_at;
  if not found then return jsonb_build_object('state', 'none'); end if;
  v_items := private.closing_book_items(v_shop);
  return jsonb_build_object('state', 'assigned', 'task_id', v_task.id,
    'business_date', v_day.business_date::text, 'expires_at', v_task.expires_at,
    'server_now', v_at,
    'item_states', coalesce((
      select jsonb_agg(jsonb_build_object('name', name.name, 'active', name.active) order by name.name)
      from public.inventory_item_names as name where name.shop_id = v_shop), '[]'::jsonb),
    'known_items', coalesce((
      select jsonb_agg(distinct item ->> 'item_name')
      from jsonb_array_elements(v_items) as item
      where item ->> 'category' = 'worked_jewelry'), '[]'::jsonb),
    'pieces', coalesce((
      select jsonb_agg(jsonb_build_object('item_name', piece ->> 'item_name',
          'category', piece ->> 'category', 'karat', (piece ->> 'karat')::int)
        order by position)
      from jsonb_array_elements(private.get_closing_book_v1_pieces(v_shop))
        with ordinality as listed(piece, position)), '[]'::jsonb),
    'scrap_karats', coalesce((
      select jsonb_agg((row ->> 'karat')::int order by (row ->> 'karat')::int)
      from jsonb_array_elements(private.daily_ledger_count_snapshot(v_shop) -> 'scrap') as row),
      '[]'::jsonb));
end;
$fn$;

-- 3. The employee sends what he counted.
create function public.submit_member_count_v1(
  p_key uuid, p_task uuid, p_counts jsonb
) returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_actor uuid := auth.uid();
  v_payload jsonb;
  v_prior private.closing_delegation_commands%rowtype;
  v_task public.member_count_tasks%rowtype;
  v_day public.business_days%rowtype;
  v_book jsonb;
  v_items jsonb;
  v_below jsonb;
  v_full jsonb;
  v_match jsonb;
  v_at timestamptz;
  v_sequence bigint;
  v_op uuid;
  v_close_payload jsonb;
  v_result jsonb;
begin
  if p_key is null or p_task is null or p_counts is null
    or jsonb_typeof(p_counts) <> 'object'
    or p_counts - 'stock' - 'scrap' <> '{}'::jsonb
    or not p_counts ?& array['stock', 'scrap'] then
    raise exception 'invalid_input';
  end if;
  v_shop := private.member_count_employee_shop();
  perform 1 from public.shops where id = v_shop for update;
  v_payload := jsonb_build_object('action', 'member_submit', 'task', p_task, 'counts', p_counts);
  select * into v_prior from private.closing_delegation_commands
  where shop_id = v_shop and key = p_key;
  if found then
    if v_prior.actor_user_id <> v_actor or v_prior.payload <> v_payload then
      raise exception 'payload_mismatch';
    end if;
    return v_prior.result || '{"replayed":true}'::jsonb;
  end if;
  v_at := pg_catalog.clock_timestamp();
  select * into v_task from public.member_count_tasks
  where shop_id = v_shop and id = p_task and member_user_id = v_actor
  for update;
  if not found or v_task.state <> 'assigned' or v_task.expires_at <= v_at then
    raise exception 'task_unavailable';
  end if;
  if not private.can_write_shop(v_shop) then raise exception 'shop_not_active'; end if;
  select day.* into v_day from public.business_days as day
  where day.shop_id = v_shop and day.id = v_task.business_day_id for update;
  if v_day.status <> 'open' then raise exception 'task_unavailable'; end if;
  v_book := private.daily_ledger_count_snapshot(v_shop);
  v_items := private.closing_book_items(v_shop);
  v_below := private.closing_below_zero(v_shop);
  -- Cash is not his to count: the book's own figure stands in for it.
  v_full := jsonb_build_object(
    'cash', (select coalesce(jsonb_object_agg(method, case
        when amount::numeric < 0 then '0' else amount end), '{}'::jsonb)
      from jsonb_each_text(v_book -> 'cash') as cash(method, amount)),
    'stock', p_counts -> 'stock', 'scrap', p_counts -> 'scrap');
  v_match := private.closing_counts_match_v4(v_full, v_book, v_items, v_below);
  if v_match ->> 'match' = 'true' then
    select coalesce(max(operation.shop_sequence), 0) + 1 into v_sequence
    from public.financial_operations as operation where operation.shop_id = v_shop;
    v_close_payload := jsonb_build_object('version', 4, 'kind', 'close_day',
      'day_id', v_day.id, 'expected_version', v_day.day_version,
      'close', jsonb_build_object('mode', 'count', 'counts', v_full,
        'below_zero', v_below, 'task_id', p_task));
    insert into public.financial_operations (
      shop_id, shop_sequence, kind, business_day_id, actor_user_id, created_at
    ) values (v_shop, v_sequence, 'close_day', v_day.id, v_actor, v_at)
    returning id into v_op;
    insert into public.financial_operation_details (operation_id, shop_id, payload, created_at)
    values (v_op, v_shop, v_close_payload, v_at);
    update public.business_days set status = 'closed', closed_at = v_at,
      day_version = day_version + 1 where id = v_day.id;
    insert into public.financial_audit_events (
      shop_id, actor_user_id, action, operation_id, created_at, details
    ) values (v_shop, v_actor, 'business_day_closed', v_op, v_at,
      jsonb_build_object('business_day_id', v_day.id, 'close_version', 4,
        'count_skipped', false, 'counted_by', v_actor,
        'authorised_by', v_task.assigned_by, 'member_task_id', p_task,
        'cash_counted', false,
        'count_observations', p_counts, 'book_counts', v_book,
        'book_items', v_items, 'below_zero_skipped', v_below,
        'accepted_differences', v_match -> 'differences'));
    insert into public.financial_outbox (shop_id, operation_id, event_type, created_at)
    values (v_shop, v_op, 'business_day_closed', v_at);
    insert into public.financial_command_requests (
      shop_id, idempotency_key, payload_canonical, payload_sha256, operation_id, created_at
    ) values (v_shop, p_key, v_close_payload,
      extensions.digest(convert_to(v_close_payload::text, 'UTF8'), 'sha256'), v_op, v_at);
    update public.member_count_tasks
    set state = 'closed', observations = p_counts, submitted_at = v_at,
      closed_operation_id = v_op, closed_by = v_actor
    where id = p_task;
    insert into public.member_count_task_events (shop_id, task_id, actor_user_id, action, operation_id, created_at)
    values (v_shop, p_task, v_actor, 'closed_by_count', v_op, v_at);
    v_result := jsonb_build_object('ok', true, 'task_id', p_task, 'closed', true, 'replayed', false);
  else
    update public.member_count_tasks
    set state = 'for_review', observations = p_counts, submitted_at = v_at
    where id = p_task;
    insert into public.member_count_task_events (shop_id, task_id, actor_user_id, action, created_at)
    values (v_shop, p_task, v_actor, 'sent_for_review', v_at);
    v_result := jsonb_build_object('ok', true, 'task_id', p_task, 'closed', false, 'replayed', false);
  end if;
  insert into private.closing_delegation_commands (shop_id, actor_user_id, key, payload, result, created_at)
  values (v_shop, v_actor, p_key, v_payload, v_result, v_at);
  return v_result;
end;
$fn$;

-- The bars and coins of `get_closing_book_v1`, without their figures.
create function private.get_closing_book_v1_pieces(p_shop uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('item_name', piece.item_name,
      'category', piece.category, 'karat', piece.karat)
    order by case piece.category when 'coin' then 0 else 1 end,
      piece.nominal nulls last, piece.item_name, piece.karat), '[]'::jsonb)
  from (
    select denomination.label as item_name, 'bullion'::text as category, 24 as karat,
      denomination.nominal_milligrams as nominal
    from public.bullion_denominations as denomination
    where denomination.shop_id = p_shop and denomination.active
    union
    select coin.label, 'coin', 21, coin.nominal_milligrams
    from public.coin_types as coin
    where coin.shop_id = p_shop and coin.active
    union
    select item ->> 'item_name', item ->> 'category', (item ->> 'karat')::int,
      case item ->> 'category'
        when 'bullion' then (select denomination.nominal_milligrams
          from public.bullion_denominations as denomination
          where denomination.shop_id = p_shop and denomination.label = item ->> 'item_name')
        else (select coin.nominal_milligrams from public.coin_types as coin
          where coin.shop_id = p_shop and coin.label = item ->> 'item_name') end
    from jsonb_array_elements(private.closing_book_items(p_shop)) as item
    where item ->> 'category' in ('bullion', 'coin')
      and ((item ->> 'count')::bigint <> 0 or (item ->> 'milligrams')::bigint <> 0)
  ) as piece;
$fn$;

revoke all on function private.member_count_open_day(uuid),
  private.member_count_task_for_review(uuid, uuid, uuid),
  private.member_count_task_closed(uuid, uuid, uuid, timestamptz),
  private.member_count_employee_shop(),
  private.mutate_member_count_v1_impl(uuid, text, uuid, uuid),
  private.list_member_counts_v1_impl(),
  private.get_closing_book_v1_pieces(uuid)
  from public, anon, authenticated;

-- The page of ADR 0056: the owner, or a partner holding «تقفيل اليومية».
create function public.mutate_member_count_v1(
  p_key uuid, p_action text, p_member uuid, p_task uuid
) returns jsonb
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
  v_result := private.mutate_member_count_v1_impl(p_key, p_action, p_member, p_task);
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

create function public.list_member_counts_v1()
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
  v_result := private.list_member_counts_v1_impl();
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

revoke all on function public.mutate_member_count_v1(uuid, text, uuid, uuid),
  public.list_member_counts_v1(),
  public.get_my_member_count_v1(),
  public.submit_member_count_v1(uuid, uuid, jsonb)
  from public, anon;
grant execute on function public.mutate_member_count_v1(uuid, text, uuid, uuid),
  public.list_member_counts_v1(),
  public.get_my_member_count_v1(),
  public.submit_member_count_v1(uuid, uuid, jsonb)
  to authenticated;

notify pgrst, 'reload schema';

commit;
