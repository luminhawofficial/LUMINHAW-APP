create table public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique
    references auth.users (id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'processing', 'rejected')),
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users (id) on delete set null,
  rejection_reason text
    check (rejection_reason is null or length(rejection_reason) between 1 and 1000),
  check (
    (status in ('pending', 'processing') and reviewed_at is null)
    or (status = 'rejected' and reviewed_at is not null)
  )
);

create index account_deletion_requests_status_requested_idx
  on public.account_deletion_requests (status, requested_at);

alter table public.account_deletion_requests enable row level security;

revoke all on public.account_deletion_requests from public, anon, authenticated;
grant select on public.account_deletion_requests to authenticated;
grant all on public.account_deletion_requests to service_role;

create policy "Users read their own account deletion request"
  on public.account_deletion_requests
  for select to authenticated
  using (user_id = (select auth.uid()));

create function public.submit_account_deletion_request(p_user_id uuid)
returns table(request_id uuid, status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row public.account_deletion_requests%rowtype;
begin
  insert into public.account_deletion_requests (user_id)
  values (p_user_id)
  on conflict (user_id) do update
  set status = 'pending',
      requested_at = pg_catalog.clock_timestamp(),
      reviewed_at = null,
      reviewed_by = null,
      rejection_reason = null
  where public.account_deletion_requests.status = 'rejected'
  returning * into request_row;

  if not found then
    select * into request_row
    from public.account_deletion_requests
    where user_id = p_user_id
    for update;
  end if;

  if request_row.id is null then
    raise exception 'Could not create an account deletion request.';
  end if;

  return query select request_row.id, request_row.status;
end;
$$;

revoke all on function public.submit_account_deletion_request(uuid)
  from public, anon, authenticated;
grant execute on function public.submit_account_deletion_request(uuid)
  to service_role;
