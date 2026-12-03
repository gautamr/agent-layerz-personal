#!/usr/bin/env bash
# Tests skills/gr-postgres/scripts/pg-readonly.sh.
#   bash tests/pg-readonly.test.sh
# Without a database it checks the text layer: every refused statement stops before psql
# connects (exit 2), and no refusal echoes the query. With GR_PG_TEST_URL set to a throwaway
# database as a superuser, it also checks the role layer and the transaction layer: a privileged
# role is refused, a read-only review role works, writes the text layer cannot see are rejected,
# and no row changes. Never point GR_PG_TEST_URL at a database you care about: the test creates
# and drops a table and a role.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
r="$here/skills/gr-postgres/scripts/pg-readonly.sh"
pass=0 fail=0
ok()  { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }
expect() { local what=$1; shift; if "$@"; then ok; else bad "$what"; fi; }
check() { # want-exit description args...
  local want=$1 what=$2 rc; shift 2
  env -u GR_PG_URL PGHOST=/nonexistent PGCONNECT_TIMEOUT=1 bash "$r" "$@" >/dev/null 2>&1; rc=$?
  if [ "$rc" = "$want" ]; then ok; else bad "want=$want got=$rc $what"; fi
}
command -v psql >/dev/null 2>&1 || { echo "pg-readonly: skipped, psql is not installed"; exit 0; }

# Text layer: refused before any connection.
for q in "insert into t values (1)" "update t set x = 0" "delete from t" "merge into t using s on true when matched then delete" \
  "commit" "select 1; commit; insert into t values (1)" "rollback" "begin" "begin read write" "set transaction read write" \
  "reset all" "do \$\$ begin end \$\$" "call p()" "copy t to program 'id'" "vacuum t" "analyze t" "lock t" \
  "create table x (a int)" "drop table t" "alter table t add column y int" "truncate t" "grant select on t to public" \
  "/* hidden */ update t set x = 0" "-- comment
delete from t" "select set_config('transaction_read_only', 'off', true)" "select pg_terminate_backend(1)" \
  "select pg_cancel_backend(1)" "select pg_reload_conf()" "select pg_sleep(100)" "select setval('s', 1)" \
  "select nextval('s')" "select pg_advisory_lock(1)" "select pg_try_advisory_lock(1)" "select pg_read_file('/etc/passwd')" \
  "select pg_notify('c', 'x')" "select pg_create_logical_replication_slot('s', 'test_decoding')" \
  "select * from pg_logical_slot_get_changes('s', null, null)" "select pg_promote()" "select pg_file_write('f', 'x', false)" \
  "select query_to_xml('delete from t', true, true, '')" "select http_get('https://example.invalid')" \
  "select U&\"set!005fconfig\" UESCAPE '!'('a', 'b', true)" "select txid_current()" \
  "select * from ts_stat('select set_con' || 'fig(1)')" "select ts_rewrite('a'::tsquery, 'select 1')" "select * from crosstab('select 1')" \
  'select 1 \! id' '\! id' 'select 1 \g /tmp/out' "   "; do
  check 2 "refuses: $q" -c "$q"
done
# The escape found in review: a comment marker inside a string hid the rest from the old check.
check 2 "string with -- then commit" -c "select '--'; commit; set default_transaction_read_only = off; insert into t values (1);"
check 2 "string with /* then commit" -c "select '/*'; commit; select '*/'"
check 2 "dollar-quoted -- then commit" -c "select \$\$--\$\$; commit; insert into t values (1)"
check 2 "multi-line comment trick" -c "select 1 /*
--*/; commit; insert into t values (1)"
check 2 "no arguments"
check 2 "unreadable file" -f /nonexistent/x.sql
# -f takes .sql files only, and a refusal never echoes the file's content.
tmp=$(mktemp -d); printf 'DATABASE_URL=postgresql://user:SECRET-PASSWORD@host/db\n' > "$tmp/x.env"
cp "$tmp/x.env" "$tmp/x.sql"
check 2 "a .env file" -f "$tmp/x.env"
out=$(env -u GR_PG_URL PGHOST=/nonexistent bash "$r" -f "$tmp/x.sql" 2>&1)
case "$out" in *SECRET*|*secret*|*DATABASE_URL*) bad "a refusal echoed file content: $out" ;; *) ok ;; esac
out=$(env -u GR_PG_URL PGHOST=/nonexistent bash "$r" -c "insert into secret_table values ('SECRET-VALUE')" 2>&1)
case "$out" in *SECRET*) bad "a refusal echoed the query: $out" ;; *) ok ;; esac
rm -rf "$tmp"
# Settings and connection strings.
for t in 0 0s 0ms 301s 10min abc -5s; do
  env -u GR_PG_URL PGHOST=/nonexistent GR_PG_STATEMENT_TIMEOUT="$t" bash "$r" -c "select 1" >/dev/null 2>&1
  rc=$?; expect "statement timeout $t was accepted" [ "$rc" = 2 ]
done
for u in "not-a-url" "mysql://u:p@h/db" "postgresql://u:p@h:notaport/db" "postgresql://u:p@h/db?options=-cdefault_transaction_read_only%3Doff" "postgresql:///db"; do
  out=$(GR_PG_URL="$u" bash "$r" -c "select 1" 2>&1); rc=$?
  expect "bad URL accepted ($rc): $u" [ "$rc" = 2 ]
  case "$out" in *"u:p"*|*notaport*) bad "URL text was printed: $out" ;; esac
done
# Allowed statements get past the text layer and fail only at connection.
for q in "select 1" "with a as (select 1) select * from a" "explain select 1" "show server_version" "values (1)" "table pg_class"; do
  out=$(env -u GR_PG_URL PGHOST=/nonexistent PGCONNECT_TIMEOUT=1 bash "$r" -c "$q" 2>&1)
  case "$out" in *"is refused"*|*"refused:"*|*"are refused"*) bad "refused an allowed statement: $q | $out" ;; *) ok ;; esac
done

# Role and transaction layers, only against a throwaway database.
if [ -n "${GR_PG_TEST_URL:-}" ]; then
  psql -X -q "$GR_PG_TEST_URL" -v ON_ERROR_STOP=1 -c "
    drop table if exists pg_readonly_probe; create table pg_readonly_probe (x int); insert into pg_readonly_probe values (1);
    create or replace function pg_readonly_probe_w() returns int language sql as 'insert into pg_readonly_probe values (9) returning 1';
    do \$\$ begin if not exists (select from pg_roles where rolname = 'readonly_probe_reviewer') then
      create role readonly_probe_reviewer login password 'reviewer'; end if; end \$\$;
    grant select on pg_readonly_probe to readonly_probe_reviewer;
    grant execute on function pg_readonly_probe_w() to readonly_probe_reviewer;
    revoke create on schema public from readonly_probe_reviewer;" >/dev/null 2>&1
  rv=$(python3 -I -c 'import sys, urllib.parse as u; p = u.urlsplit(sys.argv[1]); print(u.urlunsplit((p.scheme, "readonly_probe_reviewer:reviewer@%s:%s" % (p.hostname, p.port or 5432), p.path, p.query, "")))' "$GR_PG_TEST_URL")
  db() { local want=$1 url=$2 q=$3 rc; GR_PG_URL="$url" bash "$r" -c "$q" >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok; else bad "db want=$want got=$rc $q"; fi; }
  db 2 "$GR_PG_TEST_URL" "select 1"   # superuser: refused by the role check
  out=$(GR_PG_URL="$GR_PG_TEST_URL" bash "$r" -c "select 1" 2>&1)
  case "$out" in *superuser*) ok ;; *) bad "superuser refusal did not say why: $out" ;; esac
  db 0 "$rv" "select count(*) from pg_readonly_probe"
  # The bundled audit passes the text layer and runs as the review role.
  GR_PG_URL="$rv" bash "$r" -f "$here/skills/gr-postgres/scripts/catalog-audit.sql" >/dev/null 2>&1
  rc=$?; expect "catalog-audit.sql does not run through the runner as the review role" [ "$rc" = 0 ]
  db 0 "$rv" "explain (analyze) select * from pg_readonly_probe"
  db 3 "$rv" "with w as (insert into pg_readonly_probe values (2) returning 1) select * from w"
  db 3 "$rv" "explain analyze delete from pg_readonly_probe"
  db 3 "$rv" "select pg_readonly_probe_w()"
  GR_PG_STATEMENT_TIMEOUT=1s db 3 "$rv" "select count(*) from generate_series(1, 1e10)"
  n=$(GR_PG_URL="$rv" GR_PG_MAX_OUTPUT=100 bash "$r" -c "select repeat('x', 100000)" 2>/dev/null | wc -c | tr -d ' ')
  expect "output was not capped: $n bytes" [ "$n" -le 100 ]
  GR_PG_URL="$rv" GR_PG_MAX_OUTPUT=100 bash "$r" -c "select repeat('x', 1000)" >/dev/null 2>&1
  rc=$?; expect "truncated output did not exit 4" [ "$rc" = 4 ]
  err=$(GR_PG_URL="$rv" GR_PG_MAX_OUTPUT=100 bash "$r" -c "select repeat('x', 1000)" 2>&1 >/dev/null)
  case "$err" in *truncated*) ok ;; *) bad "truncation was not reported: $err" ;; esac
  GR_PG_URL="$rv" GR_PG_MAX_OUTPUT=100000 bash "$r" -c "select 1" >/dev/null 2>&1
  rc=$?; expect "small output did not exit 0" [ "$rc" = 0 ]
  # A role that can write is refused, even without superuser: table and column grants.
  psql -X -q "$GR_PG_TEST_URL" -c "grant insert on pg_readonly_probe to readonly_probe_reviewer" >/dev/null
  db 2 "$rv" "select 1"
  psql -X -q "$GR_PG_TEST_URL" -c "revoke insert on pg_readonly_probe from readonly_probe_reviewer; grant update (x) on pg_readonly_probe to readonly_probe_reviewer" >/dev/null
  db 2 "$rv" "select 1"
  psql -X -q "$GR_PG_TEST_URL" -c "revoke update (x) on pg_readonly_probe from readonly_probe_reviewer" >/dev/null
  # A role that could SET ROLE into a privileged one is refused, even through NOINHERIT.
  psql -X -q "$GR_PG_TEST_URL" -c "drop role if exists readonly_probe_bypass; create role readonly_probe_bypass nologin bypassrls; grant readonly_probe_bypass to readonly_probe_reviewer with inherit false" >/dev/null 2>&1 \
    || psql -X -q "$GR_PG_TEST_URL" -c "drop role if exists readonly_probe_bypass; create role readonly_probe_bypass nologin bypassrls; alter role readonly_probe_reviewer noinherit; grant readonly_probe_bypass to readonly_probe_reviewer" >/dev/null
  db 2 "$rv" "select 1"
  psql -X -q "$GR_PG_TEST_URL" -c "revoke readonly_probe_bypass from readonly_probe_reviewer; drop role readonly_probe_bypass; alter role readonly_probe_reviewer inherit" >/dev/null
  db 0 "$rv" "select 1"
  # The override is for throwaway databases and works only from the environment.
  GR_PG_ALLOW_PRIVILEGED=1 db 0 "$GR_PG_TEST_URL" "select 1"
  GR_PG_ALLOW_PRIVILEGED=1 db 2 "$GR_PG_TEST_URL" "select '--'; commit; insert into pg_readonly_probe values (3)"
  n=$(psql -X -qAt "$GR_PG_TEST_URL" -c "select count(*) from pg_readonly_probe")
  expect "a write got through: $n rows" [ "$n" = "1" ]
  psql -X -q "$GR_PG_TEST_URL" -c "drop function pg_readonly_probe_w(); drop table pg_readonly_probe; drop role readonly_probe_reviewer;" >/dev/null
else
  echo "pg-readonly: database cases skipped (set GR_PG_TEST_URL to a throwaway database)"
fi

echo "pg-readonly: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
