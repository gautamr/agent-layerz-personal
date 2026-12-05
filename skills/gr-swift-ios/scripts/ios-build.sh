#!/usr/bin/env bash
# Build an iOS app or Swift package with strict diagnostics, or run its tests with coverage, and
# summarise the result for a review.
#
#   ios-build.sh DIR SCHEME
#
# Settings (environment):
#   GR_IOS_ALLOW_BUILD     must be 1. A build runs the project's own code (Run Script phases,
#                          package plugins, macros, and in test mode the tests), so the owner opts
#                          in for each session by exporting it; the review guard refuses it on the
#                          command line.
#   GR_IOS_BUILD_MODE      diagnostics (default): a clean build for the simulator with
#                          SWIFT_STRICT_CONCURRENCY=complete and slow type-check warnings, the
#                          compiler warnings grouped by kind, then SwiftLint's analyzer rules on the
#                          build log. test: the scheme's tests on an available iPhone simulator with
#                          code coverage, then the failures and coverage per target and file.
#   GR_SWIFTLINT_VERSION   SwiftLint release for the analyzer rules (default 0.65.1)
#
# Exit status: 0 when the summary is printed (even with build or test failures, which are reported),
# 2 for bad arguments, 3 when it cannot run here (not allowed, no Xcode, no simulator).
#
# Everything is written to an empty temporary folder (derived data, result bundle, logs) and
# removed afterwards. Macro and package-plugin validation are never skipped: a macro that has not
# been trusted in Xcode stops the build, and the output says so. Package resolution may fetch the
# packages the project names (network).
set -euo pipefail
[ $# -eq 2 ] || { echo "usage: ios-build.sh DIR SCHEME" >&2; exit 2; }
d="$1"; scheme="$2"
case "$d" in -*|*:*) echo "ios-build: give a local folder, no options or URLs." >&2; exit 2 ;; esac
printf '%s' "$scheme" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 _.-]{0,63}$' || { echo "ios-build: the scheme name may hold letters, digits, spaces, dots, dashes and underscores only." >&2; exit 2; }
[ -d "$d" ] && [ -r "$d" ] || { echo "ios-build: cannot read the folder given." >&2; exit 2; }
mode="${GR_IOS_BUILD_MODE:-diagnostics}"
case "$mode" in diagnostics|test) ;; *) echo "ios-build: GR_IOS_BUILD_MODE must be diagnostics or test." >&2; exit 2 ;; esac
lint_version="${GR_SWIFTLINT_VERSION:-0.65.1}"
printf '%s' "$lint_version" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "ios-build: GR_SWIFTLINT_VERSION must be a release number." >&2; exit 2; }
[ "${GR_IOS_ALLOW_BUILD:-0}" = 1 ] || { echo "ios-build: not run. Building executes the project's code (build phases, plugins, macros, tests); the owner must export GR_IOS_ALLOW_BUILD=1 to allow it. Record this under 'not checked'." >&2; exit 3; }
src="$(cd -P "$d" && pwd -P)"
command -v python3 >/dev/null 2>&1 || { echo "ios-build: needs python3." >&2; exit 3; }

container=()
ws=$(find "$src" -maxdepth 2 -name '*.xcworkspace' -not -path '*.xcodeproj/*' -not -path '*/Pods/*' | head -n 1)
pj=$(find "$src" -maxdepth 2 -name '*.xcodeproj' -not -path '*/Pods/*' | head -n 1)
if [ -n "$ws" ]; then container=(-workspace "$ws"); elif [ -n "$pj" ]; then container=(-project "$pj"); fi

work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT

if [ ${#container[@]} -eq 0 ]; then
  [ -f "$src/Package.swift" ] || { echo "ios-build: no .xcworkspace, .xcodeproj or Package.swift in the folder." >&2; exit 2; }
  command -v swift >/dev/null 2>&1 || { echo "ios-build: not run: no Swift toolchain." >&2; exit 3; }
  cd "$src"
  if [ "$mode" = diagnostics ]; then
    echo "ios-build: swift build (package), strict concurrency complete"
    set +e; swift build --scratch-path "$work/.build" -Xswiftc -strict-concurrency=complete > "$work/build.log" 2>&1; rc=$?; set -e
  else
    echo "ios-build: swift test (package) with coverage"
    set +e; swift test --scratch-path "$work/.build" --enable-code-coverage > "$work/build.log" 2>&1; rc=$?; set -e
    cov=$(swift test --scratch-path "$work/.build" --show-codecov-path 2>/dev/null || true)
    [ -n "$cov" ] && [ -f "$cov" ] && cp "$cov" "$work/codecov.json"
  fi
  echo "ios-build: exit $rc"
else
  xcodebuild -version >/dev/null 2>&1 || { echo "ios-build: not run: xcodebuild needs Xcode (only the Command Line Tools are selected). Record this under 'not checked'." >&2; exit 3; }
  echo "ios-build: $(xcodebuild -version | tr '\n' ' '), ${container[1]#"$src"/}, scheme '$scheme', mode $mode"
  common=("${container[@]}" -scheme "$scheme" -derivedDataPath "$work/dd" CODE_SIGNING_ALLOWED=NO)
  if [ "$mode" = diagnostics ]; then
    set +e
    # shellcheck disable=SC2016 # $(inherited) is for xcodebuild to expand, not the shell
    xcodebuild clean build "${common[@]}" -destination 'generic/platform=iOS Simulator' \
      -resultBundlePath "$work/build.xcresult" SWIFT_STRICT_CONCURRENCY=complete \
      'OTHER_SWIFT_FLAGS=$(inherited) -Xfrontend -warn-long-function-bodies=200 -Xfrontend -warn-long-expression-type-checking=200' \
      > "$work/build.log" 2>&1
    rc=$?
    set -e
    echo "ios-build: xcodebuild exit $rc"
  else
    udid=$(xcrun simctl list devices available --json 2>/dev/null | python3 -I -c '
import json, sys
d = json.load(sys.stdin).get("devices", {})
for rt in sorted((k for k in d if "iOS" in k), reverse=True):
    for dev in d[rt]:
        if dev.get("name", "").startswith("iPhone"):
            print(dev["udid"]); raise SystemExit
' || true)
    [ -n "$udid" ] || { echo "ios-build: not run: no available iPhone simulator." >&2; exit 3; }
    set +e
    xcodebuild test "${common[@]}" -destination "id=$udid" -resultBundlePath "$work/test.xcresult" \
      -enableCodeCoverage YES > "$work/build.log" 2>&1
    rc=$?
    set -e
    echo "ios-build: xcodebuild test exit $rc (simulator $udid)"
    xcrun xcresulttool get test-results summary --path "$work/test.xcresult" --compact > "$work/summary.json" 2>/dev/null || true
    xcrun xccov view --report --json "$work/test.xcresult" > "$work/coverage.json" 2>/dev/null || true
  fi
fi

if grep -q "must be enabled before it can be used\|Validate Plug-In\|plugin.*must be trusted\|has not been trusted" "$work/build.log" 2>/dev/null; then
  echo "ios-build: a macro or package plugin has not been trusted on this machine; the build stopped there. Trust it in Xcode after reviewing it, then run again."
fi

python3 -I - "$work" "$src/" "$mode" <<'PY'
import json, os, re, sys, collections
work, src, mode = sys.argv[1], sys.argv[2], sys.argv[3]
log = open(os.path.join(work, "build.log"), encoding="utf-8", errors="replace").read()
diag = re.compile(r"^(/[^:\n]+):(\d+):(\d+): (warning|error): (.+)$", re.M)
kinds = [
    ("concurrency", r"Sendable|actor-isolated|main actor|MainActor|data race|nonisolated|isolat|concurren|@preconcurrency|global actor|task-isolated"),
    ("slow type-check", r"took \d+ms to type-check|instance method .* took|global function .* took"),
    ("deprecation", r"deprecated|renamed"),
    ("unused", r"never used|never mutated|unused|was never read"),
    ("optional and conversion", r"implicitly coerced|forced unwrap|always succeeds|always fails|will never be executed"),
]
seen, rows = set(), []
for m in diag.finditer(log):
    path, line, _, sev, msg = m.groups()
    if not path.startswith(src):
        continue
    key = (path, line, msg)
    if key in seen:
        continue
    seen.add(key)
    kind = next((k for k, rx in kinds if re.search(rx, msg)), "other")
    rows.append((sev, kind, path[len(src):], int(line), msg.strip()))
count = collections.Counter((r[0], r[1]) for r in rows)
print("compiler diagnostics in the project's own files: %d errors, %d warnings" % (
    sum(v for (s, _), v in count.items() if s == "error"), sum(v for (s, _), v in count.items() if s == "warning")))
for (sev, kind), n in sorted(count.items(), key=lambda kv: (kv[0][0] != "error", -kv[1])):
    print("  %-8s %-24s %5d" % (sev, kind, n))
for sev, kind, path, line, msg in sorted(rows, key=lambda r: (r[0] != "error", r[1], r[2], r[3]))[:250]:
    print("  %s:%d %s [%s] %s" % (path, line, sev, kind, msg[:220]))
if not rows:
    tail = "\n".join(l for l in log.splitlines()[-25:] if l.strip())
    print("(no file diagnostics; last lines of the log:)\n" + tail)

def load(name):
    try:
        return json.load(open(os.path.join(work, name), encoding="utf-8"))
    except (OSError, ValueError):
        return None
s = load("summary.json")
if mode == "test" and s:
    print("tests: result %s, %s total, %s passed, %s failed, %s skipped, %s expected failures" % (
        s.get("result"), s.get("totalTestCount"), s.get("passedTests"), s.get("failedTests"), s.get("skippedTests"), s.get("expectedFailures")))
    for f in (s.get("testFailures") or [])[:40]:
        print("  FAILED %s (%s): %s" % (f.get("testName"), f.get("targetName"), (f.get("failureText") or "").strip()[:200]))
elif mode == "test" and not os.path.exists(os.path.join(work, "codecov.json")):
    print("tests: no result summary (the build or the test run failed before results were written)")
elif mode == "test":
    m = re.search(r"Executed (\d+) tests?, with (\d+) failures?", log)
    t = re.search(r"Test run with (\d+) tests? (?:in \d+ suites? )?(passed|failed)", log)
    print("tests (swift test): %s" % ("; ".join(x for x in (m and "XCTest %s run, %s failed" % m.groups(), t and "Swift Testing %s tests %s" % t.groups()) if x) or "see the log; exit status above"))
pc = load("codecov.json")
if mode == "test" and pc:
    data = (pc.get("data") or [{}])[0]
    lines = (data.get("totals") or {}).get("lines") or {}
    print("line coverage overall (llvm-cov, includes dependencies' sources if built): %.1f%%" % (lines.get("percent") or 0))
    files = [((f.get("summary") or {}).get("lines") or {}, (f.get("filename") or "")) for f in data.get("files") or []]
    own = [(l.get("percent", 0), l.get("count", 0), n.replace(src, "")) for l, n in files if n.startswith(src) and "/.build/" not in n and "/Tests/" not in n]
    print("  least covered files with 30+ executable lines:")
    for cov, n, path in sorted(x for x in own if x[1] >= 30)[:20]:
        print("    %5.1f%% %5d  %s" % (cov, n, path))
    print("  files with no coverage at all: %d of %d" % (sum(1 for x in own if x[0] == 0), len(own)))
c = load("coverage.json")
if mode == "test" and c:
    print("line coverage overall: %.1f%%" % (100 * (c.get("lineCoverage") or 0)))
    files = []
    for t in c.get("targets") or []:
        print("  target %-30s %5.1f%% of %d lines" % (t.get("name"), 100 * (t.get("lineCoverage") or 0), t.get("executableLines") or 0))
        for f in t.get("files") or []:
            files.append((f.get("lineCoverage") or 0, f.get("executableLines") or 0, (f.get("path") or "").replace(src, "")))
    big = [f for f in files if f[1] >= 30]
    print("  least covered files with 30+ executable lines:")
    for cov, n, path in sorted(big)[:20]:
        print("    %5.1f%% %5d  %s" % (100 * cov, n, path))
    print("  files with no coverage at all: %d of %d" % (sum(1 for f in files if f[0] == 0), len(files)))
PY

if [ "$mode" = diagnostics ] && [ ${#container[@]} -gt 0 ] && command -v mise >/dev/null 2>&1; then
  echo "ios-build: SwiftLint $lint_version analyzer rules (unused_import, capture_variable, typesafe_array_init) on the build log"
  printf 'analyzer_rules: [unused_import, capture_variable, typesafe_array_init]\n' > "$work/.swiftlint.yml"
  cd "$work"
  set +e
  MISE_CEILING_PATHS="$work" mise exec "aqua:realm/SwiftLint@$lint_version" -- \
    swiftlint analyze --quiet --config "$work/.swiftlint.yml" --compiler-log-path "$work/build.log" 2>&1 \
    | sed "s#$src/##" | head -n 200
  set -e
fi
