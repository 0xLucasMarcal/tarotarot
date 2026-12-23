-- local_date follows profiles.timezone, which users can change. With an exact
-- match, deleting a daily dated tomorrow (in a zone further east) and switching
-- back left today unguarded: draw, delete, repeat. Reject any date up to the
-- latest deleted one.

create or replace function public.reject_deleted_daily()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from public.profiles
             where id = new.user_id and deleted_daily_date >= new.local_date) then
    raise unique_violation using message = 'daily reading already used';
  end if;
  return null;
end;
$$;
