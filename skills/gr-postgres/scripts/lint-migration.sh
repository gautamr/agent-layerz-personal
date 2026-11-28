#!/usr/bin/env bash
# Lint PostgreSQL migration files with squawk (https://github.com/sbdchd/squawk), a pinned
# version run through mise, so nothing is installed globally.
#
#   lint-migration.sh path/to/0042_add_index.sql [more.sql ...]
#
# Settings:
#   GR_SQUAWK_VERSION         squawk-cli version (default 2.74.0)
#   GR_PG_VERSION             server major version the rules assume (default 17)
#   GR_SQUAWK_IN_TRANSACTION  1 when the migration runner wraps each file in a transaction
#                             (most ORM runners do); squawk then flags statements that cannot
#                             run inside one, such as CREATE INDEX CONCURRENTLY.
# squawk catches the mechanical hazards: table rewrites, ACCESS EXCLUSIVE locks without a
# lock_timeout, non-concurrent index builds, constraints added without NOT VALID, and more.
# It does not judge row-level security, grants or data correctness: the review checklist does.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: lint-migration.sh FILE.sql [FILE.sql ...]" >&2; exit 2; }
for f in "$@"; do [ -r "$f" ] || { echo "lint-migration: cannot read $f" >&2; exit 2; }; done

version="${GR_SQUAWK_VERSION:-2.74.0}"
args=(--pg-version "${GR_PG_VERSION:-17}")
[ "${GR_SQUAWK_IN_TRANSACTION:-0}" = 1 ] && args+=(--assume-in-transaction)

if command -v mise >/dev/null 2>&1; then
  exec mise exec "npm:squawk-cli@$version" -- squawk "${args[@]}" "$@"
elif command -v npx >/dev/null 2>&1; then
  exec npx --yes "squawk-cli@$version" "${args[@]}" "$@"
else
  echo "lint-migration: needs mise (preferred) or npx to run squawk-cli@$version." >&2
  exit 2
fi
