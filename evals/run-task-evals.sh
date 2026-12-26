#!/usr/bin/env bash
# Run one skill's task cases with `claude plugin eval`, against that skill.
#
#   evals/run-task-evals.sh SKILL [claude plugin eval options ...]
#   evals/run-task-evals.sh gr-postgres --scaffold --allow-tools Write Edit Bash
#   evals/run-task-evals.sh agent:spec-review --scaffold
#
# agent:NAME runs the cases in evals/agents/NAME/ against a staged plugin that holds that agent,
# rendered for Claude Code from agents/NAME.md, and the skills it preloads.
#
# The cases live in evals/SKILL/, outside skills/SKILL/, so a layer build never copies graders
# into a repository where agents could read them. `claude plugin eval` only reads cases below
# the plugin it tests, so this script stages a plugin in a temporary folder that holds
# skills/SKILL, the layer skills its SKILL.md names, and the cases in its evals/ folder, and
# tests that plugin; without it, a run against the layer
# resolves no plugin and the cases run against plain Claude Code. Results are copied back to
# evals/SKILL/results/, which git ignores.
#
# The cases call a model and cost money; options such as --runs, --case and --max-cost-usd pass
# through. Only run cases you have read: --scaffold runs each case's script as you.
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: run-task-evals.sh SKILL|agent:AGENT [claude plugin eval options ...]" >&2; exit 2; }
target="$1"; shift
name="${target#agent:}"
printf '%s' "$name" | grep -Eq '^[a-z0-9][a-z0-9-]*$' || { echo "run-task-evals: give a skill folder name like gr-postgres, or agent:NAME." >&2; exit 2; }
layer=$(cd -P "$(dirname "$0")/.." && pwd -P)
command -v claude >/dev/null 2>&1 || { echo "run-task-evals: needs the claude CLI." >&2; exit 2; }
if [ "$target" != "$name" ]; then
  [ -f "$layer/agents/$name.md" ] || { echo "run-task-evals: no agents/$name.md." >&2; exit 2; }
  cases="$layer/evals/agents/$name"
else
  [ -f "$layer/skills/$name/SKILL.md" ] || { echo "run-task-evals: no skills/$name/SKILL.md." >&2; exit 2; }
  cases="$layer/evals/$name"
fi
[ -d "$cases" ] || { echo "run-task-evals: no ${cases#"$layer/"} folder." >&2; exit 2; }

stage=$(mktemp -d); stage=$(cd -P "$stage" && pwd -P)
plugin="$stage/$name"
keep() {
  if [ -d "$plugin/evals/results" ]; then
    mkdir -p "$cases/results"
    cp -R "$plugin/evals/results/." "$cases/results/"
    echo "run-task-evals: results in ${cases#"$layer/"}/results/"
  fi
  rm -rf "$stage"
}
trap keep EXIT
if [ "$target" != "$name" ]; then
  # Render the layer agent the way alz build does for Claude Code, closely enough for an eval:
  # the frontmatter keys Claude Code reads, then the body unchanged.
  mkdir -p "$plugin/.claude-plugin" "$plugin/agents" "$plugin/skills"
  printf '{"name": "%s-eval", "version": "0.0.0"}\n' "$name" > "$plugin/.claude-plugin/plugin.json"
  skills=$(python3 -I - "$layer/agents/$name.md" "$plugin/agents/$name.md" <<'PY'
import json, re, sys
src, out = sys.argv[1], sys.argv[2]
text = open(src, encoding="utf-8").read()
m = re.match(r"---\n(.*?)\n---\n(.*)", text, re.S)
if not m:
    sys.exit("run-task-evals: no frontmatter in " + src)
front, body = m.group(1), m.group(2)
def get(key):
    hit = re.search(r"^ *" + key + r": *(.*)$", front, re.M)
    return hit.group(1).strip() if hit else ""
def items(value):
    return [v.strip() for v in value.strip("[]").split(",") if v.strip()]
tools = {"read": "Read", "grep": "Grep", "glob": "Glob", "write": "Write", "edit": "Edit",
         "bash": "Bash", "web_search": "WebSearch", "web_fetch": "WebFetch",
         "skill": "Skill", "agent": "Agent", "todo_write": "TodoWrite", "notebook_edit": "NotebookEdit"}
lines = ["---", "name: " + get("name"), "description: " + json.dumps(get("description").strip('"')),
         "tools: " + ", ".join(tools.get(t, t) for t in items(get("tools")))]
if get("permission_mode"):
    lines.append("permissionMode: " + get("permission_mode"))
skills = items(get("skills"))
if skills:
    lines.append("skills:")
    lines += ["  - " + s for s in skills]
if get("maxTurns"):
    lines.append("maxTurns: " + get("maxTurns"))
lines.append("---")
open(out, "w", encoding="utf-8").write("\n".join(lines) + "\n" + body)
print(" ".join(skills))
PY
)
else
  mkdir -p "$plugin/.claude-plugin" "$plugin/skills"
  printf '{"name": "%s-eval", "version": "0.0.0"}\n' "$name" > "$plugin/.claude-plugin/plugin.json"
  skills="$name"
fi
# Skills refer to each other by name (gr-spec's formats, gr-api-design's rules), and a layer
# installs them together, so stage each skill under test with the layer skills its SKILL.md names.
staged=()
for s in $skills; do
  [ -f "$layer/skills/$s/SKILL.md" ] || continue
  staged+=("$s")
  for dep in "$layer"/skills/*/; do
    dep=$(basename "$dep")
    grep -qw -- "$dep" "$layer/skills/$s/SKILL.md" && staged+=("$dep")
  done
done
for s in $(printf '%s\n' "${staged[@]}" | sort -u); do
  cp -R "$layer/skills/$s" "$plugin/skills/$s"
done
rm -rf "$plugin/evals"
mkdir "$plugin/evals"
# Everything except earlier results.
for entry in "$cases"/* "$cases"/.[!.]*; do
  [ -e "$entry" ] || continue
  [ "$(basename "$entry")" = results ] && continue
  cp -R "$entry" "$plugin/evals/"
done
# The target goes first: --allow-tools takes every word after it as a tool name.
claude plugin eval "$plugin" "$@"
