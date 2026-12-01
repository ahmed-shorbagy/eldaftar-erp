-- Owner feedback of 2026-11-30 (ADR 0057): «اسم العميل مش بيبان فوق الرقم،
-- يعني هو أول سطر المفروض يبان اسم العميل وتاني سطر الرقم بتاعه».
--
-- A customer captured from a sale kept his name only when it held an Arabic
-- letter. A name typed in Latin letters («Nour») was thrown away and the file
-- was named «عميل» followed by the phone number, so the card showed the
-- number twice and no name.
--
-- From here a customer name may be written in Arabic or Latin letters:
--   * the capture keeps the name as typed;
--   * a file still carrying the placeholder takes the name of the next sale
--     that has one;
--   * files already created with the placeholder take the name of the sale
--     that created them;
--   * creating and editing a file by hand accept the same names.
--
-- Builds released before this change refuse a customer whose name has no
-- Arabic letter and would fail to open «بيانات العملاء». A request that does
-- not declare it can read such a name (header `x-eldafttar-customer-names: 1`)
-- receives it as «عميل» followed by the name, which those builds accept.

begin;

create function private.customer_names_any_script()
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(
    (
      nullif(pg_catalog.current_setting('request.headers', true), '')::jsonb
        ->> 'x-eldafttar-customer-names'
    ) = '1',
    false
  );
$fn$;

create function private.customer_shown_name(p_name text)
returns text
language sql
stable
security definer
set search_path = ''
as $fn$
  select case
    when p_name ~ '[ء-ي]' or private.customer_names_any_script() then p_name
    else pg_catalog.left('عميل ' || p_name, 200)
  end;
$fn$;

-- True while the file still carries the name the capture gave it when the
-- sale had no usable name: «عميل» followed by the phone as it was typed.
create function private.customer_placeholder_name(
  p_shop uuid, p_customer uuid, p_name text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select exists (
    select 1
    from public.customer_phones as phone
    where phone.shop_id = p_shop
      and phone.customer_id = p_customer
      and p_name = 'عميل ' || phone.raw_number
  ) and exists (
    select 1
    from public.customer_events as created
    where created.shop_id = p_shop
      and created.customer_id = p_customer
      and created.event_type = 'created'
      and created.payload ->> 'source' = 'auto'
  );
$fn$;

revoke all on function private.customer_names_any_script()
  from public, anon, authenticated;
revoke all on function private.customer_shown_name(text)
  from public, anon, authenticated;
revoke all on function private.customer_placeholder_name(uuid, uuid, text)
  from public, anon, authenticated;

alter table public.customers
  drop constraint customers_name_check,
  add constraint customers_name_check check (
    pg_catalog.char_length(display_name) between 1 and 200
    and display_name = pg_catalog.btrim(display_name)
    and display_name ~ '[ء-يA-Za-z]'
  );

create or replace function private.customer_name(p_value jsonb)
returns text
language plpgsql
immutable
security invoker
set search_path = ''
as $fn$
declare
  v_text text;
begin
  v_text := private.customer_exact_text(p_value, 1, 200);
  if v_text !~ '[ء-يA-Za-z]' then
    raise exception 'invalid_name';
  end if;
  return v_text;
end;
$fn$;

do $patch_view$
declare
  v_def text;
  v_old text := $old$'display_name', p_customer.display_name,$old$;
  v_new text := $new$'display_name', private.customer_shown_name(p_customer.display_name),$new$;
  v_count integer;
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'private.customer_view(public.customers, text)'::regprocedure
    ),
    E'\r\n',
    E'\n'
  );
  if pg_catalog.strpos(v_def, 'customer_shown_name') > 0 then
    return;
  end if;
  v_count := (
    pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, ''))
  ) / pg_catalog.length(v_old);
  if v_count <> 1 then
    raise exception 'customer_view_name_anchor %', v_count;
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch_view$;

create or replace function private.customer_auto_capture(p_shop uuid, p_operation uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_kind text;
  v_actor uuid;
  v_payload jsonb;
  v_name text;
  v_raw text;
  v_phone text;
  v_name_ok boolean;
  v_customer public.customers%rowtype;
  v_matches integer;
  v_at timestamptz;
  v_actor_name text;
  v_placeholder text;
begin
  select operation.kind, operation.actor_user_id, detail.payload
    into v_kind, v_actor, v_payload
  from public.financial_operations as operation
  join public.financial_operation_details as detail
    on detail.shop_id = operation.shop_id
   and detail.operation_id = operation.id
  where operation.shop_id = p_shop and operation.id = p_operation;
  if v_kind is null or v_kind not in ('sale', 'purchase') then
    return;
  end if;
  if exists (
    select 1
    from public.customer_operation_links as link
    where link.shop_id = p_shop
      and link.operation_id = p_operation
      and link.status = 'active'
  ) then
    return;
  end if;

  v_name := pg_catalog.btrim(coalesce(v_payload ->> 'customer_name', ''));
  v_raw := pg_catalog.btrim(coalesce(v_payload ->> 'customer_phone', ''));
  v_phone := null;
  if v_raw <> '' then
    begin
      v_phone := private.customer_normalize_phone(v_raw);
    exception
      when others then
        v_phone := null;
    end;
  end if;
  v_name_ok := pg_catalog.char_length(v_name) between 1 and 200
    and v_name ~ '[ء-يA-Za-z]';
  if v_phone is null and not v_name_ok then
    return;
  end if;

  if v_phone is not null then
    select customer.* into v_customer
    from public.customer_phones as phone
    join public.customers as customer
      on customer.shop_id = phone.shop_id
     and customer.id = phone.customer_id
    where phone.shop_id = p_shop
      and phone.normalized_number = v_phone
    for update of customer;
    if found and v_customer.status = 'archived' then
      return;
    end if;
  else
    select count(*) into v_matches
    from public.customers as customer
    where customer.shop_id = p_shop
      and customer.status = 'active'
      and customer.display_name = v_name;
    if v_matches > 1 then
      return;
    end if;
    if v_matches = 1 then
      select customer.* into v_customer
      from public.customers as customer
      where customer.shop_id = p_shop
        and customer.status = 'active'
        and customer.display_name = v_name
      for update;
    end if;
  end if;

  v_at := pg_catalog.clock_timestamp();
  v_actor_name := private.customer_actor_name(p_shop);
  if v_customer.id is null then
    insert into public.customers (
      shop_id, status, record_version, display_name, is_vip,
      has_open_request, created_at, updated_at, created_by
    ) values (
      p_shop, 'active', 1,
      case when v_name_ok then v_name else 'عميل ' || v_raw end,
      false, false, v_at, v_at, v_actor
    )
    returning * into v_customer;
    if v_phone is not null then
      insert into public.customer_phones (
        shop_id, customer_id, raw_number, normalized_number, is_primary, created_at
      ) values (
        p_shop, v_customer.id, pg_catalog.left(v_raw, 32), v_phone, true, v_at
      );
    end if;
    perform private.customer_event(
      p_shop, v_customer.id, 'created', v_actor, v_actor_name, v_at,
      pg_catalog.jsonb_build_object(
        'source', 'auto',
        'operation_id', p_operation,
        'record_version', '1'
      )
    );
  elsif v_name_ok
    and v_customer.display_name is distinct from v_name
    and private.customer_placeholder_name(
      p_shop, v_customer.id, v_customer.display_name
    ) then
    -- The file was captured from a sale without a name. This sale has one.
    v_placeholder := v_customer.display_name;
    update public.customers
    set display_name = v_name,
        record_version = record_version + 1,
        updated_at = v_at
    where shop_id = p_shop and id = v_customer.id
    returning * into v_customer;
    perform private.customer_event(
      p_shop, v_customer.id, 'edited', v_actor, v_actor_name, v_at,
      pg_catalog.jsonb_build_object(
        'source', 'auto',
        'operation_id', p_operation,
        'display_name', v_name,
        'before', pg_catalog.jsonb_build_object('display_name', v_placeholder),
        'record_version', v_customer.record_version::text
      )
    );
  end if;

  insert into public.customer_operation_links (
    shop_id, customer_id, operation_id, status, linked_at, linked_by
  ) values (
    p_shop, v_customer.id, p_operation, 'active', v_at, v_actor
  );
  update public.customers
  set record_version = record_version + 1,
      updated_at = v_at
  where shop_id = p_shop and id = v_customer.id
  returning * into v_customer;
  perform private.customer_event(
    p_shop, v_customer.id, 'linked', v_actor, v_actor_name, v_at,
    pg_catalog.jsonb_build_object(
      'source', 'auto',
      'operation_id', p_operation,
      'operation_kind', v_kind,
      'record_version', v_customer.record_version::text
    )
  );
  perform private.bump_shop_sync(p_shop, 'customer');
end;
$fn$;

revoke all on function private.customer_auto_capture(uuid, uuid)
  from public, anon, authenticated;

-- Files already created with the placeholder take the name of the sale that
-- created them. The change is recorded in each file's history.
do $backfill$
declare
  v_row record;
  v_version bigint;
  v_at timestamptz := pg_catalog.clock_timestamp();
begin
  for v_row in
    select
      customer.shop_id,
      customer.id,
      customer.display_name as old_name,
      created.actor_user_id,
      created.actor_display_name,
      (created.payload ->> 'operation_id')::uuid as operation_id,
      pg_catalog.btrim(detail.payload ->> 'customer_name') as new_name
    from public.customers as customer
    join public.customer_events as created
      on created.shop_id = customer.shop_id
     and created.customer_id = customer.id
     and created.event_type = 'created'
     and created.payload ->> 'source' = 'auto'
    join public.financial_operation_details as detail
      on detail.shop_id = customer.shop_id
     and detail.operation_id = (created.payload ->> 'operation_id')::uuid
    where private.customer_placeholder_name(
        customer.shop_id, customer.id, customer.display_name
      )
      and pg_catalog.char_length(
        pg_catalog.btrim(coalesce(detail.payload ->> 'customer_name', ''))
      ) between 1 and 200
      and pg_catalog.btrim(detail.payload ->> 'customer_name') ~ '[ء-يA-Za-z]'
    for update of customer
  loop
    update public.customers
    set display_name = v_row.new_name,
        record_version = record_version + 1,
        updated_at = v_at
    where shop_id = v_row.shop_id and id = v_row.id
    returning record_version into v_version;
    perform private.customer_event(
      v_row.shop_id, v_row.id, 'edited',
      v_row.actor_user_id, v_row.actor_display_name, v_at,
      pg_catalog.jsonb_build_object(
        'source', 'auto',
        'operation_id', v_row.operation_id,
        'display_name', v_row.new_name,
        'before', pg_catalog.jsonb_build_object('display_name', v_row.old_name),
        'record_version', v_version::text
      )
    );
    perform private.bump_shop_sync(v_row.shop_id, 'customer');
  end loop;
end;
$backfill$;

notify pgrst, 'reload schema';
commit;
