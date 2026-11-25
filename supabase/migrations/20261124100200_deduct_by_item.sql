-- Owner feedback of 2026-11-24: «إضافة أو تعديل وزنة» deducts a weight from an
-- item by its name and karat, not from a lot the owner would have to pick.
--
-- 1. `inventory_removal` accepts a line without `lot_id`:
--    {item_name, category, karat, milligrams, count}. It takes the item's
--    stock first in, first out; what is not there goes below zero for a build
--    that can read it (ADR 0051), and is refused otherwise.
-- 2. For such a build a named jewelry item is taken from its own stock only.
--    Before, a sale of «خواتم» with no rings in stock took other items'
--    weight; now «خواتم» itself goes below zero and the other rows stay.
--    Older builds keep the old order (ADR 0043, B-D14).

begin;

do $patch$
declare
  v_def text;
  v_old text;
  v_new text;
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'private.consume_fifo_named(uuid, uuid, text, smallint, bigint, bigint, text, text)'::regprocedure
    ),
    E'\r\n', E'\n'
  );
  v_old := E'      and lot.karat = p_karat and lot.stock_class = ''owned_available''\n    order by\n      case';
  v_new := E'      and lot.karat = p_karat and lot.stock_class = ''owned_available''\n'
    || E'      and (\n'
    || E'        not private.signed_balances_enabled()\n'
    || E'        or v_name is null\n'
    || E'        or p_category <> ''worked_jewelry''\n'
    || E'        or private.canonical_jewelry_name(product.name) = v_name\n'
    || E'      )\n'
    || E'    order by\n      case';
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'named_stock_anchor';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);

  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'private.post_inventory_command(uuid, jsonb)'::regprocedure
    ),
    E'\r\n', E'\n'
  );
  v_old := E'  elsif v_kind = ''inventory_removal'' then\n'
    || E'    for v_line in select value from jsonb_array_elements(p_payload -> ''lines'')\n'
    || E'    loop\n';
  v_new := v_old
    || E'      if jsonb_typeof(v_line) = ''object'' and not (v_line ? ''lot_id'') then\n'
    || E'        if v_line - ''item_name'' - ''category'' - ''karat'' - ''milligrams'' - ''count'' <> ''{}''::jsonb\n'
    || E'          or jsonb_typeof(v_line -> ''item_name'') <> ''string''\n'
    || E'          or jsonb_typeof(v_line -> ''category'') <> ''string''\n'
    || E'          or jsonb_typeof(v_line -> ''karat'') <> ''number''\n'
    || E'          or jsonb_typeof(v_line -> ''milligrams'') <> ''string'' then\n'
    || E'          raise exception ''invalid_input'';\n'
    || E'        end if;\n'
    || E'        v_category := v_line ->> ''category'';\n'
    || E'        v_karat := (v_line ->> ''karat'')::smallint;\n'
    || E'        if not private.opening_pair_allowed(v_category, v_karat) then\n'
    || E'          raise exception ''unsupported_category_karat'';\n'
    || E'        end if;\n'
    || E'        v_mg := private.line_milligrams(v_line);\n'
    || E'        if v_category = ''scrap'' then\n'
    || E'          if v_line -> ''count'' <> ''null''::jsonb then raise exception ''invalid_input''; end if;\n'
    || E'          v_count := 0;\n'
    || E'        else\n'
    || E'          v_count := private.line_count(v_line, v_category);\n'
    || E'        end if;\n'
    || E'        perform private.consume_fifo_named(\n'
    || E'          v_shop, v_operation, v_category, v_karat, v_mg, v_count, ''removal'',\n'
    || E'          v_line ->> ''item_name''\n'
    || E'        );\n'
    || E'        perform private.post_account_delta(\n'
    || E'          v_shop, v_operation,\n'
    || E'          case when v_category = ''scrap'' then ''scrap_metal'' else ''saleable_metal'' end,\n'
    || E'          ''gold_mg'', v_category, v_karat, null, -v_mg,\n'
    || E'          ''adjustment_gold_clearing'', false\n'
    || E'        );\n'
    || E'        if v_category <> ''scrap'' then\n'
    || E'          perform private.post_account_delta(\n'
    || E'            v_shop, v_operation, ''saleable_count'', ''count'', v_category,\n'
    || E'            v_karat, null, -v_count, ''adjustment_count_clearing'', false\n'
    || E'          );\n'
    || E'        end if;\n'
    || E'        continue;\n'
    || E'      end if;\n';
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'removal_by_item_anchor';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

notify pgrst, 'reload schema';
commit;
