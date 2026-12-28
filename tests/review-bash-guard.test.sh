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
api="$proj/.claude/skills/gr-api-design/scripts"
mkdir -p "$api" "$proj/elsewhere/skills/gr-api-design/scripts"
cp "$here/skills/gr-api-design/scripts/"* "$api/"
cp "$api/api-lint.sh" "$proj/elsewhere/skills/gr-api-design/scripts/"
ln -s "$api/api-lint.sh" "$proj/link-api-lint.sh"
AL="$api/api-lint.sh"; AD="$api/api-diff.sh"
ios="$proj/.claude/skills/gr-swift-ios/scripts"
mkdir -p "$ios" "$proj/elsewhere/skills/gr-swift-ios/scripts" "$proj/ios/App" "$proj/secrets"
cp "$here/skills/gr-swift-ios/scripts/"* "$ios/"
cp "$ios/ios-audit.sh" "$proj/elsewhere/skills/gr-swift-ios/scripts/"
ln -s "$ios/ios-audit.sh" "$proj/link-ios-audit.sh"
IA="$ios/ios-audit.sh"; IL="$ios/ios-lint.sh"; IB="$ios/ios-build.sh"; IP="$ios/ios-deps.sh"; ID="$ios/ios-deadcode.sh"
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
A="api-review"
# Allowed for api-review (and an overlay-renamed variant).
run allow $A "$AL openapi.yaml"
run allow $A "bash $AL docs/reference/openapi.json"
run allow $A "GR_API_LINT_MODE=recommended $AL spec/root.yml"
run allow $A "$AD base.yaml head.yaml"
run allow $A "$AL $proj/docs/reference/openapi.yaml"
run allow $A "$AL api/monkeys.yaml"
run allow $A "GR_API_DIFF_MODE=changelog $AD old.json new.json"
run allow api-review-strict "$AL openapi.yaml"
run deny  api-review-strict "ls"
run allow api-architect "npx @stoplight/spectral-cli lint openapi.yaml"
# Refused for api-review.
for c in "ls" "cat openapi.yaml" "npx @stoplight/spectral-cli lint openapi.yaml" "mise x github:oasdiff/oasdiff@1.38.0 -- oasdiff breaking a.yaml b.yaml" \
  "curl https://example.invalid/openapi.yaml" "$AL openapi.yaml | tee out.txt" "$AL openapi.yaml > out.txt" "$AL openapi.yaml; id" \
  "$AL \$(id).yaml" "$AL openapi.yaml #c" ".claude/skills/gr-api-design/scripts/api-lint.sh openapi.yaml" \
  "$AL" "$AL a.yaml b.yaml" "$AL --help" "$AL -x.yaml" "$AL ../app/.env" "$AL notes.md" "$AL openapi.yaml.sh" \
  "$AD a.yaml" "$AD a.yaml b.yaml c.yaml" "$AD a.yaml --open" "$AD --fetch a.yaml" "$AD a.yaml b.txt" \
  "GR_VACUUM_VERSION=0.43.0 $AL a.yaml" "GR_OASDIFF_VERSION=9.9.9 $AD a.yaml b.yaml" "GR_API_RULESET=evil.js $AL a.yaml" \
  "GR_API_LINT_MODE=hard $AL a.yaml" "GR_API_REFS=1 $AL a.yaml" "GR_API_REFS=2 $AL a.yaml" "$AL http://host/x.yaml" "$AD a.yaml https://h/b.yaml" "GR_API_DIFF_MODE=all $AD a.yaml b.yaml" "GR_PG_VERSION=17 $AL a.yaml" \
  "$proj/elsewhere/skills/gr-api-design/scripts/api-lint.sh a.yaml" "$proj/link-api-lint.sh a.yaml" \
  "$R -c 'select 1'" "$L a.sql" "api-lint.sh a.yaml" \
  "$AL /tmp/openapi.yaml" "$AL ../openapi.yaml" "$AL /Users/someone/.config/gcloud/application_default_credentials.json" \
  "$AL credentials.json" "$AL secrets/app.yaml" "$AL config/.env.yaml" "$AL deploy/service-account.json" \
  "$AL keys/signing.json" "$AD openapi.yaml /etc/x.yaml"; do
  run deny $A "$c"
done
I="ios-review"
# Allowed for ios-review (and an overlay-renamed variant).
run allow $I "$IA ios"
run allow $I "$IA ."
run allow $I "bash $IL ios/App"
run allow $I "GR_IOS_LINT_CONFIG=repo GR_IOS_LINT_LIMIT=500 $IL ios"
run allow $I "GR_IOS_SIGNAL_LIMIT=20 $IA $proj/ios"
run allow $I "$IP ios"
run allow $I "$IB ios 'App Dev'"
run allow $I "GR_IOS_BUILD_MODE=diagnostics $IB ios App"
run allow $I "$ID ios App"
run allow ios-review-strict "$IA ios"
run deny  ios-review-strict "ls"
run allow ios-engineer "xcodebuild -scheme App build"
# Refused for ios-review.
for c in "ls" "xcodebuild -scheme App test" "swiftlint lint ios" "swift build" "periphery scan" "mise exec aqua:realm/SwiftLint -- swiftlint" \
  "GR_IOS_ALLOW_BUILD=1 $IB ios App" "GR_SWIFTLINT_VERSION=0.1.0 $IL ios" "GR_IOS_LINT_CONFIG=https://x.invalid/c.yml $IL ios" "GR_IOS_BUILD_MODE=archive $IB ios App" \
  "GR_IOS_SIGNAL_LIMIT=999 $IA ios" "$IA" "$IA ios ios" "$IA --help" "$IA -x" "$IA http://host/ios" "$IA /tmp" "$IA .." "$IA ../.." "$IA secrets" \
  "$IA nowhere" "$IB ios" "$IB ios App extra" "$IB ios 'App;id'" "$IB ios '\$(id)'" "$ID ios" "$IL ios | tee out.txt" "$IL ios > out.txt" "$IA ios; id" "$IA ios && id" "$IA ios #c" \
  ".claude/skills/gr-swift-ios/scripts/ios-audit.sh ios" "$proj/elsewhere/skills/gr-swift-ios/scripts/ios-audit.sh ios" "$proj/link-ios-audit.sh ios" \
  "ios-audit.sh ios" "$AL openapi.yaml" "$R -c 'select 1'"; do
  run deny $I "$c"
done
# The other reviewers cannot run the iOS scripts.
run deny $A "$IA ios"
run deny $D "$IL ios"
# database-review cannot run the API scripts.
run deny $D "$AL openapi.yaml"
run deny $D "$AD a.yaml b.yaml"
rm -rf "$proj"
echo "review-bash-guard: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
