#!/usr/bin/env bash
# Unused code in an iOS app or Swift package, with Periphery at a pinned version run through mise.
#
#   ios-deadcode.sh DIR SCHEME
#
# Settings (environment):
#   GR_IOS_ALLOW_BUILD    must be 1: Periphery builds the project to read its index, which runs the
#                         project's code (build phases, plugins, macros). The owner exports it; the
#                         review guard refuses it on the command line.
#   GR_PERIPHERY_VERSION  Periphery release (default 3.8.0)
#
# Exit status: 0 when the summary is printed, 2 for bad arguments, 3 when it cannot run here.
#
# It retains what is used only by synthesised or runtime code (SwiftUI previews, Codable, Equatable
# and Hashable properties, Objective-C accessible members). A .periphery.yml in the project is
# used when present. Results are candidates: code reached only from a configuration, target or
# scheme that was not built (#if DEBUG, extensions, other schemes), from Interface Builder, or by
# reflection, appears unused. Confirm each one by searching for its name.
set -euo pipefail
[ $# -eq 2 ] || { echo "usage: ios-deadcode.sh DIR SCHEME" >&2; exit 2; }
d="$1"; scheme="$2"
case "$d" in -*|*:*) echo "ios-deadcode: give a local folder, no options or URLs." >&2; exit 2 ;; esac
printf '%s' "$scheme" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9 _.-]{0,63}$' || { echo "ios-deadcode: the scheme name may hold letters, digits, spaces, dots, dashes and underscores only." >&2; exit 2; }
[ -d "$d" ] && [ -r "$d" ] || { echo "ios-deadcode: cannot read the folder given." >&2; exit 2; }
version="${GR_PERIPHERY_VERSION:-3.8.0}"
printf '%s' "$version" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "ios-deadcode: GR_PERIPHERY_VERSION must be a release number." >&2; exit 2; }
[ "${GR_IOS_ALLOW_BUILD:-0}" = 1 ] || { echo "ios-deadcode: not run. Periphery builds the project, which executes its code; the owner must export GR_IOS_ALLOW_BUILD=1 to allow it. Record this under 'not checked'." >&2; exit 3; }
src="$(cd -P "$d" && pwd -P)"
command -v mise >/dev/null 2>&1 || { echo "ios-deadcode: needs mise to run Periphery $version." >&2; exit 3; }
command -v python3 >/dev/null 2>&1 || { echo "ios-deadcode: needs python3." >&2; exit 3; }

args=(scan --schemes "$scheme" --format json --relative-results --quiet --disable-update-check
      --retain-swift-ui-previews --retain-codable-properties --retain-equatable-properties
      --retain-hashable-properties --retain-objc-accessible)
ws=$(find "$src" -maxdepth 2 -name '*.xcworkspace' -not -path '*.xcodeproj/*' -not -path '*/Pods/*' | head -n 1)
pj=$(find "$src" -maxdepth 2 -name '*.xcodeproj' -not -path '*/Pods/*' | head -n 1)
if [ -n "$ws" ] || [ -n "$pj" ]; then
  xcodebuild -version >/dev/null 2>&1 || { echo "ios-deadcode: not run: Periphery needs Xcode to index an app project (only the Command Line Tools are selected). Record this under 'not checked'." >&2; exit 3; }
  args+=(--project "${ws:-$pj}")
elif [ ! -f "$src/Package.swift" ]; then
  echo "ios-deadcode: no .xcworkspace, .xcodeproj or Package.swift in the folder." >&2; exit 2
fi
[ -f "$src/.periphery.yml" ] && [ ! -L "$src/.periphery.yml" ] && args+=(--config "$src/.periphery.yml")

work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
echo "ios-deadcode: Periphery $version, scheme '$scheme'${ws:+, workspace}${pj:+, project}"
cd "$src"
set +e
mise exec "aqua:peripheryapp/periphery@$version" -- periphery "${args[@]}" -- \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work/dd" CODE_SIGNING_ALLOWED=NO \
  > "$work/periphery.json" 2> "$work/periphery.err"
rc=$?
set -e
python3 -I - "$work/periphery.json" "$work/periphery.err" "$rc" <<'PY'
import json, sys, collections
path, err, rc = sys.argv[1], sys.argv[2], int(sys.argv[3])
try:
    rows = json.load(open(path, encoding="utf-8"))
except ValueError:
    print("ios-deadcode: Periphery produced no results (exit %d); not checked. Its error output:" % rc)
    print(open(err, encoding="utf-8", errors="replace").read()[-3000:])
    sys.exit(0)
by = collections.Counter((",".join(r.get("hints") or ["unused"]), r.get("kind")) for r in rows)
print("ios-deadcode: %d results (candidates; confirm each by searching for the name)" % len(rows))
for (hint, kind), n in sorted(by.items(), key=lambda kv: -kv[1]):
    print("  %-28s %-28s %5d" % (hint, kind, n))
for r in sorted(rows, key=lambda r: r.get("location") or "")[:300]:
    print("  [DED-02] %s %s %s '%s'" % (r.get("location"), ",".join(r.get("hints") or ["unused"]), r.get("kind"), r.get("name")))
PY
