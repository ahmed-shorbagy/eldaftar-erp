-- Owner feedback of 2026-11-24, second reading of the voice notes.
--
-- 1. Bullion and coin stock follows its item. The details behind «عدد السبائك»,
--    «وزن السبائك», «عدد الجنيهات» and «وزن الجنيهات» are grouped by the lot's
--    item, but a deduction or a sale named an item by text only and took the
--    oldest bars of any item, and a ledger purchase never set the item. Now a
--    line that names an item moves that item's stock and goes below zero on
--    that item when it has none (ADR 0051). A line names an item when its name
--    is the item's label, or when its weight for one piece is the weight of
--    exactly one active item. A line that matches no item behaves as before.
--    Only for a request that carries the signed-balances header; older builds
--    keep the old order.
-- 2. «سجل العمليات» says «إضافة وزنة», «خصم وزنة», and for a correction that only
--    moves cash «إضافة نقدية» or «خصم نقدية». The key and shape of the read are
--    unchanged; only the label text differs.

begin;

create or replace function pg_temp.patch_fn(
  p_fn regprocedure, p_old text, p_new text, p_expected integer
) returns void language plpgsql as $patch$
declare
  v_def text;
  v_found integer;
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(p_fn), E'\r\n', E'\n'
  );
  v_found := (
    pg_catalog.length(v_def)
    - pg_catalog.length(pg_catalog.replace(v_def, p_old, ''))
  ) / pg_catalog.length(p_old);
  if v_found <> p_expected then
    raise exception 'patch_anchor % expected % found %', p_fn, p_expected, v_found;
  end if;
  execute pg_catalog.replace(v_def, p_old, p_new);
end;
$patch$;

-- The bullion or coin item a line names, or null.
create function private.resolve_piece_item(
  p_shop uuid, p_category text, p_name text, p_mg bigint, p_count bigint,
  p_active_only boolean
) returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_name text := pg_catalog.btrim(coalesce(p_name, ''));
  v_unit bigint;
  v_id uuid;
  v_matches integer;
begin
  if p_category not in ('bullion', 'coin') then return null; end if;
  if p_count is not null and p_count > 0 and p_mg is not null and p_mg > 0
    and p_mg % p_count = 0 then
    v_unit := p_mg / p_count;
  end if;
  if p_category = 'bullion' then
    select item.id into v_id
    from public.bullion_denominations as item
    where item.shop_id = p_shop and item.label = v_name
      and (item.active or not p_active_only);
    if v_id is not null or v_unit is null then return v_id; end if;
    select count(*)::integer, (pg_catalog.array_agg(item.id))[1]
      into v_matches, v_id
    from public.bullion_denominations as item
    where item.shop_id = p_shop and item.active
      and item.nominal_milligrams = v_unit;
  else
    select item.id into v_id
    from public.coin_types as item
    where item.shop_id = p_shop and item.label = v_name
      and (item.active or not p_active_only);
    if v_id is not null or v_unit is null then return v_id; end if;
    select count(*)::integer, (pg_catalog.array_agg(item.id))[1]
      into v_matches, v_id
    from public.coin_types as item
    where item.shop_id = p_shop and item.active
      and item.nominal_milligrams = v_unit;
  end if;
  if v_matches = 1 then return v_id; end if;
  return null;
end;
$fn$;

revoke all on function private.resolve_piece_item(uuid, text, text, bigint, bigint, boolean)
  from public, anon, authenticated;

-- The item of a new lot of [p_want] ('bullion' or 'coin'), for a build that
-- reads the new rule.
create function private.lot_piece_item(
  p_shop uuid, p_category text, p_want text, p_name text, p_mg bigint,
  p_count bigint
) returns uuid
language sql
stable
security definer
set search_path = ''
as $fn$
  select case
    when p_category = p_want and private.signed_balances_enabled()
      then private.resolve_piece_item(p_shop, p_category, p_name, p_mg, p_count, true)
  end;
$fn$;

revoke all on function private.lot_piece_item(uuid, text, text, text, bigint, bigint)
  from public, anon, authenticated;

-- What an item does not have comes from that item's own shortfall lot.
create function private.take_item_shortfall(
  p_shop uuid, p_operation uuid, p_category text, p_karat smallint,
  p_mg bigint, p_count bigint, p_kind text, p_item uuid
) returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_label text;
  v_product uuid;
  v_lot uuid;
begin
  if not private.signed_balances_enabled() then
    raise exception 'negative_owned_balance';
  end if;
  if p_category not in ('bullion', 'coin') or p_item is null
    or p_mg < 0 or p_count < 0 or (p_mg = 0 and p_count = 0) then
    raise exception 'invalid_input';
  end if;
  if p_category = 'bullion' then
    select item.label into v_label from public.bullion_denominations as item
    where item.shop_id = p_shop and item.id = p_item;
  else
    select item.label into v_label from public.coin_types as item
    where item.shop_id = p_shop and item.id = p_item;
  end if;
  if v_label is null then raise exception 'not_found'; end if;
  select lot.id into v_lot
  from public.inventory_lots as lot
  where lot.shop_id = p_shop and lot.category_code = p_category
    and lot.karat = p_karat and lot.stock_class = 'owned_available'
    and lot.allows_negative
    and case p_category when 'bullion' then lot.denomination_id
      else lot.coin_type_id end = p_item
  order by lot.created_at, lot.id
  limit 1
  for update;
  if v_lot is null then
    v_product := private.inventory_product_id(p_shop, v_label, p_category, p_karat);
    insert into public.inventory_lots (
      shop_id, product_id, category_code, karat, display_name,
      original_milligrams, original_count, tracks_count, stock_class,
      trader_id, legacy_aggregate, denomination_id, coin_type_id,
      origin_operation_id, allows_negative
    ) values (
      p_shop, v_product, p_category, p_karat, v_label,
      0, 0, true, 'owned_available',
      null, false,
      case when p_category = 'bullion' then p_item end,
      case when p_category = 'coin' then p_item end,
      p_operation, true
    ) returning id into v_lot;
  end if;
  perform private.add_lot_movement(
    p_shop, v_lot, p_operation, -p_mg, -p_count, p_kind, 'deterministic_fifo'
  );
end;
$fn$;

revoke all on function private.take_item_shortfall(uuid, uuid, text, smallint, bigint, bigint, text, uuid)
  from public, anon, authenticated;

-- A deduction or a sale that names a bullion or coin item takes that item.
select pg_temp.patch_fn(
  'private.consume_fifo_named(uuid, uuid, text, smallint, bigint, bigint, text, text)',
  E'  v_adjust_mg bigint;\nbegin\n',
  E'  v_adjust_mg bigint;\n  v_item uuid;\n  v_item_label text;\nbegin\n',
  1
);

select pg_temp.patch_fn(
  'private.consume_fifo_named(uuid, uuid, text, smallint, bigint, bigint, text, text)',
  E'  order by lot.id for update;\n  -- O1 (owner answer 2026-11-11)',
  E'  order by lot.id for update;\n'
    || E'  if private.signed_balances_enabled() and p_category in (''bullion'', ''coin'') then\n'
    || E'    v_item := private.resolve_piece_item(p_shop, p_category, p_name, p_mg, p_count, false);\n'
    || E'    if v_item is not null and p_category = ''bullion'' then\n'
    || E'      select item.label into v_item_label from public.bullion_denominations as item\n'
    || E'      where item.shop_id = p_shop and item.id = v_item;\n'
    || E'    elsif v_item is not null then\n'
    || E'      select item.label into v_item_label from public.coin_types as item\n'
    || E'      where item.shop_id = p_shop and item.id = v_item;\n'
    || E'    end if;\n'
    || E'  end if;\n'
    || E'  -- O1 (owner answer 2026-11-11)',
  1
);

select pg_temp.patch_fn(
  'private.consume_fifo_named(uuid, uuid, text, smallint, bigint, bigint, text, text)',
  E'        or private.canonical_jewelry_name(product.name) = v_name\n      )\n    order by\n      case\n',
  E'        or private.canonical_jewelry_name(product.name) = v_name\n      )\n'
    || E'      and (\n'
    || E'        v_item is null\n'
    || E'        or case p_category when ''bullion'' then lot.denomination_id\n'
    || E'          else lot.coin_type_id end = v_item\n'
    || E'        or (\n'
    || E'          case p_category when ''bullion'' then lot.denomination_id\n'
    || E'            else lot.coin_type_id end is null\n'
    || E'          and product.name = v_item_label\n'
    || E'        )\n'
    || E'      )\n'
    || E'    order by\n      case\n',
  1
);

select pg_temp.patch_fn(
  'private.consume_fifo_named(uuid, uuid, text, smallint, bigint, bigint, text, text)',
  E'  if v_need_mg <> 0 or v_need_count <> 0 then\n'
    || E'    perform private.take_shortfall(\n'
    || E'      p_shop, p_operation, p_category, p_karat, v_need_mg, v_need_count,\n'
    || E'      p_kind, p_name\n'
    || E'    );\n'
    || E'  end if;\n',
  E'  if (v_need_mg <> 0 or v_need_count <> 0) and v_item is not null then\n'
    || E'    perform private.take_item_shortfall(\n'
    || E'      p_shop, p_operation, p_category, p_karat, v_need_mg, v_need_count,\n'
    || E'      p_kind, v_item\n'
    || E'    );\n'
    || E'  elsif v_need_mg <> 0 or v_need_count <> 0 then\n'
    || E'    perform private.take_shortfall(\n'
    || E'      p_shop, p_operation, p_category, p_karat, v_need_mg, v_need_count,\n'
    || E'      p_kind, p_name\n'
    || E'    );\n'
    || E'  end if;\n',
  1
);

-- A purchase, a customer return or a scrap move that brings in bullion or
-- coins puts them under the item the line names.
select pg_temp.patch_fn(
  'private.apply_operation_lots_before_compensation(uuid, uuid)',
  E'        ''owned_available'', null, false, v_denom, v_coin, ''purchase'', ''purchase_line''\n',
  E'        ''owned_available'', null, false,\n'
    || E'        coalesce(v_denom, private.lot_piece_item(p_shop, v_category, ''bullion'', v_name, v_mg, v_count)),\n'
    || E'        coalesce(v_coin, private.lot_piece_item(p_shop, v_category, ''coin'', v_name, v_mg, v_count)),\n'
    || E'        ''purchase'', ''purchase_line''\n',
  1
);

select pg_temp.patch_fn(
  'private.apply_operation_lots_before_compensation(uuid, uuid)',
  E'        ''owned_available'', null, false, null, null, ''return'', ''manual''\n',
  E'        ''owned_available'', null, false,\n'
    || E'        private.lot_piece_item(p_shop, v_line ->> ''category'', ''bullion'', v_line ->> ''item_name'',\n'
    || E'          private.line_milligrams(v_line), private.line_count(v_line, v_line ->> ''category'')),\n'
    || E'        private.lot_piece_item(p_shop, v_line ->> ''category'', ''coin'', v_line ->> ''item_name'',\n'
    || E'          private.line_milligrams(v_line), private.line_count(v_line, v_line ->> ''category'')),\n'
    || E'        ''return'', ''manual''\n',
  1
);

select pg_temp.patch_fn(
  'private.apply_operation_lots_before_compensation(uuid, uuid)',
  E'      v_mg, v_count, ''owned_available'', null, false, null, null,\n      ''conversion_in'', ''manual''\n',
  E'      v_mg, v_count, ''owned_available'', null, false,\n'
    || E'      private.lot_piece_item(p_shop, v_category, ''bullion'', v_payload ->> ''item_name'', v_mg, v_count),\n'
    || E'      private.lot_piece_item(p_shop, v_category, ''coin'', v_payload ->> ''item_name'', v_mg, v_count),\n'
    || E'      ''conversion_in'', ''manual''\n',
  1
);

-- «سجل العمليات» in the owner's words.
select pg_temp.patch_fn(
  'private.audit_trail_action_label(text)',
  E'    when ''inventory_addition_confirmed'' then ''إضافة مخزون''\n'
    || E'    when ''inventory_removal_confirmed'' then ''خصم مخزون''\n',
  E'    when ''inventory_addition_confirmed'' then ''إضافة وزنة''\n'
    || E'    when ''inventory_removal_confirmed'' then ''خصم وزنة''\n',
  1
);

-- A correction that only moves cash is «إضافة نقدية» or «خصم نقدية».
create function private.audit_trail_entry_label(
  p_action text, p_shop uuid, p_operation uuid
) returns text
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_payload jsonb;
  v_plus integer;
  v_minus integer;
begin
  if p_action is distinct from 'inventory_correction_confirmed' then
    return private.audit_trail_action_label(p_action);
  end if;
  select detail.payload into v_payload
  from public.financial_operation_details as detail
  where detail.shop_id = p_shop and detail.operation_id = p_operation;
  if pg_catalog.jsonb_typeof(v_payload -> 'cash_deltas') = 'array'
    and pg_catalog.jsonb_array_length(v_payload -> 'cash_deltas') > 0
    and pg_catalog.jsonb_typeof(v_payload -> 'metal_deltas') = 'array'
    and pg_catalog.jsonb_array_length(v_payload -> 'metal_deltas') = 0 then
    select
      count(*) filter (where (line.value ->> 'piastres') ~ '^[0-9]+$')::integer,
      count(*) filter (where (line.value ->> 'piastres') ~ '^-[0-9]+$')::integer
      into v_plus, v_minus
    from pg_catalog.jsonb_array_elements(v_payload -> 'cash_deltas') as line(value);
    if v_plus > 0 and v_minus = 0 then return 'إضافة نقدية'; end if;
    if v_minus > 0 and v_plus = 0 then return 'خصم نقدية'; end if;
  end if;
  return private.audit_trail_action_label(p_action);
end;
$fn$;

revoke all on function private.audit_trail_entry_label(text, uuid, uuid)
  from public, anon, authenticated;

select pg_temp.patch_fn(
  'public.list_shop_audit_trail_v1(text, timestamp with time zone, uuid, integer)',
  E'        ''action_label'', private.audit_trail_action_label(entry.action),\n',
  E'        ''action_label'', private.audit_trail_entry_label(\n'
    || E'          entry.action, v_shop, entry.operation_id\n'
    || E'        ),\n',
  1
);

notify pgrst, 'reload schema';
commit;
