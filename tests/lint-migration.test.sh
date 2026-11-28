#!/usr/bin/env bash
# Tests the argument and version checks of skills/gr-postgres/scripts/lint-migration.sh. These
# refusals happen before squawk runs, so no network or tool is needed.
#   bash tests/lint-migration.test.sh
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
l="$here/skills/gr-postgres/scripts/lint-migration.sh"
tmp=$(mktemp -d); printf 'SECRET=hunter2\n' > "$tmp/.env"; printf 'select 1;\n' > "$tmp/a.sql"; printf 'x\n' > "$tmp/notes.md"
pass=0 fail=0
check() { local want=$1 what=$2 rc out; shift 2; out=$(bash "$l" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL want=$want got=$rc $what"; fi
  case "$out" in *hunter2*) fail=$((fail + 1)); echo "FAIL secret echoed: $what" ;; esac; }
check 2 "no files"
check 2 ".env file" "$tmp/.env"
check 2 "markdown file" "$tmp/notes.md"
check 2 "an option" --help
check 2 "an option before a file" -x "$tmp/a.sql"
check 2 "missing .sql file" "$tmp/missing.sql"
GR_SQUAWK_VERSION=https://example.invalid/x.tgz check 2 "URL as version" "$tmp/a.sql"
GR_SQUAWK_VERSION=latest check 2 "tag as version" "$tmp/a.sql"
GR_SQUAWK_VERSION=file:../x check 2 "file spec as version" "$tmp/a.sql"
GR_PG_VERSION=17x check 2 "bad PG version" "$tmp/a.sql"
rm -rf "$tmp"
echo "lint-migration: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
