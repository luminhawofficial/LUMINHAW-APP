create or replace function public.hook_reject_unregistered_google_signup(
  event jsonb
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  provider text;
  providers jsonb;
begin
  provider := event #>> '{user,app_metadata,provider}';
  providers := event #> '{user,app_metadata,providers}';

  if provider is null then
    return pg_catalog.jsonb_build_object(
      'error',
      pg_catalog.jsonb_build_object(
        'http_code', 400,
        'message', 'Unable to verify the account provider.'
      )
    );
  end if;

  if provider = 'google'
    or coalesce(providers, '[]'::jsonb) @> '["google"]'::jsonb
  then
    return pg_catalog.jsonb_build_object(
      'error',
      pg_catalog.jsonb_build_object(
        'http_code', 403,
        'message',
        'This Google account is not registered in LUMINHAW. Please create an account first.'
      )
    );
  end if;

  return '{}'::jsonb;
end;
$$;

grant usage on schema public to supabase_auth_admin;
grant execute
  on function public.hook_reject_unregistered_google_signup(jsonb)
  to supabase_auth_admin;
revoke execute
  on function public.hook_reject_unregistered_google_signup(jsonb)
  from public, anon, authenticated;
