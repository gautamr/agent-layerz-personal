#!/usr/bin/env bash
# Formatting, analyzer and tests with coverage for a Flutter app or Dart workspace, with the
# project's own pinned Flutter SDK.
#
#   flutter-check.sh DIR
#
# Settings (environment):
#   GR_FLUTTER_ALLOW_BUILD=1   required: the owner's opt-in. `flutter pub get` resolves packages,
#                              `flutter analyze` loads the project's analyzer plugins, and
#                              `flutter test` runs the project's tests: all of them run code the
#                              project chose. Without it the script refuses (exit 3).
#   GR_FLUTTER_CHECK_STEPS     which steps, comma-separated (default format,analyze,test).
#
# The SDK is the one the project pins: `mise exec -- flutter` when a mise config names flutter,
# `fvm flutter` when .fvmrc exists, else `flutter` on PATH (reported as unpinned). Packages are
# resolved with --enforce-lockfile, so a stale pubspec.lock fails here as it would in CI.
#
# Output: one block per step with its exit code and the last lines of its output, then a
# coverage summary (lines hit/found per package from coverage/lcov.info) and NOT CHECKED.
# Exit 0 with a report (failing steps are reported, not fatal), 2 for bad input, 3 when it cannot
# run here.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: flutter-check.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "flutter-check: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "flutter-check: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "flutter-check: cannot read the folder given." >&2; exit 2; }
steps="${GR_FLUTTER_CHECK_STEPS:-format,analyze,test}"
printf '%s' "$steps" | grep -Eq '^(format|analyze|test)(,(format|analyze|test))*$' \
  || { echo "flutter-check: GR_FLUTTER_CHECK_STEPS takes format, analyze and test, comma-separated." >&2; exit 2; }
root="$(cd -P "$d" && pwd -P)"
[ -f "$root/pubspec.yaml" ] || { echo "flutter-check: no pubspec.yaml in the folder given; give the app or workspace root." >&2; exit 2; }
if [ "${GR_FLUTTER_ALLOW_BUILD:-}" != "1" ]; then
  echo "flutter-check: not run. Resolving packages, analyzing with plugins and testing run the project's code;"
  echo "  the owner opts in with GR_FLUTTER_ALLOW_BUILD=1 for this run. Record it under NOT CHECKED."
  exit 3
fi

cd "$root"
if grep -Eqs '^[[:space:]]*flutter[[:space:]]*=' mise.toml .mise.toml 2>/dev/null && command -v mise >/dev/null 2>&1; then
  sdk=(mise exec -- flutter); dart=(mise exec -- dart); pin="mise"
elif [ -f .fvmrc ] && command -v fvm >/dev/null 2>&1; then
  sdk=(fvm flutter); dart=(fvm dart); pin="fvm"
elif command -v flutter >/dev/null 2>&1; then
  sdk=(flutter); dart=(dart); pin="PATH (unpinned: BLD-04)"
else
  echo "flutter-check: no Flutter SDK here (mise, fvm or flutter on PATH); not checked."
  exit 3
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo "flutter-check: SDK from $pin: $("${sdk[@]}" --version 2>/dev/null | head -n 1 || echo unknown)"

run() { # name, command...
  local name="$1"; shift
  local rc=0
  "$@" > "$work/$name.log" 2>&1 || rc=$?
  echo ""
  echo "== $name (exit $rc): $*"
  tail -n 40 "$work/$name.log"
}

run pub-get "${sdk[@]}" pub get --enforce-lockfile
case ",$steps," in *,format,*) run format "${dart[@]}" format --output=none --set-exit-if-changed . ;; esac
case ",$steps," in *,analyze,*) run analyze "${sdk[@]}" analyze --no-fatal-infos ;; esac
case ",$steps," in *,test,*)
  if [ -d test ] || grep -q '^workspace:' pubspec.yaml; then
    run test "${sdk[@]}" test --coverage --reporter=compact
  else
    echo ""; echo "== test: no test/ folder (TST-01)"
  fi ;;
esac

echo ""
echo "COVERAGE"
python3 -I - "$root" <<'PY'
import os, sys
root = sys.argv[1]
found = False
for base, dirs, files in os.walk(root):
    dirs[:] = [d for d in dirs if d not in (".git", ".dart_tool", "build", "node_modules")]
    if "lcov.info" in files and os.path.basename(base) == "coverage":
        found = True
        per = {}
        cur = None
        for line in open(os.path.join(base, "lcov.info"), encoding="utf-8", errors="replace"):
            if line.startswith("SF:"):
                cur = line[3:].strip()
            elif line.startswith("LF:") and cur:
                per.setdefault(cur, [0, 0])[0] += int(line[3:])
            elif line.startswith("LH:") and cur:
                per.setdefault(cur, [0, 0])[1] += int(line[3:])
        lf = sum(v[0] for v in per.values()); lh = sum(v[1] for v in per.values())
        print("  %s: %d/%d lines (%.1f%%) in %d files" % (os.path.relpath(os.path.dirname(base), root) or ".", lh, lf, 100.0 * lh / lf if lf else 0, len(per)))
        low = sorted(((v[1] / v[0] if v[0] else 1.0), f) for f, v in per.items() if v[0] >= 20)[:5]
        for ratio, f in low:
            print("      lowest: %s %.0f%%" % (os.path.relpath(f, root) if os.path.isabs(f) else f, 100 * ratio))
if not found:
    print("  no coverage/lcov.info produced")
PY
echo ""
echo "NOT CHECKED"
echo "  device and integration tests (patrol or integration_test on an emulator), goldens on another platform than CI's, performance in profile mode"
