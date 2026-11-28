#!/usr/bin/env bash
# Replays Bash hook inputs against hooks/scripts/review-bash-guard.sh.
#   bash tests/review-bash-guard.test.sh
# Builds a throwaway project with the scripts installed where the hook expects them.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
guard="$here/hooks/scripts/review-bash-guard.sh"
proj=$(mktemp -d); proj=$(cd -P "$proj" && pwd -P)
inst="$proj/.claude/skills/gr-postgres/scripts"
mkdir -p "$inst" "$proj/elsewhere/skills/gr-postgres/scripts" "$proj/migrations"
cp "$here/skills/gr-postgres/scripts/"* "$inst/"
cp "$inst/pg-readonly.sh" "$proj/elsewhere/skills/gr-postgres/scripts/"
ln -s "$proj/elsewhere/skills/gr-postgres/scripts/pg-readonly.sh" "$proj/link-readonly.sh"
R="$inst/pg-readonly.sh"; L="$inst/lint-migration.sh"
pass=0 fail=0
run() { # want agent command
  local want=$1 agent=$2 cmd=$3 rc got out
  out=$(jq -nc --arg a "$agent" --arg c "$cmd" 'if $a == "" then {tool_name:"Bash",tool_input:{command:$c}} else {tool_name:"Bash",agent_type:$a,tool_input:{command:$c}} end' \
    | CLAUDE_PROJECT_DIR="$proj" bash "$guard" 2>&1); rc=$?
  case $rc in 0) got=allow ;; 2) got=deny ;; *) got="exit$rc" ;; esac
  if [ "$got" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL want=$want got=$got agent=${agent:-main} $cmd${out:+ | $out}"; fi
}
D=database-review
# Other agents and the main session: not restricted.
run allow ""                "rm -rf /tmp/x"
run allow security-reviewer "git log -3"
run allow database-architect "psql -c 'select 1'"
# Allowed for database-review (and an overlay-renamed variant).
run allow $D "$R -c 'select count(*) from pg_class'"
run allow $D "bash $R -f $inst/catalog-audit.sql"
run deny  $D ".claude/skills/gr-postgres/scripts/pg-readonly.sh -c 'select 1'"   # relative: refused
run allow $D "GR_PG_STATEMENT_TIMEOUT=30s $R -c 'select 1; select 2'"
run allow $D "$L migrations/0042_add_index.sql"
run allow $D "GR_SQUAWK_IN_TRANSACTION=1 GR_PG_VERSION=17 bash $L a.sql b.sql"
run allow $D "$R -c \"explain (analyze, buffers) select * from orders where id = 1\""
run allow database-review-strict "$R -c 'select 1'"
run deny  database-review-strict "ls"
# Refused for database-review.
for c in "psql -c 'select 1'" "git log" "cat ~/.pgpass" "ls" "bash -c 'id'" "env" "/usr/bin/env bash $R -c 'select 1'" \
  "$R -c 'select 1' | tee out.txt" "$R -c 'select 1' > out.txt" "$R -c 'select 1'; id" "$R -c 'select 1' && id" \
  "$R -c \"select \$(id)\"" "$R -c 'select \`id\`'" "$R -c \"select '\${HOME}'\"" "(cd /tmp && $R -c 'select 1')" \
  "$R -c x#;id" "$R -c 'select 1'#&&id" "$R -c x#|id" "$R -c 'select 1' #comment" \
  "GR_PG_URL=postgresql://u:p@h/db $R -c 'select 1'" "PGPASSWORD=x $R -c 'select 1'" "PGOPTIONS=-cdefault_transaction_read_only=off $R -c 'select 1'" \
  "GR_PG_ALLOW_PRIVILEGED=1 $R -c 'select 1'" "GR_PG_MAX_OUTPUT=999999999 $R -c 'select 1'" \
  "GR_SQUAWK_VERSION=https://example.invalid/x.tgz $L a.sql" "GR_SQUAWK_VERSION=2.74.0 $L a.sql" "GR_PG_VERSION=17x $L a.sql" \
  "GR_PG_STATEMENT_TIMEOUT=0;id $R -c 'select 1'" "GR_SQUAWK_IN_TRANSACTION=yes $L a.sql" \
  "$R -c 'select 1' extra" "$R" "$R -x 'select 1'" "$R -f ../app/.env" "$R -f notes.txt" \
  "$L ../app/.env" "$L --help" "$L -c x.sql" "$L" "$L a.sql notes.md" \
  "$proj/elsewhere/skills/gr-postgres/scripts/pg-readonly.sh -c 'select 1'" "$proj/link-readonly.sh -c 'select 1'" \
  "/tmp/skills/gr-postgres/scripts/pg-readonly.sh -c 'select 1'" "$inst/rls-cross-user-test.sql" \
  "pg-readonly.sh -c 'select 1'" "lint-migration.sh a.sql" "bash" "" "$R -c 'select 1
id'" "$R -c 'unterminated"; do
  run deny $D "$c"
done
rm -rf "$proj"
echo "review-bash-guard: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
