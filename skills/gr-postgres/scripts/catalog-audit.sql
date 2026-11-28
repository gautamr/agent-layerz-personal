-- gr-postgres catalog audit. Read-only; run it through the read-only runner:
--   scripts/pg-readonly.sh -f scripts/catalog-audit.sql
-- Each query is one check and names itself in the first column. Rows are findings to judge,
-- not verdicts: read them with references/rls-and-privileges.md and the review checklist.
-- Every query skips system schemas and the schemas common managed platforms create for
-- themselves (the `ex` list at the top of each query). Add your platform's schemas there.
-- Queries read the catalogs only: no table data, no query text from other sessions.

-- 1. Tables and their row-level security. Tables without RLS sort first.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('pg_toast'), ('auth'), ('storage'), ('realtime'),
  ('_realtime'), ('extensions'), ('graphql'), ('graphql_public'), ('vault'), ('net'), ('pgsodium'), ('pgsodium_masks'),
  ('supabase_functions'), ('supabase_migrations'), ('cron'), ('pgbouncer'), ('topology'), ('tiger'), ('tiger_data'))
select 'rls_coverage' as check, n.nspname as schema, c.relname as "table", c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced, (select count(*) from pg_policy p where p.polrelid = c.oid) as policies,
       pg_get_userbyid(c.relowner) as owner
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('r', 'p') and n.nspname not in (select s from ex) and n.nspname not like 'pg_temp%'
order by c.relrowsecurity, policies, 2, 3;

-- 2. Policies, with flags for the usual mistakes:
--    to_public: the policy applies to every role.
--    context_not_fail_closed: reads a setting without NULLIF(..., ''), so an expired
--      transaction-local value ('') may compare true or raise instead of denying.
--    context_per_row: reads a setting outside a scalar subselect, so it runs once per row.
--    insert_without_check: an INSERT or ALL policy with no WITH CHECK on a permissive policy.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('auth'), ('storage'), ('realtime'), ('_realtime'),
  ('extensions'), ('graphql'), ('vault'), ('net'), ('supabase_functions'), ('cron'))
select 'policy' as check, p.schemaname as schema, p.tablename as "table", p.policyname as policy, p.cmd, p.permissive,
       array_to_string(p.roles, ',') as roles,
       ('public' = any (p.roles)) as to_public,
       (lower(coalesce(p.qual, '') || coalesce(p.with_check, '')) like '%current_setting(%'
        and lower(coalesce(p.qual, '') || coalesce(p.with_check, '')) not like '%nullif(current_setting(%') as context_not_fail_closed,
       (lower(coalesce(p.qual, '') || coalesce(p.with_check, '')) like '%current_setting(%'
        and lower(coalesce(p.qual, '') || coalesce(p.with_check, '')) not like '%select%current_setting(%') as context_per_row,
       (p.cmd in ('INSERT', 'ALL') and p.with_check is null and p.cmd = 'INSERT') as insert_without_check,
       p.qual as using_expr, p.with_check as check_expr
from pg_policies p
where p.schemaname not in (select s from ex)
order by 2, 3, 4;

-- 3. Table privileges held by roles other than the owner. grantee '-' is PUBLIC.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('pg_toast'), ('auth'), ('storage'), ('realtime'),
  ('_realtime'), ('extensions'), ('graphql'), ('graphql_public'), ('vault'), ('net'), ('pgsodium'), ('supabase_functions'),
  ('supabase_migrations'), ('cron'), ('pgbouncer'))
select 'table_privilege' as check, n.nspname as schema, c.relname as "table",
       case when a.grantee = 0 then '-' else pg_get_userbyid(a.grantee) end as grantee,
       string_agg(a.privilege_type, ',' order by a.privilege_type) as privileges
from pg_class c join pg_namespace n on n.oid = c.relnamespace
cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) a
where c.relkind in ('r', 'p', 'v', 'm') and n.nspname not in (select s from ex) and a.grantee <> c.relowner
group by 2, 3, 4
order by 2, 3, 4;

-- 4. Roles that can log in or skip security. Look for application roles that are superuser,
--    BYPASSRLS, or own the tables they serve (compare with the owners in check 1).
select 'role' as check, r.rolname as role, r.rolcanlogin as can_login, r.rolsuper as superuser,
       r.rolbypassrls as bypass_rls, r.rolcreaterole as create_role, r.rolcreatedb as create_db,
       (select string_agg(s, ', ') from pg_db_role_setting d, unnest(d.setconfig) s
         where d.setrole = r.oid and (s like '%timeout%' or s like '%read_only%' or s like 'search_path%')) as role_settings
from pg_roles r
where r.rolname !~ '^pg_'
order by r.rolsuper desc, r.rolbypassrls desc, r.rolname;

-- 5. SECURITY DEFINER functions: each must pin search_path, must not be executable by PUBLIC,
--    and must check its caller inside. pins_search_path false or public_execute true is a finding.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('auth'), ('storage'), ('realtime'), ('_realtime'),
  ('extensions'), ('graphql'), ('graphql_public'), ('vault'), ('net'), ('pgsodium'), ('supabase_functions'), ('cron'),
  ('pgbouncer'))
select 'security_definer' as check, n.nspname as schema, p.proname as function, pg_get_function_identity_arguments(p.oid) as args,
       pg_get_userbyid(p.proowner) as owner,
       coalesce((select s from unnest(p.proconfig) s where s like 'search_path=%'), '') as search_path,
       exists (select 1 from unnest(p.proconfig) s where s like 'search_path=%') as pins_search_path,
       exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
               where a.grantee = 0 and a.privilege_type = 'EXECUTE') as public_execute,
       (select string_agg(pg_get_userbyid(a.grantee), ',') from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
         where a.grantee <> 0 and a.privilege_type = 'EXECUTE') as execute_roles
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where p.prosecdef and n.nspname not in (select s from ex)
order by pins_search_path, public_execute desc, 2, 3;

-- 6. Views that run as their owner (no security_invoker), and materialized views, which never
--    apply the row-level security of the tables they read.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('auth'), ('storage'), ('realtime'), ('_realtime'),
  ('extensions'), ('graphql'), ('graphql_public'), ('vault'), ('net'), ('pgsodium'), ('pgsodium_masks'), ('cron'))
select 'view' as check, n.nspname as schema, c.relname as view,
       case c.relkind when 'm' then 'materialized' else 'view' end as kind,
       coalesce(array_to_string(c.reloptions, ','), '') as options,
       (c.relkind = 'v' and not coalesce('security_invoker=true' = any (c.reloptions), false)) as runs_as_owner
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('v', 'm') and n.nspname not in (select s from ex)
order by 2, 3;

-- 7. Default privileges: what future tables, sequences and functions will grant.
select 'default_privilege' as check, pg_get_userbyid(d.defaclrole) as for_role,
       coalesce(n.nspname, '(all schemas)') as schema,
       case d.defaclobjtype when 'r' then 'tables' when 'S' then 'sequences' when 'f' then 'functions'
            when 'T' then 'types' when 'n' then 'schemas' end as objects,
       array_to_string(d.defaclacl, ',') as acl
from pg_default_acl d left join pg_namespace n on n.oid = d.defaclnamespace
order by 2, 3, 4;

-- 8. Foreign keys with no index whose leading columns are the key's columns. Deletes and key
--    updates on the parent then scan the child.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('auth'), ('storage'), ('realtime'), ('_realtime'),
  ('extensions'), ('graphql'), ('vault'), ('net'), ('supabase_functions'), ('cron'))
select 'fk_without_index' as check, n.nspname as schema, c.conrelid::regclass::text as "table", c.conname as constraint_name,
       (select string_agg(a.attname, ',' order by k.ord) from unnest(c.conkey) with ordinality k(attnum, ord)
          join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.attnum) as columns
from pg_constraint c join pg_namespace n on n.oid = c.connamespace
where c.contype = 'f' and n.nspname not in (select s from ex)
  and not exists (
    select 1 from pg_index i
    where i.indrelid = c.conrelid
      and (string_to_array(i.indkey::text, ' ')::int2[])[1:cardinality(c.conkey)] @> c.conkey
      and (string_to_array(i.indkey::text, ' ')::int2[])[1:cardinality(c.conkey)] <@ c.conkey)
order by 2, 3, 4;

-- 9. Tables without a primary key.
with ex(s) as (values ('pg_catalog'), ('information_schema'), ('pg_toast'), ('auth'), ('storage'), ('realtime'),
  ('_realtime'), ('extensions'), ('graphql'), ('vault'), ('net'), ('pgsodium'), ('supabase_functions'), ('cron'))
select 'table_without_pk' as check, n.nspname as schema, c.relname as "table"
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('r', 'p') and n.nspname not in (select s from ex)
  and not exists (select 1 from pg_constraint k where k.conrelid = c.oid and k.contype = 'p')
order by 2, 3;

-- 10. Indexes never scanned since statistics were last reset (not unique, not a constraint).
--     Check the reset time and replicas before dropping any.
select 'unused_index' as check, s.schemaname as schema, s.relname as "table", s.indexrelname as index,
       pg_size_pretty(pg_relation_size(s.indexrelid)) as size, s.idx_scan as scans
from pg_stat_user_indexes s join pg_index i on i.indexrelid = s.indexrelid
where s.idx_scan = 0 and not i.indisunique and not i.indisprimary
  and not exists (select 1 from pg_constraint c where c.conindid = s.indexrelid)
order by pg_relation_size(s.indexrelid) desc;

-- 11. Duplicate indexes: same table, columns, operator classes, expressions and predicate.
select 'duplicate_index' as check, i.indrelid::regclass::text as "table",
       string_agg(i.indexrelid::regclass::text, ' = ' order by i.indexrelid::regclass::text) as indexes
from pg_index i join pg_class c on c.oid = i.indrelid join pg_namespace n on n.oid = c.relnamespace
where n.nspname not in ('pg_catalog', 'information_schema', 'pg_toast')
group by i.indrelid, i.indkey::text, i.indclass::text, coalesce(pg_get_expr(i.indexprs, i.indrelid), ''),
         coalesce(pg_get_expr(i.indpred, i.indrelid), '')
having count(*) > 1;

-- 12. Extensions and the schema each lives in.
select 'extension' as check, e.extname as extension, e.extversion as version, n.nspname as schema
from pg_extension e join pg_namespace n on n.oid = e.extnamespace
order by 2;

-- 13. Sessions by role and state, the oldest open transaction, and anything idle in a transaction.
--     No query text is read.
select 'sessions' as check, coalesce(a.usename, '(background)') as role, coalesce(a.state, '-') as state, count(*) as sessions,
       max(now() - a.xact_start) as oldest_transaction
from pg_stat_activity a
where a.pid <> pg_backend_pid()
group by 2, 3
order by oldest_transaction desc nulls last;

-- 14. Transaction ID age per database; plan a freeze well before 1 billion.
select 'xid_age' as check, d.datname as database, age(d.datfrozenxid) as xid_age,
       round(100.0 * age(d.datfrozenxid) / 2147483647, 1) as percent_of_limit
from pg_database d
order by 3 desc;
