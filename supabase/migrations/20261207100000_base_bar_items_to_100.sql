-- Owner note A10 of 2026-12-07 (ADR 0058): every shop, existing and new, has
-- the base bar items up to 100 grams, named as the form names them. The ounce
-- is «31.10 جرام». A bar of 30 waits for the owner's answer (plan question 1).
--
-- The rule of ADR 0053 decision 7 still holds: an item is added only when the
-- shop has no item of that name or weight, active or not, so an item he
-- deleted (kept as an inactive row) stays deleted and nothing is updated.
-- The new-shop trigger of 20261125100000 calls this function and needs no
-- change. The coin list is unchanged.

create or replace function private.seed_base_piece_items(p_shop uuid)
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
    ('1.00 جرام', 1000::bigint),
    ('2.50 جرام', 2500::bigint),
    ('5.00 جرام', 5000::bigint),
    ('10.00 جرام', 10000::bigint),
    ('20.00 جرام', 20000::bigint),
    ('31.10 جرام', 31100::bigint),
    ('50.00 جرام', 50000::bigint),
    ('100.00 جرام', 100000::bigint)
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

select private.seed_base_piece_items(shop.id) from public.shops as shop;
