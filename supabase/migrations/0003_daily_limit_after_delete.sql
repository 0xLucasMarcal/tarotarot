-- Deleting today's daily reading must not free up a second free daily card.
-- readings_daily_unique_idx only sees existing rows, so remember the date of a
-- deleted daily on the profile. Clients cannot write this column: 0001 grants
-- authenticated column-level updates only.

alter table public.profiles add column deleted_daily_date date;

create function public.remember_deleted_daily()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- No-op during account deletion: the profile row is already gone.
  update public.profiles
    set deleted_daily_date = greatest(deleted_daily_date, old.local_date)
    where id = old.user_id;
  return null;
end;
$$;

create trigger readings_remember_deleted_daily
  after delete on public.readings
  for each row when (old.spread = 'daily' and old.status <> 'failed')
  execute function public.remember_deleted_daily();

-- unique_violation is what create_reading_reservation already maps to
-- daily_conflict. Runs after the insert so it sees a delete that the unique
-- index made it wait for.
create function public.reject_deleted_daily()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.profiles
             where id = new.user_id and deleted_daily_date = new.local_date) then
    raise unique_violation using message = 'daily reading already used';
  end if;
  return null;
end;
$$;

create trigger readings_reject_deleted_daily
  after insert on public.readings
  for each row when (new.spread = 'daily')
  execute function public.reject_deleted_daily();
