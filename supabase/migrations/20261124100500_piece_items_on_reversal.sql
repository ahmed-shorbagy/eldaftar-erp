-- Owner feedback of 2026-11-24: an edited or deleted sale keeps bullion and
-- coins under their item.
--
-- A trade change reverses the original operation. The reversal of a sale put
-- the bars back as stock without an item, so the details behind the bullion
-- and coin cards drifted after an edit or a delete. Only for a request that
-- carries the signed-balances header.
--
-- A purchase needs no change here: its reversal takes the lots the purchase
-- created, and the server refuses to change a purchase whose stock was
-- already used (`trade_has_followups`).

begin;

do $patch$
declare
  v_def text;
  v_old text := E'          ''owned_available'', null, false, null, null, ''return'', ''return_mirror'');\n';
  v_new text := E'          ''owned_available'', null, false,\n'
    || E'          private.lot_piece_item(p_shop, v_line.category, ''bullion'', v_line.item_name,\n'
    || E'            v_line.milligrams, v_line.piece_count),\n'
    || E'          private.lot_piece_item(p_shop, v_line.category, ''coin'', v_line.item_name,\n'
    || E'            v_line.milligrams, v_line.piece_count),\n'
    || E'          ''return'', ''return_mirror'');\n';
begin
  v_def := pg_catalog.replace(
    pg_catalog.pg_get_functiondef(
      'private.apply_operation_lots_before_weight_rule(uuid, uuid)'::regprocedure
    ),
    E'\r\n', E'\n'
  );
  if (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def, v_old, '')))
      / pg_catalog.length(v_old) <> 1 then
    raise exception 'sale_reversal_anchor';
  end if;
  execute pg_catalog.replace(v_def, v_old, v_new);
end;
$patch$;

notify pgrst, 'reload schema';
commit;
