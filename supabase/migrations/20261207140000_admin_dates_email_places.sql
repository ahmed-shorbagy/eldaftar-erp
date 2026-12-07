-- ADR 0060 (amends ADR 0032): three admin-panel requests from the owner's
-- note A2 supplied on 2026-12-07, pieces 4 to 6.
--
-- 4. «أعمل تعديل لتاريخ البدء وتاريخ الانتهاء»: a platform admin sets a shop's
--    subscription start and end with a required reason. One command,
--    idempotent by its request key, recorded in the admin audit log with the
--    old and the new dates. The shop's app follows through the existing sync
--    trigger on `shop_entitlements`.
-- 5. «الإيميل عاوزه يبان»: `admin_get_subscriber_contact_v2` returns v1's
--    fields and the shop's email, behind the same permission, and records the
--    reveal as v1 does. v1 is unchanged.
-- 6. «كام واحد في كل محافظة … ولو بره مصر يظهرلي الدول»: one read of the
--    number of shops per Egyptian governorate and per other country. The three
--    stored forms of a governorate (`EG-GZ`, `EG:giza`, an Arabic name) are
--    read as the one list `egypt_governorates`; a shop that matches none is
--    counted under «غير محدد», never dropped. Stored rows are not changed.

begin;

-- 4. Subscription dates ------------------------------------------------------

alter table public.platform_admin_audit_events
  drop constraint platform_admin_audit_events_family_check,
  drop constraint platform_admin_audit_events_action_check;
alter table public.platform_admin_audit_events
  add constraint platform_admin_audit_events_family_check
    check (family in ('app_version', 'help', 'announcement', 'broadcast', 'subscription')),
  add constraint platform_admin_audit_events_action_check check (action in (
    'app_version_set', 'app_version_cleared',
    'help_topic_created', 'help_topic_updated', 'help_topic_deleted',
    'help_article_created', 'help_article_updated', 'help_article_deleted',
    'announcement_published', 'announcement_updated', 'announcement_cleared',
    'broadcast_sent', 'broadcast_withdrawn',
    'subscription_dates_changed'
  ));

-- One change per request key: a retry finds the first.
create unique index platform_admin_audit_events_dates_request_key
  on public.platform_admin_audit_events ((details ->> 'request_key'))
  where action = 'subscription_dates_changed';

create function public.admin_set_subscription_dates_v1(
  p_shop_id uuid,
  p_starts_at timestamptz,
  p_expires_at timestamptz,
  p_reason text,
  p_request_key uuid
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_gate text := private.admin_subscriber_gate();
  v_reason text := pg_catalog.btrim(coalesce(p_reason, ''));
  v_prior public.platform_admin_audit_events%rowtype;
  v_old_starts timestamptz;
  v_old_expires timestamptz;
  v_had_row boolean;
  v_now timestamptz := pg_catalog.now();
begin
  if v_gate is distinct from 'ok' then
    raise exception '%', v_gate using errcode = '42501';
  end if;
  if p_shop_id is null or p_request_key is null
    or p_starts_at is null or p_expires_at is null then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  if p_expires_at <= p_starts_at then
    raise exception 'invalid_dates' using errcode = '22023';
  end if;
  if pg_catalog.char_length(v_reason) < 3 or pg_catalog.char_length(v_reason) > 300 then
    raise exception 'invalid_reason' using errcode = '22023';
  end if;

  -- A retry with the same key returns the first change; another change under
  -- the same key is refused.
  select * into v_prior
  from public.platform_admin_audit_events as event
  where event.action = 'subscription_dates_changed'
    and event.details ->> 'request_key' = p_request_key::text;
  if found then
    if v_prior.target is distinct from p_shop_id::text
      or (v_prior.details ->> 'starts_at')::timestamptz is distinct from p_starts_at
      or (v_prior.details ->> 'expires_at')::timestamptz is distinct from p_expires_at
      or v_prior.details ->> 'reason' is distinct from v_reason then
      raise exception 'request_key_reused' using errcode = '22023';
    end if;
    return pg_catalog.jsonb_build_object(
      'ok', true,
      'replayed', true,
      'shop_id', p_shop_id,
      'starts_at', (v_prior.details ->> 'starts_at')::timestamptz,
      'expires_at', (v_prior.details ->> 'expires_at')::timestamptz,
      'previous_starts_at', (v_prior.details ->> 'previous_starts_at')::timestamptz,
      'previous_expires_at', (v_prior.details ->> 'previous_expires_at')::timestamptz,
      'changed_at', v_prior.occurred_at);
  end if;

  -- The shop row serialises changes to a shop that has no period yet.
  perform 1 from public.shops as shop where shop.id = p_shop_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  select entitlement.starts_at, entitlement.expires_at
  into v_old_starts, v_old_expires
  from public.shop_entitlements as entitlement
  where entitlement.shop_id = p_shop_id
  for update;
  v_had_row := found;

  if v_had_row then
    update public.shop_entitlements
    set starts_at = p_starts_at, expires_at = p_expires_at
    where shop_id = p_shop_id;
  else
    insert into public.shop_entitlements (shop_id, starts_at, expires_at)
    values (p_shop_id, p_starts_at, p_expires_at);
  end if;

  insert into public.platform_admin_audit_events
    (occurred_at, actor_user_id, family, action, target, details)
  values (v_now, auth.uid(), 'subscription', 'subscription_dates_changed',
    p_shop_id::text,
    pg_catalog.jsonb_build_object(
      'request_key', p_request_key::text,
      'starts_at', p_starts_at,
      'expires_at', p_expires_at,
      'previous_starts_at', v_old_starts,
      'previous_expires_at', v_old_expires,
      'reason', v_reason));

  return pg_catalog.jsonb_build_object(
    'ok', true,
    'replayed', false,
    'shop_id', p_shop_id,
    'starts_at', p_starts_at,
    'expires_at', p_expires_at,
    'previous_starts_at', v_old_starts,
    'previous_expires_at', v_old_expires,
    'changed_at', v_now);
end;
$fn$;

revoke all on function public.admin_set_subscription_dates_v1(uuid, timestamptz, timestamptz, text, uuid)
  from public, anon;
grant execute on function public.admin_set_subscription_dates_v1(uuid, timestamptz, timestamptz, text, uuid)
  to authenticated;

-- The admin audit log: a date change names its shop, and the family filter
-- accepts «subscription». Text patches with an anchor that must occur once.
do $patch$
declare
  v_def text := pg_catalog.pg_get_functiondef(
    'private.admin_list_audit_events_payload(text, uuid, timestamptz, text, integer)'::regprocedure);
  v_list text := pg_catalog.pg_get_functiondef(
    'public.admin_list_audit_events_v1(text, uuid, text, integer)'::regprocedure);
  v_anchor text := 'platform_event.actor_user_id,' || pg_catalog.chr(10)
    || '          null::uuid,';
  v_family text := '''broadcast'') then';
begin
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_anchor, '')))
      / pg_catalog.length(v_anchor) <> 1 then
    raise exception 'admin_dates: audit payload anchor not found once';
  end if;
  if (pg_catalog.length(v_list) - pg_catalog.length(pg_catalog.replace(v_list, v_family, '')))
      / pg_catalog.length(v_family) <> 1 then
    raise exception 'admin_dates: audit family anchor not found once';
  end if;
  execute pg_catalog.replace(v_def, v_anchor,
    'platform_event.actor_user_id,' || pg_catalog.chr(10)
    || '          case when platform_event.action = ''subscription_dates_changed'''
    || ' then platform_event.target::uuid end,');
  execute pg_catalog.replace(v_list, v_family, '''broadcast'', ''subscription'') then');
end;
$patch$;

-- 5. The email with the phone -------------------------------------------------

create function public.admin_get_subscriber_contact_v2(p_shop_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_contact jsonb;
  v_email text;
begin
  -- v1 checks the permission, reads the phone and the place, and records the
  -- reveal; the email is read only after it succeeded.
  v_contact := public.admin_get_subscriber_contact_v1(p_shop_id);
  select nullif(pg_catalog.btrim(shop.email), '') into v_email
  from public.shops as shop
  where shop.id = p_shop_id;
  return v_contact || pg_catalog.jsonb_build_object('email', v_email);
end;
$fn$;

revoke all on function public.admin_get_subscriber_contact_v2(uuid) from public, anon;
grant execute on function public.admin_get_subscriber_contact_v2(uuid) to authenticated;

-- 6. Place figures -----------------------------------------------------------

-- The governorate code of an Egyptian shop, from any of its stored forms, or
-- null when none matches.
create function private.shop_governorate_code(
  p_governorate text,
  p_region text
) returns text
language sql
stable
security definer
set search_path = ''
as $fn$
  with forms as (
    select pg_catalog.btrim(coalesce(p_governorate, '')) as raw,
      pg_catalog.btrim(coalesce(p_region, '')) as region
  ),
  slug as (
    select forms.*,
      case when forms.raw like 'EG:%'
        then pg_catalog.btrim(pg_catalog.substr(forms.raw, 4)) else forms.raw end as tail
    from forms
  ),
  key as (
    select slug.*,
      pg_catalog.regexp_replace(pg_catalog.lower(slug.tail), '[^a-z]', '', 'g') as latin
    from slug
  )
  select coalesce(
    (select gov.code from public.egypt_governorates as gov, key where gov.code = key.raw),
    (select gov.code from public.egypt_governorates as gov, key
     where gov.name_ar in (key.tail, key.region)
     order by (gov.name_ar = key.tail) desc limit 1),
    (select names.code from key, (values
      ('EG-ALX', 'alexandria'), ('EG-ALX', 'alex'),
      ('EG-IS', 'ismailia'), ('EG-LX', 'luxor'),
      ('EG-BA', 'redsea'), ('EG-BH', 'beheira'), ('EG-BH', 'behera'), ('EG-BH', 'buhayrah'),
      ('EG-GZ', 'giza'), ('EG-DK', 'dakahlia'), ('EG-DK', 'dakahliya'), ('EG-DK', 'daqahliyah'),
      ('EG-SUZ', 'suez'), ('EG-SHR', 'sharqia'), ('EG-SHR', 'sharkia'), ('EG-SHR', 'sharqiyah'),
      ('EG-GH', 'gharbia'), ('EG-GH', 'gharbiya'), ('EG-GH', 'gharbiyah'),
      ('EG-FYM', 'faiyum'), ('EG-FYM', 'fayoum'), ('EG-FYM', 'fayyum'),
      ('EG-C', 'cairo'), ('EG-KB', 'qalyubia'), ('EG-KB', 'qaliubiya'), ('EG-KB', 'kalyoubia'),
      ('EG-MNF', 'monufia'), ('EG-MNF', 'menofia'), ('EG-MNF', 'minufiyah'),
      ('EG-MN', 'minya'), ('EG-MN', 'menia'), ('EG-MN', 'minia'),
      ('EG-WAD', 'newvalley'), ('EG-ASN', 'aswan'),
      ('EG-AST', 'asyut'), ('EG-AST', 'assiut'), ('EG-AST', 'asiut'),
      ('EG-BNS', 'benisuef'), ('EG-BNS', 'banisuwayf'),
      ('EG-PTS', 'portsaid'), ('EG-JS', 'southsinai'), ('EG-DT', 'damietta'),
      ('EG-SHG', 'sohag'), ('EG-SHG', 'suhag'), ('EG-SIN', 'northsinai'),
      ('EG-KN', 'qena'), ('EG-KN', 'qina'),
      ('EG-KFS', 'kafrelsheikh'), ('EG-KFS', 'kafrashshaykh'),
      ('EG-MT', 'matrouh'), ('EG-MT', 'matruh')
    ) as names (code, latin)
    where key.latin <> '' and names.latin = key.latin limit 1)
  );
$fn$;

revoke all on function private.shop_governorate_code(text, text)
  from public, anon, authenticated;

create function public.admin_get_place_figures_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_gate text := private.admin_subscriber_gate();
begin
  if v_gate is distinct from 'ok' then
    raise exception '%', v_gate using errcode = '42501';
  end if;
  return (
    with places as (
      select
        nullif(pg_catalog.upper(pg_catalog.btrim(coalesce(shop.country_code, ''))), '') as country,
        case when pg_catalog.upper(pg_catalog.btrim(coalesce(shop.country_code, ''))) = 'EG'
          then private.shop_governorate_code(shop.governorate_code, shop.region_name)
        end as governorate
      from public.shops as shop
    ),
    egypt as (
      select gov.code, gov.name_ar, gov.display_order, pg_catalog.count(places.country) as shops
      from public.egypt_governorates as gov
      left join places on places.country = 'EG' and places.governorate = gov.code
      group by gov.code, gov.name_ar, gov.display_order
    ),
    countries as (
      select places.country, pg_catalog.count(*) as shops
      from places
      where places.country is not null and places.country <> 'EG'
      group by places.country
    )
    select pg_catalog.jsonb_build_object(
      'snapshot_at', pg_catalog.now(),
      'total', (select pg_catalog.count(*)::text from places),
      'egypt_total', (select pg_catalog.count(*)::text from places where places.country = 'EG'),
      'egypt', coalesce((
        select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'code', egypt.code, 'name_ar', egypt.name_ar, 'shops', egypt.shops::text)
          order by egypt.shops desc, egypt.display_order)
        from egypt where egypt.shops > 0), '[]'::jsonb),
      'egypt_unmatched', (select pg_catalog.count(*)::text from places
        where places.country = 'EG' and places.governorate is null),
      'countries', coalesce((
        select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'country_code', countries.country, 'shops', countries.shops::text)
          order by countries.shops desc, countries.country)
        from countries), '[]'::jsonb),
      'country_unknown', (select pg_catalog.count(*)::text from places where places.country is null)
    )
  );
end;
$fn$;

revoke all on function public.admin_get_place_figures_v1() from public, anon;
grant execute on function public.admin_get_place_figures_v1() to authenticated;

do $revoke_service$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'revoke all on function public.admin_set_subscription_dates_v1(uuid, timestamptz, timestamptz, text, uuid) from service_role';
    execute 'revoke all on function public.admin_get_subscriber_contact_v2(uuid) from service_role';
    execute 'revoke all on function public.admin_get_place_figures_v1() from service_role';
    execute 'revoke all on function private.shop_governorate_code(text, text) from service_role';
  end if;
end;
$revoke_service$;

notify pgrst, 'reload schema';

commit;
