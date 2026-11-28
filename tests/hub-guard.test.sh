#!/usr/bin/env bash
# Replays hook inputs against hooks/scripts/hub-guard.sh and checks allow or deny.
# Run from anywhere: bash tests/hub-guard.test.sh. It builds throwaway fixture hubs under
# $TMPDIR; the guard itself opens no file other than the fixtures' layer.yaml files.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
guard="$here/hooks/scripts/hub-guard.sh"
fx="${TMPDIR:-/tmp}/hub-guard-test"; rm -rf "$fx"; mkdir -p "$fx"
fx=$(cd -P "$fx" && pwd -P)

# A personal layer and an unrelated client layer.
mkdir -p "$fx/personal/skills" "$fx/personal/.git" "$fx/personal/.claude/agent-memory" "$fx/other"
printf 'name: personal\nkind: personal\n' > "$fx/personal/layer.yaml"
printf 'name: other\nkind: client\n' > "$fx/other/layer.yaml"
ln -sfn "$fx/personal" "$fx/personal-link"
ln -sfn "$fx/personal/.git" "$fx/personal/skills/git-link"
mkdir -p "$fx/personal-evil"
# Hubs: personal first, personal by symlink, a client layer first, no path entry, not a hub.
mk_hub() { mkdir -p "$fx/$1/layer"; printf 'name: h\n' > "$fx/$1/layer/layer.yaml"; printf '%s\n' "$2" > "$fx/$1/layer.yaml"; }
mk_hub hub     $'stack:\n  - source: path:../personal\n    ref: v1'
mk_hub hublink $'stack:\n  - source: path:../personal-link'
mk_hub hubclnt $'stack:\n  - source: path:../other'
mk_hub hubgit  $'stack:\n  - source: git:https://example.invalid/personal'
mkdir -p "$fx/nothub"

pass=0 fail=0
run() { # want project-dir file-path
  local want=$1 proj=$2 p=$3 out rc got
  out=$(jq -nc --arg p "$p" '{tool_name:"Write",tool_input:{file_path:$p}}' | CLAUDE_PROJECT_DIR="$proj" bash "$guard" 2>&1); rc=$?
  case $rc in 0) got=allow ;; 2) got=deny ;; *) got="exit$rc" ;; esac
  if [ "$got" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL want=$want got=$got proj=${proj##*/} $p${out:+ | $out}"; fi
}

H="$fx/hub" P="$fx/personal"
# The hub itself, and the personal layer source.
run allow "$H" "$H/notes.md"
run allow "$H" "$P/skills/x/SKILL.md"
run allow "$H" "$P/agents/new.md"
run allow "$H" "$P/.claude/agent-memory/r/m.md"
run allow "$fx/hublink" "$P/skills/x.md"
# Protected inside the personal layer, in any letter case.
for p in "$P/.git/config" "$P/.GIT/config" "$P/.Git/hooks/pre-commit" "$P/skills/git-link/config" \
  "$P/.claude/settings.json" "$P/.Claude/settings.json" "$P/.CLAUDE/hooks/x.sh" \
  "$P/AGENTS.md" "$P/Agents.md" "$P/CLAUDE.md" "$P/claude.local.md" "$P/GEMINI.md" "$P/.mcp.json" "$P/layer.lock" \
  "$P/.env" "$P/.ENV" "$P/.env.local" "$P/dev.env" "$P/x.tfvars" "$P/x.TFVARS" "$P/x.tfvars.json" "$P/x.tfstate.backup" \
  "$P/x.tfplan" "$P/id_ed25519" "$P/k.pem" "$P/k.p8" "$P/k.jks" "$P/keystore.properties" "$P/.git-credentials" \
  "$P/a-service-account.json" "$P/secrets/x.txt" "$P/.ssh/config"; do run deny "$H" "$p"; done
run allow "$H" "$P/config.env.example"
# Outside: siblings, prefixes, '..', and hubs without a personal first entry.
run deny "$H" "$fx/other/x.md"
run deny "$H" "$fx/personal-evil/x.md"
run deny "$H" "$P/../other/x.md"
run deny "$fx/hubclnt" "$P/skills/x.md"
run deny "$fx/hubclnt" "$fx/other/x.md"
run deny "$fx/hubgit" "$P/skills/x.md"
# Not a hub: the guard does nothing.
run allow "$fx/nothub" "$fx/other/x.md"

echo "hub-guard: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
