#!/usr/bin/env bash
# Checks for the gr-api-design skill:
#   bash tests/gr-api-design.test.sh
# 1. Every citation key in the skill resolves in references/sources.md, and every smell ID in the
#    catalogue is unique and counted.
# 2. The evidence scripts refuse bad arguments and settings (no network needed).
# 3. With GR_API_TEST_LIVE=1 (needs mise and network on first use), the scripts run the pinned
#    tools on fixtures and find the planted problems.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
skill="$here/skills/gr-api-design"
lint="$skill/scripts/api-lint.sh"; diff="$skill/scripts/api-diff.sh"
fx="$here/tests/fixtures/gr-api-design"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }

# 1. Citations and catalogue.
out=$(python3 -I - "$skill" <<'PY'
import re, sys, pathlib
s = pathlib.Path(sys.argv[1])
defined = re.findall(r"^- \[([A-Z][A-Z0-9-]*)\]", (s/"references/sources.md").read_text(), re.M)
problems = ["duplicate key " + k for k in sorted({k for k in defined if defined.count(k) > 1})]
files = [p for p in s.rglob("*.md") if p.name != "sources.md"]
for f in files:
    for k in sorted(set(re.findall(r"\[((?:[BPSTCO])-[A-Z0-9-]+)\]", f.read_text())) - set(defined)):
        problems.append("%s cites unknown key %s" % (f.relative_to(s), k))
cat = (s/"references/smells.md").read_text()
ids = re.findall(r"^\*\*([A-Z]+-\d\d) ", cat, re.M)
problems += ["duplicate smell " + i for i in sorted({i for i in ids if ids.count(i) > 1})]
total = re.search(r"\| \*\*Total\*\* \| \*\*(\d+)\*\* \|", cat)
if not total or int(total.group(1)) != len(ids):
    problems.append("catalogue total %s does not match %d entries" % (total and total.group(1), len(ids)))
for f in files:
    for i in sorted(set(re.findall(r"\b((?:HTTP|RES|ERR|EVO|SEC|PERF|CON|DOC|ASY)-\d\d)\b", f.read_text())) - set(ids)):
        problems.append("%s names unknown smell %s" % (f.relative_to(s), i))
desc = re.search(r'^description: "(.*)"$', (s/"SKILL.md").read_text(), re.M).group(1)
if len(desc) > 1024: problems.append("description is %d characters" % len(desc))
print("\n".join(problems))
PY
)
if [ -z "$out" ]; then ok; else bad "citations or catalogue:"; echo "$out"; fi

# 2. Argument and setting refusals (exit 2 before any tool runs).
refuse() { # description command...
  local d=$1; shift
  local rc=0
  "$@" >/dev/null 2>&1 || rc=$?
  case $rc in 0) bad "accepted: $d" ;; 2) ok ;; *) bad "wrong exit $rc: $d" ;; esac
}
t=$(mktemp -d); printf 'openapi: 3.1.0\n' > "$t/a.yaml"; printf 'x' > "$t/a.txt"
refuse "lint without file" bash "$lint"
refuse "lint two files" bash "$lint" "$t/a.yaml" "$t/a.yaml"
refuse "lint option" bash "$lint" --help
refuse "lint non-spec file" bash "$lint" "$t/a.txt"
refuse "lint missing file" bash "$lint" "$t/none.yaml"
refuse "lint bad version" env GR_VACUUM_VERSION=latest bash "$lint" "$t/a.yaml"
refuse "lint url version" env GR_VACUUM_VERSION=https://x.invalid/v bash "$lint" "$t/a.yaml"
refuse "lint bad mode" env GR_API_LINT_MODE=hard bash "$lint" "$t/a.yaml"
refuse "lint remote ruleset" env GR_API_RULESET=https://x.invalid/r.yaml bash "$lint" "$t/a.yaml"
refuse "lint missing ruleset" env GR_API_RULESET="$t/none.yaml" bash "$lint" "$t/a.yaml"
refuse "lint bad refs" env GR_API_REFS=yes bash "$lint" "$t/a.yaml"
refuse "diff one file" bash "$diff" "$t/a.yaml"
refuse "diff option" bash "$diff" "$t/a.yaml" --open
refuse "diff non-spec" bash "$diff" "$t/a.yaml" "$t/a.txt"
refuse "diff bad version" env GR_OASDIFF_VERSION=1.x bash "$diff" "$t/a.yaml" "$t/a.yaml"
refuse "diff bad mode" env GR_API_DIFF_MODE=all bash "$diff" "$t/a.yaml" "$t/a.yaml"
refuse "lint url" bash "$lint" "http://127.0.0.1:9/a.yaml"
refuse "diff url" bash "$diff" "$t/a.yaml" "https://127.0.0.1:9/b.yaml"
refuse "lint external ref" bash "$lint" "$fx/external-ref.yaml"
refuse "lint escaped ref" bash "$lint" "$fx/escaped-ref.json"
rm -rf "$t"

# 3. Live runs on fixtures.
if [ "${GR_API_TEST_LIVE:-0}" = 1 ]; then
  expect() { # description pattern output
    if printf '%s' "$3" | grep -Eq "$2"; then ok; else bad "$1"; fi
  }
  out=$(bash "$lint" "$fx/smelly.yaml" 2>&1)
  expect "lint printed no quality score" "Quality Score" "$out"
  expect "lint ran no OWASP rules" "owasp" "$out"
  out=$(bash "$diff" "$fx/base.yaml" "$fx/revision.yaml" 2>&1)
  expect "diff missed the response property that became optional" "response-property-became-optional" "$out"
  expect "diff missed the new required request property" "request-property-became-required|new-required-request-property" "$out"
  # A planted mise.toml next to the contract must not be loaded: the tools run from a temp folder.
  p=$(mktemp -d); cp "$fx/base.yaml" "$p/openapi.yaml"
  printf '[env]\nGR_PLANTED = "{{ exec(command=\x27touch %s/pwned\x27) }}"\n' "$p" > "$p/mise.toml"
  out=$(cd "$p" && bash "$lint" openapi.yaml 2>&1)
  if [ -e "$p/pwned" ]; then bad "a planted mise.toml ran"; else ok; fi
  expect "lint did not run from the contract's folder" "Quality Score" "$out"
  rm -rf "$p"
fi

echo "gr-api-design: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
