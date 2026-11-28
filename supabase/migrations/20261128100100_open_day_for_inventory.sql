-- The three buttons of «الجرد الفوري» are not locked while the day is closed
-- (ADR 0056 decision 8, the developer's decision of 2026-11-28 on question 2;
-- owner note C2: «تقفيل اليومية مش عارف هما هيتقفلوا ليه؟»).
--
-- A change still belongs to a business day, so the app opens a new day when
-- the change is confirmed and records it on that day. Opening a day was the
-- owner's, or a partner's holding «تقفيل اليومية». Whoever may use the three
-- buttons (the owner, or a partner holding «الجرد») now opens the day this
-- way too; an employee holds neither and is refused. The day is opened by the
-- same function as «فتح يوم جديد» on the ledger, with the same audit row
-- under the caller's own account, and only when the last day is closed.
--
-- `open_daily_ledger_day` is unchanged. No existing read or payload changes
-- shape; an older build keeps its buttons off on a closed day.

begin;

create function public.open_day_for_inventory_v1(p_idempotency_key uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission(
    private.first_held_permission(array['inventory', 'day_close'])
  );
  v_result jsonb;
begin
  v_result := public.open_daily_ledger_day_before_owner_page(p_idempotency_key);
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

revoke all on function public.open_day_for_inventory_v1(uuid) from public, anon;
grant execute on function public.open_day_for_inventory_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
