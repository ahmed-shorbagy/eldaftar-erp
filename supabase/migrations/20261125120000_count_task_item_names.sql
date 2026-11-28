-- The closing-count task lists a shop name only if it was ever the shop's own
-- stock (emulator check of 2026-11-25, ADR 0054).
--
-- «استلام ذهب» asks for a name for a weight received from a trader. That name
-- is not an item, but the task listed every name the shop used, so the
-- employee's count form showed it as a row. A name now needs a lot of the
-- shop's own stock, at any time; whether it holds anything today is not
-- looked at, so the task still says nothing about quantities.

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

select pg_temp.patch_fn(
  'public.get_my_closing_task_v1()',
  E'    where product.shop_id = v_shop\n'
    || E'      and (product.category_code, product.karat) in (\n',
  E'    where product.shop_id = v_shop\n'
    || E'      and exists (\n'
    || E'        select 1 from public.inventory_lots as lot\n'
    || E'        where lot.shop_id = v_shop and lot.product_id = product.id\n'
    || E'          and lot.stock_class = ''owned_available''\n'
    || E'      )\n'
    || E'      and (product.category_code, product.karat) in (\n',
  1
);

notify pgrst, 'reload schema';

commit;
