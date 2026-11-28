-- Owner answers of 2026-11-25 (docs/operations/owner-answers-2026-11-25.md,
-- ADR 0053).
--
-- 1. A coin item needs its weight, like a bullion item.
-- 2. Every shop starts with the base bullion and coin items; he adds his own.
-- 3. The inventory totals also say what was received from traders, by karat.
-- 4. An employee holds sale and purchase only; a partner's grants are the
--    owner's choice as before.
-- 5. «سجل العمليات» keeps the words it had for a stock addition and a stock
--    deduction. A correction that only moves cash still reads «إضافة نقدية» or
--    «خصم نقدية».
-- 6. The closing-count task carries the names the owner added or deleted.
--
-- No read or payload changes shape for an older build.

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

-- 1. A coin item needs its weight.
select pg_temp.patch_fn(
  'private.save_inventory_item(uuid, jsonb)',
  E'  if v_nominal is null and v_action = ''add'' and v_kind = ''bullion'' then\n',
  E'  if v_nominal is null and v_action = ''add''\n'
    || E'    and v_kind in (''bullion'', ''coin'') then\n',
  1
);

-- 2. The base items. A row he deleted stays deleted: nothing is updated.
create function private.seed_base_piece_items(p_shop uuid)
returns void
language sql
security definer
set search_path = ''
as $fn$
  insert into public.bullion_denominations (shop_id, label, nominal_milligrams, active)
  select p_shop, item.label, item.mg, true
  from (values
    ('0.25 جرام', 250::bigint),
    ('0.50 جرام', 500::bigint),
    ('1.00 جرام', 1000::bigint)
  ) as item(label, mg)
  where not exists (
    select 1 from public.bullion_denominations as existing
    where existing.shop_id = p_shop
      and (existing.label = item.label or existing.nominal_milligrams = item.mg)
  );
  insert into public.coin_types (shop_id, label, nominal_milligrams, active)
  select p_shop, item.label, item.mg, true
  from (values
    ('ثمن جنيه', 1000::bigint),
    ('ربع جنيه', 2000::bigint),
    ('نصف جنيه', 4000::bigint),
    ('جنيه', 8000::bigint)
  ) as item(label, mg)
  where not exists (
    select 1 from public.coin_types as existing
    where existing.shop_id = p_shop
      and (existing.label = item.label or existing.nominal_milligrams = item.mg)
  );
$fn$;

revoke all on function private.seed_base_piece_items(uuid)
  from public, anon, authenticated;

create function private.seed_base_piece_items_trg()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  perform private.seed_base_piece_items(new.id);
  return null;
end;
$fn$;

revoke all on function private.seed_base_piece_items_trg()
  from public, anon, authenticated;

create trigger shops_seed_base_piece_items
after insert on public.shops
for each row execute function private.seed_base_piece_items_trg();

select private.seed_base_piece_items(shop.id) from public.shops as shop;

-- 3. What was received from traders, by karat.
create function private.trader_received_by_karat(
  p_shop uuid, p_category text, p_karat smallint
) returns jsonb
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'karat', received.karat,
    'milligrams', received.milligrams::text
  ) order by received.karat), '[]'::jsonb)
  from (
    select receipt.karat, sum(receipt.milligrams)::bigint as milligrams
    from public.inventory_receipts as receipt
    where receipt.shop_id = p_shop
      and receipt.trader_id is not null
      and (p_category is null or receipt.category_code = p_category)
      and (p_karat is null or receipt.karat = p_karat)
    group by receipt.karat
  ) as received;
$fn$;

revoke all on function private.trader_received_by_karat(uuid, text, smallint)
  from public, anon, authenticated;

select pg_temp.patch_fn(
  'public.get_inventory_totals_v1(text, smallint)',
  E'  v_result := public.get_inventory_totals_v1_before_grant_fix(p_category, p_karat);\n',
  E'  v_result := public.get_inventory_totals_v1_before_grant_fix(p_category, p_karat);\n'
    || E'  if v_result ->> ''ok'' = ''true'' then\n'
    || E'    v_result := v_result || pg_catalog.jsonb_build_object(\n'
    || E'      ''trader_received'', private.trader_received_by_karat(\n'
    || E'        private.opening_require_reader_shop(), p_category, p_karat\n'
    || E'      )\n'
    || E'    );\n'
    || E'  end if;\n',
  1
);

-- 4. An employee holds sale and purchase only.
select pg_temp.patch_fn(
  'private.has_shop_permission(uuid, text)',
  E'        and grant_row.permission = p_permission\n',
  E'        and grant_row.permission = p_permission\n'
    || E'        and (membership.role = ''partner''\n'
    || E'          or p_permission in (''sale'', ''purchase''))\n',
  1
);

select pg_temp.patch_fn(
  'public.begin_shop_staff_creation_v1(uuid, text, text, text, text[], text)',
  E'  if p_role = ''partner'' and cardinality(v_grants) = 6 then\n'
    || E'    null; -- full partner\n'
    || E'  end if;\n',
  E'  if p_role = ''employee''\n'
    || E'    and not (v_grants <@ array[''purchase'', ''sale'']::text[]) then\n'
    || E'    raise exception ''invalid_input'';\n'
    || E'  end if;\n',
  1
);

select pg_temp.patch_fn(
  'public.set_shop_staff_grants_v1(uuid, uuid, text[])',
  E'    raise exception ''target_staff_unavailable'';\n  end if;\n',
  E'    raise exception ''target_staff_unavailable'';\n  end if;\n'
    || E'  if not (v_grants <@ array[''purchase'', ''sale'']::text[]) and exists (\n'
    || E'    select 1 from public.shop_memberships\n'
    || E'    where shop_id = v_shop and user_id = p_user_id\n'
    || E'      and role = ''employee'' and revoked_at is null\n'
    || E'  ) then\n'
    || E'    raise exception ''invalid_input'';\n'
    || E'  end if;\n',
  1
);

-- 5. «سجل العمليات»: the words it had.
select pg_temp.patch_fn(
  'private.audit_trail_action_label(text)',
  E'    when ''inventory_addition_confirmed'' then ''إضافة وزنة''\n'
    || E'    when ''inventory_removal_confirmed'' then ''خصم وزنة''\n',
  E'    when ''inventory_addition_confirmed'' then ''إضافة مخزون''\n'
    || E'    when ''inventory_removal_confirmed'' then ''خصم مخزون''\n',
  1
);

-- 6. The closing-count task carries the owner's added and deleted names.
select pg_temp.patch_fn(
  'public.get_my_closing_task_v1()',
  E'  return v_task || jsonb_build_object(''item_names'', v_names);\n',
  E'  return v_task || jsonb_build_object(\n'
    || E'    ''item_names'', v_names,\n'
    || E'    ''item_states'', (\n'
    || E'      select coalesce(jsonb_agg(jsonb_build_object(\n'
    || E'        ''name'', item.name, ''active'', item.active\n'
    || E'      ) order by item.name), ''[]''::jsonb)\n'
    || E'      from (\n'
    || E'        select name, active from public.inventory_item_names\n'
    || E'        where shop_id = v_shop order by name limit 500\n'
    || E'      ) as item\n'
    || E'    )\n'
    || E'  );\n',
  1
);

notify pgrst, 'reload schema';

commit;
