#!/usr/bin/env bash
# PreToolUse hook for Bash. Limits review agents whose role may gather database evidence to the
# gr-postgres read-only scripts. Applies only when the hook input names one of the agents in
# RESTRICTED; the main session and every other agent are not affected.
#
# Allowed, for a restricted agent, one command and nothing else:
#   [VAR=value ...] [bash] <path>/skills/gr-postgres/scripts/pg-readonly.sh -c '<SQL>' | -f FILE
#   [VAR=value ...] [bash] <path>/skills/gr-postgres/scripts/lint-migration.sh FILE ...
# where VAR is one of the runner's tuning variables. Refused: pipes, lists, redirections,
# subshells, command or variable substitution ($ and backticks), any other program, and
# connection settings on the command line (pass GR_PG_URL or PG* through the environment, so a
# password never appears in a command or a log).
set -u
trap 'rc=$?; [ "$rc" -eq 0 ] || exit 2' EXIT
RESTRICTED="database-review"

input=$(cat)
command -v jq >/dev/null 2>&1 || { echo "Blocked: jq is not installed; the review bash guard cannot check this command." >&2; exit 2; }
agent=$(printf '%s' "$input" | jq -r '.agent_type // empty')
restricted=""
for a in $RESTRICTED; do [ "$agent" = "$a" ] && restricted=1; done
[ -n "$restricted" ] || exit 0

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -n "$cmd" ] || { echo "Blocked: empty command." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "Blocked: python3 is needed to check this command." >&2; exit 2; }

verdict=$(CMD="$cmd" python3 -I -c '
import os, shlex, re
cmd = os.environ["CMD"]
if "\n" in cmd or "$" in cmd or "`" in cmd:
    print("newlines, $ and backticks are refused (no substitution or second command)"); raise SystemExit
try:
    lex = shlex.shlex(cmd, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    tokens = list(lex)
except ValueError as e:
    print("the command cannot be parsed: %s" % e); raise SystemExit
for t in tokens:
    if t and all(ch in ";&|<>()" for ch in t):
        print("operators such as %r are refused: run one script, nothing else" % t); raise SystemExit
allowed_env = {"GR_PG_STATEMENT_TIMEOUT", "GR_PG_LOCK_TIMEOUT", "GR_PG_VERSION", "GR_SQUAWK_IN_TRANSACTION", "GR_SQUAWK_VERSION"}
i = 0
while i < len(tokens) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", tokens[i]):
    name = tokens[i].split("=", 1)[0]
    if name not in allowed_env:
        print("setting %s on the command line is refused; connection settings come from the environment" % name); raise SystemExit
    i += 1
rest = tokens[i:]
if rest and rest[0] in ("bash", "/bin/bash", "/usr/bin/env"):
    rest = rest[1:] if rest[0] != "/usr/bin/env" else rest[1:]
    if rest and rest[0] == "bash": rest = rest[1:]
if not rest:
    print("no script given"); raise SystemExit
prog = rest[0]
script = os.path.basename(prog)
if not re.search(r"(^|/)skills/gr-postgres/scripts/(pg-readonly|lint-migration)\.sh$", prog):
    print("only the gr-postgres pg-readonly.sh and lint-migration.sh scripts may run (got %r)" % prog); raise SystemExit
if script == "pg-readonly.sh" and (len(rest) != 3 or rest[1] not in ("-c", "-f")):
    print("pg-readonly.sh takes exactly -c SQL or -f FILE"); raise SystemExit
print("ok")
')
[ "$verdict" = "ok" ] && exit 0
echo "Blocked by review-bash-guard ($agent): $verdict." >&2
exit 2
