-- Edit and delete as a grant, and «الموظفون والصلاحيات» as a partner's page
-- (ADR 0056 decisions 4 and 5; owner voice note C5 of 2026-11-27,
-- docs/operations/owner-answers-2026-11-27.md, questions 12 and 13). Approved
-- by the developer on 2026-11-27 with the six guards of decision 5.
--
-- 1. One store for every grant beyond the six of ADR 0033: `trade_change`
--    («تعديل أو مسح العمليات»), the six pages of ADR 0055 and ten pages of the
--    owner's own (day_close, staff, shop_profile, shop_logo, payment_methods,
--    invoice_appearance, invoice_message, subscription, broadcasts, support).
--    They are rows of shop_member_grants and are read in `pages`, which an
--    older build reads and ignores when it does not know a value. `grants`
--    keeps the six values only.
-- 2. An employee may hold `trade_change` besides sale and purchase; he never
--    holds a page (guard 5).
-- 3. review_ledger_trade_change_v1 and post_ledger_trade_change_v1: the owner,
--    or a member holding `trade_change` and the grant of the operation's kind.
--    An employee changes only sale and purchase operations he recorded.
--    Editing or deleting a note (post_daily_note_change_v1) is unchanged.
-- 4. set_shop_staff_pages_v2 sets the grants beyond the six. v1 still replaces
--    the six pages of ADR 0055 only, so an older owner build keeps the rest.
-- 5. Staff management for the owner or a partner holding `staff`, with the
--    guards: the owner is never a target (1); a partner never changes or
--    revokes himself (2); a grant or page he does not hold stays as it is on
--    the member (3); `staff` itself is the owner's to give or remove (4); every
--    audit row is written with the caller's own account (6).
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

-- 1. The grant lists.
create function private.owner_page_grants()
returns text[]
language sql
immutable
set search_path = ''
as $fn$
  select array[
    'broadcasts', 'day_close', 'invoice_appearance', 'invoice_message',
    'payment_methods', 'shop_logo', 'shop_profile', 'staff', 'subscription', 'support'
  ]::text[];
$fn$;
revoke all on function private.owner_page_grants() from public, anon;
grant execute on function private.owner_page_grants() to authenticated;

-- Everything a member can hold beyond the six ledger grants, read as `pages`.
create function private.member_extra_grants()
returns text[]
language sql
immutable
set search_path = ''
as $fn$
  select private.partner_page_grants() || private.owner_page_grants()
    || array['trade_change']::text[];
$fn$;
revoke all on function private.member_extra_grants() from public, anon;
grant execute on function private.member_extra_grants() to authenticated;

-- What an employee may hold (ADR 0053 decision 12, and C5 for trade_change).
create function private.employee_grants()
returns text[]
language sql
immutable
set search_path = ''
as $fn$
  select array['purchase', 'sale', 'trade_change']::text[];
$fn$;
revoke all on function private.employee_grants() from public, anon;
grant execute on function private.employee_grants() to authenticated;

alter table public.shop_member_grants
  drop constraint shop_member_grants_permission_check;
alter table public.shop_member_grants
  add constraint shop_member_grants_permission_check check (permission = any (array[
    'sale', 'purchase', 'inventory', 'expense', 'reports', 'invoice_send',
    'traders', 'customers', 'debts', 'repairs', 'daily_notes', 'audit_trail',
    'trade_change', 'day_close', 'staff', 'shop_profile', 'shop_logo',
    'payment_methods', 'invoice_appearance', 'invoice_message', 'subscription',
    'broadcasts', 'support'
  ]::text[]));

select pg_temp.patch_fn(
  'private.allow_member_permission(text)',
  E'    ''traders'', ''customers'', ''debts'', ''repairs'', ''daily_notes'', ''audit_trail''\n',
  E'    ''traders'', ''customers'', ''debts'', ''repairs'', ''daily_notes'', ''audit_trail'',\n'
    || E'    ''trade_change'', ''day_close'', ''staff'', ''shop_profile'', ''shop_logo'',\n'
    || E'    ''payment_methods'', ''invoice_appearance'', ''invoice_message'', ''subscription'',\n'
    || E'    ''broadcasts'', ''support''\n',
  1
);

-- 2. An employee holds sale, purchase and trade_change at most.
select pg_temp.patch_fn(
  'private.has_shop_permission(uuid, text)',
  E'          or p_permission in (''sale'', ''purchase''))\n',
  E'          or p_permission = any (private.employee_grants()))\n',
  1
);

-- The same answer for a member named by id (for the service-role completions).
create function private.member_holds(p_shop uuid, p_user uuid, p_permission text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select p_shop is not null and p_user is not null and p_permission is not null
    and exists (
      select 1
      from public.shop_memberships as membership
      where membership.shop_id = p_shop
        and membership.user_id = p_user
        and membership.revoked_at is null
        and (
          membership.role = 'owner'
          or (
            membership.role in ('partner', 'employee')
            and (membership.role = 'partner' or p_permission = any (private.employee_grants()))
            and exists (
              select 1 from public.shop_member_grants as grant_row
              where grant_row.shop_id = membership.shop_id
                and grant_row.user_id = membership.user_id
                and grant_row.permission = p_permission
            )
          )
        )
    );
$fn$;
revoke all on function private.member_holds(uuid, uuid, text) from public, anon, authenticated;

create function private.shop_owner_user(p_shop uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $fn$
  select membership.user_id
  from public.shop_memberships as membership
  where membership.shop_id = p_shop
    and membership.role = 'owner'
    and membership.revoked_at is null
  limit 1;
$fn$;
revoke all on function private.shop_owner_user(uuid) from public, anon;
grant execute on function private.shop_owner_user(uuid) to authenticated;

-- The caller's shop when he is the owner or holds p_page. The owner's path is
-- private.opening_require_reader_shop() exactly; the declaration is restored.
create function private.require_owner_or_page(p_page text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission(p_page);
  v_shop uuid;
begin
  v_shop := private.opening_require_reader_shop();
  perform private.end_member_permission(v_prev);
  return v_shop;
end;
$fn$;
revoke all on function private.require_owner_or_page(text) from public, anon;
grant execute on function private.require_owner_or_page(text) to authenticated;

-- 3. The reads.
create or replace function public.list_my_shop_accounts()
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
      when membership.role = 'owner' then private.member_extra_grants()
      else coalesce((
        select array_agg(grant_row.permission order by grant_row.permission)
        from public.shop_member_grants as grant_row
        where grant_row.shop_id = membership.shop_id
          and grant_row.user_id = membership.user_id
          and grant_row.permission = any (private.member_extra_grants())
          and (membership.role = 'partner'
            or grant_row.permission = any (private.employee_grants()))
      ), '{}'::text[])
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
  v_shop := private.require_owner_or_page('staff');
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
        'pages', coalesce((
          select jsonb_agg(grant_row.permission order by grant_row.permission)
          from public.shop_member_grants as grant_row
          where grant_row.shop_id = membership.shop_id
            and grant_row.user_id = membership.user_id
            and grant_row.permission = any (private.member_extra_grants())
            and (membership.role = 'partner'
              or grant_row.permission = any (private.employee_grants()))
        ), '[]'::jsonb)
      ) order by membership.joined_at, membership.user_id)
      from public.shop_memberships as membership
      where membership.shop_id = v_shop
        and membership.role in ('partner', 'employee')
        and membership.revoked_at is null
    ), '[]'::jsonb)
  );
end;
$fn$;

-- 4. Edit and delete. The owner as before; a member with trade_change and the
-- grant of the operation's kind; an employee only his own sale and purchase.
-- Returns the grant to declare for the inner chain, or null for the owner.
create function private.trade_change_grant(p_shop uuid, p_operation_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_role text := private.shop_member_role(p_shop);
  v_kind text;
  v_actor uuid;
  v_grant text;
begin
  if v_role = 'owner' then
    return null;
  end if;
  if v_role is null or v_role not in ('partner', 'employee')
    or not private.has_shop_permission(p_shop, 'trade_change') then
    raise exception 'forbidden';
  end if;
  select operation.kind, operation.actor_user_id
    into v_kind, v_actor
  from public.financial_operations as operation
  where operation.shop_id = p_shop and operation.id = p_operation_id;
  if not found then
    raise exception 'forbidden';
  end if;
  v_grant := case v_kind
    when 'sale' then 'sale'
    when 'customer_return' then 'sale'
    when 'purchase' then 'purchase'
    when 'expense' then 'expense'
    else null
  end;
  if v_grant is null then
    raise exception 'trade_not_editable';
  end if;
  if v_role = 'employee'
    and (v_kind not in ('sale', 'purchase') or v_actor is distinct from auth.uid()) then
    raise exception 'forbidden';
  end if;
  if not private.has_shop_permission(p_shop, v_grant) then
    raise exception 'forbidden';
  end if;
  return v_grant;
end;
$fn$;
revoke all on function private.trade_change_grant(uuid, uuid) from public, anon;
grant execute on function private.trade_change_grant(uuid, uuid) to authenticated;

create or replace function public.review_ledger_trade_change_v1_before_tender_label(
  p_operation_id uuid, p_action text, p_replacement jsonb default null::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission('ledger_read');
  v_shop uuid;
  v_grant text;
  v_result jsonb;
begin
  v_shop := private.opening_require_reader_shop();
  if p_operation_id is null then raise exception 'invalid_input'; end if;
  v_grant := private.trade_change_grant(v_shop, p_operation_id);
  perform private.end_member_permission(v_prev);
  if v_grant is not null then
    perform private.allow_member_permission(v_grant);
  end if;
  v_result := public.review_ledger_trade_change_v1_before_owner_check(
    p_operation_id, p_action, p_replacement
  );
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

create or replace function public.post_ledger_trade_change_v1_before_tender_label(
  p_idempotency_key uuid, p_operation_id uuid, p_action text, p_replacement jsonb,
  p_expected_day_id uuid, p_expected_day_version bigint, p_source_sha256 text,
  p_review_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_prev text := private.begin_member_permission('ledger_read');
  v_shop uuid;
  v_grant text;
  v_result jsonb;
begin
  v_shop := private.opening_require_reader_shop();
  if p_operation_id is null then raise exception 'invalid_input'; end if;
  v_grant := private.trade_change_grant(v_shop, p_operation_id);
  perform private.end_member_permission(v_prev);
  if v_grant is not null then
    perform private.allow_member_permission(v_grant);
  end if;
  v_result := public.post_ledger_trade_change_v1_before_owner_check(
    p_idempotency_key, p_operation_id, p_action, p_replacement,
    p_expected_day_id, p_expected_day_version, p_source_sha256, p_review_token
  );
  perform private.end_member_permission(v_prev);
  return v_result;
end;
$fn$;

-- 5. Staff management: the owner, or a partner holding «الموظفون والصلاحيات».
-- Guards 1 and 2: the target is another partner or an employee.
create function private.staff_guard(
  p_shop uuid, p_user uuid, p_domain text[], p_requested text[]
)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_held text[];
  v_requested text[];
  v_current text[];
begin
  if private.is_shop_owner(p_shop) then
    return;
  end if;
  if p_user is null or p_user = auth.uid() then
    raise exception 'forbidden';
  end if;
  if not exists (
    select 1 from public.shop_memberships
    where shop_id = p_shop and user_id = p_user
      and role in ('partner', 'employee') and revoked_at is null
  ) then
    raise exception 'target_staff_unavailable';
  end if;
  if p_domain is null then
    return;
  end if;
  -- Guards 3 and 4: outside what the caller holds, and for `staff` always,
  -- the member keeps what he has.
  select coalesce(array_agg(grant_name order by grant_name), '{}'::text[]) into v_held
  from pg_catalog.unnest(p_domain) as grant_name
  where grant_name <> 'staff' and private.has_shop_permission(p_shop, grant_name);
  select coalesce(array_agg(distinct grant_name order by grant_name), '{}'::text[]) into v_requested
  from pg_catalog.unnest(coalesce(p_requested, '{}'::text[])) as grant_name
  where not grant_name = any (v_held);
  select coalesce(array_agg(distinct grant_row.permission order by grant_row.permission), '{}'::text[])
    into v_current
  from public.shop_member_grants as grant_row
  join public.shop_memberships as membership
    on membership.shop_id = grant_row.shop_id
   and membership.user_id = grant_row.user_id
   and membership.revoked_at is null
  where grant_row.shop_id = p_shop and grant_row.user_id = p_user
    and grant_row.permission = any (p_domain)
    and not grant_row.permission = any (v_held)
    -- An employee's rows beyond his grants no longer count (ADR 0053).
    and (membership.role = 'partner'
      or grant_row.permission = any (private.employee_grants()));
  if v_requested is distinct from v_current then
    raise exception 'grant_not_held';
  end if;
end;
$fn$;
revoke all on function private.staff_guard(uuid, uuid, text[], text[]) from public, anon;
grant execute on function private.staff_guard(uuid, uuid, text[], text[]) to authenticated;

-- A partner revokes a member only when he holds every grant and page that
-- member holds and the member does not hold `staff` (guards 3 and 4).
create function private.staff_guard_revoke(p_shop uuid, p_user uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $fn$
begin
  perform private.staff_guard(p_shop, p_user, null, null);
  if private.is_shop_owner(p_shop) then
    return;
  end if;
  if exists (
    select 1
    from public.shop_member_grants as grant_row
    join public.shop_memberships as membership
      on membership.shop_id = grant_row.shop_id
     and membership.user_id = grant_row.user_id
     and membership.revoked_at is null
    where grant_row.shop_id = p_shop and grant_row.user_id = p_user
      and (membership.role = 'partner'
        or grant_row.permission = any (private.employee_grants()))
      and (grant_row.permission = 'staff'
        or not private.has_shop_permission(p_shop, grant_row.permission))
  ) then
    raise exception 'grant_not_held';
  end if;
end;
$fn$;
revoke all on function private.staff_guard_revoke(uuid, uuid) from public, anon;
grant execute on function private.staff_guard_revoke(uuid, uuid) to authenticated;

select pg_temp.patch_fn(
  'public.set_shop_staff_grants_v1(uuid, uuid, text[])',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''staff'');\n',
  1
);
select pg_temp.patch_fn(
  'public.set_shop_staff_grants_v1(uuid, uuid, text[])',
  E'  delete from public.shop_member_grants\n'
    || E'  where shop_id = v_shop and user_id = p_user_id\n'
    || E'    and permission = any (private.ledger_grants());\n',
  E'  perform private.staff_guard(v_shop, p_user_id, private.ledger_grants(), v_grants);\n'
    || E'  delete from public.shop_member_grants\n'
    || E'  where shop_id = v_shop and user_id = p_user_id\n'
    || E'    and permission = any (private.ledger_grants());\n',
  1
);

select pg_temp.patch_fn(
  'public.set_shop_staff_pages_v1(uuid, uuid, text[])',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''staff'');\n',
  1
);
select pg_temp.patch_fn(
  'public.set_shop_staff_pages_v1(uuid, uuid, text[])',
  E'  delete from public.shop_member_grants\n'
    || E'  where shop_id = v_shop and user_id = p_user_id\n'
    || E'    and permission = any (private.partner_page_grants());\n',
  E'  perform private.staff_guard(v_shop, p_user_id, private.partner_page_grants(), v_pages);\n'
    || E'  delete from public.shop_member_grants\n'
    || E'  where shop_id = v_shop and user_id = p_user_id\n'
    || E'    and permission = any (private.partner_page_grants());\n',
  1
);

select pg_temp.patch_fn(
  'public.revoke_shop_staff_v1(uuid, uuid)',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''staff'');\n',
  1
);
select pg_temp.patch_fn(
  'public.revoke_shop_staff_v1(uuid, uuid)',
  E'  update public.shop_memberships\n'
    || E'  set revoked_at = clock_timestamp()\n',
  E'  perform private.staff_guard_revoke(v_shop, p_user_id);\n'
    || E'  update public.shop_memberships\n'
    || E'  set revoked_at = clock_timestamp()\n',
  1
);

-- A partner creates a member only with grants he holds.
select pg_temp.patch_fn(
  'public.begin_shop_staff_creation_v1(uuid, text, text, text, text[], text)',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''staff'');\n',
  1
);
select pg_temp.patch_fn(
  'public.begin_shop_staff_creation_v1(uuid, text, text, text, text[], text)',
  E'  v_phone := p_phone;\n',
  E'  if not private.is_shop_owner(v_shop) and exists (\n'
    || E'    select 1 from pg_catalog.unnest(v_grants) as wanted\n'
    || E'    where not private.has_shop_permission(v_shop, wanted)\n'
    || E'  ) then\n'
    || E'    raise exception ''grant_not_held'';\n'
    || E'  end if;\n'
    || E'  v_phone := p_phone;\n',
  1
);
select pg_temp.patch_fn(
  'public.get_shop_staff_creation_status_v1(uuid)',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''staff'');\n',
  1
);
-- The Edge Function completes with the creator's id: the owner, or a partner
-- who still holds `staff` and every grant he asked for.
select pg_temp.patch_fn(
  'public.complete_shop_staff_creation_v1(uuid, uuid)',
  E'    where shop_id = v_request.shop_id and user_id = p_owner\n'
    || E'      and role = ''owner'' and revoked_at is null\n'
    || E'  ) or not exists (\n',
  E'    where shop_id = v_request.shop_id and user_id = p_owner\n'
    || E'      and revoked_at is null\n'
    || E'      and (role = ''owner'' or (\n'
    || E'        role = ''partner''\n'
    || E'        and private.member_holds(v_request.shop_id, p_owner, ''staff'')\n'
    || E'        and not exists (\n'
    || E'          select 1 from pg_catalog.unnest(v_request.grants) as wanted\n'
    || E'          where not private.member_holds(v_request.shop_id, p_owner, wanted)\n'
    || E'        )\n'
    || E'      ))\n'
    || E'  ) or not exists (\n',
  1
);

-- 6. The grants beyond the six: pages for a partner, trade_change for both.
create function public.set_shop_staff_pages_v2(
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
  v_role text;
  v_prior public.shop_member_grant_audits%rowtype;
  v_details jsonb;
begin
  if p_key is null or p_user_id is null or p_pages is null then
    raise exception 'invalid_input';
  end if;
  v_shop := private.require_owner_or_page('staff');
  perform 1 from public.shops where id = v_shop for update;
  if not private.can_write_shop(v_shop) then raise exception 'shop_not_active'; end if;
  select coalesce(array_agg(distinct page order by page), '{}'::text[]) into v_pages
  from pg_catalog.unnest(p_pages) as page
  where page = any (private.member_extra_grants());
  if cardinality(v_pages) is distinct from cardinality(p_pages) then
    raise exception 'invalid_input';
  end if;
  v_details := jsonb_build_object('pages', to_jsonb(v_pages), 'version', 2);
  select * into v_prior
  from public.shop_member_grant_audits
  where shop_id = v_shop and request_key = p_key;
  if found then
    if v_prior.action is distinct from 'pages_set'
      or v_prior.subject_user_id is distinct from p_user_id
      or v_prior.actor_user_id is distinct from auth.uid()
      or v_prior.details is distinct from v_details then
      raise exception 'payload_mismatch';
    end if;
    return jsonb_build_object(
      'ok', true, 'user_id', p_user_id, 'pages', to_jsonb(v_pages), 'replayed', true
    );
  end if;
  select role into v_role
  from public.shop_memberships
  where shop_id = v_shop and user_id = p_user_id
    and role in ('partner', 'employee') and revoked_at is null;
  if v_role is null then
    raise exception 'target_staff_unavailable';
  end if;
  -- An employee holds no page (guard 5); trade_change is his only extra.
  if v_role = 'employee' and not (v_pages <@ array['trade_change']::text[]) then
    raise exception 'invalid_input';
  end if;
  perform private.staff_guard(
    v_shop, p_user_id,
    case when v_role = 'employee' then array['trade_change']::text[]
      else private.member_extra_grants() end,
    v_pages
  );
  delete from public.shop_member_grants
  where shop_id = v_shop and user_id = p_user_id
    and permission = any (private.member_extra_grants());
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
revoke all on function public.set_shop_staff_pages_v2(uuid, uuid, text[]) from public, anon;
grant execute on function public.set_shop_staff_pages_v2(uuid, uuid, text[]) to authenticated;

notify pgrst, 'reload schema';

commit;
