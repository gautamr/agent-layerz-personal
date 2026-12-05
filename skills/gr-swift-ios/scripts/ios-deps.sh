#!/usr/bin/env bash
# Known vulnerabilities in the Swift packages an app resolves, with osv-scanner at a pinned version
# run through mise.
#
#   ios-deps.sh DIR
#
# Settings (environment):
#   GR_OSV_SCANNER_VERSION   osv-scanner release (default 2.7.1; Package.resolved v2 and v3 are
#                            read by default since 2.4.0)
#
# Every Package.resolved under DIR (not in build or vendored folders) is copied into an empty
# temporary folder and scanned there, so an osv-scanner.toml in the repository (which can ignore
# vulnerabilities) is never loaded.
#
# Network: osv-scanner sends the names and versions of the resolved open-source packages to the
# OSV database (api.osv.dev); nothing else leaves the machine. That is the purpose of the check.
# mise downloads the pinned release on first use.
#
# What it cannot do: packages pinned to a branch or revision carry no version and cannot be
# matched; Package.resolved v1 files and CocoaPods are not covered; a clean result means "no known
# advisory", not "safe". Licences are not checked.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: ios-deps.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "ios-deps: options are not accepted; give one folder." >&2; exit 2 ;; esac
case "$d" in *:*) echo "ios-deps: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "ios-deps: cannot read the folder given." >&2; exit 2; }
src="$(cd -P "$d" && pwd -P)"
version="${GR_OSV_SCANNER_VERSION:-2.7.1}"
printf '%s' "$version" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "ios-deps: GR_OSV_SCANNER_VERSION must be a release number like 2.7.1." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ios-deps: needs python3." >&2; exit 2; }
command -v mise >/dev/null 2>&1 || { echo "ios-deps: needs mise to run osv-scanner $version." >&2; exit 2; }
work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
n=$(python3 -I - "$src" "$work/scan" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
skip = {".git", "DerivedData", "Pods", ".build", "Carthage", "build", "node_modules", "SourcePackages", "vendor"}
n = 0
for base, dirs, files in os.walk(src, followlinks=False):
    dirs[:] = [x for x in dirs if x not in skip]
    if "Package.resolved" in files and not os.path.islink(os.path.join(base, "Package.resolved")):
        out = os.path.join(dst, "%02d" % n)
        os.makedirs(out)
        shutil.copyfile(os.path.join(base, "Package.resolved"), os.path.join(out, "Package.resolved"))
        print("ios-deps: %02d = %s" % (n, os.path.relpath(os.path.join(base, "Package.resolved"), src)), file=sys.stderr)
        n += 1
print(n)
PY
)
[ "$n" -gt 0 ] || { echo "ios-deps: no Package.resolved under the folder: nothing to scan (DEP-01 if the app uses Swift packages)."; exit 0; }
echo "ios-deps: osv-scanner $version on $n Package.resolved file(s)"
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
    print("ios-deps: osv-scanner produced no JSON (exit %d); not checked. Its error output:" % rc)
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
print("ios-deps: %d packages scanned, %d known vulnerabilities (osv-scanner exit %d)" % (scanned, len(vulns), rc))
for name, ver, vid, aliases, sev, summary, fixed in vulns:
    print("  [DEP-04] %s %s: %s%s, severity %s, fixed in %s: %s" % (name, ver, vid, " (" + aliases + ")" if aliases else "", sev, fixed, summary))
if scanned == 0 and not vulns:
    print("ios-deps: osv-scanner reported no packages: an old Package.resolved format or branch pins; treat as not checked.")
PY
