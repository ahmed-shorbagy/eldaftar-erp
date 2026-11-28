-- The rounding bound of the previous migration was one hundredth of a gram
-- of 24 for every payment, which also let 100.01 g of 21 pay 100.00 g of 21.
-- The bound is now one hundredth of a gram in the smallest karat he is
-- paying with: a payment is above what is owed only when he could have typed
-- one hundredth of a gram less on some line and still paid everything.
-- 116.67 g of 18 still pays 100.00 g owed in 21; 100.01 g of 21 is refused.

begin;

do $patch$
declare
  v_def text;
  v_old text := E'  if v_paid_units >= v_owed_units + 240 then\n';
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'private.post_trader_payment(uuid, jsonb)'::regprocedure
    ),
    E'\r\n', E'\n'
  );
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'trader_payment_rounding_anchor';
  end if;
  execute pg_catalog.replace(
    v_def, v_old,
    E'  if v_paid_units > v_owed_units\n'
      || E'    and v_paid_units >= v_owed_units + 10 * coalesce((\n'
      || E'      select min((line.value ->> ''karat'')::integer)\n'
      || E'      from jsonb_array_elements(p_payload -> ''lines'') as line(value)\n'
      || E'    ), 0) then\n'
  );
end;
$patch$;

notify pgrst, 'reload schema';

commit;
