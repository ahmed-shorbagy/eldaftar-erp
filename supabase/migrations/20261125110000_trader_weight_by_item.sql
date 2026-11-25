-- «إضافة إلى المخزون» on a trader's account, item by item (owner answer of
-- 2026-11-25, ADR 0054).
--
-- A weight received from a trader is one receipt: one category, one karat.
-- The existing transfer adds it to the shop's stock under the receipt's own
-- name. The owner enters it as items («50 جرام خواتم، 30 جرام حلقان»), so an
-- ownership transfer may now carry `lines`: each line becomes stock under its
-- item name, in the receipt's karat. Everything else is the existing transfer
-- with a gold obligation: the weight leaves the trader's lot, the shop's stock
-- grows by the same weight and count, and the trader is owed that weight in
-- that karat. A request without `lines` is the transfer as it was.

begin;

create function private.post_ownership_transfer_by_item(p_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_gate jsonb; v_shop uuid; v_day uuid; v_actor uuid; v_at timestamptz;
  v_operation uuid; v_receipt public.inventory_receipts%rowtype;
  v_source public.inventory_lots%rowtype; v_mg bigint; v_count bigint;
  v_gold_mg bigint; v_gold_karat smallint; v_line jsonb; v_name text;
  v_line_mg bigint; v_line_count bigint; v_new uuid;
  v_sum_mg numeric := 0; v_sum_count numeric := 0;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object'
    or p_payload ->> 'kind' is distinct from 'ownership_transfer'
    or p_payload - 'version' - 'kind' - 'expected_day_id' - 'expected_day_version'
      - 'receipt_id' - 'milligrams' - 'count' - 'reason' - 'obligation_karat'
      - 'obligation_milligrams' - 'lines' <> '{}'::jsonb
    or jsonb_typeof(p_payload -> 'lines') is distinct from 'array'
    or jsonb_array_length(p_payload -> 'lines') not between 1 and 50
    or jsonb_typeof(p_payload -> 'obligation_milligrams') is distinct from 'string'
    or jsonb_typeof(p_payload -> 'obligation_karat') is distinct from 'number' then
    raise exception 'invalid_input';
  end if;
  perform private.require_reason(p_payload);
  for v_line in select value from jsonb_array_elements(p_payload -> 'lines') loop
    if jsonb_typeof(v_line) <> 'object'
      or v_line - 'item_name' - 'milligrams' - 'count' <> '{}'::jsonb
      or jsonb_typeof(v_line -> 'item_name') is distinct from 'string'
      or jsonb_typeof(v_line -> 'milligrams') is distinct from 'string'
      or jsonb_typeof(v_line -> 'count') is distinct from 'string' then
      raise exception 'invalid_input';
    end if;
    v_name := v_line ->> 'item_name';
    if v_name is distinct from pg_catalog.btrim(v_name)
      or v_name = '' or char_length(v_name) > 120
      or v_name <> private.canonical_jewelry_name(v_name)
      or v_name in ('جنيهات', 'سبائك', 'كسر', 'أخرى', 'رصيد افتتاحي مجمّع') then
      raise exception 'invalid_input';
    end if;
    v_line_mg := private.opening_checked_bigint(
      private.opening_parse_amount(v_line ->> 'milligrams'));
    v_line_count := private.opening_checked_bigint(
      private.opening_parse_amount(v_line ->> 'count'));
    if v_line_mg <= 0 or v_line_count <= 0 then
      raise exception 'invalid_input';
    end if;
    v_sum_mg := v_sum_mg + v_line_mg;
    v_sum_count := v_sum_count + v_line_count;
  end loop;
  v_gate := private.replay_or_gate(p_key, p_payload);
  if v_gate ->> 'replayed' = 'true' then return v_gate; end if;
  v_shop := (v_gate ->> 'shop_id')::uuid;
  v_day := (v_gate ->> 'day_id')::uuid;
  v_actor := (v_gate ->> 'actor')::uuid;
  v_at := (v_gate ->> 'at')::timestamptz;
  v_receipt := private.lock_receipt(v_shop, private.uuid_or_null(p_payload -> 'receipt_id'));
  if v_receipt.recognition_policy is distinct from 'custody'
    or v_receipt.owner_kind is distinct from 'trader'
    or v_receipt.category_code is distinct from 'worked_jewelry' then
    raise exception 'invalid_input';
  end if;
  select quantity.milligrams, quantity.piece_count into v_mg, v_count
  from private.category_quantity(
    p_payload, v_receipt.category_code, 'milligrams', 'count'
  ) as quantity;
  -- The totals the owner reviewed are the sum of his lines.
  if v_mg is distinct from v_sum_mg or v_count is distinct from v_sum_count then
    raise exception 'invalid_input';
  end if;
  -- The trader is owed what was entered, in the karat it was received in.
  v_gold_karat := (p_payload ->> 'obligation_karat')::smallint;
  v_gold_mg := private.opening_checked_bigint(
    private.opening_parse_amount(p_payload ->> 'obligation_milligrams'));
  if v_gold_karat is distinct from v_receipt.karat
    or v_gold_mg is distinct from v_mg then
    raise exception 'invalid_input';
  end if;
  perform private.take_receipt_quantity(
    v_receipt.id, v_receipt.category_code, v_mg, v_count
  );
  perform private.lock_lots_ordered(v_shop, array[v_receipt.lot_id]);
  select * into v_source from public.inventory_lots as lot
  where lot.shop_id = v_shop and lot.id = v_receipt.lot_id;
  if v_source.stock_class is distinct from 'trader_custody' then
    raise exception 'invalid_input';
  end if;
  v_operation := private.insert_operation(
    v_shop, 'ownership_transfer', v_day, v_actor, v_at, p_payload
  );
  perform private.add_lot_movement(
    v_shop, v_source.id, v_operation, -v_mg, -v_count,
    'transfer_out', 'ownership_transfer'
  );
  for v_line in
    select line.value
    from jsonb_array_elements(p_payload -> 'lines') with ordinality as line(value, position)
    order by line.position
  loop
    v_line_mg := private.opening_checked_bigint(
      private.opening_parse_amount(v_line ->> 'milligrams'));
    v_line_count := private.opening_checked_bigint(
      private.opening_parse_amount(v_line ->> 'count'));
    v_new := private.create_stock_lot(
      v_shop, v_operation, v_line ->> 'item_name', v_source.category_code,
      v_source.karat, v_line_mg, v_line_count, 'owned_available', null, false,
      null, null, 'transfer_in', 'ownership_transfer'
    );
    perform private.insert_receipt_allocation(
      v_shop, v_receipt.id, v_operation, 'ownership_transfer',
      v_line_mg, v_line_count, v_new
    );
  end loop;
  perform private.post_owned_increase(
    v_shop, v_operation, v_source.category_code, v_source.karat, v_mg, v_count, 'movement'
  );
  insert into public.gold_obligations (
    operation_id, shop_id, trader_id, counterparty_name, karat,
    initial_milligrams, remaining_milligrams, created_at, updated_at
  ) values (
    v_operation, v_shop, v_receipt.trader_id, v_receipt.counterparty_name,
    v_gold_karat, v_gold_mg, v_gold_mg, v_at, v_at
  );
  return private.finish_financial_command(
    v_shop, v_operation, v_actor, v_at, v_day, 'ownership_transfer_confirmed',
    p_key, p_payload,
    jsonb_build_object(
      'operation_id', v_operation, 'receipt_id', v_receipt.id,
      'trader_id', v_receipt.trader_id
    )
  );
end;
$fn$;

revoke all on function private.post_ownership_transfer_by_item(uuid, jsonb)
  from public, anon, authenticated;

create or replace function public.post_ownership_transfer_v1(
  p_idempotency_key uuid, p_payload jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if p_payload ? 'lines' then
    return private.post_ownership_transfer_by_item(p_idempotency_key, p_payload);
  end if;
  return private.post_ownership_transfer(p_idempotency_key, p_payload);
end;
$fn$;

notify pgrst, 'reload schema';

commit;
