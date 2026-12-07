-- ADR 0058 decision 19, follow-up found on development: an opening keeps no
-- payload in `financial_operation_details`, so its detail came out empty. Its
-- figures are read from the operation's own journal postings instead: the
-- stock and the scrap in grams, the cash in pounds.
--
-- Replaces only the opening branch of `private.audit_trail_detail_v1`,
-- added the same day and called only by `list_shop_audit_trail_v2`.

do $patch$
declare
  v_def text := pg_catalog.pg_get_functiondef(
    'private.audit_trail_detail_v1(uuid, text, uuid, jsonb)'::regprocedure);
  v_from integer := pg_catalog.strpos(v_def, '  when ''opening_balances_confirmed'' then');
  v_to integer := pg_catalog.strpos(v_def,
    '  when ''exchange_confirmed'', ''ledger_correction_confirmed'' then');
  v_branch text := $branch$  when 'opening_balances_confirmed' then
    v_text := private.audit_trail_grams((
      select sum(posting.amount)::text
      from public.journal_postings as posting
      join public.ledger_accounts as account
        on account.shop_id = posting.shop_id and account.id = posting.account_id
      where posting.shop_id = p_shop and posting.operation_id = p_operation
        and account.account_kind = 'saleable_metal'));
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'مخزون ' || v_text);
    end if;
    v_text := private.audit_trail_grams((
      select sum(posting.amount)::text
      from public.journal_postings as posting
      join public.ledger_accounts as account
        on account.shop_id = posting.shop_id and account.id = posting.account_id
      where posting.shop_id = p_shop and posting.operation_id = p_operation
        and account.account_kind = 'scrap_metal'));
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'كسر ' || v_text);
    end if;
    v_text := private.audit_trail_pounds((
      select sum(posting.amount)::text
      from public.journal_postings as posting
      join public.ledger_accounts as account
        on account.shop_id = posting.shop_id and account.id = posting.account_id
      where posting.shop_id = p_shop and posting.operation_id = p_operation
        and account.account_kind = 'cash_method'));
    if v_text is not null then
      v_parts := pg_catalog.array_append(v_parts, 'نقدية ' || v_text);
    end if;

$branch$;
begin
  if v_from = 0 or v_to = 0 or v_to < v_from
    or (pg_catalog.length(v_def) - pg_catalog.length(pg_catalog.replace(v_def,
      'when ''opening_balances_confirmed'' then', '')))
      / pg_catalog.length('when ''opening_balances_confirmed'' then') <> 1 then
    raise exception 'audit_trail_opening_detail: anchor not found once';
  end if;
  execute pg_catalog.substr(v_def, 1, v_from - 1) || v_branch
    || pg_catalog.substr(v_def, v_to);
end;
$patch$;
