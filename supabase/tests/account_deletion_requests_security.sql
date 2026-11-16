begin;

select plan(10);

select ok(
  (select relrowsecurity from pg_class
   where oid = 'public.account_deletion_requests'::regclass),
  'account deletion requests have RLS enabled'
);

select ok(
  exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'account_deletion_requests'
      and policyname = 'Users read their own account deletion request'
      and qual like '%auth.uid%'
  ),
  'users can read only their own request'
);

select ok(
  has_table_privilege(
    'authenticated',
    'public.account_deletion_requests',
    'SELECT'
  ),
  'authenticated users can check their request status'
);

select ok(
  not has_table_privilege(
    'authenticated',
    'public.account_deletion_requests',
    'INSERT'
  )
  and not has_table_privilege(
    'authenticated',
    'public.account_deletion_requests',
    'UPDATE'
  )
  and not has_table_privilege(
    'authenticated',
    'public.account_deletion_requests',
    'DELETE'
  ),
  'only trusted server functions can create or review requests'
);

select ok(
  has_table_privilege(
    'service_role',
    'public.account_deletion_requests',
    'ALL'
  ),
  'trusted server functions can manage deletion requests'
);

select ok(
  exists (
    select 1 from pg_indexes
    where schemaname = 'public'
      and tablename = 'account_deletion_requests'
      and indexdef like '%UNIQUE%'
      and indexdef like '%user_id%'
  ),
  'each account has at most one deletion request'
);

select ok(
  has_column('public', 'account_deletion_requests', 'rejection_reason'),
  'rejection reasons can be shown to the account owner'
);

select ok(
  not exists (
    select 1 from pg_constraint
    where conrelid = 'public.account_deletion_requests'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%rejection_reason is not null%'
  ),
  'rejection reasons are optional'
);

select ok(
  has_function_privilege(
    'service_role',
    'public.submit_account_deletion_request(uuid)',
    'EXECUTE'
  ),
  'only trusted functions can submit deletion requests'
);

select ok(
  not has_function_privilege(
    'authenticated',
    'public.submit_account_deletion_request(uuid)',
    'EXECUTE'
  ),
  'authenticated clients cannot bypass recent-authentication checks'
);

select * from finish();

rollback;
