#!/usr/bin/env bash
# Known vulnerabilities in the Dart and Flutter packages an app resolves, with osv-scanner at a pinned version
# run through mise.
#
#   flutter-deps.sh DIR
#
# Settings (environment):
#   GR_OSV_SCANNER_VERSION   osv-scanner release (default 2.7.1, as in gr-swift-ios;
#                            supports the pub ecosystem)
#
# Every pubspec.lock under DIR (not in build or vendored folders) is copied into an empty
# temporary folder and scanned there, so an osv-scanner.toml in the repository (which can ignore
# vulnerabilities) is never loaded.
#
# Network: osv-scanner sends the names and versions of the resolved open-source packages to the
# OSV database (api.osv.dev); nothing else leaves the machine. That is the purpose of the check.
# mise downloads the pinned release on first use.
#
# What it cannot do: git and path dependencies carry no published version and cannot be matched;
# native libraries vendored by plugins (Gradle, CocoaPods) are not covered; a clean result means
# "no known advisory", not "safe". Licences are not checked (the audit's DEP-07 list and
# flutter-freshness.sh cover the known paid ones).
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: flutter-deps.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "flutter-deps: options are not accepted; give one folder." >&2; exit 2 ;; esac
case "$d" in *:*) echo "flutter-deps: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "flutter-deps: cannot read the folder given." >&2; exit 2; }
src="$(cd -P "$d" && pwd -P)"
version="${GR_OSV_SCANNER_VERSION:-2.7.1}"
printf '%s' "$version" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "flutter-deps: GR_OSV_SCANNER_VERSION must be a release number like 2.7.1." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "flutter-deps: needs python3." >&2; exit 2; }
command -v mise >/dev/null 2>&1 || { echo "flutter-deps: needs mise to run osv-scanner $version." >&2; exit 2; }
work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
n=$(python3 -I - "$src" "$work/scan" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
skip = {".git", ".dart_tool", "build", ".gradle", "node_modules", ".fvm", "Pods", "ephemeral", "vendor", ".pub-cache"}
n = 0
for base, dirs, files in os.walk(src, followlinks=False):
    dirs[:] = [x for x in dirs if x not in skip]
    if "pubspec.lock" in files and not os.path.islink(os.path.join(base, "pubspec.lock")):
        out = os.path.join(dst, "%02d" % n)
        os.makedirs(out)
        shutil.copyfile(os.path.join(base, "pubspec.lock"), os.path.join(out, "pubspec.lock"))
        print("flutter-deps: %02d = %s" % (n, os.path.relpath(os.path.join(base, "pubspec.lock"), src)), file=sys.stderr)
        n += 1
print(n)
PY
)
[ "$n" -gt 0 ] || { echo "flutter-deps: no pubspec.lock under the folder: nothing to scan (DEP-01 for an application)."; exit 0; }
echo "flutter-deps: osv-scanner $version on $n pubspec.lock file(s)"
cd "$work"
set +e
MISE_CEILING_PATHS="$work" mise exec "aqua:google/osv-scanner@$version" -- \
  osv-scanner scan source -r --format json "$work/scan" > "$work/osv.json" 2> "$work/osv.err"
rc=$?
set -e
python3 -I - "$work/osv.json" "$work/osv.err" "$rc" <<'PY'
import json, sys
path, err, rc = sys.argv[1], sys.argv[2], int(sys.argv[3])
try:
    data = json.load(open(path, encoding="utf-8"))
except ValueError:
    print("flutter-deps: osv-scanner produced no JSON (exit %d); not checked. Its error output:" % rc)
    print(open(err, encoding="utf-8", errors="replace").read()[-2000:])
    sys.exit(0)
pkgs, vulns = 0, []
for res in data.get("results") or []:
    for p in res.get("packages") or []:
        pkgs += 1
        pk = p.get("package") or {}
        for v in p.get("vulnerabilities") or []:
            sev = ",".join(s.get("score", "") for s in v.get("severity") or []) or "unscored"
            fixed = sorted({e["fixed"] for a in v.get("affected") or [] for r in a.get("ranges") or [] for e in r.get("events") or [] if "fixed" in e})
            vulns.append((pk.get("name"), pk.get("version"), v.get("id"), ",".join(v.get("aliases") or []), sev, (v.get("summary") or "").strip()[:140], ",".join(fixed[:3]) or "none listed"))
import re
log = open(err, encoding="utf-8", errors="replace").read()
scanned = sum(int(n) for n in re.findall(r"found (\d+) packages", log))
print("flutter-deps: %d packages scanned, %d known vulnerabilities (osv-scanner exit %d)" % (scanned, len(vulns), rc))
for name, ver, vid, aliases, sev, summary, fixed in vulns:
    print("  [DEP-06] %s %s: %s%s, severity %s, fixed in %s: %s" % (name, ver, vid, " (" + aliases + ")" if aliases else "", sev, fixed, summary))
if scanned == 0 and not vulns:
    print("flutter-deps: osv-scanner reported no packages: only git or path dependencies, or an unreadable lock file; treat as not checked.")
PY
