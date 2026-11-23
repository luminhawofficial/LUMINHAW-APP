alter table public.profiles
  add column if not exists oauth_registered_at timestamptz,
  add column if not exists google_identity_registered boolean not null default false;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_date_of_birth_past_check'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_date_of_birth_past_check
      check (date_of_birth is null or date_of_birth < current_date);
  end if;
end
$$;

alter table public.profiles
  drop constraint if exists profiles_phone_number_format_check;

drop trigger if exists validate_profile_phone_number
  on public.profiles;

create or replace function public.validate_profile_phone_number()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.phone_number is not null
      and new.phone_number !~ '^09[0-9]{9}$'
    then
      raise exception 'Please enter a valid 11-digit Philippine mobile number starting with 09.'
        using errcode = '23514';
    end if;
  elsif new.phone_number is distinct from old.phone_number
    and new.phone_number is not null
    and new.phone_number !~ '^09[0-9]{9}$'
  then
    raise exception 'Please enter a valid 11-digit Philippine mobile number starting with 09.'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

create trigger validate_profile_phone_number
  before insert or update of phone_number on public.profiles
  for each row
  execute function public.validate_profile_phone_number();

update public.profiles
set google_identity_registered = true,
    oauth_registered_at = coalesce(oauth_registered_at, created_at)
where id in (
  select distinct user_id
  from auth.identities
  where provider = 'google'
);
