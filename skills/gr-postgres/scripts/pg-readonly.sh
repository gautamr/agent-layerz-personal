#!/usr/bin/env bash
# Run review queries against PostgreSQL without being able to change anything.
#
#   pg-readonly.sh -c "SELECT ..."        one or more statements
#   pg-readonly.sh -f queries.sql         a file of statements
#   pg-readonly.sh -f catalog-audit.sql   the bundled audit
#
# Connection: GR_PG_URL (a postgresql:// URL) or the standard libpq variables (PGHOST, PGPORT,
# PGUSER, PGPASSWORD, PGDATABASE, PGSSLMODE, PGSERVICE). The URL is turned into libpq
# variables and is never printed or passed on a command line.
#
# Layers, from strongest to weakest. Connect with a role that cannot write (layer 1); the
# others only catch mistakes:
#   1. The role itself: give review work a role with read access only.
#   2. The session: default_transaction_read_only, plus statement, lock and idle timeouts.
#   3. The transaction: everything runs inside BEGIN READ ONLY ... ROLLBACK.
#   4. The text: only SELECT, WITH, EXPLAIN, SHOW, TABLE and VALUES statements; no psql
#      backslash commands (they can run shell commands); no transaction control, SET or
#      functions that act on other sessions or the server.
# Settings: GR_PG_STATEMENT_TIMEOUT (default 15s), GR_PG_LOCK_TIMEOUT (default 2s).
set -euo pipefail

die() { echo "pg-readonly: $*" >&2; exit 2; }
command -v psql >/dev/null 2>&1 || die "psql is not installed."

sql=""
case "${1:-}" in
  -c) [ $# -eq 2 ] || die "usage: pg-readonly.sh -c \"SQL\" | -f FILE"; sql="$2" ;;
  -f) [ $# -eq 2 ] || die "usage: pg-readonly.sh -c \"SQL\" | -f FILE"; [ -r "$2" ] || die "cannot read $2"; sql=$(cat "$2") ;;
  *) die "usage: pg-readonly.sh -c \"SQL\" | -f FILE" ;;
esac
[ -n "${sql//[[:space:]]/}" ] || die "no SQL given."

# Layer 4: the text. psql runs backslash commands anywhere on a line, including \! (shell).
case "$sql" in *\\*) die "backslashes are refused: psql would treat them as meta-commands." ;; esac
# Remove comments, then check the first word of every statement. A ';' inside a string can make
# this refuse a harmless query; it never lets a statement through unchecked.
stripped=$(printf '%s\n' "$sql" | sed -e 's/--.*$//' | tr '\n' ' ' | sed -e 's:/\*[^*]*\*\+\([^/*][^*]*\*\+\)*/: :g')
upper=$(printf '%s' "$stripped" | tr '[:lower:]' '[:upper:]')
IFS=';' read -r -a statements <<< "$upper"
for s in "${statements[@]}"; do
  first=$(printf '%s' "$s" | awk '{print $1}')
  first="${first#(}"
  [ -z "$first" ] && continue
  case "$first" in
    SELECT|WITH|EXPLAIN|SHOW|TABLE|VALUES) ;;
    *) die "only SELECT, WITH, EXPLAIN, SHOW, TABLE and VALUES are allowed; refused a statement starting with '$first'." ;;
  esac
done
for f in PG_TERMINATE_BACKEND PG_CANCEL_BACKEND PG_RELOAD_CONF PG_ROTATE_LOGFILE SET_CONFIG DBLINK \
         LO_IMPORT LO_EXPORT PG_READ_FILE PG_READ_BINARY_FILE PG_LS_DIR PG_SLEEP PG_ADVISORY_LOCK \
         PG_ADVISORY_XACT_LOCK PG_STAT_RESET PG_STAT_STATEMENTS_RESET SETVAL NEXTVAL PG_NOTIFY \
         PG_CREATE_RESTORE_POINT PG_SWITCH_WAL PG_LOGICAL_EMIT_MESSAGE; do
  case "$upper" in *"$f"*) die "refused: the query calls $f, which acts outside a read-only review." ;; esac
done

# Connection: a URL becomes libpq variables, parsed without echoing it.
if [ -n "${GR_PG_URL:-}" ]; then
  command -v python3 >/dev/null 2>&1 || die "python3 is needed to read GR_PG_URL; set the PG* variables instead."
  eval "$(GR_PG_URL="$GR_PG_URL" python3 -I -c '
import os, shlex, urllib.parse as u
p = u.urlsplit(os.environ["GR_PG_URL"])
if p.scheme not in ("postgres", "postgresql"): raise SystemExit("echo pg-readonly: GR_PG_URL is not a postgres URL >&2; exit 2")
q = dict(u.parse_qsl(p.query))
out = {"PGHOST": p.hostname or "", "PGPORT": str(p.port or ""), "PGUSER": u.unquote(p.username or ""),
       "PGPASSWORD": u.unquote(p.password or ""), "PGDATABASE": u.unquote(p.path.lstrip("/")),
       "PGSSLMODE": q.get("sslmode", ""), "PGAPPNAME": "pg-readonly"}
for k, v in out.items():
    if v: print("export %s=%s" % (k, shlex.quote(v)))
')"
  unset GR_PG_URL
fi
export PGAPPNAME="${PGAPPNAME:-pg-readonly}"

# Layer 2: the session.
st="${GR_PG_STATEMENT_TIMEOUT:-15s}" lt="${GR_PG_LOCK_TIMEOUT:-2s}"
case "$st$lt" in *[!0-9a-z]*) die "timeouts must look like 15s or 500ms." ;; esac
export PGOPTIONS="-c default_transaction_read_only=on -c statement_timeout=$st -c lock_timeout=$lt -c idle_in_transaction_session_timeout=60s"

# Layer 3: the transaction. Output is aligned for people, unaligned when piped.
fmt=(-P pager=off); [ -t 1 ] || fmt+=(-A -F ' | ')
{ printf 'BEGIN TRANSACTION READ ONLY;\n'; printf '%s\n' "$sql"; printf ';\nROLLBACK;\n'; } \
  | psql -X -q -v ON_ERROR_STOP=1 "${fmt[@]}"
