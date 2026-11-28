-- «مراجعة تسوية فرق الجرد» on the closing screen follows «تقفيل اليومية»
-- (ADR 0056 decision 5). post_ledger_correction_v1 is reached only from the
-- closing screen, so a partner given the page uses it whole, as C5 says of a
-- page («يختار الصفحة اللي هو عايزها ويعملها براحته»). The owner passes as
-- before; an employee never holds the page.
--
-- No existing read or payload changes shape.

begin;

do $wrap$
declare
  v_inner text := 'post_ledger_correction_v1_before_owner_page';
begin
  if not exists (
    select 1 from pg_catalog.pg_proc
    where oid = 'public.post_ledger_correction_v1(uuid, jsonb)'::regprocedure
      and pg_catalog.pg_get_function_result(oid) = 'jsonb'
  ) then
    raise exception 'closing_correction_unexpected';
  end if;
  execute format('alter function public.post_ledger_correction_v1(uuid, jsonb) rename to %I', v_inner);
  execute format('revoke all on function public.%I(uuid, jsonb) from public, anon, authenticated', v_inner);
end;
$wrap$;

create function public.post_ledger_correction_v1(p_idempotency_key uuid, p_payload jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission(
    private.first_held_permission('{day_close}'::text[])
  );
  v_result jsonb;
begin
  v_result := public.post_ledger_correction_v1_before_owner_page(p_idempotency_key, p_payload);
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;
revoke all on function public.post_ledger_correction_v1(uuid, jsonb) from public, anon;
grant execute on function public.post_ledger_correction_v1(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';

commit;
