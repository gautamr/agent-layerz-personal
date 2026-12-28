#!/usr/bin/env bash
# Build checks for a Kotlin Multiplatform / Compose Multiplatform repository with the project's own
# Gradle wrapper: static analysis, tests on the JVM and Android targets (and iOS on macOS with
# Xcode), Android Lint, and coverage when Kover is applied.
#
#   kmp-check.sh DIR
#
# Settings (environment):
#   GR_KMP_ALLOW_BUILD=1    required: the owner's opt-in. Gradle runs the project's build scripts,
#                           plugins and tests: arbitrary code the project chose. Without it the
#                           script refuses (exit 3).
#   GR_KMP_CHECK_TASKS      Gradle tasks to run, space-separated (default: chosen from what the
#                           build applies: detekt, ktlintCheck or spotlessCheck, allTests or test,
#                           lint, koverXmlReport). Only names made of letters, digits, : - _.
#
# Runs ./gradlew from DIR (never a global gradle) with --console=plain --continue, so one failing
# task does not hide the others, and --no-daemon so nothing outlives the run. Exit 0 with a report
# (failing tasks are reported, not fatal), 2 for bad input, 3 when it cannot run here.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: kmp-check.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "kmp-check: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "kmp-check: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "kmp-check: cannot read the folder given." >&2; exit 2; }
tasks="${GR_KMP_CHECK_TASKS:-}"
if [ -n "$tasks" ]; then
  printf '%s' "$tasks" | grep -Eq '^[A-Za-z0-9:_ -]+$' || { echo "kmp-check: GR_KMP_CHECK_TASKS takes task names only." >&2; exit 2; }
  case " $tasks " in *" -"*) echo "kmp-check: GR_KMP_CHECK_TASKS takes task names, not options." >&2; exit 2 ;; esac
fi
root="$(cd -P "$d" && pwd -P)"
[ -f "$root/settings.gradle.kts" ] || [ -f "$root/settings.gradle" ] || { echo "kmp-check: no settings.gradle(.kts) in the folder given; give the build root." >&2; exit 2; }
if [ "${GR_KMP_ALLOW_BUILD:-}" != "1" ]; then
  echo "kmp-check: not run. Gradle executes the project's build scripts, plugins and tests;"
  echo "  the owner opts in with GR_KMP_ALLOW_BUILD=1 for this run. Record it under NOT CHECKED."
  exit 3
fi
[ -x "$root/gradlew" ] || { echo "kmp-check: no executable ./gradlew (BLD-04); not checked."; exit 3; }
command -v java >/dev/null 2>&1 || [ -n "${JAVA_HOME:-}" ] || { echo "kmp-check: no JDK here; not checked."; exit 3; }

cd "$root"
if [ -z "$tasks" ]; then
  all=$(cat settings.gradle* build.gradle* gradle/libs.versions.toml 2>/dev/null; find . -name 'build.gradle*' -not -path './build/*' -not -path '*/build/*' -exec cat {} + 2>/dev/null || true)
  tasks=""
  printf '%s' "$all" | grep -q 'detekt' && tasks="$tasks detekt"
  printf '%s' "$all" | grep -q 'ktlint' && tasks="$tasks ktlintCheck"
  printf '%s' "$all" | grep -q 'spotless' && tasks="$tasks spotlessCheck"
  if printf '%s' "$all" | grep -q 'multiplatform'; then tasks="$tasks allTests"; else tasks="$tasks test"; fi
  printf '%s' "$all" | grep -q 'com.android.application\|androidApplication' && tasks="$tasks lint"
  printf '%s' "$all" | grep -q 'kover' && tasks="$tasks koverXmlReport"
fi
if [ "$(uname -s)" != "Darwin" ] || ! command -v xcodebuild >/dev/null 2>&1; then
  ios_note="iOS targets: not built or tested (needs macOS with Xcode); allTests runs only the targets this machine can run"
else
  ios_note="iOS targets: tested by allTests where the build declares them"
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo "kmp-check: ./gradlew$tasks --continue"
rc=0
# shellcheck disable=SC2086 # task names are validated above and must split
./gradlew $tasks --continue --console=plain --no-daemon > "$work/gradle.log" 2>&1 || rc=$?
echo ""
echo "== gradle (exit $rc)"
grep -E '^> Task .*FAILED|FAILURE:|BUILD (SUCCESSFUL|FAILED)|tests completed|[0-9]+ tests? failed|^e: |^w: ' "$work/gradle.log" | head -n 80 || true
echo ""
echo "== last lines"
tail -n 30 "$work/gradle.log"
echo ""
echo "REPORTS"
find . -path '*/build/reports/*' \( -name 'index.html' -o -name '*.xml' -o -name '*.sarif' \) -newer "$work/gradle.log" 2>/dev/null \
  | grep -E 'detekt|ktlint|lint-results|kover|tests' | head -n 20 || true
echo ""
echo "NOT CHECKED"
echo "  $ios_note"
echo "  instrumented and device tests (connectedAndroidTest, Maestro), screenshot tests that need recorded baselines, performance on a device (Macrobenchmark)"
