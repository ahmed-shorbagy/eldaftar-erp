-- Hosted check for the owner feedback of 2026-11-24 (ADR 0051, ADR 0052).
--
-- Run the whole file as ONE statement batch against the development project
-- (for example the connector's `execute_sql`). It reads a shop with history,
-- acts as its owner, and ends with `raise exception 'RESULT ok …'`, so every
-- change rolls back and the result arrives in the error text. A failed
-- expectation arrives as `FAIL …` instead.
--
-- Do not use `set constraints all deferred` here: it also defers
-- `inventory_sync_request`, which is immediate in real use, and a last-piece
-- sale then fails with `journal_imbalance`. Flush the three conservation
-- triggers by name, as `pg_temp.flush()` does.
--
-- The shop below is the development test shop «ahmed». It needs an open day.

create function pg_temp.flush() returns void language plpgsql as $fn$
begin
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg immediate;
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
end;
$fn$;

create function pg_temp.refused(p_sql text) returns text language plpgsql as $fn$
begin
  execute p_sql;
  perform pg_temp.flush();
  return 'accepted';
exception when others then
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;
  return sqlerrm;
end;
$fn$;

create function pg_temp.expect(p_what text, p_got text, p_want text)
returns void language plpgsql as $fn$
begin
  if p_got is distinct from p_want then
    raise exception 'FAIL %: got %, wanted %', p_what, coalesce(p_got, 'null'), p_want;
  end if;
end;
$fn$;

-- The day anchor every inventory command carries.
create function pg_temp.anchor(p_kind text) returns jsonb language sql as $fn$
  select jsonb_build_object('version', 1, 'kind', p_kind,
    'expected_day_id', day.state ->> 'business_day_id',
    'expected_day_version', day.state ->> 'day_version')
  from (select public.get_daily_ledger_day_state() as state) as day;
$fn$;

-- One line of the details behind the bullion or coin cards: 'milligrams/count'.
create function pg_temp.piece(p_rows text, p_label text) returns text language sql as $fn$
  select coalesce((
    select (cell ->> 'milligrams') || '/' || (cell ->> 'count')
    from pg_catalog.jsonb_array_elements(public.get_inventory_totals_v1() -> p_rows) as cell
    where cell ->> 'label' = p_label), 'none');
$fn$;

-- One cell of the item table: 'milligrams/count', '0/0' when absent.
create function pg_temp.cell(p_name text, p_karat integer) returns text language sql as $fn$
  select coalesce((
    select (cell ->> 'milligrams') || '/' || (cell ->> 'count')
    from pg_catalog.jsonb_array_elements(public.get_inventory_item_grid_v1() -> 'rows') as cell
    where cell ->> 'item_name' = p_name and (cell ->> 'karat')::int = p_karat), '0/0');
$fn$;

create function pg_temp.trade_payload(
  p_kind text, p_category text, p_karat integer, p_mg bigint, p_count bigint, p_name text
) returns jsonb language sql as $fn$
  select jsonb_build_object(
    'version', 1, 'kind', p_kind, 'total_piastres', '1000',
    'tenders', '[{"method":"cash","piastres":"1000"}]'::jsonb,
    'items', jsonb_build_array(jsonb_build_object('category', p_category, 'karat', p_karat,
      'milligrams', p_mg::text, 'count', p_count::text, 'item_name', p_name,
      'line_price_piastres', null)),
    'description', '', 'customer_name', '', 'customer_phone', '', 'note', '');
$fn$;

-- A sale or a purchase from the daily ledger.
create function pg_temp.trade(
  p_kind text, p_category text, p_karat integer, p_mg bigint, p_count bigint, p_name text
) returns uuid language plpgsql as $fn$
declare v_r jsonb;
begin
  v_r := public.post_daily_ledger_trade(gen_random_uuid(),
    pg_temp.trade_payload(p_kind, p_category, p_karat, p_mg, p_count, p_name));
  perform pg_temp.flush();
  return (v_r ->> 'operation_id')::uuid;
end;
$fn$;

-- An edit or a delete of an operation; returns the operation that stands.
create function pg_temp.change(p_operation uuid, p_action text, p_new jsonb)
returns uuid language plpgsql as $fn$
declare v_review jsonb; v_r jsonb;
begin
  v_review := public.review_ledger_trade_change_v1(p_operation, p_action, p_new);
  v_r := public.post_ledger_trade_change_v1(gen_random_uuid(), p_operation, p_action, p_new,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  return coalesce((v_r ->> 'replacement_operation_id')::uuid, p_operation);
end;
$fn$;

-- «إضافة أو تعديل وزنة»: an addition carries the item, a deduction names it.
create function pg_temp.stock(
  p_add boolean, p_category text, p_karat integer, p_mg bigint, p_count bigint,
  p_name text, p_item uuid
) returns void language plpgsql as $fn$
begin
  if p_add then
    perform public.post_inventory_addition_v1(gen_random_uuid(),
      pg_temp.anchor('inventory_addition') || jsonb_build_object('reason', 'إضافة وزنة',
        'lines', jsonb_build_array(jsonb_build_object('item_name', p_name,
          'category', p_category, 'karat', p_karat, 'milligrams', p_mg::text,
          'count', p_count::text,
          'denomination_id', case when p_category = 'bullion' then p_item end,
          'coin_type_id', case when p_category = 'coin' then p_item end))));
  else
    perform public.post_inventory_removal_v1(gen_random_uuid(),
      pg_temp.anchor('inventory_removal') || jsonb_build_object('reason', 'خصم وزنة',
        'lines', jsonb_build_array(jsonb_build_object('item_name', p_name,
          'category', p_category, 'karat', p_karat, 'milligrams', p_mg::text,
          'count', p_count::text))));
  end if;
  perform pg_temp.flush();
end;
$fn$;

do $check$
declare
  v_shop uuid := 'd169dc89-26d5-43fd-a4b9-0a04e2315d25';
  v_owner uuid;
  v_a uuid;
  v_b uuid;
  v_c uuid;
  v_op uuid;
  v_lines jsonb;
  v_entries jsonb;
  v_old text;
  v_on text := '{"x-eldafttar-signed-balances":"1"}';
  v_state jsonb;
  v_base jsonb;
  v_r jsonb;
  v_key uuid;
  v_den uuid;
  v_sale uuid;
  v_review jsonb;
  v_new jsonb;
  v_debt jsonb;
  v_amount bigint;
  v_mg bigint;
  v_counts jsonb;
  v_v2 jsonb;
  v_sale_payload jsonb := '{"version":1,"kind":"sale","total_piastres":"300000","tenders":[{"method":"card","piastres":"300000"}],"items":[{"category":"worked_jewelry","karat":18,"milligrams":"1000","count":"1","item_name":"خواتم","line_price_piastres":null}],"description":"","customer_name":"","customer_phone":"","note":""}';
begin
  select membership.user_id into v_owner
  from public.shop_memberships as membership
  where membership.shop_id = v_shop and membership.role = 'owner'
    and membership.revoked_at is null;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_owner::text, true);
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
  v_state := public.get_daily_ledger_day_state();
  if v_state ->> 'state' is distinct from 'open' then
    raise exception 'FAIL the test shop has no open day';
  end if;
  v_base := jsonb_build_object('version', 1, 'kind', 'inventory_item',
    'expected_day_id', v_state ->> 'business_day_id',
    'expected_day_version', v_state ->> 'day_version');

  -- 1. «إضافة أو حذف صنف»: names.
  v_key := gen_random_uuid();
  v_r := public.save_inventory_item_v1(v_key, v_base
    || '{"action":"add","item_kind":"jewelry","name":"أقفال","nominal_milligrams":null}');
  perform pg_temp.expect('added name is active',
    (select active::text from public.inventory_item_names
      where shop_id = v_shop and name = 'أقفال'), 'true');
  perform pg_temp.expect('replay',
    public.save_inventory_item_v1(v_key, v_base
      || '{"action":"add","item_kind":"jewelry","name":"أقفال","nominal_milligrams":null}')
      ->> 'replayed', 'true');
  perform pg_temp.expect('singular name', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"jewelry","name":"خاتم","nominal_milligrams":null}')),
    'invalid_input');
  perform pg_temp.expect('reserved name', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"jewelry","name":"كسر","nominal_milligrams":null}')),
    'invalid_input');
  if exists (
    select 1 from pg_catalog.jsonb_array_elements(public.get_inventory_item_grid_v1() -> 'rows') as cell
    where cell ->> 'item_name' = 'خواتم'
  ) then
    perform pg_temp.expect('delete with stock', pg_temp.refused(format(
      'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
      v_base || '{"action":"delete","item_kind":"jewelry","name":"خواتم","nominal_milligrams":null}')),
      'item_has_stock');
  end if;
  perform public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"delete","item_kind":"jewelry","name":"أقفال","nominal_milligrams":null}');
  perform pg_temp.expect('deleted name is not active',
    (select active::text from public.inventory_item_names
      where shop_id = v_shop and name = 'أقفال'), 'false');
  perform public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"add","item_kind":"jewelry","name":"أقفال","nominal_milligrams":null}');
  perform pg_temp.expect('one row per name',
    (select count(*)::text from public.inventory_item_names
      where shop_id = v_shop and name = 'أقفال'), '1');

  -- 2. Bullion and coin items.
  perform pg_temp.expect('bullion needs a weight', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"bullion","name":"987.65 جرام","nominal_milligrams":null}')),
    'invalid_input');
  v_r := public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"add","item_kind":"bullion","name":"987.65 جرام","nominal_milligrams":"987650"}');
  v_den := (v_r ->> 'id')::uuid;
  perform pg_temp.expect('bullion twice', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"bullion","name":"987.65 جرام","nominal_milligrams":"987650"}')),
    'item_exists');
  perform public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"delete","item_kind":"bullion","name":"987.65 جرام","nominal_milligrams":null}');
  perform pg_temp.expect('bullion deleted',
    (select active::text from public.bullion_denominations where id = v_den), 'false');
  v_r := public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"add","item_kind":"bullion","name":"987.65 جرام","nominal_milligrams":"987650"}');
  perform pg_temp.expect('bullion restored on the same row', v_r ->> 'id', v_den::text);
  perform public.save_inventory_item_v1(gen_random_uuid(), v_base
    || '{"action":"add","item_kind":"coin","name":"جنيه اختبار","nominal_milligrams":"8000"}');
  perform pg_temp.expect('coin with another weight', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"coin","name":"جنيه اختبار","nominal_milligrams":"7980"}')),
    'item_exists');
  perform pg_temp.expect('unknown coin', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"delete","item_kind":"coin","name":"صنف غير موجود","nominal_milligrams":null}')),
    'not_found');
  perform pg_temp.expect('label cannot change', pg_temp.refused(format(
    'update public.bullion_denominations set label = %L where id = %L', 'x', v_den)),
    'audit_append_only');
  perform pg_temp.expect('row cannot be removed', pg_temp.refused(format(
    'delete from public.bullion_denominations where id = %L', v_den)),
    'audit_append_only');

  -- 3. Bullion and coins follow their item. A is the older stock, so first
  --    in, first out would reach it before B.
  v_a := (public.save_inventory_item_v1(gen_random_uuid(), pg_temp.anchor('inventory_item')
    || '{"action":"add","item_kind":"bullion","name":"7.77 جرام","nominal_milligrams":"7770"}') ->> 'id')::uuid;
  v_b := (public.save_inventory_item_v1(gen_random_uuid(), pg_temp.anchor('inventory_item')
    || '{"action":"add","item_kind":"bullion","name":"3.33 جرام","nominal_milligrams":"3330"}') ->> 'id')::uuid;
  v_c := (public.save_inventory_item_v1(gen_random_uuid(), pg_temp.anchor('inventory_item')
    || '{"action":"add","item_kind":"coin","name":"عملة اختبار","nominal_milligrams":"1230"}') ->> 'id')::uuid;
  -- The shop's stock without an item leaves first, as in a new shop.
  select jsonb_agg(jsonb_build_object('lot_id', lot.id,
    'milligrams', remaining.milligrams::text, 'count', remaining.piece_count::text))
  into v_lines
  from public.inventory_lots as lot
  cross join lateral private.lot_remaining(lot.id) as remaining
  where lot.shop_id = v_shop and lot.category_code in ('bullion', 'coin')
    and lot.stock_class = 'owned_available' and remaining.milligrams > 0;
  if v_lines is not null then
    perform public.post_inventory_removal_v1(gen_random_uuid(),
      pg_temp.anchor('inventory_removal') || jsonb_build_object('reason', 'اختبار', 'lines', v_lines));
    perform pg_temp.flush();
  end if;
  perform pg_temp.stock(true, 'bullion', 24, 15540, 2, '7.77 جرام', v_a);
  perform pg_temp.stock(true, 'bullion', 24, 3330, 1, '3.33 جرام', v_b);
  perform pg_temp.expect('A added', pg_temp.piece('denomination_rows', '7.77 جرام'), '15540/2');
  perform pg_temp.expect('B added', pg_temp.piece('denomination_rows', '3.33 جرام'), '3330/1');

  -- An older build (no header) keeps today's behaviour: a deduction beyond
  -- B's stock, and a sale named as the ledger's ready list names it, take
  -- A's bar. Each runs in a block that is undone.
  begin
    perform set_config('request.headers', '{}', true);
    perform pg_temp.stock(false, 'bullion', 24, 6660, 2, '3.33 جرام', null);
    v_old := 'A ' || pg_temp.piece('denomination_rows', '7.77 جرام')
      || ', B ' || pg_temp.piece('denomination_rows', '3.33 جرام');
    raise exception 'undo';
  exception when others then
    if sqlerrm <> 'undo' then raise; end if;
  end;
  perform pg_temp.expect('older build, deduction', v_old, 'A 12210/1, B none');
  begin
    perform set_config('request.headers', '{}', true);
    v_op := pg_temp.trade('sale', 'bullion', 24, 3330, 1, 'سبيكة اختبار');
    v_old := 'A ' || pg_temp.piece('denomination_rows', '7.77 جرام')
      || ', B ' || pg_temp.piece('denomination_rows', '3.33 جرام');
    raise exception 'undo';
  exception when others then
    if sqlerrm <> 'undo' then raise; end if;
  end;
  perform pg_temp.expect('older build, sale', v_old, 'A 12210/1, B 3330/1');
  perform set_config('request.headers', v_on, true);
  set constraints public.journals_conservation_trg,
    public.journal_postings_conservation_trg,
    public.journal_postings_nonnegative_trg deferred;

  -- A build that sends the header: the item named is the item moved.
  perform pg_temp.stock(false, 'bullion', 24, 6660, 2, '3.33 جرام', null);
  perform pg_temp.expect('deduction takes B below zero',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '-3330/-1');
  perform pg_temp.expect('the deduction leaves A',
    pg_temp.piece('denomination_rows', '7.77 جرام'), '15540/2');
  perform pg_temp.stock(true, 'bullion', 24, 9990, 3, '3.33 جرام', v_b);
  perform pg_temp.expect('B refilled', pg_temp.piece('denomination_rows', '3.33 جرام'), '6660/2');
  -- A sale named by the ready list, matched by the weight of one bar.
  v_op := pg_temp.trade('sale', 'bullion', 24, 3330, 1, 'سبيكة اختبار');
  perform pg_temp.expect('sale by weight takes B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '3330/1');
  perform pg_temp.change(v_op, 'delete', null);
  perform pg_temp.expect('a deleted sale restores B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '6660/2');
  perform pg_temp.expect('nothing is left without an item',
    pg_temp.piece('denomination_rows', 'سبيكة بلا فئة'), 'none');
  -- A sale named by the item, edited beyond its stock, then deleted.
  v_op := pg_temp.trade('sale', 'bullion', 24, 3330, 1, '3.33 جرام');
  perform pg_temp.expect('sale by name takes B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '3330/1');
  v_op := pg_temp.change(v_op, 'edit',
    pg_temp.trade_payload('sale', 'bullion', 24, 9990, 3, '3.33 جرام'));
  perform pg_temp.expect('an edited sale takes B below zero',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '-3330/-1');
  perform pg_temp.change(v_op, 'delete', null);
  perform pg_temp.expect('the deleted edit restores B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '6660/2');
  -- A purchase, edited, then deleted.
  v_op := pg_temp.trade('purchase', 'bullion', 24, 3330, 1, 'سبيكة اختبار');
  perform pg_temp.expect('purchase by weight adds to B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '9990/3');
  v_op := pg_temp.change(v_op, 'edit',
    pg_temp.trade_payload('purchase', 'bullion', 24, 6660, 2, 'سبيكة اختبار'));
  perform pg_temp.expect('an edited purchase adds to B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '13320/4');
  perform pg_temp.change(v_op, 'delete', null);
  perform pg_temp.expect('a deleted purchase leaves B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '6660/2');
  -- A customer return, then its delete.
  v_op := (public.post_customer_return_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'customer_return', 'total_piastres', '1000',
    'tenders', '[{"method":"cash","piastres":"1000"}]'::jsonb,
    'items', jsonb_build_array(jsonb_build_object('category', 'bullion', 'karat', 24,
      'milligrams', '3330', 'count', '1', 'item_name', '3.33 جرام', 'line_price_piastres', null)),
    'customer_name', '', 'customer_phone', '', 'note', '')) ->> 'operation_id')::uuid;
  perform pg_temp.flush();
  perform pg_temp.expect('a customer return adds to B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '9990/3');
  perform pg_temp.change(v_op, 'delete', null);
  perform pg_temp.expect('a deleted customer return leaves B',
    pg_temp.piece('denomination_rows', '3.33 جرام'), '6660/2');
  -- An older build still cannot take an item below zero.
  perform set_config('request.headers', '{}', true);
  perform pg_temp.expect('older build beyond the stock', pg_temp.refused(format(
    'select public.post_inventory_removal_v1(gen_random_uuid(), %L::jsonb)',
    pg_temp.anchor('inventory_removal') || jsonb_build_object('reason', 'خصم وزنة',
      'lines', jsonb_build_array(jsonb_build_object('item_name', '3.33 جرام',
        'category', 'bullion', 'karat', 24, 'milligrams', '333000', 'count', '100'))))),
    'negative_owned_balance');
  perform set_config('request.headers', v_on, true);
  -- Coins.
  perform pg_temp.stock(true, 'coin', 21, 2460, 2, 'عملة اختبار', v_c);
  perform pg_temp.stock(false, 'coin', 21, 3690, 3, 'عملة اختبار', null);
  perform pg_temp.expect('a coin item goes below zero',
    pg_temp.piece('coin_rows', 'عملة اختبار'), '-1230/-1');
  perform pg_temp.expect('A never moved',
    pg_temp.piece('denomination_rows', '7.77 جرام'), '15540/2');
  perform pg_temp.expect('nothing without an item at the end',
    pg_temp.piece('denomination_rows', 'سبيكة بلا فئة'), 'none');
  -- Not covered: a line whose name and weight match no item still takes the
  -- oldest bars of any item (the plan, «what is left»).
  perform pg_temp.trade('sale', 'bullion', 24, 1110, 1, 'سبيكة غريبة');
  perform pg_temp.expect('a line that matches no item takes the oldest bar',
    pg_temp.piece('denomination_rows', '7.77 جرام'), '14430/1');
  perform private.assert_shop_lots(v_shop);

  -- 4. «سجل العمليات» in the owner's words; the shape of an entry is unchanged
  --    and an older build reads the same text.
  v_r := public.post_inventory_correction_v1(gen_random_uuid(),
    pg_temp.anchor('inventory_correction')
    || '{"reason":"إضافة نقدية","cash_deltas":[{"method":"cash","piastres":"500"}],"metal_deltas":[]}');
  perform pg_temp.flush();
  v_entries := public.list_shop_audit_trail_v1(null, null, null, 50) -> 'entries';
  perform pg_temp.expect('cash added', (
    select entry ->> 'action_label' from jsonb_array_elements(v_entries) as entry
    where entry ->> 'operation_id' = v_r ->> 'operation_id'), 'إضافة نقدية');
  v_r := public.post_inventory_correction_v1(gen_random_uuid(),
    pg_temp.anchor('inventory_correction')
    || '{"reason":"خصم نقدية","cash_deltas":[{"method":"cash","piastres":"-300"}],"metal_deltas":[]}');
  perform pg_temp.flush();
  perform set_config('request.headers', '{}', true);
  v_entries := public.list_shop_audit_trail_v1(null, null, null, 50) -> 'entries';
  perform set_config('request.headers', v_on, true);
  perform pg_temp.expect('cash deducted', (
    select entry ->> 'action_label' from jsonb_array_elements(v_entries) as entry
    where entry ->> 'operation_id' = v_r ->> 'operation_id'), 'خصم نقدية');
  perform pg_temp.expect('weight added', (
    select entry ->> 'action_label' from jsonb_array_elements(v_entries) as entry
    where entry ->> 'action' = 'inventory_addition_confirmed' limit 1), 'إضافة مخزون');
  perform pg_temp.expect('weight deducted', (
    select entry ->> 'action_label' from jsonb_array_elements(v_entries) as entry
    where entry ->> 'action' = 'inventory_removal_confirmed' limit 1), 'خصم مخزون');
  perform pg_temp.expect('entry keys', (
    select string_agg(name, ',' order by name)
    from jsonb_object_keys(v_entries -> 0) as name),
    'action,action_family,action_label,actor_display_name,actor_user_id,business_date,'
    || 'created_at,created_at_shop,id,operation_id,shop_sequence,summary');

  -- 5. Balances below zero, through the entry points the app calls. While a
  --    balance is below zero a request without the header is refused whatever
  --    it asks, so the older-build checks of section 3 run before that.
  select amount into v_amount from public.ledger_account_balances
  where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'wallet';
  perform set_config('request.headers', '{}', true);
  perform pg_temp.expect('transfer without the header', pg_temp.refused(format(
    'select public.post_daily_ledger_cash_transfer(gen_random_uuid(), %L::jsonb)',
    jsonb_build_object('version', 1, 'kind', 'cash_transfer', 'from_method', 'wallet',
      'to_method', 'cash', 'amount_piastres', (v_amount + 10000)::text, 'note', ''))),
    'negative_owned_balance');
  perform set_config('request.headers', '{"x-eldafttar-signed-balances":"1"}', true);
  perform public.post_daily_ledger_cash_transfer(gen_random_uuid(),
    jsonb_build_object('version', 1, 'kind', 'cash_transfer', 'from_method', 'wallet',
      'to_method', 'cash', 'amount_piastres', (v_amount + 10000)::text, 'note', ''));
  perform pg_temp.flush();
  perform pg_temp.expect('transfer below zero',
    (select amount::text from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'wallet'),
    '-10000');

  -- A debt the shop owes, paid from the method that is now below zero.
  v_debt := public.post_debt_declare_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'debt_declare', 'direction', 'shop_owes', 'unit', 'money',
    'karat', null, 'amount', '5000', 'party_name', 'طرف اختبار السالب',
    'contact_phone', '', 'reason', 'اختبار', 'external_reference', null));
  v_state := public.get_daily_ledger_day_state();
  perform public.post_debt_settle_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'debt_settle', 'source_kind', 'standalone',
    'source_id', v_debt ->> 'source_id', 'direction', 'shop_owes', 'unit', 'money',
    'karat', null, 'amount', '5000', 'expected_remaining', '5000',
    'expected_version', v_debt -> 'record_version', 'ledger_effect', 'move',
    'reason', 'سداد', 'settlement_reference', gen_random_uuid(),
    'expected_day_id', v_state ->> 'business_day_id',
    'expected_day_version', v_state ->> 'day_version',
    'tenders', '[{"method":"wallet","piastres":"5000"}]'::jsonb,
    'deliveries', null, 'receipt', null));
  perform pg_temp.flush();
  perform pg_temp.expect('debt paid below zero',
    (select amount::text from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'wallet'),
    '-15000');

  -- Scrap to stock and a customer return.
  perform public.post_daily_ledger_scrap_to_stock(gen_random_uuid(),
    '{"version":1,"kind":"scrap_to_stock","category":"worked_jewelry","karat":22,"milligrams":"7770000","count":"3","item_name":"خواتم","note":""}');
  perform pg_temp.flush();
  if (select amount from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'scrap_metal' and karat = 22) >= 0 then
    raise exception 'FAIL scrap to stock did not go below zero';
  end if;
  select amount into v_amount from public.ledger_account_balances
  where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'card';
  perform public.post_customer_return_v1(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'customer_return', 'total_piastres', (v_amount + 2500)::text,
    'tenders', jsonb_build_array(jsonb_build_object('method', 'card', 'piastres', (v_amount + 2500)::text)),
    'items', jsonb_build_array(jsonb_build_object('category', 'worked_jewelry', 'karat', 21,
      'milligrams', '10000', 'count', '1', 'item_name', 'خواتم', 'line_price_piastres', null)),
    'customer_name', '', 'customer_phone', '', 'note', ''));
  perform pg_temp.flush();
  perform pg_temp.expect('customer return below zero',
    (select amount::text from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'card'),
    '-2500');

  -- A sale edited beyond the stock, then deleted.
  v_r := public.post_daily_ledger_trade(gen_random_uuid(), v_sale_payload);
  perform pg_temp.flush();
  v_sale := (v_r ->> 'operation_id')::uuid;
  v_new := jsonb_set(jsonb_set(v_sale_payload, '{items,0,milligrams}', '"9000000"'),
    '{items,0,count}', '"400"');
  v_review := public.review_ledger_trade_change_v1(v_sale, 'edit', v_new);
  v_r := public.post_ledger_trade_change_v1(gen_random_uuid(), v_sale, 'edit', v_new,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  v_sale := coalesce((v_r ->> 'replacement_operation_id')::uuid, v_sale);
  if not exists (
    select 1 from pg_catalog.jsonb_array_elements(public.get_inventory_item_grid_v1() -> 'rows') as cell
    where cell ->> 'item_name' = 'خواتم' and (cell ->> 'karat')::int = 18
      and (cell ->> 'milligrams')::bigint < 0 and (cell ->> 'count')::bigint < 0
  ) then
    raise exception 'FAIL an edit beyond the stock did not take the item below zero';
  end if;
  v_review := public.review_ledger_trade_change_v1(v_sale, 'delete', null);
  v_r := public.post_ledger_trade_change_v1(gen_random_uuid(), v_sale, 'delete', null,
    (v_review ->> 'expected_day_id')::uuid, (v_review ->> 'expected_day_version')::bigint,
    v_review ->> 'source_sha256', v_review ->> 'review_token');
  perform pg_temp.flush();
  perform pg_temp.expect('sale deleted', v_r ->> 'ok', 'true');
  perform private.assert_shop_lots(v_shop);

  -- 5b. His own examples (voice notes 1 and 10 of 2026-11-24, A6 of
  --     2026-11-25): a 1.5 g ring of 18 sold for 10,000 with none in stock,
  --     a 1.5 g ring bought into «الكسر» with too little cash, and an expense
  --     with the cash already below zero. «أقفال» was added above and holds
  --     nothing.
  v_old := pg_temp.cell('أقفال', 18);
  perform pg_temp.expect('«أقفال» 18 starts empty', v_old, '0/0');
  select amount into v_amount from public.ledger_account_balances
  where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'cash';
  perform public.post_daily_ledger_trade(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'sale', 'total_piastres', '1000000',
    'tenders', '[{"method":"cash","piastres":"1000000"}]'::jsonb,
    'items', jsonb_build_array(jsonb_build_object('category', 'worked_jewelry', 'karat', 18,
      'milligrams', '1500', 'count', '1', 'item_name', 'أقفال', 'line_price_piastres', null)),
    'description', '', 'customer_name', '', 'customer_phone', '', 'note', ''));
  perform pg_temp.flush();
  perform pg_temp.expect('the sale takes the item below zero', pg_temp.cell('أقفال', 18), '-1500/-1');
  perform pg_temp.expect('the sale adds the cash',
    (select amount from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'cash')::text,
    (v_amount + 1000000)::text);
  select amount into v_amount from public.ledger_account_balances
  where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'cash';
  select coalesce(sum(amount), 0) into v_mg from public.ledger_account_balances
  where shop_id = v_shop and account_kind = 'scrap_metal' and karat = 18;
  perform public.post_daily_ledger_trade(gen_random_uuid(), jsonb_build_object(
    'version', 1, 'kind', 'purchase', 'total_piastres', (v_amount + 100000)::text,
    'tenders', jsonb_build_array(jsonb_build_object('method', 'cash', 'piastres', (v_amount + 100000)::text)),
    'items', jsonb_build_array(jsonb_build_object('category', 'scrap', 'karat', 18,
      'milligrams', '1500', 'count', null, 'item_name', 'خواتم', 'line_price_piastres', null)),
    'description', '', 'customer_name', '', 'customer_phone', '', 'note', ''));
  perform pg_temp.flush();
  perform pg_temp.expect('the purchase takes the cash below zero',
    (select amount from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'cash')::text,
    '-100000');
  perform pg_temp.expect('the purchase adds to «الكسر» 18',
    (select coalesce(sum(amount), 0) from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'scrap_metal' and karat = 18)::text,
    (v_mg + 1500)::text);
  perform public.post_daily_ledger_trade(gen_random_uuid(),
    '{"version":1,"kind":"expense","total_piastres":"100000","tenders":[{"method":"cash","piastres":"100000"}],"items":[],"description":"مصروف اختبار","customer_name":"","customer_phone":"","note":""}'::jsonb);
  perform pg_temp.flush();
  perform pg_temp.expect('the expense goes further below zero',
    (select amount from public.ledger_account_balances
      where shop_id = v_shop and account_kind = 'cash_method' and method_code = 'cash')::text,
    '-200000');
  perform private.assert_shop_lots(v_shop);

  -- 6. Closing: a count of zero against a book below zero does not close.
  v_state := public.get_daily_ledger_day_state();
  v_counts := v_state -> 'counts';
  v_v2 := jsonb_build_object('version', 2,
    'cash', (select jsonb_object_agg(method, case when amount::numeric < 0 then '0' else amount end)
      from jsonb_each_text(v_counts -> 'cash') as cash(method, amount)),
    'stock', (select jsonb_agg(jsonb_build_object(
        'item_name', case row ->> 'category' when 'worked_jewelry' then 'خواتم'
          when 'coin' then 'جنيهات' else 'سبائك' end,
        'category', row ->> 'category', 'karat', (row ->> 'karat')::int,
        'count', case when (row ->> 'count')::numeric < 0 then '0' else row ->> 'count' end,
        'milligrams', null))
      from jsonb_array_elements(v_counts -> 'stock') as row),
    'scrap', (select jsonb_agg(case when (row ->> 'milligrams')::numeric < 0
        then jsonb_set(row, '{milligrams}', '"0"') else row end)
      from jsonb_array_elements(v_counts -> 'scrap') as row));
  v_r := public.close_daily_ledger_day_v2(gen_random_uuid(),
    (v_state ->> 'business_day_id')::uuid, (v_state ->> 'day_version')::bigint, v_v2);
  perform pg_temp.expect('close with a balance below zero', v_r ->> 'reason', 'count_mismatch');
  perform pg_temp.expect('the day stays open',
    public.get_daily_ledger_day_state() ->> 'state', 'open');

  -- 7. The item names are for the shop's members; clients cannot write them.
  set local role authenticated;
  if (select count(*) from public.inventory_item_names where shop_id = v_shop) < 1 then
    raise exception 'FAIL a member cannot read the item names';
  end if;
  perform pg_temp.expect('client insert', left(pg_temp.refused(format(
    'insert into public.inventory_item_names (shop_id, name, active) values (%L, %L, true)',
    v_shop, 'x')), 17), 'permission denied');
  perform set_config('request.jwt.claims',
    json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
  perform pg_temp.expect('a stranger reads nothing',
    (select count(*)::text from public.inventory_item_names), '0');
  perform pg_temp.expect('a stranger cannot save', pg_temp.refused(format(
    'select public.save_inventory_item_v1(gen_random_uuid(), %L::jsonb)',
    v_base || '{"action":"add","item_kind":"jewelry","name":"طقم","nominal_milligrams":null}')),
    'forbidden');
  reset role;

  raise exception 'RESULT ok: items, his sale, purchase and expense examples, balances below zero, bullion and coins by item, the trail words, closing and access';
end;
$check$;
