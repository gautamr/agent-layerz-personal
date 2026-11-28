-- Cross-user row-level security test, as a template. Copy it next to your tests, replace the
-- names in the first block, and run it on a fresh connection to a throwaway or test database,
-- never a shared one: it writes rows and always rolls them back.
--   psql -X -v ON_ERROR_STOP=1 -f rls-cross-user-test.sql "$TEST_DATABASE_URL"
-- Run it as a role that is a member of the application role (SET ROLE needs that), usually
-- app_owner (the migration role) or a superuser of the throwaway database. Every check runs as the application
-- role, so the policies really apply, FORCE ROW LEVEL SECURITY included.
-- It raises an exception at the first broken guarantee. See references/rls-and-privileges.md,
-- "Testing". A refusal counts whether it is silent (0 rows), a policy error (42501) or a
-- column-privilege error (also 42501).

begin;

create temporary table rls_test_config on commit drop as
select
  'app'::text         as schema_name,   -- schema of the table under test
  'documents'::text   as table_name,    -- table under test
  'owner_id'::text    as owner_column,  -- column the policies compare with the context
  'app_runtime'::text as app_role,      -- the role the application connects as
  'app.user_id'::text as context_name,  -- the transaction-local setting the policies read
  gen_random_uuid()   as user_a,
  gen_random_uuid()   as user_b;
grant select on rls_test_config to public;

do $$
declare
  c record;
  t text;
  n bigint;
  refused boolean;
  -- Extra columns the table needs on INSERT, as ", col1, col2" and ", 'v1', 'v2'"; empty if none.
  extra_cols text := '';
  extra_vals text := '';
begin
  select * into c from rls_test_config;
  t := format('%I.%I', c.schema_name, c.table_name);
  execute format('set local role %I', c.app_role);

  -- 1. No context, never set on this connection (current_setting(..., true) is NULL): nothing is
  --    visible and nothing can be written. Needs a fresh connection with no role or database
  --    default for the setting.
  if current_setting(c.context_name, true) is not null then
    raise exception 'SETUP: % is already set on this connection; use a fresh connection', c.context_name;
  end if;
  execute format('select count(*) from %s', t) into n;
  if n <> 0 then raise exception 'FAIL 1: a never-set context sees % rows', n; end if;
  refused := false;
  begin
    execute format('insert into %s (%I%s) values ($1%s)', t, c.owner_column, extra_cols, extra_vals) using c.user_a;
  exception when insufficient_privilege or check_violation or invalid_text_representation then refused := true;
  end;
  if not refused then raise exception 'FAIL 2: a never-set context can insert a row'; end if;

  -- 2. User A inserts and sees their own row. This also seeds the row (as the application role,
  --    so it works under FORCE). If the application never inserts into this table, seed it as a
  --    superuser or BYPASSRLS role instead and drop this check.
  perform set_config(c.context_name, c.user_a::text, true);
  execute format('insert into %s (%I%s) values ($1%s)', t, c.owner_column, extra_cols, extra_vals) using c.user_a;
  execute format('select count(*) from %s where %I = $1', t, c.owner_column) into n using c.user_a;
  if n <> 1 then raise exception 'FAIL 3: the owner cannot see their own row (% rows)', n; end if;

  -- 3. User A cannot give the row to user B (WITH CHECK on UPDATE, or no UPDATE on the column).
  refused := false;
  begin
    execute format('update %s set %I = $2 where %I = $1', t, c.owner_column, c.owner_column) using c.user_a, c.user_b;
    get diagnostics n = row_count;
    refused := (n = 0);
  exception when insufficient_privilege or check_violation then refused := true;
  end;
  if not refused then raise exception 'FAIL 4: the owner can move their row to another user'; end if;

  -- 4. User B sees nothing of A's, and cannot change, delete or create rows in A's name.
  perform set_config(c.context_name, c.user_b::text, true);
  execute format('select count(*) from %s where %I = $1', t, c.owner_column) into n using c.user_a;
  if n <> 0 then raise exception 'FAIL 5: another user can read the row'; end if;
  refused := false;
  begin
    execute format('update %s set %I = %I where %I = $1', t, c.owner_column, c.owner_column, c.owner_column) using c.user_a;
    get diagnostics n = row_count;
    refused := (n = 0);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'FAIL 6: another user can update the row'; end if;
  refused := false;
  begin
    execute format('delete from %s where %I = $1', t, c.owner_column) using c.user_a;
    get diagnostics n = row_count;
    refused := (n = 0);
  exception when insufficient_privilege then refused := true;
  end;
  if not refused then raise exception 'FAIL 7: another user can delete the row'; end if;
  refused := false;
  begin
    execute format('insert into %s (%I%s) values ($1%s)', t, c.owner_column, extra_cols, extra_vals) using c.user_a;
  exception when insufficient_privilege or check_violation then refused := true;
  end;
  if not refused then raise exception 'FAIL 8: another user can insert a row owned by the first'; end if;

  -- 5. An empty context (what an expired transaction-local value reads as) sees and changes nothing.
  perform set_config(c.context_name, '', true);
  begin
    execute format('select count(*) from %s', t) into n;
  exception when invalid_text_representation then n := 0;   -- a strict cast also fails closed
  end;
  if n <> 0 then raise exception 'FAIL 9: an empty context sees % rows', n; end if;
  begin
    execute format('update %s set %I = %I', t, c.owner_column, c.owner_column);
    get diagnostics n = row_count;
  exception when insufficient_privilege or invalid_text_representation then n := 0;
  end;
  if n <> 0 then raise exception 'FAIL 10: an empty context can update % rows', n; end if;
  begin
    execute format('delete from %s', t);
    get diagnostics n = row_count;
  exception when insufficient_privilege or invalid_text_representation then n := 0;
  end;
  if n <> 0 then raise exception 'FAIL 11: an empty context can delete % rows', n; end if;

  execute 'reset role';
  raise notice 'PASS: % (no-context read and write refused; own row visible; ownership change refused; cross-user read, update, delete and insert refused; empty context sees and changes nothing)', t;
end $$;

rollback;
