-- «وزنة التجار» leaves out a trader's weight the shop bought for money
-- (ADR 0056 decision 2, the developer's decision of 2026-11-28 on question 3,
-- read from the owner's own definition in note C1: «الوزنة الأصلية دي وزنة
-- المحل ماينس وزنة التجار … ووزنة التجار الوزن اللي أنا واخدها من التجار»).
--
-- A weight received from a trader and then bought with money becomes the
-- shop's: nothing of it is the trader's any more, whether the price was paid
-- at once or is still owed (what is owed is money, on his account). Such a
-- purchase is an ownership transfer that recorded no weight owed; the weight
-- it took from the receipt is its receipt allocation.
--
-- `trader_received` keeps its meaning for older builds. A weight marked as
-- added by hand and a weight not yet added to stock stay counted.

begin;

create or replace function private.trader_weight_by_karat(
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
      -- Paid back on the weight owed for a received weight.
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
      union all
      -- Bought for money: an ownership transfer with no weight owed.
      select receipt.karat, -allocation.milligrams
      from public.receipt_quantity_allocations as allocation
      join public.inventory_receipts as receipt
        on receipt.shop_id = allocation.shop_id
       and receipt.id = allocation.receipt_id
      where allocation.shop_id = p_shop
        and allocation.allocation_kind = 'ownership_transfer'
        and receipt.trader_id is not null
        and (p_category is null or receipt.category_code = p_category)
        and (p_karat is null or receipt.karat = p_karat)
        and not exists (
          select 1 from public.gold_obligations as obligation
          where obligation.shop_id = allocation.shop_id
            and obligation.operation_id = allocation.operation_id
        )
    ) as moved
    group by moved.karat
    having sum(moved.milligrams) <> 0
  ) as weight;
$fn$;

revoke all on function private.trader_weight_by_karat(uuid, text, smallint)
  from public, anon, authenticated;

notify pgrst, 'reload schema';

commit;
