-- Owner feedback of 2026-11-24 (ADR 0052): «إضافة أو حذف صنف» on «الجرد الفوري».
--
-- 1. `inventory_item_names` holds the shop's own decisions about jewelry item
--    names: `active = true` is a name the owner added, shown in the table
--    with zeros before it has stock; `active = false` is a name he deleted,
--    built-in or his own. A name with no row behaves as before.
-- 2. `save_inventory_item_v1` adds or deletes a jewelry name, a bullion item
--    (`bullion_denominations`) or a coin item (`coin_types`). Delete is
--    refused with `item_has_stock` while the item holds weight or pieces.
-- 3. Bullion and coin items may change `active` and nothing else; they were
--    append-only, so an item could never be removed.
--
-- Older builds are not affected: no existing read or payload changes shape.

begin;

create table public.inventory_item_names (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops (id),
  name text not null,
  active boolean not null,
  created_at timestamptz not null default pg_catalog.clock_timestamp(),
  updated_at timestamptz not null default pg_catalog.clock_timestamp(),
  constraint inventory_item_names_shop_id_id_key unique (shop_id, id),
  constraint inventory_item_names_name_key unique (shop_id, name),
  constraint inventory_item_names_name_check check (
    nullif(btrim(name), '') is not null and char_length(name) <= 120
    and name = btrim(name)
  )
);

comment on table public.inventory_item_names is
  'Jewelry item names a shop added (active) or deleted (not active).';

create function private.catalog_active_only()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if tg_op = 'DELETE' then
    raise exception 'audit_append_only';
  end if;
  if (pg_catalog.to_jsonb(new) - 'active' - 'updated_at')
    is distinct from (pg_catalog.to_jsonb(old) - 'active' - 'updated_at') then
    raise exception 'audit_append_only';
  end if;
  return new;
end;
$fn$;

revoke all on function private.catalog_active_only()
  from public, anon, authenticated;

create trigger inventory_item_names_active_only
before update or delete on public.inventory_item_names
for each row execute function private.catalog_active_only();

drop trigger bullion_denominations_append_only on public.bullion_denominations;
create trigger bullion_denominations_active_only
before update or delete on public.bullion_denominations
for each row execute function private.catalog_active_only();

drop trigger coin_types_append_only on public.coin_types;
create trigger coin_types_active_only
before update or delete on public.coin_types
for each row execute function private.catalog_active_only();

alter table public.inventory_item_names enable row level security;
revoke all on table public.inventory_item_names from public, anon, authenticated;
grant select on table public.inventory_item_names to authenticated;
create policy inventory_item_names_select_owner
  on public.inventory_item_names for select to authenticated
  using (private.opening_financial_visible(shop_id));

do $service$
begin
  if exists (select 1 from pg_catalog.pg_roles where rolname = 'service_role') then
    revoke insert, update, delete, truncate
      on table public.inventory_item_names from service_role;
    grant select on table public.inventory_item_names to service_role;
  end if;
end;
$service$;

-- A change to the item names is an inventory change for the other sessions.
do $patch$
declare
  v_def text;
  v_old text := E'    when ''coin_types'' then ''inventory''\n';
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef('private.shop_sync_touch()'::regprocedure),
    E'\r\n', E'\n'
  );
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'shop_sync_touch_anchor';
  end if;
  execute pg_catalog.replace(
    v_def, v_old,
    v_old || E'    when ''inventory_item_names'' then ''inventory''\n'
  );
end;
$patch$;

create trigger shop_sync_inventory_item_names
after insert or update or delete on public.inventory_item_names
for each row execute function private.shop_sync_touch();

alter table public.inventory_catalog_events
  drop constraint inventory_catalog_events_action_check,
  add constraint inventory_catalog_events_action_check check (action in (
    'product_saved', 'bullion_denomination_saved', 'coin_type_saved',
    'trader_saved', 'item_added', 'item_deleted'
  ));

create function private.save_inventory_item(p_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_gate jsonb;
  v_shop uuid;
  v_actor uuid;
  v_action text;
  v_kind text;
  v_name text;
  v_nominal bigint;
  v_id uuid;
  v_active boolean;
  v_old_nominal bigint;
  v_result jsonb;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object'
    or p_payload ->> 'kind' is distinct from 'inventory_item'
    or p_payload - 'version' - 'kind' - 'expected_day_id' - 'expected_day_version'
      - 'action' - 'item_kind' - 'name' - 'nominal_milligrams' <> '{}'::jsonb
    or jsonb_typeof(p_payload -> 'action') is distinct from 'string'
    or jsonb_typeof(p_payload -> 'item_kind') is distinct from 'string'
    or jsonb_typeof(p_payload -> 'name') is distinct from 'string'
    or not (p_payload ? 'nominal_milligrams') then
    raise exception 'invalid_input';
  end if;
  v_action := p_payload ->> 'action';
  v_kind := p_payload ->> 'item_kind';
  v_name := p_payload ->> 'name';
  if v_action not in ('add', 'delete')
    or v_kind not in ('jewelry', 'bullion', 'coin')
    or v_name is distinct from pg_catalog.btrim(v_name)
    or v_name = '' or char_length(v_name) > 120 then
    raise exception 'invalid_input';
  end if;
  if p_payload -> 'nominal_milligrams' = 'null'::jsonb then
    v_nominal := null;
  elsif jsonb_typeof(p_payload -> 'nominal_milligrams') <> 'string' then
    raise exception 'invalid_input';
  else
    v_nominal := private.opening_checked_bigint(
      private.opening_parse_amount(p_payload ->> 'nominal_milligrams'));
    if v_nominal <= 0 then raise exception 'invalid_input'; end if;
  end if;
  -- Only a new bullion or coin item carries a weight; bullion must.
  if v_nominal is not null and (v_action = 'delete' or v_kind = 'jewelry') then
    raise exception 'invalid_input';
  end if;
  if v_nominal is null and v_action = 'add' and v_kind = 'bullion' then
    raise exception 'invalid_input';
  end if;
  if v_kind = 'jewelry' and (
    v_name <> private.canonical_jewelry_name(v_name)
    or v_name in ('جنيهات', 'سبائك', 'كسر', 'أخرى', 'رصيد افتتاحي مجمّع')
  ) then
    raise exception 'invalid_input';
  end if;

  v_gate := private.begin_catalog_command(p_key, p_payload);
  if v_gate ->> 'replayed' = 'true' then return v_gate; end if;
  v_shop := (v_gate ->> 'shop_id')::uuid;
  v_actor := (v_gate ->> 'actor')::uuid;

  if v_kind = 'jewelry' then
    if v_action = 'delete' and exists (
      select 1
      from public.inventory_lots as lot
      join public.inventory_products as product
        on product.shop_id = lot.shop_id and product.id = lot.product_id
      join public.inventory_lot_movements as movement
        on movement.shop_id = lot.shop_id and movement.lot_id = lot.id
      where lot.shop_id = v_shop
        and lot.category_code = 'worked_jewelry'
        and private.canonical_jewelry_name(product.name) = v_name
      group by lot.karat, lot.stock_class
      having coalesce(sum(movement.delta_milligrams), 0) <> 0
        or coalesce(sum(movement.delta_count), 0) <> 0
    ) then
      raise exception 'item_has_stock';
    end if;
    insert into public.inventory_item_names (shop_id, name, active)
    values (v_shop, v_name, v_action = 'add')
    on conflict on constraint inventory_item_names_name_key do update
      set active = excluded.active, updated_at = pg_catalog.clock_timestamp()
    returning id into v_id;
  elsif v_kind = 'bullion' then
    select item.id, item.active, item.nominal_milligrams
      into v_id, v_active, v_old_nominal
    from public.bullion_denominations as item
    where item.shop_id = v_shop and item.label = v_name;
    if v_action = 'add' then
      if v_id is null then
        insert into public.bullion_denominations (shop_id, label, nominal_milligrams, active)
        values (v_shop, v_name, v_nominal, true) returning id into v_id;
      elsif v_active or v_old_nominal <> v_nominal then
        raise exception 'item_exists';
      else
        update public.bullion_denominations set active = true where id = v_id;
      end if;
    else
      if v_id is null then raise exception 'not_found'; end if;
      if exists (
        select 1
        from public.inventory_lots as lot
        join public.inventory_lot_movements as movement
          on movement.shop_id = lot.shop_id and movement.lot_id = lot.id
        where lot.shop_id = v_shop and lot.denomination_id = v_id
        group by lot.karat, lot.stock_class
        having coalesce(sum(movement.delta_milligrams), 0) <> 0
          or coalesce(sum(movement.delta_count), 0) <> 0
      ) then
        raise exception 'item_has_stock';
      end if;
      update public.bullion_denominations set active = false
      where id = v_id and active;
    end if;
  else
    select item.id, item.active, item.nominal_milligrams
      into v_id, v_active, v_old_nominal
    from public.coin_types as item
    where item.shop_id = v_shop and item.label = v_name;
    if v_action = 'add' then
      if v_id is null then
        insert into public.coin_types (shop_id, label, nominal_milligrams, active)
        values (v_shop, v_name, v_nominal, true) returning id into v_id;
      elsif v_active or v_old_nominal is distinct from v_nominal then
        raise exception 'item_exists';
      else
        update public.coin_types set active = true where id = v_id;
      end if;
    else
      if v_id is null then raise exception 'not_found'; end if;
      if exists (
        select 1
        from public.inventory_lots as lot
        join public.inventory_lot_movements as movement
          on movement.shop_id = lot.shop_id and movement.lot_id = lot.id
        where lot.shop_id = v_shop and lot.coin_type_id = v_id
        group by lot.karat, lot.stock_class
        having coalesce(sum(movement.delta_milligrams), 0) <> 0
          or coalesce(sum(movement.delta_count), 0) <> 0
      ) then
        raise exception 'item_has_stock';
      end if;
      update public.coin_types set active = false where id = v_id and active;
    end if;
  end if;

  v_result := jsonb_build_object('ok', true, 'id', v_id, 'replayed', false);
  insert into public.inventory_catalog_events (
    shop_id, actor_user_id, action, details
  ) values (
    v_shop, v_actor,
    case v_action when 'add' then 'item_added' else 'item_deleted' end,
    jsonb_build_object('id', v_id, 'item_kind', v_kind, 'name', v_name)
  );
  insert into public.inventory_catalog_requests (
    shop_id, idempotency_key, payload, payload_sha256, result
  ) values (
    v_shop, p_key, p_payload, decode(v_gate ->> 'hash', 'hex'), v_result
  );
  return v_result;
end;
$fn$;

revoke all on function private.save_inventory_item(uuid, jsonb)
  from public, anon, authenticated;

create function public.save_inventory_item_v1(
  p_idempotency_key uuid, p_payload jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if p_payload ->> 'kind' is distinct from 'inventory_item' then
    raise exception 'invalid_input';
  end if;
  perform private.allow_member_permission('inventory');
  return private.save_inventory_item(p_idempotency_key, p_payload);
end;
$fn$;

revoke all on function public.save_inventory_item_v1(uuid, jsonb)
  from public, anon;
grant execute on function public.save_inventory_item_v1(uuid, jsonb)
  to authenticated;

notify pgrst, 'reload schema';
commit;
