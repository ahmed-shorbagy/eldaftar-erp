-- The owner's own pages as pages a partner may hold (ADR 0056 decision 5;
-- owner voice note C5 of 2026-11-27: «ممكن صاحب المحل يختار الشريك يكون عنده كل
-- الصلاحيات … زيه زي صاحب المحل بالظبط»). Approved by the developer on
-- 2026-11-27. «الموظفون والصلاحيات» (`staff`) and the store of the grants are
-- in 20261127110000_trade_change_and_staff_page.
--
-- Each function behind a page now lets the owner through exactly as before and
-- a partner holding the page:
--   day_close           closing and opening the day, the review of a count
--                       sent by «فريق عد التقفيل», and that team
--   shop_profile        «بيانات المتجر» (the shop phone is the owner's sign-in:
--                       a partner changes the shop name only; reading of
--                       guard 1)
--   shop_logo           «لوجو المحل»
--   payment_methods     «وسائل الدفع»
--   invoice_appearance  «مظهر الفاتورة»
--   invoice_message     «رسالة الفاتورة»
--   subscription        redeeming a code and the subscription notices
--   broadcasts          «الرسائل»
--   support             «تواصل مع الدعم»
-- and media: record_r2_media_object_v1 and record_report_pdf_object_v1 accept
-- a partner for the kind whose page or grant he holds (shop image shop_logo,
-- invoice logo invoice_appearance, note image daily_notes, report PDF reports).
-- An employee never holds any of these (private.has_shop_permission).
--
-- No table policy changes: the tables behind these pages are read through
-- these functions only, and their policies admit no partner today.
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

-- The ADR 0055 wrapper: renames the function to <name>_before_owner_page and
-- puts in its place one with the same signature that declares the page and
-- restores the previous declaration when it returns.
create or replace function pg_temp.page_wrap(p_fn regprocedure, p_grants text[])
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
  v_inner := v_name || '_before_owner_page';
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

-- The owner's own path for the shop image (it does not wait for the
-- subscription to start), and the page for a partner.
create function private.require_owned_shop_or_page(p_page text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if exists (
    select 1 from public.shop_memberships as membership
    where membership.user_id = auth.uid()
      and membership.role = 'owner'
      and membership.revoked_at is null
  ) then
    return private.require_owned_shop();
  end if;
  return private.require_owner_or_page(p_page);
end;
$fn$;
revoke all on function private.require_owned_shop_or_page(text) from public, anon;
grant execute on function private.require_owned_shop_or_page(text) to authenticated;

-- 1. «تقفيل اليومية» with «فريق عد التقفيل».
do $day_close$
declare
  v_fn regprocedure;
begin
  foreach v_fn in array array[
    'public.close_daily_ledger_day(uuid, uuid, bigint, jsonb)',
    'public.close_daily_ledger_day_v2(uuid, uuid, bigint, jsonb)',
    'public.close_daily_ledger_day_v3(uuid, uuid, bigint, jsonb, jsonb)',
    'public.get_closing_below_zero_v1()',
    'public.open_daily_ledger_day(uuid)',
    'public.close_daily_ledger_from_staff_v1(uuid, uuid, jsonb)',
    'public.close_daily_ledger_from_staff_v2(uuid, uuid, jsonb, jsonb)',
    'public.list_closing_staff_v1()',
    'public.mutate_closing_delegation_v1(uuid, text, uuid, uuid, bigint)',
    'public.begin_closing_staff_creation_v1(uuid, text, text, text)',
    'public.get_closing_staff_creation_status_v1(uuid)'
  ]::regprocedure[] loop
    perform pg_temp.page_wrap(v_fn, array['day_close']);
  end loop;
end;
$day_close$;

-- The closing screen reads the item grid and the lots for the count.
select pg_temp.patch_fn(
  'public.list_inventory_lots_v1(text, smallint, text, text, integer, text)',
  E'    private.first_held_permission(array[''inventory'', ''traders''])\n',
  E'    private.first_held_permission(array[''inventory'', ''traders'', ''day_close''])\n',
  1
);
select pg_temp.patch_fn(
  'public.get_inventory_item_grid_v1()',
  E'    private.first_held_permission(array[''inventory'', ''traders''])\n',
  E'    private.first_held_permission(array[''inventory'', ''traders'', ''day_close''])\n',
  1
);

-- The closing-staff-create Edge Function completes with the creator's id.
select pg_temp.patch_fn(
  'public.complete_closing_staff_creation_v1(uuid, uuid)',
  E'    and user_id=p_owner and role=''owner'' and revoked_at is null)\n',
  E'    and user_id=p_owner and revoked_at is null and (role=''owner''\n'
    || E'      or (role=''partner'' and private.member_holds(v_request.shop_id, p_owner, ''day_close''))))\n',
  1
);

-- 2. «بيانات المتجر». A partner changes the shop name; the phone, which is the
-- owner's sign-in, and the owner's name stay as they are.
select pg_temp.patch_fn(
  'public.get_shop_profile_v1()',
  E'private.require_shop_owner()',
  E'private.require_owner_or_page(''shop_profile'')',
  1
);
select pg_temp.patch_fn(
  'public.update_shop_profile_v1(uuid, text, text, text)',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''shop_profile'');\n',
  1
);
select pg_temp.patch_fn(
  'public.update_shop_profile_v1(uuid, text, text, text)',
  E'  if not private.is_shop_owner(v_shop) then raise exception ''forbidden''; end if;\n',
  E'  if not private.is_shop_owner(v_shop) and exists (\n'
    || E'    select 1 from public.shops as shop_row\n'
    || E'    where shop_row.id = v_shop\n'
    || E'      and (shop_row.phone is distinct from private.registration_phone(p_phone, shop_row.governorate_code)\n'
    || E'        or shop_row.owner_display_name is distinct from btrim(p_owner_display_name))\n'
    || E'  ) then\n'
    || E'    raise exception ''owner_field_forbidden'';\n'
    || E'  end if;\n',
  1
);
select pg_temp.patch_fn(
  'public.update_shop_profile_v1(uuid, text, text, text)',
  E'      and identity.id is distinct from auth.uid()\n',
  E'      and identity.id is distinct from private.shop_owner_user(v_shop)\n',
  1
);
select pg_temp.patch_fn(
  'public.update_shop_profile_v1(uuid, text, text, text)',
  E'      updated_at = clock_timestamp()\n'
    || E'  where id = auth.uid();\n',
  E'      updated_at = clock_timestamp()\n'
    || E'  where id = auth.uid() and private.is_shop_owner(v_shop);\n',
  1
);

-- 3. «لوجو المحل».
select pg_temp.patch_fn(
  'public.record_shop_image_v1(text, text, text, integer, integer, integer)',
  E'private.require_owned_shop()',
  E'private.require_owned_shop_or_page(''shop_logo'')',
  1
);
select pg_temp.patch_fn(
  'public.clear_shop_image_v1()',
  E'private.require_owned_shop()',
  E'private.require_owned_shop_or_page(''shop_logo'')',
  1
);
select pg_temp.patch_fn(
  'public.get_shop_image_v1()',
  E'private.require_owned_shop()',
  E'private.require_owned_shop_or_page(''shop_logo'')',
  1
);

-- 4. «وسائل الدفع».
select pg_temp.patch_fn(
  'public.list_shop_payment_methods_v1()',
  E'private.require_shop_owner()',
  E'private.require_owner_or_page(''payment_methods'')',
  1
);
select pg_temp.patch_fn(
  'public.save_shop_payment_methods_v1(uuid, jsonb)',
  E'  v_shop := private.require_shop_owner();\n',
  E'  v_shop := private.require_owner_or_page(''payment_methods'');\n',
  1
);
select pg_temp.patch_fn(
  'public.save_shop_payment_methods_v1(uuid, jsonb)',
  E'  if not private.is_shop_owner(v_shop) then raise exception ''forbidden''; end if;\n',
  E'  if private.require_owner_or_page(''payment_methods'') is distinct from v_shop then\n'
    || E'    raise exception ''forbidden'';\n'
    || E'  end if;\n',
  1
);

-- 5. «مظهر الفاتورة» and «رسالة الفاتورة». Their reads keep invoice_send for
-- the invoices themselves.
do $invoice$
declare
  v_fn regprocedure;
begin
  foreach v_fn in array array[
    'public.review_invoice_appearance_v1(jsonb)',
    'public.post_invoice_appearance_v1(uuid, jsonb)',
    'public.get_invoice_appearance_status_v1(uuid, jsonb)',
    'public.confirm_invoice_logo_v2(text)'
  ]::regprocedure[] loop
    perform pg_temp.page_wrap(v_fn, array['invoice_appearance']);
  end loop;
  foreach v_fn in array array[
    'public.review_invoice_message_v1(jsonb)',
    'public.post_invoice_message_v1(uuid, jsonb)',
    'public.get_invoice_message_status_v1(uuid, jsonb)'
  ]::regprocedure[] loop
    perform pg_temp.page_wrap(v_fn, array['invoice_message']);
  end loop;
end;
$invoice$;
select pg_temp.patch_fn(
  'public.get_invoice_appearance_v1()',
  E'private.begin_member_permission(''invoice_send'')',
  E'private.begin_member_permission(\n'
    || E'    private.first_held_permission(array[''invoice_send'', ''invoice_appearance''])\n'
    || E'  )',
  1
);
select pg_temp.patch_fn(
  'public.get_invoice_message_v1()',
  E'private.begin_member_permission(''invoice_send'')',
  E'private.begin_member_permission(\n'
    || E'    private.first_held_permission(array[''invoice_send'', ''invoice_message''])\n'
    || E'  )',
  1
);

-- 6. The subscription: redeeming a code and the notices.
select pg_temp.patch_fn(
  'public.redeem_subscription_code(uuid, text)',
  E'    and ownership.role = ''owner''\n'
    || E'    and ownership.revoked_at is null;\n',
  E'    and ownership.revoked_at is null\n'
    || E'    and (ownership.role = ''owner'' or (ownership.role = ''partner''\n'
    || E'      and private.member_holds(ownership.shop_id, v_user, ''subscription'')));\n',
  6
);
-- A code is issued to the shop's owner; a partner redeems it for that shop.
select pg_temp.patch_fn(
  'public.redeem_subscription_code(uuid, text)',
  E'  if v_row.owner_user_id <> v_user or v_row.shop_id <> v_shop then\n',
  E'  if v_row.shop_id <> v_shop\n'
    || E'    or v_row.owner_user_id is distinct from private.shop_owner_user(v_shop) then\n',
  1
);
select pg_temp.patch_fn(
  'public.list_my_subscription_notices_v1()',
  E'    and ownership.role = ''owner''\n',
  E'    and (ownership.role = ''owner'' or (ownership.role = ''partner''\n'
    || E'      and private.member_holds(ownership.shop_id, auth.uid(), ''subscription'')))\n',
  1
);
select pg_temp.patch_fn(
  'public.dismiss_subscription_notice_v1(uuid, text, timestamp with time zone)',
  E'      and ownership.role = ''owner''\n',
  E'      and (ownership.role = ''owner'' or (ownership.role = ''partner''\n'
    || E'        and private.member_holds(ownership.shop_id, auth.uid(), ''subscription'')))\n',
  1
);

-- 7. «الرسائل» and «تواصل مع الدعم».
select pg_temp.patch_fn(
  'private.broadcast_owner_shop()',
  E'    and ownership.role = ''owner''\n',
  E'    and (ownership.role = ''owner'' or (ownership.role = ''partner''\n'
    || E'      and private.member_holds(ownership.shop_id, auth.uid(), ''broadcasts'')))\n',
  1
);
select pg_temp.patch_fn(
  'private.support_owner_shop()',
  E'    and membership.role = ''owner''\n',
  E'    and (membership.role = ''owner'' or (membership.role = ''partner''\n'
    || E'      and private.member_holds(membership.shop_id, auth.uid(), ''support'')))\n',
  1
);

-- 8. Media, the same check as r2-media.
select pg_temp.patch_fn(
  'public.record_r2_media_object_v1(uuid, uuid, text, text, bigint, text, text)',
  E'      and membership.role = ''owner''\n',
  E'      and (membership.role = ''owner'' or (membership.role = ''partner''\n'
    || E'        and private.member_holds(p_shop, p_actor, case p_kind\n'
    || E'          when ''shop_image'' then ''shop_logo''\n'
    || E'          when ''invoice_logo'' then ''invoice_appearance''\n'
    || E'          when ''note_image'' then ''daily_notes''\n'
    || E'        end)))\n',
  1
);
select pg_temp.patch_fn(
  'public.record_report_pdf_object_v1(uuid, uuid, text, bigint, text)',
  E'    where shop_id=p_shop and user_id=p_actor and role=''owner'' and revoked_at is null)\n',
  E'    where shop_id=p_shop and user_id=p_actor and revoked_at is null\n'
    || E'      and (role=''owner'' or (role=''partner'' and private.member_holds(p_shop, p_actor, ''reports''))))\n',
  1
);
-- Signing a note image for reading follows «الملاحظات».
select pg_temp.patch_fn(
  'public.note_image_readable_v1(text)',
  E'  v_shop := private.opening_require_reader_shop();\n',
  E'  v_shop := private.require_owner_or_page(''daily_notes'');\n',
  1
);

notify pgrst, 'reload schema';

commit;
