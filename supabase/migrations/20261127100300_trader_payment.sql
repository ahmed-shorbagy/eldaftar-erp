-- Owner answer of 2026-11-27 (C4, ADR 0056 decision 6): paying a trader from
-- «الحسابات» is «زي إضافة أو تعديل وزنة بس هتكون خصم على طول»: grams from
-- «الكسر» by karat, from his items, and cash by method, and «لو أي حاجة زيرو
-- وهو مفيش يتسلب عادي».
--
-- One command, `post_trader_payment_v1`, payload kind `trader_payment`:
--   trader_id, lines [{item_name, category, karat, milligrams, count}],
--   tenders [{method, piastres}].
-- It is one operation and one transaction:
--   * each line leaves the shop's stock by item and karat, first in first
--     out, and may go below zero for a build that reads it (ADR 0051);
--   * each tender leaves its cash method, which may go below zero too;
--   * the weight is taken off what the shop owes the trader in weight, the
--     same karat first and then the oldest, another karat counted as
--     weight × karat ÷ 21 on both sides (the conversion of his cards);
--   * the money is taken off what the shop owes him in money, oldest first.
-- More than is owed, in weight or in money, is refused. Weight never pays
-- money and money never pays weight: he gave no price per gram.
--
-- The existing «تسوية ذهب» and money settlement are untouched. The operation
-- has no ledger label, so it is not a line of the daily ledger; it shows on
-- the trader's account and in «سجل العمليات».

begin;

do $kinds$
declare
  v_def text;
begin
  select pg_catalog.pg_get_constraintdef(oid) into v_def
  from pg_catalog.pg_constraint
  where conrelid = 'public.financial_operations'::regclass
    and conname = 'financial_operations_kind_check';
  if pg_catalog.strpos(v_def, '''trader_payment''') = 0 then
    alter table public.financial_operations
      drop constraint financial_operations_kind_check;
    execute 'alter table public.financial_operations add constraint '
      || 'financial_operations_kind_check '
      || pg_catalog.replace(v_def, 'ARRAY[', 'ARRAY[''trader_payment''::text, ');
  end if;
  select pg_catalog.pg_get_constraintdef(oid) into v_def
  from pg_catalog.pg_constraint
  where conrelid = 'public.financial_audit_events'::regclass
    and conname = 'financial_audit_events_action_check';
  if pg_catalog.strpos(v_def, '''trader_payment_confirmed''') = 0 then
    alter table public.financial_audit_events
      drop constraint financial_audit_events_action_check;
    execute 'alter table public.financial_audit_events add constraint '
      || 'financial_audit_events_action_check '
      || pg_catalog.replace(v_def, 'ARRAY[',
        'ARRAY[''trader_payment_confirmed''::text, ');
  end if;
  select pg_catalog.pg_get_constraintdef(oid) into v_def
  from pg_catalog.pg_constraint
  where conrelid = 'public.financial_outbox'::regclass
    and conname = 'financial_outbox_event_check';
  if pg_catalog.strpos(v_def, '''trader_payment_confirmed''') = 0 then
    alter table public.financial_outbox
      drop constraint financial_outbox_event_check;
    execute 'alter table public.financial_outbox add constraint '
      || 'financial_outbox_event_check '
      || pg_catalog.replace(v_def, 'ARRAY[',
        'ARRAY[''trader_payment_confirmed''::text, ');
  end if;
end;
$kinds$;

-- «سجل العمليات» names it in his word.
do $patch$
declare
  v_def text;
  v_old text := E'    else ''عملية مسجّلة''\n';
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'private.audit_trail_action_label(text)'::regprocedure
    ),
    E'\r\n', E'\n'
  );
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'audit_label_anchor';
  end if;
  execute pg_catalog.replace(
    v_def, v_old,
    E'    when ''trader_payment_confirmed'' then ''تسديد تاجر''\n' || v_old
  );
end;
$patch$;

create function private.post_trader_payment(p_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_gate jsonb; v_shop uuid; v_day uuid; v_actor uuid; v_at timestamptz;
  v_operation uuid; v_trader uuid; v_line jsonb; v_category text;
  v_karat smallint; v_mg bigint; v_count bigint;
  v_tender_sum numeric := 0; v_paid_units numeric := 0;
  v_owed_units numeric; v_owed_piastres numeric;
  v_left numeric; v_take numeric; v_units numeric; v_cut bigint;
  v_obligation record; v_payable record;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object'
    or p_payload ->> 'kind' is distinct from 'trader_payment'
    or p_payload - 'version' - 'kind' - 'expected_day_id' - 'expected_day_version'
      - 'trader_id' - 'lines' - 'tenders' <> '{}'::jsonb
    or jsonb_typeof(p_payload -> 'lines') is distinct from 'array'
    or jsonb_typeof(p_payload -> 'tenders') is distinct from 'array'
    or jsonb_array_length(p_payload -> 'lines') > 50
    or (jsonb_array_length(p_payload -> 'lines') = 0
      and jsonb_array_length(p_payload -> 'tenders') = 0) then
    raise exception 'invalid_input';
  end if;
  v_trader := private.uuid_or_null(p_payload -> 'trader_id');
  if v_trader is null then raise exception 'invalid_input'; end if;
  for v_line in select value from jsonb_array_elements(p_payload -> 'lines') loop
    if jsonb_typeof(v_line) is distinct from 'object'
      or v_line - 'item_name' - 'category' - 'karat' - 'milligrams' - 'count' <> '{}'::jsonb
      or jsonb_typeof(v_line -> 'item_name') is distinct from 'string'
      or jsonb_typeof(v_line -> 'category') is distinct from 'string'
      or jsonb_typeof(v_line -> 'karat') is distinct from 'number'
      or jsonb_typeof(v_line -> 'milligrams') is distinct from 'string'
      or nullif(pg_catalog.btrim(v_line ->> 'item_name'), '') is null
      or char_length(v_line ->> 'item_name') > 120 then
      raise exception 'invalid_input';
    end if;
    v_category := v_line ->> 'category';
    v_karat := (v_line ->> 'karat')::smallint;
    if not private.opening_pair_allowed(v_category, v_karat) then
      raise exception 'unsupported_category_karat';
    end if;
    v_mg := private.line_milligrams(v_line);
    if v_category = 'scrap' then
      if v_line ? 'count' and v_line -> 'count' <> 'null'::jsonb then
        raise exception 'invalid_input';
      end if;
    elsif private.line_count(v_line, v_category) < 0 then
      raise exception 'invalid_input';
    end if;
    v_paid_units := v_paid_units + v_mg::numeric * v_karat;
  end loop;
  if jsonb_array_length(p_payload -> 'tenders') > 0 then
    v_tender_sum := private.validated_tender_sum(p_payload -> 'tenders');
  end if;
  v_gate := private.replay_or_gate(p_key, p_payload);
  if v_gate ->> 'replayed' = 'true' then return v_gate; end if;
  v_shop := (v_gate ->> 'shop_id')::uuid;
  v_day := (v_gate ->> 'day_id')::uuid;
  v_actor := (v_gate ->> 'actor')::uuid;
  v_at := (v_gate ->> 'at')::timestamptz;
  if not exists (
    select 1 from public.traders as trader
    where trader.shop_id = v_shop and trader.id = v_trader
  ) then
    raise exception 'not_found';
  end if;
  perform 1 from public.gold_obligations as obligation
  where obligation.shop_id = v_shop and obligation.trader_id = v_trader
  order by obligation.operation_id for update;
  perform 1 from public.purchase_cash_payables as payable
  where payable.shop_id = v_shop and payable.trader_id = v_trader
  order by payable.operation_id for update;
  select coalesce(sum(obligation.remaining_milligrams::numeric * obligation.karat), 0)
    into v_owed_units
  from public.gold_obligations as obligation
  where obligation.shop_id = v_shop and obligation.trader_id = v_trader;
  select coalesce(sum(payable.remaining_piastres), 0) into v_owed_piastres
  from public.purchase_cash_payables as payable
  where payable.shop_id = v_shop and payable.trader_id = v_trader;
  -- More than he is owed is refused, as the existing settlements refuse it.
  if v_paid_units > v_owed_units then
    raise exception 'trader_weight_exceeded';
  end if;
  if v_tender_sum > v_owed_piastres then
    raise exception 'trader_money_exceeded';
  end if;
  v_operation := private.insert_operation(
    v_shop, 'trader_payment', v_day, v_actor, v_at, p_payload
  );
  for v_line in
    select line.value
    from jsonb_array_elements(p_payload -> 'lines') with ordinality as line(value, position)
    order by line.position
  loop
    v_category := v_line ->> 'category';
    v_karat := (v_line ->> 'karat')::smallint;
    v_mg := private.line_milligrams(v_line);
    v_count := case when v_category = 'scrap' then 0
      else private.line_count(v_line, v_category) end;
    -- The weight leaves the shop's stock; below zero for a build that reads it.
    perform private.consume_fifo_named(
      v_shop, v_operation, v_category, v_karat, v_mg, v_count,
      'gold_settlement', v_line ->> 'item_name'
    );
    perform private.post_account_delta(
      v_shop, v_operation,
      case when v_category = 'scrap' then 'scrap_metal' else 'saleable_metal' end,
      'gold_mg', v_category, v_karat, null, -v_mg,
      'movement_gold_clearing', false
    );
    if v_category <> 'scrap' then
      perform private.post_account_delta(
        v_shop, v_operation, 'saleable_count', 'count', v_category,
        v_karat, null, -v_count, 'movement_count_clearing', false
      );
    end if;
    -- And comes off what he is owed: the same karat first, then the oldest.
    -- Both sides are counted as weight × karat, so 10 g of 18 pays 8.57 g
    -- of a weight owed in 21.
    v_left := v_mg::numeric * v_karat;
    for v_obligation in
      select obligation.operation_id, obligation.karat, obligation.remaining_milligrams
      from public.gold_obligations as obligation
      where obligation.shop_id = v_shop and obligation.trader_id = v_trader
        and obligation.remaining_milligrams > 0
      order by (obligation.karat = v_karat) desc, obligation.created_at,
        obligation.operation_id
    loop
      exit when v_left <= 0;
      v_units := v_obligation.remaining_milligrams::numeric * v_obligation.karat;
      v_take := least(v_left, v_units);
      v_cut := case when v_take = v_units then v_obligation.remaining_milligrams
        else least(v_obligation.remaining_milligrams,
          pg_catalog.round(v_take / v_obligation.karat)::bigint) end;
      update public.gold_obligations
      set remaining_milligrams = remaining_milligrams - v_cut, updated_at = v_at
      where operation_id = v_obligation.operation_id and shop_id = v_shop;
      v_left := v_left - v_take;
    end loop;
  end loop;
  if v_tender_sum > 0 then
    perform private.post_cash_payment(v_shop, v_operation, p_payload -> 'tenders');
    v_left := v_tender_sum;
    for v_payable in
      select payable.operation_id, payable.remaining_piastres
      from public.purchase_cash_payables as payable
      where payable.shop_id = v_shop and payable.trader_id = v_trader
        and payable.remaining_piastres > 0
      order by payable.created_at, payable.operation_id
    loop
      exit when v_left <= 0;
      v_take := least(v_left, v_payable.remaining_piastres);
      update public.purchase_cash_payables
      set remaining_piastres = remaining_piastres - v_take::bigint, updated_at = v_at
      where operation_id = v_payable.operation_id and shop_id = v_shop;
      v_left := v_left - v_take;
    end loop;
  end if;
  return private.finish_financial_command(
    v_shop, v_operation, v_actor, v_at, v_day, 'trader_payment_confirmed',
    p_key, p_payload,
    jsonb_build_object('operation_id', v_operation, 'trader_id', v_trader,
      'paid_piastres', v_tender_sum::bigint::text)
  );
end;
$fn$;

revoke all on function private.post_trader_payment(uuid, jsonb)
  from public, anon, authenticated;

-- Behind the page «الحسابات» (ADR 0055), like the other trader commands.
create function public.post_trader_payment_v1(p_idempotency_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission('traders');
  v_result jsonb;
begin
  v_result := private.post_trader_payment(p_idempotency_key, p_payload);
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

revoke all on function public.post_trader_payment_v1(uuid, jsonb) from public, anon;
grant execute on function public.post_trader_payment_v1(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';

commit;
