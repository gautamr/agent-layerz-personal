#!/usr/bin/env bash
# PreToolUse hook for Edit and Write in a client hub: a hub session may read sibling
# repositories but never change them. Active only in a hub, recognised by the client layer it
# publishes at <repo>/layer/layer.yaml (agent-layerz hub layout). Everywhere else: allowed.
# Exception: a hub may change this personal layer's source repository, so the owner can improve
# the personal layer from whichever hub they are in. It is the first `- source: path:...` entry
# of the hub's layer.yaml, accepted only when its layer.yaml says kind: personal, and never its
# .git/, .claude/ (except .claude/agent-memory/), generated files or secret-bearing files.
set -u
input=$(cat)
root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
[ -f "$root/layer/layer.yaml" ] || exit 0
command -v jq >/dev/null 2>&1 || { echo "Blocked: jq is not installed; the hub guard cannot check this edit." >&2; exit 2; }
path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')
[ -n "$path" ] || exit 0
case "$path" in /*) abs="$path" ;; *) abs="$root/$path" ;; esac
case "$abs" in *..*) echo "Blocked: $path contains '..'." >&2; exit 2 ;; esac
case "$abs" in "$root"/*) exit 0 ;; esac

src=$(sed -n 's/^[[:space:]]*-[[:space:]]*source:[[:space:]]*path:\([^[:space:]#]*\).*/\1/p' "$root/layer.yaml" 2>/dev/null | head -n 1)
if [ -n "$src" ]; then
  case "$src" in /*) personal="$src" ;; *) personal="$root/$src" ;; esac
  personal=$(cd -P "$personal" 2>/dev/null && pwd -P) || personal=""
  if [ -n "$personal" ] && grep -qE '^kind:[[:space:]]*personal[[:space:]]*$' "$personal/layer.yaml" 2>/dev/null; then
    dir="${abs%/*}"; while [ ! -d "$dir" ]; do dir="${dir%/*}"; [ -n "$dir" ] || dir="/"; done
    real="$(cd -P "$dir" 2>/dev/null && pwd -P)${abs:${#dir}}"
    case "$real" in
      "$personal"/*)
        rel="${real:$((${#personal} + 1))}"
        case "/$rel/" in */.git/*) echo "Blocked: $path is inside the personal layer's .git/." >&2; exit 2 ;; esac
        case "/$rel/" in /.claude/agent-memory/*) ;; */.claude/*) echo "Blocked: $path is generated Claude configuration." >&2; exit 2 ;; esac
        case "${rel##*/}" in
          AGENTS.md|CLAUDE.md|CLAUDE.local.md|GEMINI.md|.mcp.json|layer.lock)
            echo "Blocked: $path is a generated file; change the layer source instead." >&2; exit 2 ;;
          .env|.env.*|*.env|.envrc|.npmrc|.netrc|*.pem|*.key|*.p12|*.tfvars|*.tfstate|*credentials*.json)
            echo "Blocked: $path is a secret-bearing file." >&2; exit 2 ;;
        esac
        exit 0 ;;
    esac
  fi
fi
echo "Blocked: $path is outside the hub. Change a sibling repository in a session started inside it." >&2
exit 2
