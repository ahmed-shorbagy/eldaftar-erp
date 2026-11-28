-- Owner answer of 2026-11-27 (C7, ADR 0056 decision 2): «أخدت من الحاج حسين
-- 100 جرام وسددتله 50 جرام، المفروض بقى وزنة التجار تقل 50 جرام».
--
-- The inventory totals carried `trader_received`, everything ever received
-- from traders (ADR 0053 decision 3), so the card never went down. They now
-- also carry `trader_weight`: the same receipts, minus what was paid back on
-- the weights owed for them. A weight owed for a trader's received weight is
-- the obligation its «إضافة إلى المخزون» (an ownership transfer) recorded;
-- what was paid back on it is its initial weight minus what is left, however
-- it was paid: «تسوية ذهب» or the trader payment of the next migration.
--
-- `trader_received` keeps its meaning for older builds. A weight bought for
-- money, a weight marked as added by hand, and a weight not yet added to
-- stock stay counted, as they are today; they are questions for the owner.

begin;

create function private.trader_weight_by_karat(
  p_shop uuid, p_category text, p_karat smallint
) returns jsonb
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'karat', weight.karat,
    'milligrams', weight.milligrams::text
  ) order by weight.karat), '[]'::jsonb)
  from (
    select moved.karat, sum(moved.milligrams)::bigint as milligrams
    from (
      select receipt.karat, receipt.milligrams
      from public.inventory_receipts as receipt
      where receipt.shop_id = p_shop
        and receipt.trader_id is not null
        and (p_category is null or receipt.category_code = p_category)
        and (p_karat is null or receipt.karat = p_karat)
      union all
      select obligation.karat,
        obligation.remaining_milligrams - obligation.initial_milligrams
      from public.gold_obligations as obligation
      join public.financial_operations as operation
        on operation.shop_id = obligation.shop_id
       and operation.id = obligation.operation_id
      where obligation.shop_id = p_shop
        and obligation.trader_id is not null
        and operation.kind = 'ownership_transfer'
        and obligation.remaining_milligrams < obligation.initial_milligrams
        and (p_karat is null or obligation.karat = p_karat)
        and (p_category is null or exists (
          select 1
          from public.receipt_quantity_allocations as allocation
          join public.inventory_receipts as receipt
            on receipt.shop_id = allocation.shop_id
           and receipt.id = allocation.receipt_id
          where allocation.shop_id = obligation.shop_id
            and allocation.operation_id = obligation.operation_id
            and receipt.category_code = p_category
        ))
    ) as moved
    group by moved.karat
    having sum(moved.milligrams) <> 0
  ) as weight;
$fn$;

revoke all on function private.trader_weight_by_karat(uuid, text, smallint)
  from public, anon, authenticated;

do $patch$
declare
  v_def text;
  v_old text;
  v_new text;
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'public.get_inventory_totals_v1(text, smallint)'::regprocedure
    ),
    E'\r\n', E'\n'
  );
  v_old := E'      ''trader_received'', private.trader_received_by_karat(\n'
    || E'        private.opening_require_reader_shop(), p_category, p_karat\n'
    || E'      )\n'
    || E'    );\n';
  v_new := E'      ''trader_received'', private.trader_received_by_karat(\n'
    || E'        private.opening_require_reader_shop(), p_category, p_karat\n'
    || E'      ),\n'
    || E'      ''trader_weight'', private.trader_weight_by_karat(\n'
    || E'        private.opening_require_reader_shop(), p_category, p_karat\n'
    || E'      )\n'
    || E'    );\n';
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'trader_weight_anchor';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

notify pgrst, 'reload schema';

commit;
