-- Owner answer of 2026-11-27 (C3, ADR 0056 decision 3): «لو بعت 5 جرام خواتم
-- وهو مفيش … واتعمل بالسالب زودت مثلاً 10 جرام … المفروض يبقى 5 جرام».
--
-- The table already showed 5 g, but the stock behind it was two lots: the
-- item's shortfall lot at −5 g / −1 and a new lot of 10 g / 2. The last-piece
-- rule (ADR 0047 D1) read the new lot only, so a sale of two pieces took the
-- whole 10 g and a sale of the one piece really left did not count as the
-- last piece.
--
-- 1. Stock added to an item first fills what the item is missing, weight and
--    pieces, and only the rest becomes a new lot. This is in
--    `private.create_stock_lot`, the one place every addition goes through:
--    «إضافة أو تعديل وزنة», a purchase kept in stock, a customer return,
--    «تحويل كسر إلى مخزون», a trader's weight added to stock, and the reversal
--    behind an edited or deleted sale.
-- 2. The last-piece rule reads the item's balance, shortfall lot included, for
--    a build that can read a balance below zero.
--
-- Scrap is untouched: it has no pieces and no last-piece rule. Trader and
-- pending stock and opening lots are untouched.

begin;

create or replace function private.create_stock_lot(
  p_shop uuid, p_operation uuid, p_name text, p_category text, p_karat smallint,
  p_mg bigint, p_count bigint, p_class text, p_trader uuid, p_legacy boolean,
  p_denom uuid, p_coin uuid, p_kind text, p_mode text
) returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_product uuid;
  v_lot uuid;
  v_count bigint := case when p_category = 'scrap' then 0 else p_count end;
  v_rest_mg bigint := p_mg;
  v_rest_count bigint := p_count;
  v_short record;
  v_short_mg bigint;
  v_short_count bigint;
  v_fill_mg bigint;
  v_fill_count bigint;
  v_filled uuid;
  v_label text;
begin
  if p_mg is null or p_mg <= 0 then raise exception 'invalid_input'; end if;
  if p_category = 'scrap' then
    if p_count is not null then raise exception 'invalid_input'; end if;
  elsif p_count is null or p_count <= 0 then
    raise exception 'invalid_input';
  end if;
  if p_denom is not null and (
    p_category <> 'bullion' or not exists (
      select 1 from public.bullion_denominations as denomination
      where denomination.id = p_denom and denomination.shop_id = p_shop
        and denomination.active
    )
  ) then raise exception 'invalid_input'; end if;
  if p_coin is not null and (
    p_category <> 'coin' or not exists (
      select 1 from public.coin_types as coin
      where coin.id = p_coin and coin.shop_id = p_shop and coin.active
    )
  ) then raise exception 'invalid_input'; end if;
  if p_trader is not null and not exists (
    select 1 from public.traders as trader
    where trader.id = p_trader and trader.shop_id = p_shop
  ) then raise exception 'not_found'; end if;
  v_product := private.inventory_product_id(p_shop, p_name, p_category, p_karat);

  -- An addition is counted against the item's balance: what the item is
  -- below zero by is filled first (owner answer of 2026-11-27, C3).
  if p_class = 'owned_available' and not p_legacy and p_category <> 'scrap' then
    if p_denom is not null then
      select item.label into v_label from public.bullion_denominations as item
      where item.shop_id = p_shop and item.id = p_denom;
    elsif p_coin is not null then
      select item.label into v_label from public.coin_types as item
      where item.shop_id = p_shop and item.id = p_coin;
    end if;
    for v_short in
      select lot.id
      from public.inventory_lots as lot
      join public.inventory_products as product
        on product.shop_id = lot.shop_id and product.id = lot.product_id
      where lot.shop_id = p_shop and lot.category_code = p_category
        and lot.karat = p_karat and lot.stock_class = 'owned_available'
        and lot.allows_negative
        and case
          when p_category = 'worked_jewelry' then
            private.canonical_jewelry_name(product.name)
              = private.canonical_jewelry_name(p_name)
          when coalesce(p_denom, p_coin) is not null then
            coalesce(lot.denomination_id, lot.coin_type_id) = coalesce(p_denom, p_coin)
            or (
              coalesce(lot.denomination_id, lot.coin_type_id) is null
              and product.name = v_label
            )
          else
            coalesce(lot.denomination_id, lot.coin_type_id) is null
            and product.name = pg_catalog.btrim(p_name)
        end
      order by lot.created_at, lot.id
      for update of lot
    loop
      exit when v_rest_mg = 0 and v_rest_count = 0;
      select remaining.milligrams, remaining.piece_count
        into v_short_mg, v_short_count
      from private.lot_remaining(v_short.id) as remaining;
      v_fill_mg := case when v_short_mg < 0
        then least(v_rest_mg, -v_short_mg) else 0 end;
      v_fill_count := case when v_short_count < 0
        then least(v_rest_count, -v_short_count) else 0 end;
      if v_fill_mg = 0 and v_fill_count = 0 then continue; end if;
      perform private.add_lot_movement(
        p_shop, v_short.id, p_operation, v_fill_mg, v_fill_count, p_kind, p_mode
      );
      v_rest_mg := v_rest_mg - v_fill_mg;
      v_rest_count := v_rest_count - v_fill_count;
      v_filled := v_short.id;
    end loop;
    if v_filled is not null then
      if v_rest_mg = 0 and v_rest_count = 0 then
        return v_filled;
      end if;
      if v_rest_mg = 0 or v_rest_count = 0 then
        -- An ordinary lot holds weight and pieces together. What is left of
        -- one alone stays on the item's shortfall lot, which may hold either.
        perform private.add_lot_movement(
          p_shop, v_filled, p_operation, v_rest_mg, v_rest_count, p_kind, p_mode
        );
        return v_filled;
      end if;
    end if;
  end if;

  insert into public.inventory_lots (
    shop_id, product_id, category_code, karat, display_name,
    original_milligrams, original_count, tracks_count, stock_class, trader_id,
    legacy_aggregate, denomination_id, coin_type_id, origin_operation_id
  ) values (
    p_shop, v_product, p_category, p_karat, btrim(p_name),
    v_rest_mg, v_rest_count, p_category <> 'scrap', p_class, p_trader,
    p_legacy, p_denom, p_coin, case when p_legacy then null else p_operation end
  ) returning id into v_lot;
  perform private.add_lot_movement(
    p_shop, v_lot, case when p_legacy then null else p_operation end,
    v_rest_mg, coalesce(case when p_category = 'scrap' then v_count else v_rest_count end, 0),
    p_kind, p_mode
  );
  return v_lot;
end;
$fn$;

revoke all on function private.create_stock_lot(
  uuid, uuid, text, text, smallint, bigint, bigint, text, uuid, boolean,
  uuid, uuid, text, text
) from public, anon, authenticated;

-- The last-piece rule reads the item's balance.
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
  v_old := E'      and remaining.milligrams > 0 and remaining.piece_count > 0;\n'
    || E'    if v_named_count = p_count';
  v_new := E'      and (\n'
    || E'        private.signed_balances_enabled()\n'
    || E'        or (remaining.milligrams > 0 and remaining.piece_count > 0)\n'
    || E'      );\n'
    || E'    if v_named_count = p_count';
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'last_piece_balance_anchor';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

notify pgrst, 'reload schema';

commit;
