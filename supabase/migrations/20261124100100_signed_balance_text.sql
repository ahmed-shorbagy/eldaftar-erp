-- The ledger read writes each balance twice: as an integer and as decimal
-- text. The text was built with `/` and `%`, which gives «-1234.-5» for
-- -123456. One helper now writes the sign once. A balance of zero or more
-- reads exactly as before.

begin;

create function private.signed_decimal_text(p_amount numeric, p_digits integer)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select case when p_amount < 0 then '-' else '' end
    || (pg_catalog.abs(p_amount)::bigint / unit.size)::text
    || '.'
    || pg_catalog.lpad(
         (pg_catalog.abs(p_amount)::bigint % unit.size)::text, p_digits, '0'
       )
  from (
    select case p_digits when 2 then 100::bigint else 1000::bigint end as size
  ) as unit;
$fn$;

revoke all on function private.signed_decimal_text(numeric, integer)
  from public, anon, authenticated;

do $patch$
declare
  v_def text;
  v_item record;
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef('public.get_daily_ledger()'::regprocedure),
    E'\r\n', E'\n'
  );
  for v_item in
    select * from (values
      (
        E'((coalesce(balance.amount, 0) / 100)::text || ''.''\n          || lpad((coalesce(balance.amount, 0) % 100)::text, 2, ''0''))',
        'private.signed_decimal_text(coalesce(balance.amount, 0), 2)'
      ),
      (
        E'((metal.amount / 1000)::text || ''.''\n          || lpad((metal.amount % 1000)::text, 3, ''0''))',
        'private.signed_decimal_text(metal.amount, 3)'
      ),
      (
        E'((scrap.amount / 1000)::text || ''.''\n          || lpad((scrap.amount % 1000)::text, 3, ''0''))',
        'private.signed_decimal_text(scrap.amount, 3)'
      )
    ) as item(old_text, new_text)
  loop
    if (pg_catalog.length(v_def)
        - pg_catalog.length(pg_catalog.replace(v_def, v_item.old_text, '')))
       / pg_catalog.length(v_item.old_text) <> 1 then
      raise exception 'balance_text_anchor %', v_item.new_text;
    end if;
    v_def := pg_catalog.replace(v_def, v_item.old_text, v_item.new_text);
  end loop;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';
commit;
