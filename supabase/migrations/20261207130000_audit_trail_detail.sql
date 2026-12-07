-- Owner note B3.1 supplied on 2026-12-07 (ADR 0058 decision 19): «سجل
-- العمليات» said «إدخال وزنة» and nothing he could use. Each entry now gains a
-- second line, built here from the operation itself: the items with karat,
-- weight and count, the money with its method, the scrap, a transfer, what an
-- edit was and what it became, and whether a close was counted.
--
-- Weights show two decimals (ADR 0050), money in pounds grouped by
-- thousands. Never copied: a customer's name or phone, a note, a
-- description, a reason, the text of a daily note.
--
-- Delivered as a new read, `list_shop_audit_trail_v2`, with the same
-- arguments and access as v1; installed builds keep calling v1, which is not
-- changed.

-- 12345 → «12.35 جم»; a negative weight keeps its sign. Rounds half away
-- from zero, as the app's display does.
create function private.audit_trail_grams(p_milligrams text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
    when p_milligrams is null or p_milligrams !~ '^-?[0-9]{1,18}$' then null
    else case when p_milligrams like '-%' then '−' else '' end
      || pg_catalog.btrim(pg_catalog.to_char(
        pg_catalog.round(pg_catalog.abs(p_milligrams::numeric) / 1000, 2),
        'FM999,999,999,999,990.00'))
      || ' جم'
  end;
$fn$;

-- 800000 piastres → «8,000»; 12345 → «123.45». A negative amount keeps its sign.
create function private.audit_trail_pounds(p_piastres text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
    when p_piastres is null or p_piastres !~ '^-?[0-9]{1,18}$' then null
    else case when p_piastres like '-%' then '−' else '' end
      || case
        when pg_catalog.abs(p_piastres::numeric) % 100 = 0 then
          pg_catalog.to_char(pg_catalog.abs(p_piastres::numeric) / 100,
            'FM999,999,999,999,990')
        else pg_catalog.to_char(pg_catalog.abs(p_piastres::numeric) / 100,
            'FM999,999,999,999,990.00')
      end
  end;
$fn$;

create function private.audit_trail_pieces(p_count text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case
    when p_count is null or p_count !~ '^[0-9]{1,9}$' or p_count::bigint = 0 then null
    when p_count::bigint = 1 then 'قطعة'
    when p_count::bigint = 2 then 'قطعتان'
    when p_count::bigint between 3 and 10 then p_count || ' قطع'
    else p_count || ' قطعة'
  end;
$fn$;

create function private.audit_trail_category(p_category text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case p_category
    when 'worked_jewelry' then 'مشغولات'
    when 'bullion' then 'سبائك'
    when 'coin' then 'جنيهات'
    when 'scrap' then 'كسر'
    else 'صنف'
  end;
$fn$;

-- «سلاسل عيار 21 · 24.75 جم · 3 قطع». A line of a linked return names its
-- place in the sale instead of an item.
create function private.audit_trail_line(p_line jsonb)
returns text
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  v_name text;
  v_parts text[] := array[]::text[];
begin
  if pg_catalog.jsonb_typeof(p_line) is distinct from 'object' then
    return null;
  end if;
  v_name := coalesce(
    nullif(pg_catalog.btrim(p_line ->> 'item_name'), ''),
    nullif(pg_catalog.btrim(p_line ->> 'product_name'), ''),
    case when p_line ? 'item_index' and (p_line ->> 'item_index') ~ '^[0-9]{1,4}$'
      then 'السطر ' || ((p_line ->> 'item_index')::integer + 1)::text end,
    private.audit_trail_category(p_line ->> 'category'));
  v_name := pg_catalog.left(v_name, 60);
  if (p_line ->> 'karat') ~ '^[0-9]{2}$'
    and pg_catalog.strpos(v_name, 'عيار') = 0 then
    v_name := v_name || ' عيار ' || (p_line ->> 'karat');
  end if;
  v_parts := pg_catalog.array_append(v_parts, v_name);
  if private.audit_trail_grams(p_line ->> 'milligrams') is not null then
    v_parts := pg_catalog.array_append(v_parts,
      private.audit_trail_grams(p_line ->> 'milligrams'));
  end if;
  if private.audit_trail_pieces(p_line ->> 'count') is not null then
    v_parts := pg_catalog.array_append(v_parts,
      private.audit_trail_pieces(p_line ->> 'count'));
  end if;
  return pg_catalog.array_to_string(v_parts, ' · ');
end;
$fn$;

-- Up to four lines, then «و N أخرى».
create function private.audit_trail_lines(p_lines jsonb)
returns text
language plpgsql
immutable
set search_path = ''
as $fn$
declare
  v_parts text[] := array[]::text[];
  v_total integer;
  v_line jsonb;
  v_text text;
begin
  if pg_catalog.jsonb_typeof(p_lines) is distinct from 'array' then
    return null;
  end if;
  v_total := pg_catalog.jsonb_array_length(p_lines);
  for v_line in select value from pg_catalog.jsonb_array_elements(p_lines) limit 4 loop
    v_text := private.audit_trail_line(v_line);
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;
  end loop;
  if pg_catalog.cardinality(v_parts) = 0 then
    return null;
  end if;
  return pg_catalog.array_to_string(v_parts, '، ')
    || case when v_total > 4 then '، و ' || (v_total - 4)::text || ' أخرى' else '' end;
end;
$fn$;

-- «نقدي 8,000، إنستاباي 2,000» with the shop's own names for its methods.
create function private.audit_trail_tenders(p_shop uuid, p_tenders jsonb)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_parts text[] := array[]::text[];
  v_tender jsonb;
  v_amount text;
begin
  if pg_catalog.jsonb_typeof(p_tenders) is distinct from 'array' then
    return null;
  end if;
  for v_tender in select value from pg_catalog.jsonb_array_elements(p_tenders) limit 6 loop
    v_amount := private.audit_trail_pounds(v_tender ->> 'piastres');
    if v_amount is not null and (v_tender ->> 'method') ~ '^[a-z_]{1,40}$' then
      v_parts := pg_catalog.array_append(v_parts,
        private.cash_method_label(p_shop, v_tender ->> 'method') || ' ' || v_amount);
    end if;
  end loop;
  if pg_catalog.cardinality(v_parts) = 0 then
    return null;
  end if;
  return pg_catalog.array_to_string(v_parts, '، ');
end;
$fn$;

-- The lines and the total of a trade payload: a sale, a purchase, a return.
create function private.audit_trail_trade(p_shop uuid, p_payload jsonb)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_parts text[] := array[]::text[];
  v_text text;
begin
  if pg_catalog.jsonb_typeof(p_payload) is distinct from 'object' then
    return null;
  end if;
  v_text := private.audit_trail_lines(p_payload -> 'items');
  if v_text is not null then
    v_parts := pg_catalog.array_append(v_parts, v_text);
  end if;
  v_text := private.audit_trail_pounds(p_payload ->> 'total_piastres');
  if v_text is not null then
    v_parts := pg_catalog.array_append(v_parts, 'الإجمالي ' || v_text);
  end if;
  v_text := private.audit_trail_tenders(p_shop, p_payload -> 'tenders');
  if v_text is not null then
    v_parts := pg_catalog.array_append(v_parts, v_text);
  end if;
  if pg_catalog.cardinality(v_parts) = 0 then
    return null;
  end if;
  return pg_catalog.array_to_string(v_parts, ' · ');
end;
$fn$;

create function private.audit_trail_sum(p_lines jsonb, p_key text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case when pg_catalog.jsonb_typeof(p_lines) = 'array' then (
    select sum((line.value ->> p_key)::numeric)::text
    from pg_catalog.jsonb_array_elements(p_lines) as line(value)
    where (line.value ->> p_key) ~ '^-?[0-9]{1,18}$'
  ) end;
$fn$;

-- The second line of one entry, or null when there is nothing to add.
create function private.audit_trail_detail_v1(
  p_shop uuid, p_action text, p_operation uuid, p_details jsonb
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_payload jsonb;
  v_other jsonb;
  v_parts text[] := array[]::text[];
  v_text text;
  v_line jsonb;
  v_details jsonb := case when pg_catalog.jsonb_typeof(p_details) = 'object'
    then p_details else '{}'::jsonb end;
begin
  select detail.payload into v_payload
  from public.financial_operation_details as detail
  where detail.shop_id = p_shop and detail.operation_id = p_operation;
  if pg_catalog.jsonb_typeof(v_payload) is distinct from 'object' then
    v_payload := '{}'::jsonb;
  end if;

  case p_action
  when 'daily_note_recorded', 'daily_note_edited', 'daily_note_deleted',
    'business_day_opened' then
    -- A daily note's text is never copied; the first line already says
    -- whether it has an attachment.
    return null;

  when 'business_day_closed' then
    if v_details ->> 'count_skipped' = 'true' then
      return 'قُفلت اليومية دون عدّ؛ بقيت الأرصدة كما هي';
    end if;
    v_text := 'قُفلت اليومية بعد العدّ';
    if v_details ? 'counted_by' and v_details ? 'confirmed_by'
      and v_details ->> 'counted_by' is distinct from v_details ->> 'confirmed_by' then
      v_text := v_text || ' · عدّها موظف';
    end if;
    if pg_catalog.jsonb_typeof(v_details -> 'accepted_differences') = 'array'
      and pg_catalog.jsonb_array_length(v_details -> 'accepted_differences') > 0 then
      v_text := v_text || ' · فروق ميزان مقبولة: '
        || pg_catalog.jsonb_array_length(v_details -> 'accepted_differences')::text;
    end if;
    return v_text;

  when 'trade_edited' then
    select detail.payload into v_other
    from public.financial_operation_details as detail
    where detail.shop_id = p_shop
      and detail.operation_id = private.uuid_or_null(v_details -> 'replacement_operation_id');
    v_text := private.audit_trail_trade(p_shop, v_payload);
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'كان: ' || v_text);
    end if;
    v_text := private.audit_trail_trade(p_shop, v_other);
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'وصار: ' || v_text);
    end if;

  when 'scrap_to_stock_confirmed' then
    v_text := 'من كسر عيار ' || coalesce(v_payload ->> 'karat', '—');
    if private.audit_trail_grams(v_payload ->> 'milligrams') is not null then
      v_text := v_text || ' ' || private.audit_trail_grams(v_payload ->> 'milligrams');
    end if;
    v_parts := pg_catalog.array_append(v_parts, v_text);
    if pg_catalog.jsonb_typeof(v_payload -> 'lines') = 'array' then
      v_parts := pg_catalog.array_append(v_parts,
        'إلى ' || private.audit_trail_lines(v_payload -> 'lines'));
    else
      v_parts := pg_catalog.array_append(v_parts, 'إلى ' || private.audit_trail_line(
        pg_catalog.jsonb_build_object('item_name', v_payload ->> 'item_name',
          'category', v_payload ->> 'category', 'count', v_payload ->> 'count')));
    end if;

  when 'cash_transfer_confirmed' then
    if (v_payload ->> 'from_method') ~ '^[a-z_]{1,40}$'
      and (v_payload ->> 'to_method') ~ '^[a-z_]{1,40}$' then
      v_parts := pg_catalog.array_append(v_parts,
        'من ' || private.cash_method_label(p_shop, v_payload ->> 'from_method')
        || ' إلى ' || private.cash_method_label(p_shop, v_payload ->> 'to_method'));
    end if;
    v_text := private.audit_trail_pounds(v_payload ->> 'amount_piastres');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'inventory_addition_confirmed', 'inventory_removal_confirmed',
    'ownership_transfer_confirmed' then
    v_text := private.audit_trail_lines(v_payload -> 'lines');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'trader_payment_confirmed' then
    v_text := private.audit_trail_lines(v_payload -> 'lines');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;
    v_text := private.audit_trail_tenders(p_shop, v_payload -> 'tenders');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'inventory_receipt_confirmed', 'gold_obligation_acquisition_confirmed' then
    v_text := private.audit_trail_line(v_payload);
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'inventory_correction_confirmed' then
    if pg_catalog.jsonb_typeof(v_payload -> 'cash_deltas') = 'array' then
      for v_line in select value
        from pg_catalog.jsonb_array_elements(v_payload -> 'cash_deltas') limit 6 loop
        v_text := private.audit_trail_pounds(v_line ->> 'piastres');
        if v_text is not null and (v_line ->> 'method') ~ '^[a-z_]{1,40}$' then
          v_parts := pg_catalog.array_append(v_parts,
            case when v_text like '−%' then 'خصم ' || pg_catalog.substr(v_text, 2)
              else 'إضافة ' || v_text end
            || ' ' || private.cash_method_label(p_shop, v_line ->> 'method'));
        end if;
      end loop;
    end if;
    v_text := private.audit_trail_lines(v_payload -> 'metal_deltas');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'gold_obligation_settled' then
    v_text := private.audit_trail_grams(
      private.audit_trail_sum(v_payload -> 'deliveries', 'milligrams'));
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'سُلّم ' || v_text);
    end if;

  when 'debt_settlement_confirmed' then
    v_text := case
      when v_payload ->> 'unit' = 'gold' then
        private.audit_trail_grams(v_payload ->> 'amount')
        || coalesce(' عيار ' || (v_payload ->> 'karat'), '')
      else private.audit_trail_pounds(v_payload ->> 'amount')
    end;
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'المبلغ ' || v_text);
    end if;
    v_text := private.audit_trail_tenders(p_shop, v_payload -> 'tenders');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'repair_fee_confirmed' then
    v_text := private.audit_trail_pounds(v_payload ->> 'final_fee_piastres');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'الأجرة ' || v_text);
    end if;
    v_text := private.audit_trail_pounds(v_payload ->> 'collected_piastres');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'المحصّل ' || v_text);
    end if;

  when 'repair_fee_collection_confirmed' then
    v_text := private.audit_trail_pounds(v_payload ->> 'amount_piastres');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'المحصّل ' || v_text);
    end if;
    v_text := private.audit_trail_tenders(p_shop, v_payload -> 'tenders');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;

  when 'purchase_settled' then
    v_text := private.audit_trail_tenders(p_shop, v_payload -> 'tenders');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'سُدّد ' || v_text);
    end if;

  when 'opening_balances_confirmed' then
    v_text := private.audit_trail_grams(
      private.audit_trail_sum(v_payload -> 'stock', 'milligrams'));
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'مخزون ' || v_text);
    end if;
    v_text := private.audit_trail_grams(
      private.audit_trail_sum(v_payload -> 'scrap', 'milligrams'));
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'كسر ' || v_text);
    end if;
    if pg_catalog.jsonb_typeof(v_payload -> 'cash') = 'object' then
      v_text := private.audit_trail_pounds((
        select sum(value::numeric)::text
        from pg_catalog.jsonb_each_text(v_payload -> 'cash')
        where value ~ '^[0-9]{1,18}$'));
      if v_text is not null then
        v_parts := pg_catalog.array_append(v_parts, 'نقدية ' || v_text);
      end if;
    end if;

  when 'exchange_confirmed', 'ledger_correction_confirmed' then
    v_text := private.audit_trail_lines(v_payload -> 'return' -> 'items');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'المرتجع: ' || v_text);
    end if;
    v_text := private.audit_trail_trade(p_shop, v_payload -> 'replacement');
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'البديل: ' || v_text);
    end if;
    if pg_catalog.cardinality(v_parts) = 0 then
      v_text := private.audit_trail_trade(p_shop, v_payload);
      if v_text is not null then
        v_parts := pg_catalog.array_append(v_parts, v_text);
      end if;
    end if;

  else
    -- A sale, a purchase, a scrap sale, an expense, a return, an invoice
    -- sent, a deleted trade: its lines, its total and how it was paid.
    v_text := private.audit_trail_trade(p_shop, v_payload);
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, v_text);
    end if;
  end case;

  if pg_catalog.cardinality(v_parts) = 0 then
    return null;
  end if;
  v_text := pg_catalog.array_to_string(v_parts, ' · ');
  if pg_catalog.char_length(v_text) > 320 then
    v_text := pg_catalog.left(v_text, 319) || '…';
  end if;
  return v_text;
end;
$fn$;

-- v1 with `detail` on each entry. Access, filters, paging and cursors are
-- v1's: it runs v1 and adds the line to the entries v1 returned.
create function public.list_shop_audit_trail_v2(
  p_family text default null,
  p_before_at timestamptz default null,
  p_before_id uuid default null,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_result jsonb;
begin
  v_result := public.list_shop_audit_trail_v1(p_family, p_before_at, p_before_id, p_limit);
  return pg_catalog.jsonb_set(v_result, '{entries}', coalesce((
    select pg_catalog.jsonb_agg(
      entry.value || pg_catalog.jsonb_build_object('detail',
        private.audit_trail_detail_v1(event.shop_id, event.action,
          event.operation_id, event.details))
      order by entry.ordinality)
    from pg_catalog.jsonb_array_elements(v_result -> 'entries')
      with ordinality as entry(value, ordinality)
    join public.financial_audit_events as event
      on event.id = (entry.value ->> 'id')::uuid
  ), '[]'::jsonb));
end;
$fn$;

revoke all on function private.audit_trail_grams(text),
  private.audit_trail_pounds(text),
  private.audit_trail_pieces(text),
  private.audit_trail_category(text),
  private.audit_trail_line(jsonb),
  private.audit_trail_lines(jsonb),
  private.audit_trail_tenders(uuid, jsonb),
  private.audit_trail_trade(uuid, jsonb),
  private.audit_trail_sum(jsonb, text),
  private.audit_trail_detail_v1(uuid, text, uuid, jsonb)
  from public, anon, authenticated;
revoke all on function public.list_shop_audit_trail_v2(text, timestamptz, uuid, integer)
  from public, anon;
grant execute on function public.list_shop_audit_trail_v2(text, timestamptz, uuid, integer)
  to authenticated;
