#!/usr/bin/env bash
# PreToolUse hook for Bash. Limits review agents whose role may gather database evidence to the
# gr-postgres read-only scripts installed in this repository. Applies only when the hook input
# names a restricted agent (agent_type is written by the harness, not by the model); the main
# session and every other agent are not affected.
#
# Allowed, for a restricted agent, one command and nothing else:
#   [VAR=value ...] [bash] <repo>/.claude/skills/gr-postgres/scripts/pg-readonly.sh -c '<SQL>' | -f FILE.sql
#   [VAR=value ...] [bash] <repo>/.claude/skills/gr-postgres/scripts/lint-migration.sh FILE.sql ...
# The script path must resolve (symlinks refused) to the copy installed under
# $CLAUDE_PROJECT_DIR/.claude/skills/gr-postgres/scripts/. VAR is one of the runner's tuning
# variables, each checked. Refused: pipes, lists, redirections, subshells, comments, command or
# variable substitution ($ and backticks), any other program, linter options, non-.sql files,
# and connection settings on the command line (pass GR_PG_URL or PG* through the environment).
# Reasoned for bash and zsh: with $, backticks, newlines and every operator refused, and comments
# not special to the parser, both shells see exactly the one command checked here.
set -u
trap 'rc=$?; [ "$rc" -eq 0 ] || exit 2' EXIT
RESTRICTED_PATTERN='^database-review($|-)'

input=$(cat)
command -v jq >/dev/null 2>&1 || { echo "Blocked: jq is not installed; the review bash guard cannot check this command." >&2; exit 2; }
agent=$(printf '%s' "$input" | jq -r '.agent_type // empty')
printf '%s' "$agent" | grep -Eq "$RESTRICTED_PATTERN" || exit 0

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -n "$cmd" ] || { echo "Blocked: empty command." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "Blocked: python3 is needed to check this command." >&2; exit 2; }
root="${CLAUDE_PROJECT_DIR:-}"
[ -n "$root" ] || { echo "Blocked: CLAUDE_PROJECT_DIR is not set, so the installed scripts cannot be located." >&2; exit 2; }

verdict=$(CMD="$cmd" ROOT="$root" python3 -I -c '
import os, re, shlex
cmd, root = os.environ["CMD"], os.environ["ROOT"]
def stop(msg):
    print(msg); raise SystemExit
if any(ch in cmd for ch in "\n\r$`#"):
    stop("newlines, $, backticks and # are refused (no substitution, comment or second command)")
try:
    lex = shlex.shlex(cmd, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    lex.commenters = ""
    tokens = list(lex)
except ValueError as e:
    stop("the command cannot be parsed: %s" % e)
for t in tokens:
    if t and all(ch in ";&|<>()" for ch in t):
        stop("operators such as %r are refused: run one script, nothing else" % t)
checks = {
    "GR_PG_STATEMENT_TIMEOUT": r"^[0-9]{1,6}(ms|s|min)$",
    "GR_PG_LOCK_TIMEOUT": r"^[0-9]{1,6}(ms|s|min)$",
    "GR_PG_VERSION": r"^[0-9]{2}$",
    "GR_SQUAWK_IN_TRANSACTION": r"^[01]$",
}
i = 0
while i < len(tokens) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", tokens[i]):
    name, value = tokens[i].split("=", 1)
    if name not in checks:
        stop("setting %s on the command line is refused; connection and tool settings come from the environment" % name)
    if not re.match(checks[name], value):
        stop("%s has a value that is not allowed" % name)
    i += 1
rest = tokens[i:]
if rest and rest[0] in ("bash", "/bin/bash"):
    rest = rest[1:]
if not rest:
    stop("no script given")
prog = rest[0]
allowed_dir = os.path.realpath(os.path.join(root, ".claude", "skills", "gr-postgres", "scripts"))
path = prog if os.path.isabs(prog) else os.path.join(root, prog)
if os.path.islink(path):
    stop("the script path is a symlink")
real = os.path.realpath(path)
name = os.path.basename(real)
if os.path.dirname(real) != allowed_dir or name not in ("pg-readonly.sh", "lint-migration.sh"):
    stop("only the installed .claude/skills/gr-postgres/scripts/pg-readonly.sh and lint-migration.sh may run")
args = rest[1:]
if name == "pg-readonly.sh":
    if len(args) != 2 or args[0] not in ("-c", "-f"):
        stop("pg-readonly.sh takes exactly -c SQL or -f FILE.sql")
    if args[0] == "-f" and not args[1].lower().endswith(".sql"):
        stop("pg-readonly.sh -f takes a .sql file only")
else:
    if not args:
        stop("lint-migration.sh needs at least one .sql file")
    for a in args:
        if a.startswith("-") or not a.lower().endswith(".sql"):
            stop("lint-migration.sh takes .sql files only, no options")
print("ok")
')
[ "$verdict" = "ok" ] && exit 0
echo "Blocked by review-bash-guard ($agent): $verdict." >&2
exit 2
