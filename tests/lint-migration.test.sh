#!/usr/bin/env bash
# Tests skills/gr-postgres/scripts/lint-migration.sh:
#   bash tests/lint-migration.test.sh
# 1. Argument and version checks. These refusals happen before squawk runs.
# 2. Stub mise and npx record how the script runs the tool: from an empty temporary folder, with
#    MISE_CEILING_PATHS set to it and an empty squawk config, on a copy of each file in its own
#    numbered folder with squawk-ignore comments made inert. So nothing in the repository under
#    review (mise.toml, .tool-versions, .npmrc, .squawk.toml, ignore comments) switches a rule
#    off or picks the tool. No network or tool is needed for 1 and 2.
# 3. With GR_PG_TEST_LIVE=1 (needs mise, and network on first use), the real squawk runs from a
#    repository that plants a trusted mise.toml, a .squawk.toml and a squawk-ignore-file comment;
#    none may have an effect, also with the temporary folder inside the repository.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
l="$here/skills/gr-postgres/scripts/lint-migration.sh"
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
printf 'SECRET=hunter2\n' > "$tmp/.env"; printf 'select 1;\n' > "$tmp/a.sql"; printf 'x\n' > "$tmp/notes.md"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }
expect() { local what=$1; shift; if "$@"; then ok; else bad "$what"; fi; }

# 1. Arguments and settings.
check() { local want=$1 what=$2 rc out; shift 2; out=$(bash "$l" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ]; then ok; else bad "want=$want got=$rc $what"; fi
  case "$out" in *hunter2*) bad "secret echoed: $what" ;; esac; }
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
ln -s "$tmp/a.sql" "$tmp/link.sql"; check 2 "a symbolic link" "$tmp/link.sql"
for name in 'a[1].sql' 'a{1}.sql' 'a*.sql' 'a?.sql' 'a\1.sql'; do
  printf 'select 1;\n' > "$tmp/$name"; check 2 "a glob character in the name $name" "$tmp/$name"
done

# 2. How the tool is run, with stubs that record it.
repo="$tmp/repo"; mkdir -p "$repo/db" "$tmp/bin-mise" "$tmp/bin-npx"
printf -- '-- squawk-ignore-file\nCREATE INDEX idx_a ON a (b); -- Squawk-Ignore require-concurrent-index-creation\n' > "$repo/db/0001.sql"
printf '[tools]\nsquawk = "0.0.1"\n' > "$repo/mise.toml"
printf 'excluded_rules = ["require-concurrent-index-creation"]\n' > "$repo/.squawk.toml"
printf 'registry=https://example.invalid/\n' > "$repo/.npmrc"
# shellcheck disable=SC2016 # the stub expands its variables when it runs, not here
stub='#!/bin/bash
log="$STUB_LOG"
{ echo "tool=$(basename "$0")"; echo "cwd=$(pwd -P)"; echo "entries=$(ls -A | wc -l | tr -d " ")"
  echo "ceiling=${MISE_CEILING_PATHS-unset}"
  prev=; for a in "$@"; do echo "arg=$a"
    if [ "$prev" = --config ]; then if [ -f "$a" ] && [ ! -s "$a" ]; then echo "config=empty"; else echo "config=not-empty"; fi; fi
    case "$a" in *.sql) echo "sql=$a"; if grep -qi squawk-ignore "$a"; then echo "sqlignore=yes"; else echo "sqlignore=no"; fi ;; esac
    prev=$a; done; } > "$log"
exit 7'
printf '%s\n' "$stub" > "$tmp/bin-mise/mise"; printf '%s\n' "$stub" > "$tmp/bin-npx/npx"
chmod +x "$tmp/bin-mise/mise" "$tmp/bin-npx/npx"
has() { grep -qxF -- "$2" "$1"; }
for tool in mise npx; do
  log="$tmp/$tool.log"; rm -f "$log"
  out=$(cd "$repo" && STUB_LOG="$log" PATH="$tmp/bin-$tool:/usr/bin:/bin" "$BASH" "$l" db/0001.sql 2>&1); rc=$?
  expect "$tool: the tool's exit code was not returned (got $rc: $out)" [ "$rc" = 7 ]
  [ -f "$log" ] || { bad "$tool: the stub did not run ($out)"; continue; }
  expect "$tool: another tool ran" has "$log" "tool=$tool"
  cwd=$(sed -n 's/^cwd=//p' "$log")
  case "$cwd" in "$repo"|"$repo"/*|'') bad "$tool: ran inside the repository ($cwd)" ;; *) ok ;; esac
  expect "$tool: its working folder was not empty" has "$log" "entries=0"
  work=$(dirname "$cwd")
  expect "$tool: the temporary folder was left behind" [ ! -e "$work" ]
  expect "$tool: squawk did not get the copy in its own folder" has "$log" "sql=$work/in/1/0001.sql"
  expect "$tool: a squawk-ignore comment reached squawk" has "$log" "sqlignore=no"
  case "$out" in *"db/0001.sql has squawk-ignore comments on lines 1 2;"*) ok ;; *) bad "$tool: the ignore lines were not named: $out" ;; esac
  expect "$tool: squawk was not given an empty --config" has "$log" "config=empty"
  if [ "$tool" = mise ]; then
    expect "mise: MISE_CEILING_PATHS is not the working folder" has "$log" "ceiling=$cwd"
    expect "mise: not the pinned squawk-cli" has "$log" "arg=npm:squawk-cli@2.74.0"
  else
    expect "npx: not the pinned squawk-cli" has "$log" "arg=squawk-cli@2.74.0"
  fi
done

# 3. Live: the real squawk, run from a repository with planted configuration.
if [ "${GR_PG_TEST_LIVE:-0}" = 1 ]; then
  printf '[env]\nGR_PLANTED = "{{ exec(command=\x27touch %s/pwned\x27) }}"\n' "$repo" > "$repo/mise.toml"
  out=$(cd "$repo" && MISE_TRUSTED_CONFIG_PATHS="$repo" bash "$l" db/0001.sql 2>&1)
  expect "live: a planted mise.toml ran" [ ! -e "$repo/pwned" ]
  case "$out" in *require-concurrent-index-creation*) ok ;; *) bad "live: a planted .squawk.toml or squawk-ignore hid a finding" ;; esac
  # The temporary folder inside the repository: only MISE_CEILING_PATHS keeps mise.toml out.
  mkdir "$repo/tmp"
  out=$(cd "$repo" && TMPDIR="$repo/tmp" MISE_TRUSTED_CONFIG_PATHS="$repo" bash "$l" db/0001.sql 2>&1)
  expect "live: a planted mise.toml above the temporary folder ran" [ ! -e "$repo/pwned" ]
  case "$out" in *require-concurrent-index-creation*) ok ;; *) bad "live: no finding with the temporary folder in the repository: $out" ;; esac
fi

echo "lint-migration: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
