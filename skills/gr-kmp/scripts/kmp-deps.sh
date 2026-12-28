#!/usr/bin/env bash
# Known vulnerabilities in the Maven dependencies of a Kotlin Multiplatform build, with
# osv-scanner at a pinned version run through mise.
#
#   kmp-deps.sh DIR
#
# Settings (environment):
#   GR_OSV_SCANNER_VERSION   osv-scanner release (default 2.7.1, as in gr-swift-ios and gr-flutter)
#
# What is scanned, best first:
#   1. every gradle.lockfile and buildscript-gradle.lockfile (all resolved versions, transitive
#      included: enable dependency locking to get them);
#   2. gradle/verification-metadata.xml (every artefact Gradle verified);
#   3. otherwise, the direct dependencies with concrete versions in gradle/libs.versions.toml and
#      inline coordinates in build files, written into a synthetic gradle.lockfile. This misses
#      transitive dependencies and BOM-managed versions: the report says so.
# Inputs are copied into an empty temporary folder and scanned there, so an osv-scanner.toml in
# the repository (which can ignore vulnerabilities) is never loaded.
#
# Network: osv-scanner sends Maven coordinates and versions of open-source packages to the OSV
# database (api.osv.dev); nothing else leaves the machine. mise downloads the pinned release on
# first use.
#
# What it cannot do: Swift packages and CocoaPods of the iOS app (use gr-swift-ios's ios-deps.sh),
# native libraries inside AARs, licences. A clean result means "no known advisory", not "safe".
set -euo pipefail
here=$(cd -P "$(dirname "$0")" && pwd -P)
[ $# -eq 1 ] || { echo "usage: kmp-deps.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "kmp-deps: options are not accepted; give one folder." >&2; exit 2 ;; esac
case "$d" in *://*) echo "kmp-deps: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "kmp-deps: cannot read the folder given." >&2; exit 2; }
src="$(cd -P "$d" && pwd -P)"
version="${GR_OSV_SCANNER_VERSION:-2.7.1}"
printf '%s' "$version" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "kmp-deps: GR_OSV_SCANNER_VERSION must be a release number like 2.7.1." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "kmp-deps: needs python3." >&2; exit 2; }
work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
mode=$(python3 -I "$here/lib/deps_inputs.py" "$src" "$work/scan")
case "$mode" in
  none) echo "kmp-deps: no lock files, verification metadata or versioned coordinates: nothing to scan (DEP-01)."; exit 0 ;;
  locked) echo "kmp-deps: osv-scanner $version on lock files and verification metadata" ;;
  synthetic:*) echo "kmp-deps: osv-scanner $version on ${mode#synthetic:} direct dependencies from the version catalog and build files (no lock files: transitive and BOM-managed versions are NOT covered; enable dependency locking, DEP-01)" ;;
esac
command -v mise >/dev/null 2>&1 || { echo "kmp-deps: needs mise to run osv-scanner $version; not checked."; exit 3; }
cd "$work"
set +e
MISE_CEILING_PATHS="$work" mise exec "aqua:google/osv-scanner@$version" -- \
  osv-scanner scan source -r --format json "$work/scan" > "$work/osv.json" 2> "$work/osv.err"
rc=$?
set -e
python3 -I - "$work/osv.json" "$work/osv.err" "$rc" <<'PY'
import json, re, sys
path, err, rc = sys.argv[1], sys.argv[2], int(sys.argv[3])
try:
    data = json.load(open(path, encoding="utf-8"))
except ValueError:
    print("kmp-deps: osv-scanner produced no JSON (exit %d); not checked. Its error output:" % rc)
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
log = open(err, encoding="utf-8", errors="replace").read()
scanned = sum(int(n) for n in re.findall(r"found (\d+) packages", log)) or pkgs
print("kmp-deps: %d packages scanned, %d known vulnerabilities (osv-scanner exit %d)" % (scanned, len(vulns), rc))
for name, ver, vid, aliases, sev, summary, fixed in vulns:
    print("  [DEP-06] %s %s: %s%s, severity %s, fixed in %s: %s" % (name, ver, vid, " (" + aliases + ")" if aliases else "", sev, fixed, summary))
PY
