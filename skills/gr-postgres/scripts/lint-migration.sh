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
#
# squawk runs from an empty temporary folder with an empty config file, so configuration in the
# repository under review (mise.toml, .tool-versions, .npmrc, .squawk.toml) is never loaded: a
# change under review cannot pick the tool that lints it or switch off the rules it breaks.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: lint-migration.sh FILE.sql [FILE.sql ...]" >&2; exit 2; }
files=()
for f in "$@"; do
  case "$f" in -*) echo "lint-migration: options are not accepted; give .sql files." >&2; exit 2 ;; esac
  case "$f" in *.sql|*.SQL) ;; *) echo "lint-migration: only .sql files are linted." >&2; exit 2 ;; esac
  [ -f "$f" ] && [ -r "$f" ] || { echo "lint-migration: cannot read a .sql file given." >&2; exit 2; }
  files+=("$(cd -P "$(dirname "$f")" && pwd -P)/$(basename "$f")")
done

# The version goes into a package spec, so only a plain release number is accepted: anything
# else (a URL, git or file: spec) would install and run a different package.
version="${GR_SQUAWK_VERSION:-2.74.0}"
case "$version" in *[!0-9.]*|'') echo "lint-migration: GR_SQUAWK_VERSION must be a release number like 2.74.0." >&2; exit 2 ;; esac
printf '%s' "$version" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "lint-migration: GR_SQUAWK_VERSION must be a release number like 2.74.0." >&2; exit 2; }
pgv="${GR_PG_VERSION:-17}"
printf '%s' "$pgv" | grep -Eq '^[0-9]{2}$' || { echo "lint-migration: GR_PG_VERSION must be a major version like 17." >&2; exit 2; }
args=(--pg-version "$pgv")
[ "${GR_SQUAWK_IN_TRANSACTION:-0}" = 1 ] && args+=(--assume-in-transaction)

if command -v mise >/dev/null 2>&1; then runner=mise
elif command -v npx >/dev/null 2>&1; then runner=npx
else
  echo "lint-migration: needs mise (preferred) or npx to run squawk-cli@$version." >&2
  exit 2
fi
work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
mkdir "$work/run"; : > "$work/squawk.toml"
args+=(--config "$work/squawk.toml")
cd "$work/run"
if [ "$runner" = mise ]; then
  MISE_CEILING_PATHS="$work/run" mise exec "npm:squawk-cli@$version" -- squawk "${args[@]}" "${files[@]}"
else
  npx --yes "squawk-cli@$version" "${args[@]}" "${files[@]}"
fi
