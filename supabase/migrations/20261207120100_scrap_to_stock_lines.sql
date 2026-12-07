-- The owner's note A1 supplied on 2026-12-07 (ADR 0058 decision 17):
-- «المفروض يظهرلي الأصناف اللي موجودة عندي»; 100 grams «في اتنين في الـ 50».
--
-- «تحويل الكسر إلى مخزون» to bars (scrap 24) or coins (scrap 21) by the
-- shop's own items: several items and counts in one move, one operation, one
-- idempotency key. Each line names a bar or coin item and a count; its weight
-- is the count times the item's weight (ADR 0053 decision 5), computed here.
-- The app sends the weight it showed for each line, and a line whose item
-- weight changed since is refused (`item_changed`), so nothing is booked that
-- the owner did not see.
--
-- The stored payload keeps the single-line fields of the first command
-- (category, karat, total weight, total count, a name) so installed builds
-- read the operation as before, and adds `lines`. The lot layer builds one lot
-- per line, under its item. post_daily_ledger_scrap_to_stock is unchanged.

begin;

do $patch$
declare
  v_fn constant regprocedure :=
    'private.apply_operation_lots_before_compensation(uuid, uuid)'::regprocedure;
  v_def text;
  v_old constant text := E'  elsif v_kind = ''scrap_to_stock'' then\n';
  v_new constant text :=
       E'  elsif v_kind = ''scrap_to_stock''\n'
    || E'    and jsonb_typeof(v_payload -> ''lines'') = ''array'' then\n'
    || E'    v_karat := (v_payload ->> ''karat'')::smallint;\n'
    || E'    perform private.consume_fifo(\n'
    || E'      p_shop, p_operation, ''scrap'', v_karat,\n'
    || E'      private.line_milligrams(v_payload), 0, ''conversion_out''\n'
    || E'    );\n'
    || E'    for v_line in\n'
    || E'      select value from jsonb_array_elements(v_payload -> ''lines'')\n'
    || E'    loop\n'
    || E'      perform private.create_stock_lot(\n'
    || E'        p_shop, p_operation, v_line ->> ''item_name'', v_payload ->> ''category'',\n'
    || E'        v_karat, private.line_milligrams(v_line),\n'
    || E'        private.opening_checked_bigint(private.opening_parse_amount(v_line ->> ''count'')),\n'
    || E'        ''owned_available'', null, false,\n'
    || E'        case when jsonb_typeof(v_line -> ''denomination_id'') = ''string''\n'
    || E'          then (v_line ->> ''denomination_id'')::uuid end,\n'
    || E'        case when jsonb_typeof(v_line -> ''coin_type_id'') = ''string''\n'
    || E'          then (v_line ->> ''coin_type_id'')::uuid end,\n'
    || E'        ''conversion_in'', ''manual''\n'
    || E'      );\n'
    || E'    end loop;\n'
    || E'  elsif v_kind = ''scrap_to_stock'' then\n';
begin
  v_def := pg_catalog.replace(pg_catalog.pg_get_functiondef(v_fn), E'\r\n', E'\n');
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'scrap_to_stock_lines_anchor';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

create function private.post_scrap_to_stock_v2(p_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shop uuid;
  v_request public.financial_command_requests%rowtype;
  v_hash bytea;
  v_day uuid;
  v_day_version bigint;
  v_category text;
  v_karat smallint;
  v_line jsonb;
  v_item_id uuid;
  v_label text;
  v_nominal bigint;
  v_count bigint;
  v_mg bigint;
  v_total_mg bigint := 0;
  v_total_count bigint := 0;
  v_seen uuid[] := '{}';
  v_lines jsonb := '[]'::jsonb;
  v_stored jsonb;
  v_actor uuid;
  v_at timestamptz;
  v_sequence bigint;
  v_operation uuid;
  v_source uuid;
  v_destination uuid;
  v_gold_clear uuid;
  v_count_account uuid;
  v_count_clear uuid;
  v_journal uuid;
begin
  if auth.uid() is null then raise exception 'unauthenticated'; end if;
  if p_key is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'invalid_input';
  end if;
  v_shop := private.opening_require_reader_shop();
  perform 1 from public.shops where id = v_shop for update;
  if private.opening_require_reader_shop() is distinct from v_shop then
    raise exception 'forbidden';
  end if;
  v_hash := extensions.digest(convert_to(p_payload::text, 'UTF8'), 'sha256');
  select request.* into v_request
  from public.financial_command_requests as request
  where request.shop_id = v_shop and request.idempotency_key = p_key
  for update;
  if found then
    if v_request.payload_canonical = p_payload and v_request.payload_sha256 = v_hash then
      return jsonb_build_object('ok', true, 'operation_id', v_request.operation_id,
        'replayed', true);
    end if;
    raise exception 'payload_mismatch';
  end if;
  if not private.can_write_shop(v_shop) then raise exception 'shop_not_active'; end if;
  if p_payload -> 'version' is distinct from '2'::jsonb
    or p_payload ->> 'kind' is distinct from 'scrap_to_stock'
    or not (p_payload ?& array['version', 'kind', 'category', 'karat', 'lines', 'note',
      'expected_day_id', 'expected_day_version'])
    or p_payload - 'version' - 'kind' - 'category' - 'karat' - 'lines' - 'note'
      - 'expected_day_id' - 'expected_day_version' <> '{}'::jsonb
    or jsonb_typeof(p_payload -> 'category') <> 'string'
    or jsonb_typeof(p_payload -> 'karat') <> 'number'
    or jsonb_typeof(p_payload -> 'note') <> 'string'
    or length(p_payload ->> 'note') > 1000
    or jsonb_typeof(p_payload -> 'lines') <> 'array'
    or jsonb_array_length(p_payload -> 'lines') not between 1 and 30 then
    raise exception 'invalid_input';
  end if;
  v_category := p_payload ->> 'category';
  v_karat := (p_payload ->> 'karat')::smallint;
  if v_category not in ('bullion', 'coin')
    or not private.opening_pair_allowed(v_category, v_karat)
    or not private.opening_pair_allowed('scrap', v_karat) then
    raise exception 'invalid_input';
  end if;
  select day.id, day.day_version into v_day, v_day_version
  from public.business_days as day
  where day.shop_id = v_shop and day.status = 'open' for update;
  if v_day is null then raise exception 'day_closed'; end if;
  if private.parse_expected_day(p_payload) is distinct from v_day
    or private.parse_expected_version(p_payload) is distinct from v_day_version then
    raise exception 'stale_day';
  end if;

  -- Each line: the shop's active item, a count, and the weight he was shown.
  for v_line in select value from jsonb_array_elements(p_payload -> 'lines') loop
    if jsonb_typeof(v_line) <> 'object'
      or v_line - 'item_id' - 'count' - 'milligrams' <> '{}'::jsonb
      or jsonb_typeof(v_line -> 'item_id') <> 'string'
      or jsonb_typeof(v_line -> 'count') <> 'string'
      or jsonb_typeof(v_line -> 'milligrams') <> 'string' then
      raise exception 'invalid_input';
    end if;
    v_item_id := private.uuid_or_null(v_line -> 'item_id');
    if v_item_id is null or v_item_id = any(v_seen) then raise exception 'invalid_input'; end if;
    v_seen := array_append(v_seen, v_item_id);
    v_label := null;
    if v_category = 'bullion' then
      select item.label, item.nominal_milligrams into v_label, v_nominal
      from public.bullion_denominations as item
      where item.shop_id = v_shop and item.id = v_item_id and item.active;
    else
      select item.label, item.nominal_milligrams into v_label, v_nominal
      from public.coin_types as item
      where item.shop_id = v_shop and item.id = v_item_id and item.active;
    end if;
    if v_label is null or v_nominal is null or v_nominal <= 0 then
      raise exception 'item_unavailable';
    end if;
    v_count := private.opening_checked_bigint(private.opening_parse_amount(v_line ->> 'count'));
    if v_count <= 0 then raise exception 'invalid_input'; end if;
    v_mg := private.opening_checked_bigint(v_count::numeric * v_nominal);
    if private.opening_parse_amount(v_line ->> 'milligrams') is distinct from v_mg::numeric then
      raise exception 'item_changed';
    end if;
    v_total_mg := private.opening_checked_bigint(v_total_mg::numeric + v_mg);
    v_total_count := private.opening_checked_bigint(v_total_count::numeric + v_count);
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'item_name', v_label,
      'denomination_id', case when v_category = 'bullion' then v_item_id end,
      'coin_type_id', case when v_category = 'coin' then v_item_id end,
      'milligrams', v_mg::text,
      'count', v_count::text
    ));
  end loop;

  -- The first command's fields, so every build reads the move; then the lines.
  v_stored := jsonb_build_object(
    'version', 1,
    'kind', 'scrap_to_stock',
    'category', v_category,
    'karat', v_karat,
    'milligrams', v_total_mg::text,
    'count', v_total_count::text,
    'item_name', case when jsonb_array_length(v_lines) = 1
      then v_lines -> 0 ->> 'item_name'
      else case when v_category = 'bullion' then 'سبائك' else 'جنيهات' end end,
    'note', p_payload ->> 'note',
    'lines', v_lines
  );

  v_source := private.financial_account(v_shop, 'scrap_metal', 'gold_mg',
    'scrap', v_karat, null, private.signed_balances_enabled());
  if v_source is null then raise exception 'insufficient_stock'; end if;
  v_destination := private.financial_account(v_shop, 'saleable_metal', 'gold_mg',
    v_category, v_karat, null, true);
  v_gold_clear := private.financial_account(v_shop, 'movement_gold_clearing',
    'gold_mg', null, v_karat, null, true);
  v_count_account := private.financial_account(v_shop, 'saleable_count', 'count',
    v_category, v_karat, null, true);
  v_count_clear := private.financial_account(v_shop, 'movement_count_clearing',
    'count', v_category, v_karat, null, true);
  v_actor := auth.uid();
  v_at := pg_catalog.clock_timestamp();
  select coalesce(max(operation.shop_sequence), 0) + 1 into v_sequence
  from public.financial_operations as operation where operation.shop_id = v_shop;
  insert into public.financial_operations (
    shop_id, shop_sequence, kind, business_day_id, actor_user_id, created_at
  ) values (v_shop, v_sequence, 'scrap_to_stock', v_day, v_actor, v_at)
  returning id into v_operation;
  insert into public.financial_operation_details (
    operation_id, shop_id, payload, created_at
  ) values (v_operation, v_shop, v_stored, v_at);
  insert into public.journals (shop_id, operation_id, unit_kind, karat, bucket_key)
  values (v_shop, v_operation, 'gold_mg', v_karat, 'gold:scrap:' || v_karat::text)
  returning id into v_journal;
  insert into public.journal_postings (shop_id, journal_id, account_id, operation_id, amount)
  values
    (v_shop, v_journal, v_source, v_operation, -v_total_mg),
    (v_shop, v_journal, v_gold_clear, v_operation, v_total_mg);
  insert into public.journals (shop_id, operation_id, unit_kind, karat, bucket_key)
  values (v_shop, v_operation, 'gold_mg', v_karat,
    'gold:' || v_category || ':' || v_karat::text)
  returning id into v_journal;
  insert into public.journal_postings (shop_id, journal_id, account_id, operation_id, amount)
  values
    (v_shop, v_journal, v_destination, v_operation, v_total_mg),
    (v_shop, v_journal, v_gold_clear, v_operation, -v_total_mg);
  insert into public.journals (shop_id, operation_id, unit_kind, karat, bucket_key)
  values (v_shop, v_operation, 'count', v_karat,
    'count:' || v_category || ':' || v_karat::text)
  returning id into v_journal;
  insert into public.journal_postings (shop_id, journal_id, account_id, operation_id, amount)
  values
    (v_shop, v_journal, v_count_account, v_operation, v_total_count),
    (v_shop, v_journal, v_count_clear, v_operation, -v_total_count);
  update public.business_days set day_version = day_version + 1 where id = v_day;
  insert into public.financial_audit_events (
    shop_id, actor_user_id, action, operation_id, created_at, details
  ) values (v_shop, v_actor, 'scrap_to_stock_confirmed', v_operation, v_at,
    jsonb_build_object('business_day_id', v_day, 'operation_id', v_operation,
      'lines', jsonb_array_length(v_lines)));
  insert into public.financial_outbox (shop_id, operation_id, event_type, created_at)
  values (v_shop, v_operation, 'scrap_to_stock_confirmed', v_at);
  insert into public.financial_command_requests (
    shop_id, idempotency_key, payload_canonical, payload_sha256, operation_id, created_at
  ) values (v_shop, p_key, p_payload, v_hash, v_operation, v_at);
  return jsonb_build_object('ok', true, 'operation_id', v_operation,
    'business_day_id', v_day, 'day_version', v_day_version + 1,
    'milligrams', v_total_mg::text, 'count', v_total_count::text,
    'replayed', false);
end;
$$;

create function public.post_scrap_to_stock_v2(p_idempotency_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.allow_member_permission('inventory');
  return private.post_scrap_to_stock_v2(p_idempotency_key, p_payload);
end;
$$;

revoke all on function private.post_scrap_to_stock_v2(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.post_scrap_to_stock_v2(uuid, jsonb) from public, anon;
grant execute on function public.post_scrap_to_stock_v2(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';

commit;
