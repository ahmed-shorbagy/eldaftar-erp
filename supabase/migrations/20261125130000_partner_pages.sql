-- The owner chooses a partner's pages (ADR 0055; owner voice note B8 of
-- 2026-11-25, docs/operations/owner-answers-2026-11-25.md, question 27).
--
-- 1. Six page grants a partner may hold: traders («الحسابات»), customers
--    («بيانات العملاء»), debts («النوتة»), repairs («المرمات»), daily_notes
--    («الملاحظات») and audit_trail («سجل العمليات»). An employee never holds
--    one: private.has_shop_permission already answers no for an employee and
--    any grant but sale and purchase.
-- 2. set_shop_staff_pages_v1 replaces a partner's pages. set_shop_staff_grants_v1
--    now replaces only the six ledger grants, so an older owner build that
--    saves a partner's grants keeps his pages.
-- 3. list_my_shop_accounts gains the column `pages`, list_shop_staff_v1 the key
--    `pages`. `grants` keeps the six ledger grants only, because an older build
--    refuses a grant it does not know.
-- 4. Every function behind a page declares the page's grant before
--    private.opening_require_reader_shop checks it, through wrappers that
--    restore the previous grant (the 2026-11-15 pattern). The audit trail reads
--    through the same gate instead of private.require_shop_owner().
-- 5. The table policies behind those pages require the page's grant too.
--
-- Still owner-only: closing and opening the day, the closing-count team, staff,
-- shop profile and settings, invoice settings, subscription, messages and
-- support, editing or deleting an operation or a note, and note images
-- (r2-media signs for the owner only).
--
-- No existing read or payload changes shape.

begin;

create or replace function pg_temp.patch_fn(
  p_fn regprocedure, p_old text, p_new text, p_expected integer
) returns void language plpgsql as $patch$
declare
  v_def text;
  v_found integer;
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(p_fn), E'\r\n', E'\n'
  );
  v_found := (
    pg_catalog.length(v_def)
    - pg_catalog.length(pg_catalog.replace(v_def, p_old, ''))
  ) / pg_catalog.length(p_old);
  if v_found <> p_expected then
    raise exception 'patch_anchor % expected % found %', p_fn, p_expected, v_found;
  end if;
  execute pg_catalog.replace(v_def, p_old, p_new);
end;
$patch$;

-- 1. The page grants.
create function private.partner_page_grants()
returns text[]
language sql
immutable
set search_path = ''
as $fn$
  select array['audit_trail', 'customers', 'daily_notes', 'debts', 'repairs', 'traders']::text[];
$fn$;
revoke all on function private.partner_page_grants() from public, anon;
grant execute on function private.partner_page_grants() to authenticated;

create function private.ledger_grants()
returns text[]
language sql
immutable
set search_path = ''
as $fn$
  select array['expense', 'inventory', 'invoice_send', 'purchase', 'reports', 'sale']::text[];
$fn$;
revoke all on function private.ledger_grants() from public, anon;
grant execute on function private.ledger_grants() to authenticated;

alter table public.shop_member_grants
  drop constraint shop_member_grants_permission_check;
alter table public.shop_member_grants
  add constraint shop_member_grants_permission_check check (permission = any (array[
    'sale', 'purchase', 'inventory', 'expense', 'reports', 'invoice_send',
    'traders', 'customers', 'debts', 'repairs', 'daily_notes', 'audit_trail'
  ]::text[]));

alter table public.shop_member_grant_audits
  drop constraint shop_member_grant_audits_action_check;
alter table public.shop_member_grant_audits
  add constraint shop_member_grant_audits_action_check check (action = any (array[
    'staff_created', 'grants_set', 'staff_revoked', 'profile_updated', 'pages_set'
  ]::text[]));

select pg_temp.patch_fn(
  'private.allow_member_permission(text)',
  E'    ''invoice_send'', ''ledger_read''\n',
  E'    ''invoice_send'', ''ledger_read'',\n'
    || E'    ''traders'', ''customers'', ''debts'', ''repairs'', ''daily_notes'', ''audit_trail''\n',
  1
);

-- The first of p_permissions the caller holds in his shop, else the first one
-- (which then fails the gate). For reads and commands two pages share.
create function private.first_held_permission(p_permissions text[])
returns text
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce((
    select wanted.permission
    from pg_catalog.unnest(p_permissions) with ordinality as wanted(permission, position)
    where exists (
      select 1 from public.shop_memberships as membership
      where membership.user_id = auth.uid()
        and membership.revoked_at is null
        and private.has_shop_permission(membership.shop_id, wanted.permission)
    )
    order by wanted.position
    limit 1
  ), p_permissions[1]);
$fn$;
revoke all on function private.first_held_permission(text[]) from public, anon;
grant execute on function private.first_held_permission(text[]) to authenticated;

-- 2. Grants and pages are set apart.
select pg_temp.patch_fn(
  'public.set_shop_staff_grants_v1(uuid, uuid, text[])',
  E'  delete from public.shop_member_grants\n'
    || E'  where shop_id = v_shop and user_id = p_user_id;\n',
  E'  delete from public.shop_member_grants\n'
    || E'  where shop_id = v_shop and user_id = p_user_id\n'
    || E'    and permission = any (private.ledger_grants());\n',
  1
);

create function public.set_shop_staff_pages_v1(
  p_key uuid,
  p_user_id uuid,
  p_pages text[]
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
  v_pages text[];
  v_prior public.shop_member_grant_audits%rowtype;
  v_details jsonb;
begin
  if p_key is null or p_user_id is null or p_pages is null then
    raise exception 'invalid_input';
  end if;
  v_shop := private.require_shop_owner();
  perform 1 from public.shops where id = v_shop for update;
  if not private.can_write_shop(v_shop) then raise exception 'shop_not_active'; end if;
  select coalesce(array_agg(distinct page order by page), '{}'::text[]) into v_pages
  from pg_catalog.unnest(p_pages) as page
  where page = any (private.partner_page_grants());
  if cardinality(v_pages) is distinct from cardinality(p_pages) then
    raise exception 'invalid_input';
  end if;
  v_details := jsonb_build_object('pages', to_jsonb(v_pages));
  select * into v_prior
  from public.shop_member_grant_audits
  where shop_id = v_shop and request_key = p_key;
  if found then
    if v_prior.action is distinct from 'pages_set'
      or v_prior.subject_user_id is distinct from p_user_id
      or v_prior.details is distinct from v_details then
      raise exception 'payload_mismatch';
    end if;
    return jsonb_build_object(
      'ok', true, 'user_id', p_user_id, 'pages', to_jsonb(v_pages), 'replayed', true
    );
  end if;
  if not exists (
    select 1 from public.shop_memberships
    where shop_id = v_shop and user_id = p_user_id
      and role = 'partner' and revoked_at is null
  ) then
    -- An employee holds sale and purchase only (ADR 0053 decision 12).
    if exists (
      select 1 from public.shop_memberships
      where shop_id = v_shop and user_id = p_user_id
        and role = 'employee' and revoked_at is null
    ) then
      raise exception 'invalid_input';
    end if;
    raise exception 'target_staff_unavailable';
  end if;
  delete from public.shop_member_grants
  where shop_id = v_shop and user_id = p_user_id
    and permission = any (private.partner_page_grants());
  insert into public.shop_member_grants (shop_id, user_id, permission, granted_by)
  select v_shop, p_user_id, page, auth.uid()
  from pg_catalog.unnest(v_pages) as page;
  insert into public.shop_member_grant_audits (
    shop_id, actor_user_id, subject_user_id, action, details, request_key
  ) values (
    v_shop, auth.uid(), p_user_id, 'pages_set', v_details, p_key
  );
  return jsonb_build_object(
    'ok', true, 'user_id', p_user_id, 'pages', to_jsonb(v_pages), 'replayed', false
  );
end;
$fn$;
revoke all on function public.set_shop_staff_pages_v1(uuid, uuid, text[]) from public, anon;
grant execute on function public.set_shop_staff_pages_v1(uuid, uuid, text[]) to authenticated;

-- 3. The reads. `grants` keeps the six ledger grants; `pages` is new.
drop function public.list_my_shop_accounts();
create function public.list_my_shop_accounts()
returns table(
  shop_id uuid,
  shop_name text,
  member_role text,
  subscription_expires_at timestamp with time zone,
  entitlement_status text,
  shop_image_sha256 text,
  grants text[],
  pages text[]
)
language sql
stable
security definer
set search_path = ''
as $fn$
  select
    shop.id,
    shop.name,
    membership.role,
    entitlement.expires_at,
    case
      when entitlement.shop_id is null or now() < entitlement.starts_at then 'pending'
      when entitlement.starts_at <= now() and now() < entitlement.expires_at then 'active'
      else 'expired'
    end,
    asset.sha256,
    case
      when membership.role = 'owner' then array[
        'sale', 'purchase', 'inventory', 'expense', 'reports', 'invoice_send'
      ]::text[]
      else coalesce((
        select array_agg(grant_row.permission order by grant_row.permission)
        from public.shop_member_grants as grant_row
        where grant_row.shop_id = membership.shop_id
          and grant_row.user_id = membership.user_id
          and grant_row.permission = any (private.ledger_grants())
      ), '{}'::text[])
    end,
    case
      when membership.role = 'owner' then private.partner_page_grants()
      when membership.role = 'partner' then coalesce((
        select array_agg(grant_row.permission order by grant_row.permission)
        from public.shop_member_grants as grant_row
        where grant_row.shop_id = membership.shop_id
          and grant_row.user_id = membership.user_id
          and grant_row.permission = any (private.partner_page_grants())
      ), '{}'::text[])
      else '{}'::text[]
    end
  from public.shop_memberships as membership
  join public.shops as shop on shop.id = membership.shop_id
  left join public.shop_entitlements as entitlement on entitlement.shop_id = shop.id
  left join public.shop_image_assets as asset
    on asset.shop_id = shop.id
   and asset.id = shop.image_asset_id
  where membership.user_id = auth.uid()
    and membership.role in ('owner', 'partner', 'employee')
    and membership.revoked_at is null
    and private.caller_session_accepted()
    and exists (
      select 1
      from auth.users as identity
      where identity.id = auth.uid()
        and coalesce(identity.is_anonymous, false) = false
        and identity.deleted_at is null
    )
  order by shop.created_at;
$fn$;
revoke all on function public.list_my_shop_accounts() from public, anon;
grant execute on function public.list_my_shop_accounts() to authenticated;

create or replace function public.list_shop_staff_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_shop uuid;
begin
  if auth.uid() is null then raise exception 'unauthenticated'; end if;
  v_shop := private.require_shop_owner();
  return jsonb_build_object(
    'shop_id', v_shop,
    'members', coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', membership.user_id,
        'role', membership.role,
        'display_name', coalesce(
          (select meta.raw_user_meta_data ->> 'display_name'
           from auth.users as meta where meta.id = membership.user_id),
          ''
        ),
        'phone', (
          select case
            when identity.phone is null or identity.phone = '' then null
            else '+' || identity.phone
          end
          from auth.users as identity where identity.id = membership.user_id
        ),
        'joined_at', membership.joined_at,
        'grants', coalesce((
          select jsonb_agg(grant_row.permission order by grant_row.permission)
          from public.shop_member_grants as grant_row
          where grant_row.shop_id = membership.shop_id
            and grant_row.user_id = membership.user_id
            and grant_row.permission = any (private.ledger_grants())
        ), '[]'::jsonb),
        'pages', case when membership.role = 'partner' then coalesce((
          select jsonb_agg(grant_row.permission order by grant_row.permission)
          from public.shop_member_grants as grant_row
          where grant_row.shop_id = membership.shop_id
            and grant_row.user_id = membership.user_id
            and grant_row.permission = any (private.partner_page_grants())
        ), '[]'::jsonb) else '[]'::jsonb end
      ) order by membership.joined_at, membership.user_id)
      from public.shop_memberships as membership
      where membership.shop_id = v_shop
        and membership.role in ('partner', 'employee')
        and membership.revoked_at is null
    ), '[]'::jsonb)
  );
end;
$fn$;

-- 4. Every function behind a page declares the page.
--
-- Renames the function to <name>_before_page_grant and puts a wrapper with the
-- same signature in its place. The wrapper declares the first of p_grants the
-- caller holds and restores the previous declaration when it returns.
create function pg_temp.page_wrap(p_fn regprocedure, p_grants text[])
returns void language plpgsql as $wrap$
declare
  v_name text;
  v_inner text;
  v_args text;
  v_identity text;
  v_names text[];
  v_call text;
begin
  select proc.proname, proc.proargnames,
    pg_catalog.pg_get_function_arguments(proc.oid),
    pg_catalog.pg_get_function_identity_arguments(proc.oid)
    into v_name, v_names, v_args, v_identity
  from pg_catalog.pg_proc as proc
  where proc.oid = p_fn
    and proc.pronamespace = 'public'::regnamespace
    and pg_catalog.pg_get_function_result(proc.oid) = 'jsonb'
    and not proc.proretset;
  if v_name is null then
    raise exception 'page_wrap_unexpected %', p_fn;
  end if;
  v_inner := v_name || '_before_page_grant';
  select coalesce(pg_catalog.string_agg(pg_catalog.quote_ident(arg), ', ' order by position), '')
    into v_call
  from pg_catalog.unnest(coalesce(v_names, '{}'::text[])) with ordinality as item(arg, position);
  execute pg_catalog.format('alter function public.%I(%s) rename to %I', v_name, v_identity, v_inner);
  execute pg_catalog.format(
    'revoke all on function public.%I(%s) from public, anon, authenticated',
    v_inner, v_identity
  );
  execute pg_catalog.format($sql$
    create function public.%1$I(%2$s)
    returns jsonb
    language plpgsql
    volatile
    security definer
    set search_path = ''
    as $fn$
    declare
      v_prev text := private.begin_member_permission(
        private.first_held_permission(%3$L::text[])
      );
      v_result jsonb;
    begin
      v_result := public.%4$I(%5$s);
      perform private.end_member_permission(v_prev);
      return v_result;
    end;
    $fn$
  $sql$, v_name, v_args, p_grants::text, v_inner, v_call);
  execute pg_catalog.format(
    'revoke all on function public.%I(%s) from public, anon', v_name, v_identity
  );
  execute pg_catalog.format(
    'grant execute on function public.%I(%s) to authenticated', v_name, v_identity
  );
end;
$wrap$;

-- The audit trail reads through the grant gate instead of the owner gate.
select pg_temp.patch_fn(
  'public.list_shop_audit_trail_v1(text, timestamp with time zone, uuid, integer)',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.opening_require_reader_shop();\n',
  1
);

-- The list is fixed before any rename, so no wrapper is wrapped again.
create temporary table page_functions on commit drop as
    select proc.oid::regprocedure as fn, case
      when proc.proname ~ '^(get|post)_customer_' then array['customers']
      when proc.proname ~ '^(get|post)_debt_' or proc.proname = 'review_debt_native_v1'
        then array['debts']
      when proc.proname ~ '^(get|post)_repair_' or proc.proname = 'list_repairs_v1'
        then array['repairs']
      -- «النوتة» settles a trader's gold or a purchase through these two.
      when proc.proname in ('post_gold_obligation_settlement_v1', 'settle_purchase_cash_payable')
        then array['traders', 'debts']
      when proc.proname in (
        'search_traders_v1', 'get_trader_v1', 'list_trader_activity_v1',
        'list_trader_obligations_v1', 'list_inventory_receipts_v1', 'save_trader_v1',
        'post_inventory_receipt_v1', 'post_inventory_recognition_v1',
        'post_ownership_transfer_v1', 'post_receipt_manual_allocation_v1',
        'post_gold_obligation_acquisition_v1'
      ) then array['traders']
      when proc.proname in (
        'get_daily_note', 'get_daily_note_status', 'list_daily_notes',
        'list_daily_notes_date_v1', 'post_daily_note'
      ) then array['daily_notes']
      when proc.proname = 'list_shop_audit_trail_v1' then array['audit_trail']
    end as grants
    from pg_catalog.pg_proc as proc
    where proc.pronamespace = 'public'::regnamespace
      and proc.prokind = 'f'
      and pg_catalog.has_function_privilege('authenticated', proc.oid, 'execute')
      and proc.proname <> 'post_customer_return_v1' -- the sale grant, unchanged
      and proc.proname !~ '_before_'
      and (
        proc.proname ~ '^(get|post)_(customer|debt|repair)_'
        or proc.proname in (
          'review_debt_native_v1', 'list_repairs_v1',
          'post_gold_obligation_settlement_v1', 'settle_purchase_cash_payable',
          'search_traders_v1', 'get_trader_v1', 'list_trader_activity_v1',
          'list_trader_obligations_v1', 'list_inventory_receipts_v1', 'save_trader_v1',
          'post_inventory_receipt_v1', 'post_inventory_recognition_v1',
          'post_ownership_transfer_v1', 'post_receipt_manual_allocation_v1',
          'post_gold_obligation_acquisition_v1',
          'get_daily_note', 'get_daily_note_status', 'list_daily_notes',
          'list_daily_notes_date_v1', 'post_daily_note',
          'list_shop_audit_trail_v1'
        )
      );

do $pages$
declare
  v_fn record;
begin
  if (select count(*) from page_functions) <> 66 then
    raise exception 'page_functions expected 66 found %', (select count(*) from page_functions);
  end if;
  for v_fn in select fn, grants from page_functions order by fn::text loop
    perform pg_temp.page_wrap(v_fn.fn, v_fn.grants);
  end loop;
end;
$pages$;

-- «الحسابات» reads the item grid and the lots that «الجرد الفوري» reads.
select pg_temp.patch_fn(
  'public.list_inventory_lots_v1(text, smallint, text, text, integer, text)',
  E'  perform private.allow_member_permission(''inventory'');\n',
  E'  perform private.allow_member_permission(\n'
    || E'    private.first_held_permission(array[''inventory'', ''traders''])\n'
    || E'  );\n',
  1
);
select pg_temp.patch_fn(
  'public.get_inventory_item_grid_v1()',
  E'  perform private.allow_member_permission(''inventory'');\n',
  E'  perform private.allow_member_permission(\n'
    || E'    private.first_held_permission(array[''inventory'', ''traders''])\n'
    || E'  );\n',
  1
);

-- 5. The table policies behind the pages.
do $policies$
declare
  v_policy record;
  v_grant text;
begin
  for v_policy in
    select policy.tablename, policy.policyname
    from pg_catalog.pg_policies as policy
    where policy.schemaname = 'public'
      and policy.cmd = 'SELECT'
      and policy.qual = 'private.opening_financial_visible(shop_id)'
      and (
        policy.tablename in ('customers', 'shop_debts', 'repairs', 'traders',
          'gold_obligations', 'daily_note_attachments')
        or policy.tablename ~ '^(customer|debt|repair)_'
      )
  loop
    v_grant := case
      when v_policy.tablename = 'customers' or v_policy.tablename ~ '^customer_' then 'customers'
      when v_policy.tablename = 'shop_debts' or v_policy.tablename ~ '^debt_' then 'debts'
      when v_policy.tablename = 'repairs' or v_policy.tablename ~ '^repair_' then 'repairs'
      when v_policy.tablename in ('traders', 'gold_obligations') then 'traders'
      when v_policy.tablename = 'daily_note_attachments' then 'daily_notes'
    end;
    execute pg_catalog.format(
      'alter policy %I on public.%I using (private.opening_financial_visible(shop_id) and private.has_shop_permission(shop_id, %L))',
      v_policy.policyname, v_policy.tablename, v_grant
    );
  end loop;
end;
$policies$;

notify pgrst, 'reload schema';

commit;
