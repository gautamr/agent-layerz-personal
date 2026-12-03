#!/usr/bin/env bash
# Check that every skill has trigger evals:
#
#   evals/check-coverage.sh [LAYER_DIR]
#
# For each skills/<skill>/SKILL.md, evals/<skill>/trigger-queries.json must be a JSON list of
# {"query": "...", "should_trigger": true|false} with at least 8 queries that should trigger
# the skill and 8 near misses that should not. Exits 1 and names each skill that falls short.
# Needs only python3; it calls no model.
set -euo pipefail
layer="${1:-$(dirname "$0")/..}"
[ -d "$layer/skills" ] || { echo "check-coverage: no skills/ folder in $layer." >&2; exit 2; }
python3 -I - "$layer" <<'PY'
import json, pathlib, sys
layer = pathlib.Path(sys.argv[1])
MIN = 8
problems, checked = [], 0
for skill_md in sorted(layer.glob("skills/*/SKILL.md")):
    skill = skill_md.parent.name
    checked += 1
    f = layer / "evals" / skill / "trigger-queries.json"
    if not f.is_file():
        problems.append(f"{skill}: no evals/{skill}/trigger-queries.json")
        continue
    try:
        rows = json.loads(f.read_text(encoding="utf-8"))
    except (ValueError, UnicodeDecodeError) as e:
        problems.append(f"{skill}: trigger-queries.json is not valid JSON ({e})")
        continue
    if not isinstance(rows, list) or not all(
        isinstance(r, dict) and isinstance(r.get("query"), str) and r["query"].strip()
        and isinstance(r.get("should_trigger"), bool) for r in rows
    ):
        problems.append(f"{skill}: every entry needs a non-empty 'query' and a true/false 'should_trigger'")
        continue
    pos = sum(r["should_trigger"] for r in rows)
    neg = len(rows) - pos
    if pos < MIN or neg < MIN:
        problems.append(f"{skill}: {pos} should trigger and {neg} should not; at least {MIN} of each are needed")
    queries = [r["query"].strip() for r in rows]
    if len(set(queries)) != len(queries):
        problems.append(f"{skill}: a query appears twice")
for p in problems:
    print("check-coverage: " + p)
print(f"check-coverage: {checked} skills, {len(problems)} problems")
sys.exit(1 if problems or checked == 0 else 0)
PY
