-- Account deletion and account reset (ADR 0059; owner notes A2.1 to A2.3 and
-- B5 supplied on 2026-12-07; decisions 1 to 3 and question 2 answered by the
-- developer on 2026-12-07).
--
-- The owner asks from the app; nothing is removed until a platform admin
-- approves with his own password, checked by the Edge Function
-- `shop-account-action`, which then calls the service-only executor below and
-- removes the shop's media from R2. An admin may also start either action from
-- the panel, through the same function.
--
-- Deleting crosses the append-only rule of the financial tables. It is allowed
-- only inside the executor's own transaction, marked by a row in
-- `private.active_shop_purges` that no client can write. Every table that holds
-- a shop's rows is listed in `private.shop_data_tables` with what each action
-- does to it; `supabase/tests/shop_account_removal_hosted.sql` fails when a
-- shop-scoped table is missing from the list.

-- 1. The requests -----------------------------------------------------------

create table public.shop_account_requests (
  id uuid primary key default gen_random_uuid(),
  -- No foreign key: the row outlives the shop until the media are removed.
  shop_id uuid not null,
  kind text not null check (kind in ('delete', 'reset')),
  origin text not null check (origin in ('owner', 'admin')),
  status text not null default 'pending'
    check (status in ('pending', 'cancelled', 'rejected', 'executing', 'done')),
  stage text check (stage is null or stage in ('media', 'finished')),
  request_key uuid not null unique,
  requested_by uuid not null,
  requested_at timestamptz not null default pg_catalog.now(),
  decided_by uuid,
  decided_at timestamptz,
  reject_reason text check (
    reject_reason is null
    or pg_catalog.char_length(reject_reason) between 3 and 300
  ),
  shop_name text,
  media_keys jsonb not null default '[]'::jsonb
    check (pg_catalog.jsonb_typeof(media_keys) = 'array'),
  counts jsonb not null default '{}'::jsonb
    check (pg_catalog.jsonb_typeof(counts) = 'object'),
  finished_at timestamptz,
  check ((status = 'rejected') = (reject_reason is not null)),
  check ((status in ('pending', 'cancelled')) or decided_by is not null),
  check (status <> 'executing' or stage = 'media'),
  check (status <> 'done' or stage = 'finished'),
  check (stage is null or status in ('executing', 'done'))
);

create unique index shop_account_requests_one_open
  on public.shop_account_requests (shop_id)
  where status in ('pending', 'executing');
create index shop_account_requests_shop
  on public.shop_account_requests (shop_id, requested_at desc);

alter table public.shop_account_requests enable row level security;
revoke all on public.shop_account_requests from public, anon, authenticated;

-- 2. The purge marker -------------------------------------------------------

create table private.active_shop_purges (
  txid bigint primary key,
  shop_id uuid not null,
  kind text not null check (kind in ('delete', 'reset'))
);
revoke all on private.active_shop_purges from public, anon, authenticated;

-- True only inside the executor's transaction.
create function private.shop_purge_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from private.active_shop_purges as purge
    where purge.txid = pg_catalog.txid_current()
  );
$$;
revoke all on function private.shop_purge_active() from public, anon, authenticated;

-- 3. Every table that holds a shop's rows ------------------------------------
--
-- on_delete: remove (by delete_filter) or cascade (removed with the shop row).
-- on_reset:  remove (by reset_filter, or delete_filter), or keep.
-- Order is not stored: the executor deletes children before parents from the
-- foreign keys at the time it runs.

create table private.shop_data_tables (
  table_name text primary key,
  on_delete text not null check (on_delete in ('remove', 'cascade')),
  delete_filter text not null default 'shop_id = $1',
  on_reset text not null check (on_reset in ('remove', 'keep')),
  reset_filter text,
  note text not null
);
revoke all on private.shop_data_tables from public, anon, authenticated;

insert into private.shop_data_tables (table_name, on_delete, on_reset, delete_filter, reset_filter, note) values
  -- The shop, its people and its settings: kept by a reset.
  ('public.shop_memberships', 'remove', 'keep', 'shop_id = $1', null, 'owner, partners and employees'),
  ('public.shop_member_grants', 'remove', 'keep', 'shop_id = $1', null, 'grants and pages'),
  ('public.shop_member_grant_audits', 'remove', 'keep', 'shop_id = $1', null, 'grant history'),
  ('public.identity_audit_events', 'remove', 'keep', 'shop_id = $1', null, 'registration and staff events'),
  ('public.shop_entitlements', 'remove', 'keep', 'shop_id = $1', null, 'subscription period'),
  ('public.subscription_notice_dismissals', 'remove', 'keep', 'shop_id = $1', null, 'notice dismissals'),
  ('private.subscription_codes', 'remove', 'keep', 'shop_id = $1', null, 'codes of the shop'),
  ('private.subscription_code_events', 'remove', 'keep', 'shop_id = $1', null, 'code history'),
  ('private.subscription_redemption_requests', 'remove', 'keep', 'shop_id = $1', null, 'code redemptions'),
  ('private.owner_registration_reservations', 'remove', 'keep', 'shop_id = $1', null, 'registration record'),
  ('private.shop_profile_commands', 'remove', 'keep', 'shop_id = $1', null, 'shop data changes'),
  ('private.payment_method_commands', 'remove', 'keep', 'shop_id = $1', null, 'payment method changes'),
  ('private.shop_staff_creation_requests', 'remove', 'keep', 'shop_id = $1', null, 'staff account creation'),
  ('public.closing_staff_accounts', 'remove', 'keep', 'shop_id = $1', null, '«فريق عد التقفيل» accounts (question 3)'),
  ('private.closing_staff_creation_requests', 'remove', 'keep', 'shop_id = $1', null, 'counting account creation'),
  ('public.shop_image_assets', 'cascade', 'keep', 'shop_id = $1', null, 'shop picture'),
  ('public.shop_sync_signals', 'cascade', 'keep', 'shop_id = $1', null, 'sync sequence'),
  ('public.invoice_logo_assets', 'remove', 'keep', 'shop_id = $1', null, 'invoice logo'),
  ('public.invoice_appearance_requests', 'remove', 'keep', 'shop_id = $1', null, 'invoice appearance'),
  ('public.invoice_appearance_revisions', 'remove', 'keep', 'shop_id = $1', null, 'invoice appearance'),
  ('public.invoice_appearance_audits', 'remove', 'keep', 'shop_id = $1', null, 'invoice appearance'),
  ('public.invoice_message_requests', 'remove', 'keep', 'shop_id = $1', null, 'invoice message'),
  ('public.invoice_message_revisions', 'remove', 'keep', 'shop_id = $1', null, 'invoice message'),
  ('public.invoice_message_audits', 'remove', 'keep', 'shop_id = $1', null, 'invoice message'),
  ('public.inventory_item_names', 'remove', 'keep', 'shop_id = $1', null, 'his item names'),
  ('public.inventory_products', 'remove', 'keep', 'shop_id = $1', null, 'item definitions'),
  ('public.coin_types', 'remove', 'keep', 'shop_id = $1', null, 'coin names'),
  ('public.bullion_denominations', 'remove', 'keep', 'shop_id = $1', null, 'bar sizes'),
  ('public.inventory_catalog_requests', 'remove', 'keep', 'shop_id = $1', null, 'item name changes'),
  ('public.inventory_catalog_events', 'remove', 'keep', 'shop_id = $1', null, 'item name history'),
  ('public.support_inquiries', 'remove', 'keep', 'shop_id = $1', null, 'support messages'),
  ('public.support_inquiry_events', 'remove', 'keep',
    'inquiry_id in (select inquiry.id from public.support_inquiries as inquiry where inquiry.shop_id = $1)',
    null, 'support message history (no shop column)'),
  ('public.platform_broadcast_recipients', 'remove', 'keep', 'shop_id = $1', null, 'messages received'),
  ('public.platform_broadcasts', 'remove', 'keep', 'segment_shop_id = $1', null, 'messages sent to this shop alone'),
  ('public.admin_subscriber_contact_reveals', 'remove', 'keep', 'shop_id = $1', null, 'panel contact reveals'),
  -- Payment methods are ledger accounts: a reset keeps the method rows
  -- (names and archive state) and removes every other account.
  ('public.ledger_accounts', 'remove', 'remove', 'shop_id = $1',
    'shop_id = $1 and account_kind <> ''cash_method''', 'accounts; a reset keeps the payment methods'),
  -- Media: a reset keeps the shop picture and the invoice logo.
  ('public.r2_media_objects', 'remove', 'remove', 'shop_id = $1',
    'shop_id = $1 and kind in (''note_image'', ''report_pdf'')', 'R2 registry; a reset removes note images and report PDFs'),
  -- The ledger and everything on it: removed by both.
  ('public.business_days', 'remove', 'remove', 'shop_id = $1', null, 'days'),
  ('public.financial_operations', 'remove', 'remove', 'shop_id = $1', null, 'operations'),
  ('public.financial_operation_details', 'remove', 'remove', 'shop_id = $1', null, 'operation lines'),
  ('public.financial_command_requests', 'remove', 'remove', 'shop_id = $1', null, 'idempotency'),
  ('public.financial_audit_events', 'remove', 'remove', 'shop_id = $1', null, 'operation audit'),
  ('public.financial_outbox', 'remove', 'remove', 'shop_id = $1', null, 'outbox'),
  ('public.journals', 'remove', 'remove', 'shop_id = $1', null, 'journals'),
  ('public.journal_postings', 'remove', 'remove', 'shop_id = $1', null, 'balances'),
  ('public.gold_obligations', 'remove', 'remove', 'shop_id = $1', null, 'gold owed'),
  ('public.purchase_cash_payables', 'remove', 'remove', 'shop_id = $1', null, 'cash owed'),
  ('public.traders', 'remove', 'remove', 'shop_id = $1', null, 'trader accounts'),
  ('public.inventory_lots', 'remove', 'remove', 'shop_id = $1', null, 'stock'),
  ('public.inventory_lot_movements', 'remove', 'remove', 'shop_id = $1', null, 'stock'),
  ('public.inventory_lot_sync', 'remove', 'remove', 'shop_id = $1', null, 'stock'),
  ('public.inventory_receipts', 'remove', 'remove', 'shop_id = $1', null, 'stock'),
  ('public.receipt_quantity_allocations', 'remove', 'remove', 'shop_id = $1', null, 'stock'),
  ('public.inventory_command_envelopes', 'remove', 'remove', 'shop_id = $1', null, 'stock commands'),
  ('public.inventory_explicit_plans', 'remove', 'remove', 'shop_id = $1', null, 'stock commands'),
  ('public.invoice_dispatch_confirmations', 'remove', 'remove', 'shop_id = $1', null, 'invoices sent'),
  ('public.invoice_presentation_requests', 'remove', 'remove', 'shop_id = $1', null, 'invoice of an operation'),
  ('public.invoice_presentation_revisions', 'remove', 'remove', 'shop_id = $1', null, 'invoice of an operation'),
  ('public.ledger_trade_changes', 'remove', 'remove', 'shop_id = $1', null, 'edits of operations'),
  ('public.ledger_trade_change_audits', 'remove', 'remove', 'shop_id = $1', null, 'edits of operations'),
  ('public.daily_note_attachments', 'remove', 'remove', 'shop_id = $1', null, '«الملاحظات» images'),
  ('public.daily_note_changes', 'remove', 'remove', 'shop_id = $1', null, '«الملاحظات» edits'),
  ('public.customers', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_phones', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_events', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_notes', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_command_requests', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_number_declarations', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_number_events', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.customer_operation_links', 'remove', 'remove', 'shop_id = $1', null, 'customers'),
  ('public.shop_debts', 'remove', 'remove', 'shop_id = $1', null, '«النوتة»'),
  ('public.debt_events', 'remove', 'remove', 'shop_id = $1', null, '«النوتة»'),
  ('public.debt_command_requests', 'remove', 'remove', 'shop_id = $1', null, '«النوتة»'),
  ('public.debt_due_dates', 'remove', 'remove', 'shop_id = $1', null, 'debt reminders'),
  ('public.debt_due_events', 'remove', 'remove', 'shop_id = $1', null, 'debt reminders'),
  ('public.debt_due_requests', 'remove', 'remove', 'shop_id = $1', null, 'debt reminders'),
  ('public.debt_native_intents', 'remove', 'remove', 'shop_id = $1', null, 'debts'),
  ('public.debt_native_events', 'remove', 'remove', 'shop_id = $1', null, 'debts'),
  ('public.debt_native_requests', 'remove', 'remove', 'shop_id = $1', null, 'debts'),
  ('public.debt_settlement_references', 'remove', 'remove', 'shop_id = $1', null, 'debts'),
  ('public.debt_source_archives', 'remove', 'remove', 'shop_id = $1', null, 'debts'),
  ('public.repairs', 'remove', 'remove', 'shop_id = $1', null, '«المرمات»'),
  ('public.repair_events', 'remove', 'remove', 'shop_id = $1', null, '«المرمات»'),
  ('public.repair_custody_events', 'remove', 'remove', 'shop_id = $1', null, '«المرمات»'),
  ('public.repair_fee_collections', 'remove', 'remove', 'shop_id = $1', null, '«المرمات»'),
  ('public.repair_command_requests', 'remove', 'remove', 'shop_id = $1', null, '«المرمات»'),
  ('public.closing_count_tasks', 'remove', 'remove', 'shop_id = $1', null, 'count tasks'),
  ('public.closing_delegation_audit', 'remove', 'remove', 'shop_id = $1', null, 'count tasks'),
  ('private.closing_delegation_commands', 'remove', 'remove', 'shop_id = $1', null, 'count tasks'),
  ('public.member_count_tasks', 'remove', 'remove', 'shop_id = $1', null, 'employee counts'),
  ('public.member_count_task_events', 'remove', 'remove', 'shop_id = $1', null, 'employee counts');

-- 4. Trigger guards let the executor's transaction through -------------------

do $patch$
declare
  v_fn regprocedure;
  v_def text;
  v_at integer;
  v_guard constant text :=
    E'\n  if tg_op = ''DELETE'' and private.shop_purge_active() then\n    return old;\n  end if;';
begin
  foreach v_fn in array array[
    'private.financial_audit_events_append_only()',
    'private.inventory_reject_mutation()',
    'private.debt_reject_mutation()',
    'private.repair_reject_mutation()',
    'private.customer_reject_mutation()',
    'private.catalog_active_only()',
    'private.repair_guard()',
    'private.purchase_cash_payables_remaining_only()',
    'private.debt_guard()',
    'private.gold_obligations_remaining_only()',
    'private.customer_guard()',
    'private.enforce_nonnegative_owned_balances()',
    'private.customer_link_guard()',
    'private.shop_image_assets_guard()',
    'private.shop_member_grant_audits_append_only()',
    'private.support_inquiry_events_append_only()',
    'private.platform_broadcasts_immutable()',
    'private.platform_broadcast_recipients_guard()',
    'private.enforce_journal_conservation()'
  ]::regprocedure[] loop
    v_def := pg_catalog.pg_get_functiondef(v_fn);
    -- The first `begin` of the body: after `$function$`, past any declare.
    v_at := pg_catalog.regexp_instr(v_def, '\mbegin\M',
      pg_catalog.strpos(v_def, '$function$'), 1, 0, 'i');
    if v_at = 0 then
      raise exception 'purge guard anchor not found in %', v_fn;
    end if;
    if pg_catalog.strpos(v_def, 'private.shop_purge_active()') > 0 then
      raise exception 'purge guard already in %', v_fn;
    end if;
    execute pg_catalog.substr(v_def, 1, v_at + 4) || v_guard || pg_catalog.substr(v_def, v_at + 5);
  end loop;
end;
$patch$;

-- 5. The opening reuses payment methods a reset kept --------------------------
--
-- Before this change no shop could hold a payment method without an opening,
-- so every existing call behaves as before.

do $patch$
declare
  v_def text := pg_catalog.pg_get_functiondef('public.confirm_opening_balances(uuid,jsonb)'::regprocedure);
  v_old constant text := E'      v_shop, ''cash_method'', ''money'', ''EGP'', v_method\n    );';
  v_new constant text := E'      v_shop, ''cash_method'', ''money'', ''EGP'', v_method\n    )\n    on conflict (shop_id, method_code) where account_kind = ''cash_method'' do nothing;';
begin
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, ''))) / pg_catalog.length(v_old) <> 1 then
    raise exception 'opening anchor not found once';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

-- 6. The admin audit gains the family «مسح الحسابات وتصفيرها» ----------------

alter table public.platform_admin_audit_events
  drop constraint platform_admin_audit_events_family_check,
  add constraint platform_admin_audit_events_family_check check (family = any (array[
    'app_version', 'help', 'announcement', 'broadcast', 'subscription', 'shop_account'
  ]));
alter table public.platform_admin_audit_events
  drop constraint platform_admin_audit_events_action_check,
  add constraint platform_admin_audit_events_action_check check (action = any (array[
    'app_version_set', 'app_version_cleared', 'help_topic_created', 'help_topic_updated',
    'help_topic_deleted', 'help_article_created', 'help_article_updated', 'help_article_deleted',
    'announcement_published', 'announcement_updated', 'announcement_cleared', 'broadcast_sent',
    'broadcast_withdrawn', 'subscription_dates_changed',
    'shop_account_request_rejected', 'shop_deleted', 'shop_reset'
  ]));

do $patch$
declare
  v_def text;
  v_old text;
  v_new text;
begin
  v_def := pg_catalog.pg_get_functiondef(
    'private.admin_list_audit_events_payload(text,uuid,timestamp with time zone,text,integer)'::regprocedure);
  v_old := 'case when platform_event.action = ''subscription_dates_changed'' then platform_event.target::uuid end';
  v_new := 'case when platform_event.action in (''subscription_dates_changed'', ''shop_reset'', ''shop_account_request_rejected'') then platform_event.target::uuid end';
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, ''))) / pg_catalog.length(v_old) <> 1 then
    raise exception 'payload anchor not found once';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);

  v_def := pg_catalog.pg_get_functiondef('public.admin_list_audit_events_v1(text,uuid,text,integer)'::regprocedure);
  v_old := '''broadcast'', ''subscription'')';
  v_new := '''broadcast'', ''subscription'', ''shop_account'')';
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, ''))) / pg_catalog.length(v_old) <> 1 then
    raise exception 'family anchor not found once';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

-- 7. The owner's commands ----------------------------------------------------

create function private.shop_account_request_json(p_request public.shop_account_requests)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'id', p_request.id,
    'kind', p_request.kind,
    'origin', p_request.origin,
    'status', p_request.status,
    'requested_at', p_request.requested_at,
    'decided_at', p_request.decided_at,
    'reject_reason', p_request.reject_reason,
    'finished_at', p_request.finished_at
  );
$$;
revoke all on function private.shop_account_request_json(public.shop_account_requests) from public, anon, authenticated;

-- The caller's shop when he is its owner; raises otherwise.
create function private.shop_account_owner_shop()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_shop uuid;
begin
  if auth.uid() is null then
    raise exception 'unauthenticated' using errcode = '42501';
  end if;
  if not private.caller_session_accepted() then
    raise exception 'session_expired' using errcode = '42501';
  end if;
  select membership.shop_id into v_shop
  from public.shop_memberships as membership
  where membership.user_id = auth.uid() and membership.role = 'owner';
  if v_shop is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  return v_shop;
end;
$$;
revoke all on function private.shop_account_owner_shop() from public, anon, authenticated;

create function public.request_shop_account_action_v1(p_kind text, p_request_key uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shop uuid := private.shop_account_owner_shop();
  v_row public.shop_account_requests%rowtype;
begin
  if p_kind is null or p_kind not in ('delete', 'reset') or p_request_key is null then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  perform 1 from public.shops as shop where shop.id = v_shop for update;
  select * into v_row from public.shop_account_requests as request
  where request.request_key = p_request_key;
  if found then
    if v_row.shop_id <> v_shop or v_row.kind <> p_kind then
      raise exception 'request_key_reused' using errcode = '22023';
    end if;
    return private.shop_account_request_json(v_row) || pg_catalog.jsonb_build_object('replayed', true);
  end if;
  if exists (
    select 1 from public.shop_account_requests as request
    where request.shop_id = v_shop and request.status in ('pending', 'executing')
  ) then
    raise exception 'request_open' using errcode = '23505';
  end if;
  insert into public.shop_account_requests (shop_id, kind, origin, request_key, requested_by)
  values (v_shop, p_kind, 'owner', p_request_key, auth.uid())
  returning * into v_row;
  return private.shop_account_request_json(v_row) || pg_catalog.jsonb_build_object('replayed', false);
end;
$$;

create function public.cancel_shop_account_request_v1(p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shop uuid := private.shop_account_owner_shop();
  v_row public.shop_account_requests%rowtype;
begin
  if p_request_id is null then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  select * into v_row from public.shop_account_requests as request
  where request.id = p_request_id and request.shop_id = v_shop
  for update;
  if not found then
    raise exception 'not_found' using errcode = '22023';
  end if;
  if v_row.status = 'cancelled' then
    return private.shop_account_request_json(v_row);
  end if;
  if v_row.status <> 'pending' then
    raise exception 'request_decided' using errcode = '22023';
  end if;
  update public.shop_account_requests as request
  set status = 'cancelled', decided_at = pg_catalog.now()
  where request.id = v_row.id
  returning * into v_row;
  return private.shop_account_request_json(v_row);
end;
$$;

-- The shop's latest request, or null.
create function public.get_shop_account_request_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_shop uuid := private.shop_account_owner_shop();
  v_row public.shop_account_requests%rowtype;
begin
  select * into v_row from public.shop_account_requests as request
  where request.shop_id = v_shop
  order by request.requested_at desc, request.id desc
  limit 1;
  if not found then
    return null;
  end if;
  return private.shop_account_request_json(v_row);
end;
$$;

-- 8. The admin's commands ----------------------------------------------------

create function public.admin_list_shop_account_requests_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_gate text := private.admin_subscriber_gate();
begin
  if v_gate is distinct from 'ok' then
    raise exception '%', v_gate using errcode = '42501';
  end if;
  return pg_catalog.jsonb_build_object(
    'snapshot_at', pg_catalog.now(),
    'rows', coalesce((
      select pg_catalog.jsonb_agg(
        private.shop_account_request_json(request)
          || pg_catalog.jsonb_build_object(
            'shop_id', request.shop_id,
            'shop_name', coalesce(shop.name, request.shop_name)
          )
        order by request.requested_at, request.id)
      from public.shop_account_requests as request
      left join public.shops as shop on shop.id = request.shop_id
      where request.status in ('pending', 'executing')
    ), '[]'::jsonb)
  );
end;
$$;

create function public.admin_reject_shop_account_request_v1(p_request_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_gate text := private.admin_subscriber_gate();
  v_reason text := pg_catalog.btrim(coalesce(p_reason, ''));
  v_row public.shop_account_requests%rowtype;
begin
  if v_gate is distinct from 'ok' then
    raise exception '%', v_gate using errcode = '42501';
  end if;
  if p_request_id is null then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  if pg_catalog.char_length(v_reason) < 3 or pg_catalog.char_length(v_reason) > 300 then
    raise exception 'invalid_reason' using errcode = '22023';
  end if;
  select * into v_row from public.shop_account_requests as request
  where request.id = p_request_id for update;
  if not found then
    raise exception 'not_found' using errcode = '22023';
  end if;
  if v_row.status = 'rejected' and v_row.reject_reason = v_reason then
    return private.shop_account_request_json(v_row);
  end if;
  if v_row.status <> 'pending' then
    raise exception 'request_decided' using errcode = '22023';
  end if;
  update public.shop_account_requests as request
  set status = 'rejected', reject_reason = v_reason,
      decided_by = auth.uid(), decided_at = pg_catalog.now()
  where request.id = v_row.id
  returning * into v_row;
  insert into public.platform_admin_audit_events (actor_user_id, family, action, target, details)
  values (auth.uid(), 'shop_account', 'shop_account_request_rejected', v_row.shop_id::text,
    pg_catalog.jsonb_build_object('request_id', v_row.id, 'kind', v_row.kind, 'reason', v_reason));
  return private.shop_account_request_json(v_row);
end;
$$;

-- 9. The executor (service role only, called by `shop-account-action`) --------

-- An admin's own request from the panel; returns the request to run. An open
-- owner request of the same kind is used as it is.
create function public.service_open_admin_shop_account_request_v1(
  p_admin uuid, p_shop_id uuid, p_kind text, p_request_key uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.shop_account_requests%rowtype;
begin
  if p_admin is null or p_shop_id is null or p_request_key is null
    or p_kind is null or p_kind not in ('delete', 'reset') then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  if not exists (select 1 from public.platform_admins as admin where admin.user_id = p_admin) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select * into v_row from public.shop_account_requests as request
  where request.request_key = p_request_key;
  if found then
    if v_row.shop_id <> p_shop_id or v_row.kind <> p_kind then
      raise exception 'request_key_reused' using errcode = '22023';
    end if;
    return v_row.id;
  end if;
  perform 1 from public.shops as shop where shop.id = p_shop_id for update;
  if not found then
    raise exception 'not_found' using errcode = '22023';
  end if;
  select * into v_row from public.shop_account_requests as request
  where request.shop_id = p_shop_id and request.status in ('pending', 'executing');
  if found then
    if v_row.kind <> p_kind then
      raise exception 'request_open' using errcode = '23505';
    end if;
    return v_row.id;
  end if;
  insert into public.shop_account_requests (shop_id, kind, origin, request_key, requested_by)
  values (p_shop_id, p_kind, 'admin', p_request_key, p_admin)
  returning id into v_row.id;
  return v_row.id;
end;
$$;

-- Removes the shop's rows in one transaction and returns the R2 keys to
-- remove. Run again on a request already past this step, it only returns
-- what is left to do.
create function public.service_run_shop_account_request_v1(p_request_id uuid, p_admin uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.shop_account_requests%rowtype;
  v_shop uuid;
  v_name text;
  v_table record;
  v_filter text;
  v_n bigint;
  v_counts jsonb := '{}'::jsonb;
  v_keys jsonb;
  v_users uuid[];
  v_users_removed bigint := 0;
  v_missing text;
begin
  if p_request_id is null or p_admin is null then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  if not exists (select 1 from public.platform_admins as admin where admin.user_id = p_admin) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select * into v_row from public.shop_account_requests as request
  where request.id = p_request_id for update;
  if not found then
    raise exception 'not_found' using errcode = '22023';
  end if;
  if v_row.status = 'executing' then
    return pg_catalog.jsonb_build_object('request_id', v_row.id, 'kind', v_row.kind,
      'shop_id', v_row.shop_id, 'stage', v_row.stage, 'media_keys', v_row.media_keys);
  end if;
  if v_row.status = 'done' then
    return pg_catalog.jsonb_build_object('request_id', v_row.id, 'kind', v_row.kind,
      'shop_id', v_row.shop_id, 'stage', v_row.stage, 'media_keys', '[]'::jsonb);
  end if;
  if v_row.status <> 'pending' then
    raise exception 'request_decided' using errcode = '22023';
  end if;
  v_shop := v_row.shop_id;
  select shop.name into v_name from public.shops as shop where shop.id = v_shop for update;
  if not found then
    raise exception 'not_found' using errcode = '22023';
  end if;

  -- Refuse to run with a shop-scoped table the list does not name.
  select pg_catalog.string_agg(missing.name, ', ') into v_missing
  from private.shop_scoped_tables_unlisted() as missing;
  if v_missing is not null then
    raise exception 'unlisted_tables: %', v_missing using errcode = '55000';
  end if;

  -- Media to remove after the rows are gone.
  select coalesce(pg_catalog.jsonb_agg(media.object_key order by media.object_key), '[]'::jsonb)
  into v_keys
  from public.r2_media_objects as media
  where media.shop_id = v_shop
    and (v_row.kind = 'delete' or media.kind in ('note_image', 'report_pdf'));
  -- Legacy Supabase Storage notes live under the shop's id.
  v_keys := v_keys || coalesce((
    select pg_catalog.jsonb_agg('storage:' || object.bucket_id || '/' || object.name order by object.name)
    from storage.objects as object
    where object.bucket_id = 'eldafttar-private-notes'
      and object.name like v_shop::text || '/%'
  ), '[]'::jsonb);

  if v_row.kind = 'delete' then
    select pg_catalog.array_agg(distinct member.user_id) into v_users
    from (
      select membership.user_id from public.shop_memberships as membership
      where membership.shop_id = v_shop
      union
      select staff.user_id from public.closing_staff_accounts as staff
      where staff.shop_id = v_shop and staff.user_id is not null
    ) as member
    where not exists (
      select 1 from public.platform_admins as admin where admin.user_id = member.user_id
    );
  end if;

  insert into private.active_shop_purges (txid, shop_id, kind)
  values (pg_catalog.txid_current(), v_shop, v_row.kind);

  for v_table in
    select listed.table_name, listed.delete_filter, listed.reset_filter, listed.on_delete, listed.on_reset
    from private.shop_data_tables as listed
    join private.shop_data_delete_order() as ordered on ordered.table_name = listed.table_name
    order by ordered.depth desc, listed.table_name
  loop
    if v_row.kind = 'delete' then
      continue when v_table.on_delete = 'cascade';
      v_filter := v_table.delete_filter;
    else
      continue when v_table.on_reset = 'keep';
      v_filter := coalesce(v_table.reset_filter, v_table.delete_filter);
    end if;
    execute pg_catalog.format('delete from %s where %s', v_table.table_name::regclass, v_filter)
      using v_shop;
    get diagnostics v_n = row_count;
    if v_n > 0 then
      v_counts := v_counts || pg_catalog.jsonb_build_object(v_table.table_name, v_n);
    end if;
  end loop;

  if v_row.kind = 'delete' then
    delete from public.shops as shop where shop.id = v_shop;
    if coalesce(pg_catalog.cardinality(v_users), 0) > 0 then
      delete from auth.users as identity where identity.id = any (v_users);
      get diagnostics v_users_removed = row_count;
    end if;
  end if;

  set constraints all immediate;
  delete from private.active_shop_purges as purge where purge.txid = pg_catalog.txid_current();

  update public.shop_account_requests as request
  set status = 'executing', stage = 'media',
      decided_by = p_admin, decided_at = pg_catalog.now(),
      shop_name = v_name, media_keys = v_keys, counts = v_counts
  where request.id = v_row.id
  returning * into v_row;

  insert into public.platform_admin_audit_events (actor_user_id, family, action, target, details)
  values (p_admin, 'shop_account',
    case v_row.kind when 'delete' then 'shop_deleted' else 'shop_reset' end,
    v_shop::text,
    pg_catalog.jsonb_build_object(
      'request_id', v_row.id,
      'origin', v_row.origin,
      'requested_at', v_row.requested_at,
      'shop_name', v_name,
      'rows', v_counts,
      'sign_ins_removed', v_users_removed,
      'media_objects', pg_catalog.jsonb_array_length(v_keys)
    ));

  return pg_catalog.jsonb_build_object('request_id', v_row.id, 'kind', v_row.kind,
    'shop_id', v_shop, 'stage', v_row.stage, 'media_keys', v_keys);
end;
$$;

-- After the media are gone. A finished deletion leaves no row with the shop's
-- id outside the platform audit.
create function public.service_finish_shop_account_request_v1(p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.shop_account_requests%rowtype;
begin
  select * into v_row from public.shop_account_requests as request
  where request.id = p_request_id for update;
  if not found then
    -- A deletion already finished.
    return pg_catalog.jsonb_build_object('request_id', p_request_id, 'status', 'done');
  end if;
  if v_row.status = 'done' then
    return pg_catalog.jsonb_build_object('request_id', v_row.id, 'status', 'done', 'kind', v_row.kind);
  end if;
  if v_row.status <> 'executing' then
    raise exception 'request_not_executing' using errcode = '22023';
  end if;
  if v_row.kind = 'delete' then
    delete from public.shop_account_requests as request where request.shop_id = v_row.shop_id;
  else
    update public.shop_account_requests as request
    set status = 'done', stage = 'finished', media_keys = '[]'::jsonb,
        finished_at = pg_catalog.now()
    where request.id = v_row.id;
  end if;
  return pg_catalog.jsonb_build_object('request_id', v_row.id, 'status', 'done', 'kind', v_row.kind);
end;
$$;

-- 10. The list's guard and the delete order ----------------------------------

-- Base tables in public and private that hold a shop's rows (a `shop_id`
-- column, or a foreign key to a listed table) and are not on the list.
create function private.shop_scoped_tables_unlisted()
returns table (name text)
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.format('%I.%I', namespace.nspname, class.relname)
  from pg_catalog.pg_class as class
  join pg_catalog.pg_namespace as namespace on namespace.oid = class.relnamespace
  where class.relkind in ('r', 'p')
    and not class.relispartition
    and namespace.nspname in ('public', 'private')
    and class.relname not in ('shops', 'shop_data_tables', 'active_shop_purges', 'shop_account_requests')
    and (
      exists (
        select 1 from pg_catalog.pg_attribute as attribute
        where attribute.attrelid = class.oid and attribute.attname = 'shop_id'
          and not attribute.attisdropped
      )
      or exists (
        select 1 from pg_catalog.pg_constraint as constraint_row
        where constraint_row.conrelid = class.oid and constraint_row.contype = 'f'
          and (constraint_row.confrelid = 'public.shops'::regclass
            or constraint_row.confrelid in (
              select listed.table_name::regclass::oid from private.shop_data_tables as listed))
      )
    )
    and not exists (
      select 1 from private.shop_data_tables as listed
      where listed.table_name::regclass::oid = class.oid
    )
  order by 1;
$$;
revoke all on function private.shop_scoped_tables_unlisted() from public, anon, authenticated;

-- The depth of each listed table below `shops` along foreign keys between
-- listed tables; deleting the deepest first removes children before parents.
create function private.shop_data_delete_order()
returns table (table_name text, depth integer)
language sql
stable
security definer
set search_path = ''
as $$
  with recursive listed as (
    select tables.table_name, tables.table_name::regclass::oid as oid
    from private.shop_data_tables as tables
  ),
  edges as (
    select child.table_name as child, parent.table_name as parent
    from pg_catalog.pg_constraint as constraint_row
    join listed as child on child.oid = constraint_row.conrelid
    join listed as parent on parent.oid = constraint_row.confrelid
    where constraint_row.contype = 'f' and constraint_row.conrelid <> constraint_row.confrelid
  ),
  paths (table_name, depth) as (
    select listed.table_name, 0 from listed
    union
    select edges.child, paths.depth + 1
    from paths join edges on edges.parent = paths.table_name
    where paths.depth < 40
  )
  select paths.table_name, pg_catalog.max(paths.depth)::integer
  from paths group by paths.table_name;
$$;
revoke all on function private.shop_data_delete_order() from public, anon, authenticated;

-- 11. Grants -----------------------------------------------------------------

revoke all on function public.request_shop_account_action_v1(text, uuid) from public, anon, service_role;
revoke all on function public.cancel_shop_account_request_v1(uuid) from public, anon, service_role;
revoke all on function public.get_shop_account_request_v1() from public, anon, service_role;
revoke all on function public.admin_list_shop_account_requests_v1() from public, anon, service_role;
revoke all on function public.admin_reject_shop_account_request_v1(uuid, text) from public, anon, service_role;
grant execute on function public.request_shop_account_action_v1(text, uuid) to authenticated;
grant execute on function public.cancel_shop_account_request_v1(uuid) to authenticated;
grant execute on function public.get_shop_account_request_v1() to authenticated;
grant execute on function public.admin_list_shop_account_requests_v1() to authenticated;
grant execute on function public.admin_reject_shop_account_request_v1(uuid, text) to authenticated;

revoke all on function public.service_open_admin_shop_account_request_v1(uuid, uuid, text, uuid) from public, anon, authenticated;
revoke all on function public.service_run_shop_account_request_v1(uuid, uuid) from public, anon, authenticated;
revoke all on function public.service_finish_shop_account_request_v1(uuid) from public, anon, authenticated;
grant execute on function public.service_open_admin_shop_account_request_v1(uuid, uuid, text, uuid) to service_role;
grant execute on function public.service_run_shop_account_request_v1(uuid, uuid) to service_role;
grant execute on function public.service_finish_shop_account_request_v1(uuid) to service_role;
