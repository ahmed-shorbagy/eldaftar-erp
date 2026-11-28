-- `public.get_daily_ledger()` runs with the caller's rights. Since
-- 20261124100100_signed_balance_text it writes each balance's decimal text
-- through `private.signed_decimal_text`, which no signed-in user may run, so a
-- direct call of the first ledger read failed with «permission denied for
-- function signed_decimal_text». The current app reads the ledger through
-- `get_daily_ledger_home_v2`, which runs with the owner's rights, so it was
-- not affected; a build that still calls `get_daily_ledger` itself was.
--
-- Found on 2026-11-28 by the local suite (`opening_balances.sql`,
-- `opening_rls.sql`, `opening_home_feed.sql`). The helper only formats a
-- number it is given; it reads no table.

begin;

grant execute on function private.signed_decimal_text(numeric, integer)
  to authenticated;

commit;
