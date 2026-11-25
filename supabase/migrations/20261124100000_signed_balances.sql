-- Owner feedback of 2026-11-24 (ADR 0051): a sale, a purchase or any other
-- deduction goes through when cash or stock is short, and the balance goes
-- below zero.
--
-- The rule applies only to a request that declares it can read a balance
-- below zero (header `x-eldafttar-signed-balances: 1`). Older builds parse
-- every balance as unsigned, so for them every check below stays as it was.
--
-- Stock that is not there is taken from a shortfall lot: one lot per item,
-- category and karat that may go below zero. Lot and journal quantities
-- still match per category and karat (private.assert_shop_lots).

begin;

create function private.signed_balances_enabled()
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(
    (
      nullif(pg_catalog.current_setting('request.headers', true), '')::jsonb
        ->> 'x-eldafttar-signed-balances'
    ) = '1',
    false
  );
$fn$;

revoke all on function private.signed_balances_enabled()
  from public, anon, authenticated;

alter table public.inventory_lots
  add column allows_negative boolean not null default false;

alter table public.inventory_lots
  drop constraint inventory_lots_weight_check,
  add constraint inventory_lots_weight_check check (
    original_milligrams > 0
    or (allows_negative and original_milligrams = 0)
  );

alter table public.inventory_lots
  drop constraint inventory_lots_count_check,
  add constraint inventory_lots_count_check check (
    (category_code = 'scrap' and not tracks_count and original_count is null)
    or (
      category_code <> 'scrap' and tracks_count
      and (original_count > 0 or (allows_negative and original_count = 0))
    )
  );

comment on column public.inventory_lots.allows_negative is
  'A shortfall lot: holds what was sold or deducted beyond the stock on hand.';

create function pg_temp.patch_fn(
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

-- A shortfall lot may go below zero and need not end weight and count together.
select pg_temp.patch_fn(
  'private.add_lot_movement(uuid, uuid, uuid, bigint, bigint, text, text)',
  $old$  if v_mg < 0 or v_count < 0 then raise exception 'negative_owned_balance'; end if;
  if v_lot.tracks_count and (v_mg = 0) <> (v_count = 0) then
    raise exception 'stock_pair_mismatch';
  end if;$old$,
  $new$  if not v_lot.allows_negative then
    if v_mg < 0 or v_count < 0 then raise exception 'negative_owned_balance'; end if;
    if v_lot.tracks_count and (v_mg = 0) <> (v_count = 0) then
      raise exception 'stock_pair_mismatch';
    end if;
  end if;$new$,
  1
);

create function private.take_shortfall(
  p_shop uuid, p_operation uuid, p_category text, p_karat smallint,
  p_mg bigint, p_count bigint, p_kind text, p_name text
) returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_tracks boolean := p_category <> 'scrap';
  v_name text := coalesce(
    nullif(pg_catalog.btrim(coalesce(p_name, '')), ''),
    case when p_category = 'scrap' then 'كسر' else 'رصيد افتتاحي مجمّع' end
  );
  v_product uuid;
  v_lot uuid;
begin
  if not private.signed_balances_enabled() then
    raise exception 'negative_owned_balance';
  end if;
  if p_mg < 0 or p_count < 0 or (p_mg = 0 and p_count = 0) then
    raise exception 'invalid_input';
  end if;
  v_product := private.inventory_product_id(p_shop, v_name, p_category, p_karat);
  select lot.id into v_lot
  from public.inventory_lots as lot
  where lot.shop_id = p_shop and lot.product_id = v_product
    and lot.category_code = p_category and lot.karat = p_karat
    and lot.stock_class = 'owned_available' and lot.allows_negative
  order by lot.created_at, lot.id
  limit 1
  for update;
  if v_lot is null then
    insert into public.inventory_lots (
      shop_id, product_id, category_code, karat, display_name,
      original_milligrams, original_count, tracks_count, stock_class,
      trader_id, legacy_aggregate, denomination_id, coin_type_id,
      origin_operation_id, allows_negative
    ) values (
      p_shop, v_product, p_category, p_karat, v_name,
      0, case when v_tracks then 0 else null end, v_tracks, 'owned_available',
      null, false, null, null, p_operation, true
    ) returning id into v_lot;
  end if;
  perform private.add_lot_movement(
    p_shop, v_lot, p_operation, -p_mg,
    case when v_tracks then -p_count else 0 end, p_kind, 'deterministic_fifo'
  );
end;
$fn$;

revoke all on function private.take_shortfall(
  uuid, uuid, text, smallint, bigint, bigint, text, text
) from public, anon, authenticated;

-- What the lots cannot cover goes to the shortfall lot.
select pg_temp.patch_fn(
  'private.consume_fifo(uuid, uuid, text, smallint, bigint, bigint, text)',
  $old$  if v_need_mg <> 0 or v_need_count <> 0 then
    raise exception 'negative_owned_balance';
  end if;$old$,
  $new$  if v_need_mg <> 0 or v_need_count <> 0 then
    perform private.take_shortfall(
      p_shop, p_operation, p_category, p_karat, v_need_mg, v_need_count,
      p_kind, null
    );
  end if;$new$,
  1
);

select pg_temp.patch_fn(
  target.fn,
  $old$  if v_need_mg <> 0 or v_need_count <> 0 then
    raise exception 'negative_owned_balance';
  end if;$old$,
  $new$  if v_need_mg <> 0 or v_need_count <> 0 then
    perform private.take_shortfall(
      p_shop, p_operation, p_category, p_karat, v_need_mg, v_need_count,
      p_kind, p_name
    );
  end if;$new$,
  1
)
from (values
  ('private.consume_fifo_named(uuid, uuid, text, smallint, bigint, bigint, text, text)'::regprocedure),
  ('private.consume_purchase_return(uuid, uuid, text, smallint, bigint, bigint, text, uuid, text)'::regprocedure)
) as target(fn);

-- The books: an account is opened on a deduction too.
select pg_temp.patch_fn(
  'private.post_account_delta(uuid, uuid, text, text, text, smallint, text, bigint, text, boolean)',
  'p_create or p_amount > 0',
  'p_create or p_amount > 0 or private.signed_balances_enabled()',
  1
);

select pg_temp.patch_fn(
  'public.post_daily_ledger_trade_before_paid_purchase(uuid, jsonb)',
  $old$null, v_kind = 'purchase');$old$,
  $new$null, v_kind = 'purchase' or private.signed_balances_enabled());$new$,
  2
);

select pg_temp.patch_fn(
  'public.post_daily_ledger_scrap_to_stock_before_staff(uuid, jsonb)',
  $old$'scrap', v_karat, null, false);$old$,
  $new$'scrap', v_karat, null, private.signed_balances_enabled());$new$,
  1
);

-- The balance checks: each still refuses for a build that cannot read a
-- balance below zero.
select pg_temp.patch_fn(
  target.fn,
  $old$raise exception 'negative_owned_balance';$old$,
  $new$if not private.signed_balances_enabled() then raise exception 'negative_owned_balance'; end if;$new$,
  target.expected
)
from (values
  ('private.enforce_nonnegative_owned_balances()'::regprocedure, 1),
  ('private.compensation_assert_cash(uuid)'::regprocedure, 1),
  ('private.debt_post_money(uuid, uuid, text, jsonb)'::regprocedure, 1),
  ('private.trade_change_assert_affordable(uuid, jsonb)'::regprocedure, 4),
  ('private.trade_change_assert_final(uuid)'::regprocedure, 1),
  ('private.post_linked_return_core(uuid, uuid, jsonb, uuid, uuid, timestamp with time zone, boolean, boolean)'::regprocedure, 3)
) as target(fn, expected);

-- Weight and count of a category need not reach zero together any more.
select pg_temp.patch_fn(
  target.fn,
  $old$raise exception 'stock_pair_mismatch';$old$,
  $new$if not private.signed_balances_enabled() then raise exception 'stock_pair_mismatch'; end if;$new$,
  1
)
from (values
  ('private.enforce_nonnegative_owned_balances()'::regprocedure),
  ('private.trade_change_assert_affordable(uuid, jsonb)'::regprocedure),
  ('private.trade_change_assert_final(uuid)'::regprocedure)
) as target(fn);

select pg_temp.patch_fn(
  'private.post_linked_return_core(uuid, uuid, jsonb, uuid, uuid, timestamp with time zone, boolean, boolean)',
  'if (v_book_mg - v_mg = 0) <> (v_book_count - v_count = 0) then',
  'if not private.signed_balances_enabled() and (v_book_mg - v_mg = 0) <> (v_book_count - v_count = 0) then',
  1
);

-- Reads: a balance below zero is a row too, for a build that can read it.
select pg_temp.patch_fn(
  'public.get_inventory_item_grid_v1()',
  'having coalesce(sum(movement.delta_milligrams), 0) > 0',
  'having coalesce(sum(movement.delta_milligrams), 0) > 0
      or (
        private.signed_balances_enabled()
        and (
          coalesce(sum(movement.delta_milligrams), 0) <> 0
          or coalesce(sum(movement.delta_count), 0) <> 0
        )
      )',
  2 -- the item rows and the coin row
);

select pg_temp.patch_fn(
  'public.get_inventory_item_grid_v1()',
  'where scrap.available_mg > 0;',
  'where scrap.available_mg > 0
    or (private.signed_balances_enabled() and scrap.available_mg <> 0);',
  1
);

-- The totals body lives in the function the staff-grant wrappers call.
select pg_temp.patch_fn(
  'public.get_inventory_totals_v1_before_grant_fix(text, smallint)',
  'having coalesce(sum(movement.delta_milligrams), 0) > 0
       or coalesce(sum(movement.delta_count), 0) > 0',
  'having coalesce(sum(movement.delta_milligrams), 0) > 0
       or coalesce(sum(movement.delta_count), 0) > 0
       or (
         private.signed_balances_enabled()
         and (
           coalesce(sum(movement.delta_milligrams), 0) <> 0
           or coalesce(sum(movement.delta_count), 0) <> 0
         )
       )',
  2
);

notify pgrst, 'reload schema';
commit;
