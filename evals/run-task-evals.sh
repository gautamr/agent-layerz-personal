#!/usr/bin/env bash
# Run one skill's task cases with `claude plugin eval`, against that skill.
#
#   evals/run-task-evals.sh SKILL [claude plugin eval options ...]
#   evals/run-task-evals.sh gr-postgres --scaffold --allow-tools Write Edit Bash
#
# The cases live in evals/SKILL/, outside skills/SKILL/, so a layer build never copies graders
# into a repository where agents could read them. `claude plugin eval` only reads cases below
# the plugin it tests, so this script stages a copy of skills/SKILL with the cases in its
# evals/ folder in a temporary folder and tests that copy; without it, a run against the layer
# resolves no plugin and the cases run against plain Claude Code. Results are copied back to
# evals/SKILL/results/, which git ignores.
#
# The cases call a model and cost money; options such as --runs, --case and --max-cost-usd pass
# through. Only run cases you have read: --scaffold runs each case's script as you.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: run-task-evals.sh SKILL [claude plugin eval options ...]" >&2; exit 2; }
skill="$1"; shift
printf '%s' "$skill" | grep -Eq '^[a-z0-9][a-z0-9-]*$' || { echo "run-task-evals: SKILL must be a skill folder name like gr-postgres." >&2; exit 2; }
layer=$(cd -P "$(dirname "$0")/.." && pwd -P)
[ -f "$layer/skills/$skill/SKILL.md" ] || { echo "run-task-evals: no skills/$skill/SKILL.md." >&2; exit 2; }
[ -d "$layer/evals/$skill" ] || { echo "run-task-evals: no evals/$skill folder." >&2; exit 2; }
command -v claude >/dev/null 2>&1 || { echo "run-task-evals: needs the claude CLI." >&2; exit 2; }

stage=$(mktemp -d); stage=$(cd -P "$stage" && pwd -P)
keep() {
  if [ -d "$stage/$skill/evals/results" ]; then
    mkdir -p "$layer/evals/$skill/results"
    cp -R "$stage/$skill/evals/results/." "$layer/evals/$skill/results/"
    echo "run-task-evals: results in evals/$skill/results/"
  fi
  rm -rf "$stage"
}
trap keep EXIT
cp -R "$layer/skills/$skill" "$stage/$skill"
rm -rf "$stage/$skill/evals"
mkdir "$stage/$skill/evals"
# Everything except earlier results.
for entry in "$layer/evals/$skill"/* "$layer/evals/$skill"/.[!.]*; do
  [ -e "$entry" ] || continue
  [ "$(basename "$entry")" = results ] && continue
  cp -R "$entry" "$stage/$skill/evals/"
done
claude plugin eval "$@" "$stage/$skill"
