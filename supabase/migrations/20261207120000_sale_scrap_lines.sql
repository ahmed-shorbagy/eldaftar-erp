-- The owner's note B1 supplied on 2026-12-07 (ADR 0058 decision 16): «لو في
-- خيار الكسر يتضاف عادي ويخصم من الكسر، زيه زي بيع الكسر من الإجراءات
-- السريعة. بس هيكون لعميل عادي».
--
-- A sale may hold scrap lines beside its items. A scrap line has a karat, a
-- weight and no count; it is taken from the scrap of that karat exactly as
-- «بيع كسر» takes it (below zero allowed, ADR 0051), and the posting core
-- already books a scrap line to `scrap_metal`. Two checks refused it by an
-- explicit rule: the post core and the edit's draft check. Both now let it
-- through only while the transaction-local setting
-- `eldaftar.sale_scrap_lines` is on, and only the new commands below turn it
-- on. Every command an installed build calls keeps refusing a scrap line in
-- a sale, as before.
--
-- Deleting such a sale, and returning it through the linked return, need no
-- new command: the server builds the reversal and the return from the stored
-- lines, and both already handle a scrap line (the return puts the weight
-- back in scrap). Checked on development (supabase/tests/sale_scrap_lines_hosted.sql).

begin;

do $patch$
declare
  v_fn regprocedure;
  v_def text;
  v_old constant text := E'or (v_kind = ''sale'' and v_category = ''scrap'')';
  v_new constant text := E'or (v_kind = ''sale'' and v_category = ''scrap''\n'
    || E'        and coalesce(pg_catalog.current_setting(''eldaftar.sale_scrap_lines'', true), '''')\n'
    || E'          is distinct from ''on'')';
begin
  foreach v_fn in array array[
    'public.post_daily_ledger_trade_before_paid_purchase(uuid, jsonb)'::regprocedure,
    'private.trade_change_assert_draft(jsonb, text)'::regprocedure
  ] loop
    v_def := pg_catalog.replace(pg_catalog.pg_get_functiondef(v_fn), E'\r\n', E'\n');
    if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
        / pg_catalog.length(v_old) <> 1 then
      raise exception 'sale_scrap_lines_anchor %', v_fn;
    end if;
    execute pg_catalog.replace(v_def, v_old, v_new);
  end loop;
end;
$patch$;

-- A sale that may hold scrap lines. Everything else is post_daily_ledger_trade.
create function public.post_daily_ledger_trade_v3(
  p_idempotency_key uuid,
  p_payload jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object'
    or p_payload ->> 'kind' is distinct from 'sale' then
    raise exception 'invalid_input';
  end if;
  perform pg_catalog.set_config('eldaftar.sale_scrap_lines', 'on', true);
  v_result := public.post_daily_ledger_trade(p_idempotency_key, p_payload);
  perform pg_catalog.set_config('eldaftar.sale_scrap_lines', '', true);
  return v_result;
end;
$$;

-- The edit of a sale that may hold scrap lines, in its review and its post.
create function public.review_ledger_trade_change_v2(
  p_operation_id uuid,
  p_action text,
  p_replacement jsonb
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  perform pg_catalog.set_config('eldaftar.sale_scrap_lines', 'on', true);
  v_result := public.review_ledger_trade_change_v1(p_operation_id, p_action, p_replacement);
  perform pg_catalog.set_config('eldaftar.sale_scrap_lines', '', true);
  return v_result;
end;
$$;

create function public.post_ledger_trade_change_v2(
  p_idempotency_key uuid,
  p_operation_id uuid,
  p_action text,
  p_replacement jsonb,
  p_expected_day_id uuid,
  p_expected_day_version bigint,
  p_source_sha256 text,
  p_review_token text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  perform pg_catalog.set_config('eldaftar.sale_scrap_lines', 'on', true);
  v_result := public.post_ledger_trade_change_v1(
    p_idempotency_key, p_operation_id, p_action, p_replacement,
    p_expected_day_id, p_expected_day_version, p_source_sha256, p_review_token
  );
  perform pg_catalog.set_config('eldaftar.sale_scrap_lines', '', true);
  return v_result;
end;
$$;

revoke all on function public.post_daily_ledger_trade_v3(uuid, jsonb) from public, anon;
grant execute on function public.post_daily_ledger_trade_v3(uuid, jsonb) to authenticated;
revoke all on function public.review_ledger_trade_change_v2(uuid, text, jsonb) from public, anon;
grant execute on function public.review_ledger_trade_change_v2(uuid, text, jsonb) to authenticated;
revoke all on function public.post_ledger_trade_change_v2(
  uuid, uuid, text, jsonb, uuid, bigint, text, text
) from public, anon;
grant execute on function public.post_ledger_trade_change_v2(
  uuid, uuid, text, jsonb, uuid, bigint, text, text
) to authenticated;

notify pgrst, 'reload schema';

commit;
