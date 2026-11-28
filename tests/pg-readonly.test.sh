#!/usr/bin/env bash
# Tests skills/gr-postgres/scripts/pg-readonly.sh.
#   bash tests/pg-readonly.test.sh
# Without a database it checks the text layer: every refused statement stops before psql
# connects (exit 2). With GR_PG_TEST_URL set to a throwaway database it also checks the
# transaction layer: writes the text layer cannot see are rejected, and no row changes. Never
# point GR_PG_TEST_URL at a database you care about: the test creates and drops a table.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
r="$here/skills/gr-postgres/scripts/pg-readonly.sh"
pass=0 fail=0
check() { # want-exit description args...
  local want=$1 what=$2 rc; shift 2
  PGHOST=/nonexistent PGCONNECT_TIMEOUT=1 bash "$r" "$@" >/dev/null 2>&1; rc=$?
  if [ "$rc" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL want=$want got=$rc $what"; fi
}
command -v psql >/dev/null 2>&1 || { echo "pg-readonly: skipped, psql is not installed"; exit 0; }

# Text layer: refused before any connection.
for q in "insert into t values (1)" "update t set x = 0" "delete from t" "merge into t using s on true when matched then delete" \
  "commit" "select 1; commit; insert into t values (1)" "rollback" "begin" "set transaction read write" \
  "reset all" "do \$\$ begin end \$\$" "call p()" "copy t to program 'id'" "vacuum t" "analyze t" "lock t" \
  "create table x (a int)" "drop table t" "alter table t add column y int" "truncate t" "grant select on t to public" \
  "/* hidden */ update t set x = 0" "-- comment
delete from t" "select set_config('transaction_read_only', 'off', true)" "select pg_terminate_backend(1)" \
  "select pg_cancel_backend(1)" "select pg_reload_conf()" "select pg_sleep(100)" "select setval('s', 1)" \
  "select nextval('s')" "select pg_advisory_lock(1)" "select pg_read_file('/etc/passwd')" "select pg_notify('c', 'x')" \
  'select 1 \! id' '\! id' 'select 1 \g /tmp/out' "   "; do
  check 2 "refuses: $q" -c "$q"
done
check 2 "no arguments"
check 2 "unreadable file" -f /nonexistent/x.sql
# Allowed statements get past the text layer and fail only at connection (psql exits 2 too,
# so tell them apart by the message).
for q in "select 1" "with a as (select 1) select * from a" "explain select 1" "show server_version" "values (1)" "table pg_class"; do
  out=$(PGHOST=/nonexistent PGCONNECT_TIMEOUT=1 bash "$r" -c "$q" 2>&1)
  case "$out" in "pg-readonly:"*) fail=$((fail + 1)); echo "FAIL refused an allowed statement: $q | $out" ;; *) pass=$((pass + 1)) ;; esac
done

# Transaction layer, only against a throwaway database.
if [ -n "${GR_PG_TEST_URL:-}" ]; then
  psql -X -q "$GR_PG_TEST_URL" -c "drop table if exists pg_readonly_probe; create table pg_readonly_probe (x int); insert into pg_readonly_probe values (1);
    create or replace function pg_readonly_probe_w() returns int language sql as 'insert into pg_readonly_probe values (9) returning 1';" >/dev/null
  db() { local want=$1 q=$2 rc; GR_PG_URL="$GR_PG_TEST_URL" bash "$r" -c "$q" >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL db want=$want got=$rc $q"; fi; }
  db 0 "select count(*) from pg_readonly_probe"
  db 0 "explain (analyze) select * from pg_readonly_probe"
  db 3 "with w as (insert into pg_readonly_probe values (2) returning 1) select * from w"
  db 3 "explain analyze delete from pg_readonly_probe"
  db 3 "select pg_readonly_probe_w()"
  GR_PG_STATEMENT_TIMEOUT=1s db 3 "select count(*) from generate_series(1, 1e10)"
  n=$(psql -X -qAt "$GR_PG_TEST_URL" -c "select count(*) from pg_readonly_probe")
  if [ "$n" = "1" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL a write got through: $n rows"; fi
  psql -X -q "$GR_PG_TEST_URL" -c "drop function pg_readonly_probe_w(); drop table pg_readonly_probe;" >/dev/null
else
  echo "pg-readonly: database cases skipped (set GR_PG_TEST_URL to a throwaway database)"
fi

echo "pg-readonly: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
