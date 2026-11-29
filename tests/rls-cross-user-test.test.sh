#!/usr/bin/env bash
# Runs skills/gr-postgres/scripts/rls-cross-user-test.sql against fixtures with known mistakes.
#   GR_PG_TEST_URL=postgresql://postgres:...@127.0.0.1:5432/postgres bash tests/rls-cross-user-test.test.sh
# Needs a throwaway database as a superuser: it creates schema app and role app_runtime and drops
# them again. Without GR_PG_TEST_URL it is skipped.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
tpl="$here/skills/gr-postgres/scripts/rls-cross-user-test.sql"
[ -n "${GR_PG_TEST_URL:-}" ] || { echo "rls-cross-user-test: skipped (set GR_PG_TEST_URL to a throwaway database)"; exit 0; }
command -v psql >/dev/null 2>&1 || { echo "rls-cross-user-test: skipped, psql is not installed"; exit 0; }
U="$GR_PG_TEST_URL"; tmp=$(mktemp -d)
psql -X -q "$U" -c "drop schema if exists app cascade; drop role if exists app_runtime;" >/dev/null 2>&1
psql -X -q "$U" -v ON_ERROR_STOP=1 -f "$here/tests/fixtures/rls-fixtures.sql" >/dev/null || { echo "rls-cross-user-test: fixtures failed"; exit 1; }
pass=0 fail=0
run() { # want table update_column extra_settings
  local want=$1 got
  sed -e "s/'documents'::text/'$2'::text/" -e "s/'body'::text        as update_column/'$3'::text as update_column/" \
      -e "s/'{}'::text\[\]        as extra_settings/'$4'::text[] as extra_settings/" "$tpl" > "$tmp/t.sql"
  got=$(psql -X -q "$U" -v ON_ERROR_STOP=1 -f "$tmp/t.sql" 2>&1 | grep -oE '(PASS|FAIL [0-9a-z]+|SETUP)' | head -1)
  if [ "$got" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $2: want $want, got ${got:-nothing}"; fi
}
run PASS        documents body     '{}'
run PASS        colgrant  body     '{}'
run SETUP       colgrant  owner_id '{}'
run "FAIL 6"    upd_open  body     '{}'
run "FAIL 6b"   takeover  owner_id '{}'
run "FAIL 2"    leaky     body     '{}'
run "FAIL 2"    nocheck   body     '{}'
run SETUP       roledoc   body     '{}'
run "FAIL 8b"   roledoc   body     '{app.role=user}'
run PASS        board     body     '{app.role=user}'
psql -X -q "$U" -c "drop schema app cascade; drop role app_runtime;" >/dev/null 2>&1
rm -rf "$tmp"
echo "rls-cross-user-test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
