-- Cross-user row-level security test, as a template. Copy it next to your tests, replace the
-- names in the first block, and run it against a throwaway or test database, never a shared
-- one: it writes rows and rolls them back. Run it as the table owner or the migration role;
-- each check switches to the application role with SET LOCAL ROLE, so policies really apply.
--   psql -X -v ON_ERROR_STOP=1 -f rls-cross-user-test.sql "$TEST_DATABASE_URL"
-- It raises an exception on the first failed guarantee and ends with ROLLBACK either way.
-- See references/rls-and-privileges.md, "Testing", for what each check proves.

begin;

create temporary table rls_test_config on commit drop as
select
  'app'::text         as schema_name,   -- schema of the table under test
  'documents'::text   as table_name,    -- table under test
  'owner_id'::text    as owner_column,  -- column the policies compare with the context
  'app_rw'::text      as app_role,      -- the role the application connects as
  'app.user_id'::text as context_name,  -- the transaction-local setting the policies read
  gen_random_uuid()   as user_a,
  gen_random_uuid()   as user_b;
grant select on rls_test_config to public;

do $$
declare
  c record;
  t text;
  n bigint;
  rejected boolean;
begin
  select * into c from rls_test_config;
  t := format('%I.%I', c.schema_name, c.table_name);

  -- Seed one row for user A as the owner, filling only the owner column. Extend this INSERT
  -- with any other NOT NULL columns your table needs.
  execute format('insert into %s (%I) values ($1)', t, c.owner_column) using c.user_a;

  -- 1. User A sees the row.
  execute format('set local role %I', c.app_role);
  perform set_config(c.context_name, c.user_a::text, true);
  execute format('select count(*) from %s where %I = $1', t, c.owner_column) into n using c.user_a;
  if n <> 1 then raise exception 'FAIL 1: the owner cannot see their own row (% rows)', n; end if;

  -- 2. User B sees nothing of A's, and cannot change or delete it (0 rows, no error).
  perform set_config(c.context_name, c.user_b::text, true);
  execute format('select count(*) from %s where %I = $1', t, c.owner_column) into n using c.user_a;
  if n <> 0 then raise exception 'FAIL 2: another user can read the row'; end if;
  execute format('update %s set %I = %I where %I = $1', t, c.owner_column, c.owner_column, c.owner_column) using c.user_a;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 3: another user can update the row'; end if;
  execute format('delete from %s where %I = $1', t, c.owner_column) using c.user_a;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 4: another user can delete the row'; end if;

  -- 3. User B cannot write a row in A's name (WITH CHECK).
  rejected := false;
  begin
    execute format('insert into %s (%I) values ($1)', t, c.owner_column) using c.user_a;
  exception when insufficient_privilege or check_violation then rejected := true;
  end;
  if not rejected then raise exception 'FAIL 5: another user can insert a row owned by the first'; end if;

  -- 4. No context at all (never set, and expired to an empty string) sees nothing.
  perform set_config(c.context_name, '', true);
  begin
    execute format('select count(*) from %s', t) into n;
  exception when invalid_text_representation then n := 0;  -- a strict cast also fails closed
  end;
  if n <> 0 then raise exception 'FAIL 6: an empty context sees % rows', n; end if;

  execute 'reset role';
  raise notice 'PASS: % (own row visible; cross-user read, update, delete and insert refused; empty context sees nothing)', t;
end $$;

rollback;
