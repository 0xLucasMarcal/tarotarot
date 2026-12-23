-- Makes one App Store transaction and the credit ledger agree. The Edge
-- Functions pass Apple's current view of the transaction, so the same call
-- covers a purchase, a replay, a refund and a reversed refund, in any order.
--
-- shortcut: a lookup made just before a refund but applied just after it can
-- re-grant one pack until the next sync; compare Apple's signedDate if seen.

create function public.sync_purchase(
  p_user_id uuid,
  p_transaction_id text,
  p_original_transaction_id text,
  p_product_id text,
  p_environment text,
  p_credits integer,
  p_revoked_at timestamptz
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_balance integer;
  v_purchase public.purchases;
  v_net integer;
  v_entries integer;
  v_delta integer;
begin
  -- The row lock serializes concurrent syncs and spending for this user.
  select balance into v_balance from public.credit_balances
    where user_id = p_user_id for update;
  if not found then
    return jsonb_build_object('error', 'user_not_found'); -- account deleted
  end if;

  insert into public.purchases
    (user_id, product_id, transaction_id, original_transaction_id, environment, credits_granted)
  values
    (p_user_id, p_product_id, p_transaction_id, p_original_transaction_id, p_environment, p_credits)
  on conflict (transaction_id) do nothing;

  select * into v_purchase from public.purchases
    where transaction_id = p_transaction_id for update;
  if v_purchase.user_id <> p_user_id then
    return jsonb_build_object('error', 'transaction_bound_to_other_account');
  end if;

  select coalesce(sum(delta), 0), count(*) into v_net, v_entries
    from public.credit_ledger
    where user_id = p_user_id and reference_id = p_transaction_id
      and source in ('purchase', 'apple_refund');

  v_delta := case when p_revoked_at is null then v_purchase.credits_granted else 0 end - v_net;

  if v_delta <> 0 then
    v_balance := v_balance + v_delta; -- may go negative after a refund
    update public.credit_balances set balance = v_balance where user_id = p_user_id;
    insert into public.credit_ledger
      (user_id, delta, source, reference_id, idempotency_key, balance_after)
    values
      (p_user_id, v_delta,
       (case when v_delta > 0 then 'purchase' else 'apple_refund' end)::public.ledger_source,
       p_transaction_id,
       (case when v_delta > 0 then 'purchase:' else 'refund:' end) || p_transaction_id
         || case when v_entries < 2 then '' else ':' || v_entries end, -- reversed refunds
       v_balance);
  end if;

  update public.purchases
    set status = (case when p_revoked_at is null then 'verified' else 'refunded' end)::public.purchase_status,
        refunded_at = p_revoked_at
    where id = v_purchase.id;

  return jsonb_build_object('balance', v_balance, 'credits_granted', v_delta);
end;
$$;

revoke execute on function public.sync_purchase from public, anon, authenticated;
grant execute on function public.sync_purchase to service_role;
