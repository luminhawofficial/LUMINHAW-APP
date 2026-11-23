begin;

select plan(6);

select is(
  public.hook_reject_unregistered_google_signup(
    '{"user":{"app_metadata":{"provider":"google","providers":["google"]}}}'::jsonb
  ) #>> '{error,message}',
  'This Google account is not registered in LUMINHAW. Please create an account first.',
  'new Google identities are rejected before user creation'
);

select is(
  public.hook_reject_unregistered_google_signup(
    '{"user":{"app_metadata":{"provider":"email","providers":["email","google"]}}}'::jsonb
  ) #>> '{error,message}',
  'This Google account is not registered in LUMINHAW. Please create an account first.',
  'Google identities are rejected even if the primary provider field differs'
);

select is(
  public.hook_reject_unregistered_google_signup(
    '{"user":{"app_metadata":{"provider":"email","providers":["email"]}}}'::jsonb
  ),
  '{}'::jsonb,
  'email registration is not blocked'
);

select is(
  public.hook_reject_unregistered_google_signup('{}'::jsonb)
    #>> '{error,message}',
  'Unable to verify the account provider.',
  'malformed hook payloads fail closed'
);

select ok(
  has_function_privilege(
    'supabase_auth_admin',
    'public.hook_reject_unregistered_google_signup(jsonb)',
    'EXECUTE'
  ),
  'Supabase Auth can execute the hook'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.hook_reject_unregistered_google_signup(jsonb)',
    'EXECUTE'
  ),
  'authenticated clients cannot call the hook function'
);

select * from finish();

rollback;
