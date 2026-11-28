-- A trader payment in another karat than the weight owed (ADR 0056 decision
-- 6) is counted as weight × karat on both sides. Weights are entered with two
-- decimals, so 116.67 g of 18 against 100.00 g owed in 21 overshoots by a
-- fraction of a hundredth of a gram that cannot be typed away, and 116.66 g
-- leaves a residue that cannot be paid exactly either. A payment that is
-- above what is owed by less than one hundredth of a gram in any karat
-- (10 mg × 24 = 240 units) therefore pays the whole weight owed; anything
-- more is still refused with `trader_weight_exceeded`.

begin;

do $patch$
declare
  v_def text;
  v_old text := E'  if v_paid_units > v_owed_units then\n';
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
    E'  -- Less than a hundredth of a gram above it is the rounding of a\n'
      || E'  -- conversion between karats, not an overpayment.\n'
      || E'  if v_paid_units >= v_owed_units + 240 then\n'
  );
end;
$patch$;

notify pgrst, 'reload schema';

commit;
