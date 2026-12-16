-- ============================================================================
-- Tarot iOS App — Supabase initial schema (M0 draft)
-- ----------------------------------------------------------------------------
-- Creates the core data model, constraints, indexes, Row Level Security and the
-- new-user trigger (welcome bonus + referral code). Ledger/reading RPCs,
-- rate-limit helpers and prompt seeding arrive in later migrations
-- (0002_functions.sql, 0003_seed_prompts.sql, 0004_rate_limits.sql).
--
-- Roles & access model:
--   * authenticated  — reads/updates their own rows only (RLS + column grants)
--   * anon           — no table access (no unauthenticated reads in V1)
--   * service_role   — bypasses RLS, used by Edge Functions (server-only)
-- ============================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Enumerated types
-- ---------------------------------------------------------------------------

create type public.reading_spread as enum ('daily', 'one_card', 'three_card');
create type public.card_orientation as enum ('upright', 'reversed');
create type public.reading_status as enum ('pending', 'completed', 'failed');
create type public.ledger_source as enum (
  'welcome_bonus',
  'purchase',
  'one_card_read',
  'three_card_read',
  'referral_reward',
  'failed_refund',
  'apple_refund',
  'admin_adjustment'
);
create type public.purchase_status as enum ('verified', 'refunded', 'rejected');
create type public.referral_status as enum ('pending', 'qualified', 'rewarded', 'rejected', 'revoked');

-- ---------------------------------------------------------------------------
-- Users & profile
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  locale text not null default 'en' check (locale in ('en', 'pt-BR')),
  timezone text not null default 'UTC',
  reversals_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.credit_balances (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  balance integer not null default 0,
  updated_at timestamptz not null default now()
);

-- Append-only source of truth for credits. balance may go negative after an
-- apple_refund/admin_adjustment; spending checks balance >= cost at reservation.
create table public.credit_ledger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  delta integer not null check (delta <> 0),
  source public.ledger_source not null,
  reference_id text,
  idempotency_key text not null,
  balance_after integer,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);

-- ---------------------------------------------------------------------------
-- Readings
-- ---------------------------------------------------------------------------

create table public.readings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  request_id uuid not null,
  spread public.reading_spread not null,
  question text check (char_length(question) <= 500),
  locale text not null default 'en' check (locale in ('en', 'pt-BR')),
  -- Local calendar date (in profiles.timezone) used to enforce one free daily
  -- card per day. Computed by the backend at reservation time.
  local_date date not null default current_date,
  status public.reading_status not null default 'pending',
  prompt_version text,
  model text,
  title text,
  summary text,
  synthesis text,
  reflection_question text,
  closing text,
  credits_charged integer not null default 0 check (credits_charged >= 0),
  ledger_entry_id uuid references public.credit_ledger (id) on delete set null,
  error_code text,
  input_tokens integer,
  output_tokens integer,
  estimated_cost_usd numeric(10, 6),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  failed_at timestamptz,
  unique (user_id, request_id)
);

create table public.reading_cards (
  id uuid primary key default gen_random_uuid(),
  reading_id uuid not null references public.readings (id) on delete cascade,
  position smallint not null check (position between 0 and 2),
  position_label text not null,
  card_id text not null check (card_id ~ '^[a-z0-9-]+$'),
  orientation public.card_orientation not null,
  interpretation text,
  unique (reading_id, position)
);

-- ---------------------------------------------------------------------------
-- Purchases
-- ---------------------------------------------------------------------------

create table public.purchases (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  product_id text not null,
  transaction_id text not null unique,
  original_transaction_id text not null,
  environment text not null check (environment in ('Sandbox', 'Production')),
  status public.purchase_status not null default 'verified',
  credits_granted integer not null check (credits_granted > 0),
  verified_at timestamptz not null default now(),
  refunded_at timestamptz,
  raw_data jsonb not null default '{}'::jsonb
);

-- ---------------------------------------------------------------------------
-- Push notifications
-- ---------------------------------------------------------------------------

create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  token text not null unique,
  device_id text not null,
  environment text not null default 'sandbox' check (environment in ('sandbox', 'production')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

create table public.notification_preferences (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  notifications_authorized boolean not null default false,
  daily_card_enabled boolean not null default false,
  reading_reminder_enabled boolean not null default false,
  referral_rewards_enabled boolean not null default true,
  marketing_enabled boolean not null default false,
  preferred_hour smallint not null default 9 check (preferred_hour between 0 and 23),
  preferred_daypart text not null default 'morning' check (preferred_daypart in ('morning', 'afternoon', 'evening')),
  updated_at timestamptz not null default now()
);

create table public.notification_log (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  category text not null check (category in ('daily_card', 'reading_reminder', 'referral_reward', 'marketing')),
  dedupe_key text not null unique,
  status text not null default 'sent' check (status in ('sent', 'failed')),
  error text,
  sent_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Referrals
-- ---------------------------------------------------------------------------

create table public.referral_codes (
  code text primary key,
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_user_id uuid not null references public.profiles (id) on delete cascade,
  referred_user_id uuid not null unique references public.profiles (id) on delete cascade,
  code text not null,
  status public.referral_status not null default 'pending',
  rejection_reason text,
  risk_signals jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  qualified_at timestamptz,
  rewarded_at timestamptz,
  reward_ledger_entry_id uuid references public.credit_ledger (id) on delete set null,
  constraint referrals_no_self_referral check (referrer_user_id <> referred_user_id)
);

-- ---------------------------------------------------------------------------
-- Apple credentials (Sign in with Apple token revocation on account deletion)
-- ---------------------------------------------------------------------------

create table public.apple_credentials (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  refresh_token text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Prompts & audit
-- ---------------------------------------------------------------------------

create table public.prompt_versions (
  id text primary key,
  kind text not null check (kind in ('reading', 'safety')),
  content text not null,
  schema_version smallint not null default 1,
  active boolean not null default false,
  rollout_percentage smallint not null default 0 check (rollout_percentage between 0 and 100),
  model text,
  notes text,
  created_at timestamptz not null default now()
);

create table public.audit_events (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles (id) on delete set null,
  actor text not null check (actor in ('user', 'system', 'admin', 'apple')),
  event_type text not null,
  entity_type text,
  entity_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Indexes
-- ---------------------------------------------------------------------------

create index credit_ledger_user_created_idx on public.credit_ledger (user_id, created_at desc);
create index readings_user_created_idx on public.readings (user_id, created_at desc);
create index purchases_user_verified_idx on public.purchases (user_id, verified_at desc);
create index referrals_referrer_status_idx on public.referrals (referrer_user_id, status, rewarded_at);
create index device_tokens_user_active_idx on public.device_tokens (user_id) where is_active;
create index audit_events_user_created_idx on public.audit_events (user_id, created_at desc);

-- One non-failed daily reading per user per local calendar day.
create unique index readings_daily_unique_idx
  on public.readings (user_id, local_date)
  where spread = 'daily' and status <> 'failed';

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

create trigger credit_balances_set_updated_at
  before update on public.credit_balances
  for each row execute function public.set_updated_at();

create trigger notification_preferences_set_updated_at
  before update on public.notification_preferences
  for each row execute function public.set_updated_at();

create trigger apple_credentials_set_updated_at
  before update on public.apple_credentials
  for each row execute function public.set_updated_at();

-- 6-char referral code using an unambiguous alphabet (no 0/O/1/I).
create or replace function public.generate_referral_code()
returns text
language plpgsql
volatile
as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  result text := '';
  i integer;
begin
  for i in 1..6 loop
    result := result || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
  end loop;
  return result;
end;
$$;

-- Runs on every new auth.users row (Sign in with Apple): profile, welcome
-- bonus (+2 credits), default notification preferences and a referral code.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
  v_locale text;
  v_code text;
begin
  v_name := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name',
                                  new.raw_user_meta_data ->> 'name', '')), '');
  v_locale := case when new.raw_user_meta_data ->> 'locale' = 'pt-BR' then 'pt-BR' else 'en' end;

  insert into public.profiles (id, display_name, locale)
  values (new.id, v_name, v_locale);

  insert into public.credit_balances (user_id, balance)
  values (new.id, 2);

  insert into public.credit_ledger (user_id, delta, source, reference_id, idempotency_key, balance_after, metadata)
  values (new.id, 2, 'welcome_bonus', new.id::text, 'welcome:' || new.id::text, 2, '{"reason":"new_account"}'::jsonb);

  insert into public.notification_preferences (user_id)
  values (new.id);

  loop
    v_code := public.generate_referral_code();
    begin
      insert into public.referral_codes (code, user_id) values (v_code, new.id);
      exit;
    exception when unique_violation then
      null; -- rare collision, retry with a fresh code
    end;
  end loop;

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.credit_balances enable row level security;
alter table public.credit_ledger enable row level security;
alter table public.readings enable row level security;
alter table public.reading_cards enable row level security;
alter table public.purchases enable row level security;
alter table public.device_tokens enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.notification_log enable row level security;
alter table public.referral_codes enable row level security;
alter table public.referrals enable row level security;
alter table public.apple_credentials enable row level security;
alter table public.prompt_versions enable row level security;
alter table public.audit_events enable row level security;

-- profiles
create policy profiles_select_own on public.profiles
  for select using (auth.uid() = id);
create policy profiles_update_own on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

-- credit_balances (read-only to users)
create policy credit_balances_select_own on public.credit_balances
  for select using (auth.uid() = user_id);

-- credit_ledger (read-only to users)
create policy credit_ledger_select_own on public.credit_ledger
  for select using (auth.uid() = user_id);

-- readings (users read/delete their own; writes via Edge Functions/service role)
create policy readings_select_own on public.readings
  for select using (auth.uid() = user_id);
create policy readings_delete_own on public.readings
  for delete using (auth.uid() = user_id);

-- reading_cards (visible only through an owned reading)
create policy reading_cards_select_own on public.reading_cards
  for select using (
    exists (
      select 1 from public.readings r
      where r.id = reading_id and r.user_id = auth.uid()
    )
  );

-- purchases (read-only to users)
create policy purchases_select_own on public.purchases
  for select using (auth.uid() = user_id);

-- device_tokens (read/delete own; writes via register-device/service role)
create policy device_tokens_select_own on public.device_tokens
  for select using (auth.uid() = user_id);
create policy device_tokens_delete_own on public.device_tokens
  for delete using (auth.uid() = user_id);

-- notification_preferences (read/update own)
create policy notification_preferences_select_own on public.notification_preferences
  for select using (auth.uid() = user_id);
create policy notification_preferences_update_own on public.notification_preferences
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- referral_codes (read own)
create policy referral_codes_select_own on public.referral_codes
  for select using (auth.uid() = user_id);

-- referrals (visible to both parties; no direct mutations)
create policy referrals_select_involved on public.referrals
  for select using (auth.uid() = referrer_user_id or auth.uid() = referred_user_id);

-- apple_credentials, prompt_versions, audit_events, notification_log:
-- no policies (deny to anon/authenticated; service_role bypasses RLS).

-- ---------------------------------------------------------------------------
-- Grants (least privilege)
-- ---------------------------------------------------------------------------

grant usage on schema public to anon, authenticated;

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

grant select on table public.profiles, public.credit_balances, public.credit_ledger,
  public.readings, public.reading_cards, public.purchases, public.device_tokens,
  public.notification_preferences, public.referral_codes, public.referrals
  to authenticated;

grant update (display_name, locale, timezone, reversals_enabled)
  on table public.profiles to authenticated;

grant update (notifications_authorized, daily_card_enabled, reading_reminder_enabled,
  referral_rewards_enabled, marketing_enabled, preferred_hour, preferred_daypart)
  on table public.notification_preferences to authenticated;

grant delete on table public.readings, public.device_tokens to authenticated;
