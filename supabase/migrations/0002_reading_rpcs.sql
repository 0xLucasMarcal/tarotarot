-- M4 — Reading reservation / finalize / fail RPCs.
--
-- These are SECURITY DEFINER and callable only by `service_role` (the Edge
-- Function verifies the user JWT, then passes an explicit `p_user_id`). They
-- make the credit ledger and reading lifecycle server-authoritative and
-- exactly-once:
--   * reservation debits credits + inserts a pending reading atomically
--   * finalize marks completed + writes card interpretations (no second debit)
--   * fail marks failed + reverses the reservation exactly once

-- ---------------------------------------------------------------------------
-- create_reading_reservation
-- ---------------------------------------------------------------------------
create or replace function public.create_reading_reservation(
  p_user_id uuid,
  p_request_id uuid,
  p_spread public.reading_spread,
  p_question text,
  p_locale text,
  p_cost integer,
  p_source public.ledger_source,
  p_prompt_version text,
  p_model text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reading_id uuid := gen_random_uuid();
  v_local_date date;
  v_balance integer;
  v_existing public.readings;
begin
  -- Idempotency: a prior attempt with the same request_id resolves to it.
  select * into v_existing from public.readings
    where user_id = p_user_id and request_id = p_request_id;
  if found then
    return jsonb_build_object('replay', v_existing.status::text, 'reading_id', v_existing.id);
  end if;

  -- Local calendar date in the user's timezone (daily-card rule).
  select (now() at time zone coalesce(
      (select timezone from public.profiles where id = p_user_id), 'UTC'))::date
    into v_local_date;

  -- Insert the pending reading. The (user_id, request_id) unique constraint and
  -- the daily partial unique index both guard here.
  begin
    insert into public.readings
      (id, user_id, request_id, spread, question, locale, local_date, status,
       credits_charged, prompt_version, model)
    values
      (v_reading_id, p_user_id, p_request_id, p_spread, p_question, p_locale,
       v_local_date, 'pending', p_cost, p_prompt_version, p_model);
  exception when unique_violation then
    select * into v_existing from public.readings
      where user_id = p_user_id and request_id = p_request_id;
    if found then
      return jsonb_build_object('replay', v_existing.status::text, 'reading_id', v_existing.id);
    end if;
    return jsonb_build_object('replay', 'daily_conflict');
  end;

  -- Reserve credits (row lock serializes concurrent reservations).
  if p_cost > 0 then
    select balance into v_balance from public.credit_balances
      where user_id = p_user_id for update;
    if coalesce(v_balance, 0) < p_cost then
      delete from public.readings where id = v_reading_id;
      return jsonb_build_object('replay', 'insufficient_credits',
        'required', p_cost, 'balance', coalesce(v_balance, 0));
    end if;

    update public.credit_balances
      set balance = balance - p_cost, updated_at = now()
      where user_id = p_user_id;

    insert into public.credit_ledger
      (user_id, delta, source, reference_id, idempotency_key, balance_after, metadata)
    values
      (p_user_id, -p_cost, p_source, v_reading_id::text,
       'reading:' || v_reading_id::text || ':charge',
       v_balance - p_cost, '{}'::jsonb);

    v_balance := v_balance - p_cost;
  else
    select coalesce(balance, 0) into v_balance from public.credit_balances
      where user_id = p_user_id;
  end if;

  return jsonb_build_object('reading_id', v_reading_id, 'balance', v_balance);
end;
$$;

revoke execute on function public.create_reading_reservation from public;
grant execute on function public.create_reading_reservation to service_role;

-- ---------------------------------------------------------------------------
-- finalize_reading
-- ---------------------------------------------------------------------------
create or replace function public.finalize_reading(
  p_user_id uuid,
  p_reading_id uuid,
  p_title text,
  p_summary text,
  p_synthesis text,
  p_reflection_question text,
  p_closing text,
  p_cards jsonb,
  p_input_tokens integer,
  p_output_tokens integer,
  p_estimated_cost_usd numeric
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reading public.readings;
  v_card jsonb;
begin
  select * into v_reading from public.readings
    where id = p_reading_id and user_id = p_user_id for update;
  if not found then
    raise exception 'reading not found';
  end if;
  if v_reading.status <> 'pending' then
    return; -- already finalized or failed; idempotent no-op
  end if;

  update public.readings
    set status = 'completed',
        title = p_title,
        summary = p_summary,
        synthesis = p_synthesis,
        reflection_question = p_reflection_question,
        closing = p_closing,
        input_tokens = p_input_tokens,
        output_tokens = p_output_tokens,
        estimated_cost_usd = p_estimated_cost_usd,
        completed_at = now()
    where id = p_reading_id;

  for v_card in select * from jsonb_array_elements(p_cards) loop
    insert into public.reading_cards
      (reading_id, position, position_label, card_id, orientation, interpretation)
    values
      (p_reading_id,
       (v_card->>'position')::smallint,
       v_card->>'position_label',
       v_card->>'card_id',
       (v_card->>'orientation')::public.card_orientation,
       v_card->>'interpretation');
  end loop;
end;
$$;

revoke execute on function public.finalize_reading from public;
grant execute on function public.finalize_reading to service_role;

-- ---------------------------------------------------------------------------
-- fail_reading
-- ---------------------------------------------------------------------------
create or replace function public.fail_reading(
  p_user_id uuid,
  p_reading_id uuid,
  p_error_code text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reading public.readings;
  v_balance integer;
begin
  select * into v_reading from public.readings
    where id = p_reading_id and user_id = p_user_id for update;
  if not found then
    raise exception 'reading not found';
  end if;
  if v_reading.status <> 'pending' then
    return; -- idempotent
  end if;

  update public.readings
    set status = 'failed', error_code = p_error_code, failed_at = now()
    where id = p_reading_id;

  if v_reading.credits_charged > 0 then
    select balance into v_balance from public.credit_balances
      where user_id = p_user_id for update;
    update public.credit_balances
      set balance = balance + v_reading.credits_charged, updated_at = now()
      where user_id = p_user_id;
    insert into public.credit_ledger
      (user_id, delta, source, reference_id, idempotency_key, balance_after, metadata)
    values
      (p_user_id, v_reading.credits_charged, 'failed_refund',
       p_reading_id::text, 'reading:' || p_reading_id::text || ':refund',
       v_balance + v_reading.credits_charged, '{}'::jsonb)
    on conflict (user_id, idempotency_key) do nothing;
  end if;
end;
$$;

revoke execute on function public.fail_reading from public;
grant execute on function public.fail_reading to service_role;
