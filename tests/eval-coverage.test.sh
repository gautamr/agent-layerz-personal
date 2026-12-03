#!/usr/bin/env bash
# Tests evals/check-coverage.sh, which CI runs so that every skill keeps its trigger evals:
#   bash tests/eval-coverage.test.sh
# The layer itself must pass; copies with a skill's trigger queries missing, too few, malformed
# or duplicated must fail and name the skill. No model is called.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
c="$here/evals/check-coverage.sh"
tmp=$(mktemp -d)
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }

if out=$(bash "$c" "$here" 2>&1); then ok; else bad "the layer itself does not pass: $out"; fi

# A small layer with one skill, rebuilt for each case.
fresh() {
  rm -rf "$tmp/l"; mkdir -p "$tmp/l/skills/demo" "$tmp/l/evals/demo"
  printf -- '---\nname: demo\ndescription: d\n---\n' > "$tmp/l/skills/demo/SKILL.md"
  python3 -I - "$tmp/l/evals/demo/trigger-queries.json" "$1" "$2" <<'PY'
import json, sys
path, pos, neg = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
rows = [{"query": f"yes {i}", "should_trigger": True} for i in range(pos)]
rows += [{"query": f"no {i}", "should_trigger": False} for i in range(neg)]
json.dump(rows, open(path, "w"))
PY
}
expect_fail() { # what
  local out rc
  out=$(bash "$c" "$tmp/l" 2>&1); rc=$?
  if [ "$rc" = 1 ] && printf '%s' "$out" | grep -q 'demo'; then ok; else bad "$1 (rc=$rc): $out"; fi
}

fresh 8 8; if out=$(bash "$c" "$tmp/l" 2>&1); then ok; else bad "8 and 8 should pass: $out"; fi
fresh 8 8; rm "$tmp/l/evals/demo/trigger-queries.json"; expect_fail "a skill with no trigger queries"
fresh 8 8; rm -rf "$tmp/l/evals"; expect_fail "a layer with no evals folder"
fresh 7 8; expect_fail "7 queries that should trigger"
fresh 8 7; expect_fail "7 near misses"
fresh 8 8; printf '[{"query": "x"' > "$tmp/l/evals/demo/trigger-queries.json"; expect_fail "invalid JSON"
fresh 8 8; printf '[{"query": "x", "should_trigger": "yes"}]' > "$tmp/l/evals/demo/trigger-queries.json"; expect_fail "a string for should_trigger"
fresh 8 8; python3 -I -c 'import json,sys; p=sys.argv[1]; r=json.load(open(p)); r[1]["query"]=r[0]["query"]; json.dump(r,open(p,"w"))' "$tmp/l/evals/demo/trigger-queries.json"; expect_fail "a duplicated query"
rm -rf "$tmp/l"; mkdir -p "$tmp/l/skills"; if bash "$c" "$tmp/l" >/dev/null 2>&1; then bad "a layer with no skills passed"; else ok; fi

rm -rf "$tmp"
echo "eval-coverage: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
