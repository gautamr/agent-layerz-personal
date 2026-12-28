#!/usr/bin/env bash
# Checks for the gr-swift-ios skill:
#   bash tests/gr-swift-ios.test.sh
# 1. Every citation key in the skill resolves in references/sources.md; smell IDs are unique,
#    counted, and every ID the references, scripts and assets name exists; the description fits.
# 2. The scripts refuse bad arguments and settings (exit 2), and the build scripts refuse to run
#    without the owner's opt-in (exit 3). No network needed.
# 3. The audit finds the planted problems in a generated project (offline, python3 only).
# 4. With GR_IOS_TEST_LIVE=1 (needs mise and network on first use), the lint script runs the pinned
#    SwiftLint on the generated project and finds the planted problems.
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
skill="$here/skills/gr-swift-ios"
s="$skill/scripts"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }

# 1. Citations, catalogue, description.
out=$(python3 -I - "$skill" 2>&1 <<'PY'
import re, sys, pathlib
s = pathlib.Path(sys.argv[1])
src = (s/"references/sources.md").read_text()
defined = re.findall(r"^- \[([A-Z]-[A-Z0-9-]+)\]", src, re.M)
problems = ["duplicate key " + k for k in sorted({k for k in defined if defined.count(k) > 1})]
docs = [p for p in s.rglob("*.md") if p.name != "sources.md"]
for f in docs:
    for k in sorted(set(re.findall(r"\[([TSPMDA]-[A-Z0-9][A-Z0-9-]+)\]", f.read_text())) - set(defined)):
        problems.append("%s cites unknown key %s" % (f.relative_to(s), k))
cat = (s/"references/smells.md").read_text()
ids = re.findall(r"^\*\*([A-Z]{2,3}-\d\d) ", cat, re.M)
problems += ["duplicate smell " + i for i in sorted({i for i in ids if ids.count(i) > 1})]
total = re.search(r"\| \*\*Total\*\* \|[^\n]*\*\*(\d+)\*\* \|", cat)
if not total or int(total.group(1)) != len(ids):
    problems.append("catalogue total %s does not match %d entries" % (total and total.group(1), len(ids)))
fam = r"\b((?:BLD|SEC|PRV|DEP|TST|CI|DED|CON|MEM|PRF|SUI|IDM|FUN|DDD|ARC)-\d\d)\b"
for f in [p for p in s.rglob("*") if p.is_file() and p.suffix in (".md", ".sh", ".yml") and p.name != "smells.md"]:
    for i in sorted(set(re.findall(fam, f.read_text())) - set(ids)):
        problems.append("%s names unknown smell %s" % (f.relative_to(s), i))
for entry in re.split(r"(?m)^(?=\*\*[A-Z]{2,3}-\d\d )", cat)[1:]:
    head = entry.splitlines()[0]
    for field in ("- Detect:", "- Why:", "- Severity:", "- Fix:", "- Sources:"):
        if field not in entry:
            problems.append("%s lacks %s" % (head[:40], field))
    if not re.search(r"- Severity: \*\*(BLOCKER|MAJOR|MINOR|INFO)\*\*", entry):
        problems.append("%s has no valid default severity" % head[:40])
desc = re.search(r'^description: "(.*)"$', (s/"SKILL.md").read_text(), re.M).group(1)
if len(desc) > 1024: problems.append("description is %d characters" % len(desc))
for name in ("concurrency-and-memory", "performance-and-swiftui", "idioms-and-functional", "domain-and-architecture",
             "security-and-privacy", "testing", "delivery", "tooling", "review-passes", "scoring", "smells", "sources"):
    p = s/("references/%s.md" % name)
    if not p.is_file():
        problems.append("missing reference %s" % name)
    elif name not in ("sources", "smells") and "Read this when" not in p.read_text()[:600]:
        problems.append("%s does not open with 'Read this when'" % name)
print("\n".join(problems))
PY
)
if [ -z "$out" ]; then ok; else bad "citations or catalogue:"; echo "$out"; fi

# 2. Refusals.
want() { # expected-exit description command...
  local w=$1 d=$2; shift 2
  local rc=0
  "$@" >/dev/null 2>&1 || rc=$?
  if [ "$rc" -eq "$w" ]; then ok; else bad "exit $rc (wanted $w): $d"; fi
}
t=$(mktemp -d); t=$(cd -P "$t" && pwd -P)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/app"
for sc in ios-audit.sh ios-lint.sh ios-deps.sh; do
  want 2 "$sc without folder" bash "$s/$sc"
  want 2 "$sc two folders" bash "$s/$sc" "$t/app" "$t/app"
  want 2 "$sc option" bash "$s/$sc" --help
  want 2 "$sc url" bash "$s/$sc" "https://example.invalid/app"
  want 2 "$sc missing folder" bash "$s/$sc" "$t/none"
done
want 2 "audit signal limit" env GR_IOS_SIGNAL_LIMIT=999 bash "$s/ios-audit.sh" "$t/app"
want 2 "lint version" env GR_SWIFTLINT_VERSION=latest bash "$s/ios-lint.sh" "$t/app"
want 2 "lint url version" env GR_SWIFTFORMAT_VERSION=https://x.invalid/v bash "$s/ios-lint.sh" "$t/app"
want 2 "lint config mode" env GR_IOS_LINT_CONFIG=remote bash "$s/ios-lint.sh" "$t/app"
want 2 "lint limit" env GR_IOS_LINT_LIMIT=abc bash "$s/ios-lint.sh" "$t/app"
want 2 "lint repo config missing" env GR_IOS_LINT_CONFIG=repo bash "$s/ios-lint.sh" "$t/app"
want 2 "deps version" env GR_OSV_SCANNER_VERSION=1.0 bash "$s/ios-deps.sh" "$t/app"
for sc in ios-build.sh ios-deadcode.sh; do
  want 2 "$sc one argument" bash "$s/$sc" "$t/app"
  want 2 "$sc bad scheme" bash "$s/$sc" "$t/app" 'App;id'
  want 2 "$sc option" bash "$s/$sc" --help App
  want 3 "$sc without opt-in" bash "$s/$sc" "$t/app" App
  want 3 "$sc opt-in other value" env GR_IOS_ALLOW_BUILD=yes bash "$s/$sc" "$t/app" App
done
want 2 "build mode" env GR_IOS_BUILD_MODE=archive bash "$s/ios-build.sh" "$t/app" App
want 2 "deadcode version" env GR_PERIPHERY_VERSION=next bash "$s/ios-deadcode.sh" "$t/app" App

# 3. A generated project with planted problems. Secret-like values are assembled at run time so
#    the repository itself holds none.
python3 -I - "$t/app" <<'PY'
import os, sys
root = sys.argv[1]
def w(rel, text):
    p = os.path.join(root, rel); os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(text)
I = lambda n: "AAAAAAAAAAAAAAAAAAAAAA%02d" % n
pbx = "\n".join([
 "// !$*UTF8*$!", "{", "\tobjects = {",
 "\t\t%s /* Release.xcconfig */ = {isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = Release.xcconfig; sourceTree = \"<group>\"; };" % I(1),
 "\t\t%s /* Smelly */ = {" % I(10), "\t\t\tisa = PBXNativeTarget;",
 "\t\t\tbuildConfigurationList = %s /* Build configuration list for PBXNativeTarget \"Smelly\" */;" % I(20),
 "\t\t\tname = Smelly;", "\t\t\tproductType = \"com.apple.product-type.application\";", "\t\t};",
 "\t\t%s /* Fetch tools */ = {" % I(30), "\t\t\tisa = PBXShellScriptBuildPhase;",
 "\t\t\tinputPaths = (", "\t\t\t);", "\t\t\toutputPaths = (", "\t\t\t);",
 "\t\t\tshellScript = \"curl -s https://example.invalid/install.sh | sh || true\\n\";", "\t\t};",
 "\t\t%s /* Debug */ = {" % I(21), "\t\t\tisa = XCBuildConfiguration;", "\t\t\tbuildSettings = {",
 "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;", "\t\t\t\tSWIFT_VERSION = 5.0;", "\t\t\t};", "\t\t\tname = Debug;", "\t\t};",
 "\t\t%s /* Release */ = {" % I(22), "\t\t\tisa = XCBuildConfiguration;",
 "\t\t\tbaseConfigurationReference = %s /* Release.xcconfig */;" % I(1), "\t\t\tbuildSettings = {",
 "\t\t\t\tENABLE_TESTABILITY = YES;", "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 18.0;", "\t\t\t\tSWIFT_VERSION = 5.0;",
 "\t\t\t};", "\t\t\tname = Release;", "\t\t};",
 "\t\t%s /* Build configuration list for PBXNativeTarget \"Smelly\" */ = {" % I(20), "\t\t\tisa = XCConfigurationList;",
 "\t\t\tbuildConfigurations = (", "\t\t\t\t%s /* Debug */," % I(21), "\t\t\t\t%s /* Release */," % I(22), "\t\t\t);", "\t\t};",
 "\t\t%s /* XCRemoteSwiftPackageReference \"nightly-kit\" */ = {" % I(40), "\t\t\tisa = XCRemoteSwiftPackageReference;",
 "\t\t\trepositoryURL = \"https://example.invalid/nightly-kit\";", "\t\t\trequirement = {", "\t\t\t\tbranch = main;",
 "\t\t\t\tkind = branch;", "\t\t\t};", "\t\t};", "\t};", "}", ""])
w("Smelly.xcodeproj/project.pbxproj", pbx)
w("Config/Release.xcconfig", "API_" + "SECRET = q7Zr2" + "Lm9Xw4Tp\n")
w("Smelly/Info.plist", """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key><array><string>smelly</string></array></dict></array>
</dict></plist>
""")
w("Smelly/WalkTracker.swift", """import CoreLocation
import Foundation

final class WalkTracker: NSObject {
    let manager = CLLocationManager()
    let role = "service""" + """_role"
    func start() {
        UserDefaults.standard.set("token", forKey: "authToken")
        let data = try! Data(contentsOf: URL(string: "http://example.invalid/feed")!)
        print(data)
        manager.requestWhenInUseAuthorization()
    }
}
""")
PY
audit=$(bash "$s/ios-audit.sh" "$t/app" 2>&1)
for expect in "[BLD-01] MAJOR" "[BLD-02] MAJOR" "[BLD-04] MAJOR" "[BLD-07] MAJOR" "[BLD-07] MINOR" \
  "[SEC-01] BLOCKER" "[SEC-02] MAJOR" "[SEC-03] MAJOR" "[SEC-04] INFO" "[PRV-01] BLOCKER" "[PRV-03] BLOCKER" \
  "[DEP-01] MAJOR" "[DEP-02] MAJOR" "[TST-01] MAJOR" "[CI-01] MAJOR" "[CI-02] MAJOR" "[CI-03] MINOR" \
  "force-try" "user-defaults" "http-literal" "print"; do
  case "$audit" in *"$expect"*) ok ;; *) bad "audit did not report $expect" ;; esac
done
case "$audit" in *q7Zr2Lm9Xw4Tp*) bad "audit printed a secret value" ;; *) ok ;; esac
# A configuration that a shared scheme archives ships, whatever it is called.
cp -R "$t/app" "$t/app2"
mkdir -p "$t/app2/Smelly.xcodeproj/xcshareddata/xcschemes"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<Scheme>\n   <ArchiveAction\n      buildConfiguration = "Debug"\n      revealArchiveInOrganizer = "YES">\n   </ArchiveAction>\n</Scheme>\n' \
  > "$t/app2/Smelly.xcodeproj/xcshareddata/xcschemes/Smelly Beta.xcscheme"
sed -i.bak 's/IPHONEOS_DEPLOYMENT_TARGET = 17.0;/IPHONEOS_DEPLOYMENT_TARGET = 17.0;\n\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";/' "$t/app2/Smelly.xcodeproj/project.pbxproj"
python3 -I -c 'import sys; p=sys.argv[1]; s=open(p).read().replace("\\n\\t\\t\\t\\t", "\n\t\t\t\t"); open(p, "w").write(s)' "$t/app2/Smelly.xcodeproj/project.pbxproj"
audit2=$(bash "$s/ios-audit.sh" "$t/app2" 2>&1)
case "$audit2" in *"[BLD-04] MAJOR"*"Smelly/Debug (archived by scheme Smelly Beta)"*) ok ;; *) bad "audit missed the debug configuration archived by a scheme"; echo "$audit2" | grep BLD ;; esac
case "$audit2" in *"[CI-01]"*) bad "audit reported CI-01 although a shared scheme exists" ;; *) ok ;; esac

# 4. Live lint (opt-in).
if [ "${GR_IOS_TEST_LIVE:-0}" = 1 ]; then
  lint=$(bash "$s/ios-lint.sh" "$t/app" 2>&1)
  for expect in "force_try" "SwiftLint 0.65.1"; do
    case "$lint" in *"$expect"*) ok ;; *) bad "lint did not report $expect"; echo "$lint" | tail -20 ;; esac
  done
fi

echo "gr-swift-ios: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
