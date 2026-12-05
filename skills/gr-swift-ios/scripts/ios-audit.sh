#!/usr/bin/env bash
# Static audit of an iOS or Swift package project: build settings, Info.plist, entitlements,
# privacy manifest, Swift packages, schemes and test plans, CI and lint configuration, and a
# signal index of code patterns for the reading passes to confirm or dismiss.
#
#   ios-audit.sh DIR
#
# DIR is the folder that holds the .xcodeproj or Package.swift (an app folder inside a monorepo
# is fine: CI files are looked for up to the enclosing git root).
#
# Settings (environment):
#   GR_IOS_SIGNAL_LIMIT   locations printed per signal (default 8, at most 50)
#
# Read-only and offline: it parses files with python3 and never runs xcodebuild, swift, git, a
# build phase or anything else from the project, so it is safe on code nobody has reviewed yet.
# Build settings are resolved approximately (target over target xcconfig over project over project
# xcconfig, no SDK defaults, no $(inherited) expansion); `xcodebuild -showBuildSettings` is the
# authority when Xcode is available. Secret-looking values are printed redacted.
#
# Output: FINDINGS (check ID, severity, location, message), SIGNALS (pattern counts with
# locations: candidates, not findings), INVENTORY (targets, settings, packages, schemes, CI) and
# NOT CHECKED. Check IDs match the smell catalogue in references/smells.md.
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: ios-audit.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "ios-audit: options are not accepted; give one project folder." >&2; exit 2 ;; esac
case "$d" in *:*) echo "ios-audit: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "ios-audit: cannot read the folder given." >&2; exit 2; }
limit="${GR_IOS_SIGNAL_LIMIT:-8}"
printf '%s' "$limit" | grep -Eq '^[0-9]{1,2}$' && [ "$limit" -ge 1 ] && [ "$limit" -le 50 ] \
  || { echo "ios-audit: GR_IOS_SIGNAL_LIMIT must be a number from 1 to 50." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ios-audit: needs python3." >&2; exit 2; }
root="$(cd -P "$d" && pwd -P)"
# Run outside a command substitution: macOS bash 3.2 misparses quotes in a here-document there.
exec python3 -I - "$root" "$limit" <<'PY'
import os, re, sys, json, plistlib

ROOT, LIMIT = sys.argv[1], int(sys.argv[2])
SKIP_DIRS = {".git", "DerivedData", "Pods", ".build", "Carthage", "build", "node_modules",
             "SourcePackages", ".swiftpm", "fastlane", "vendor", ".bundle", "xcuserdata"}
MAX_BYTES = 2_000_000
SEV_ORDER = {"BLOCKER": 0, "MAJOR": 1, "MINOR": 2, "INFO": 3}
findings, notes = [], []

def rel(p):
    return os.path.relpath(p, ROOT)

def add(cid, sev, where, msg):
    findings.append((SEV_ORDER[sev], cid, sev, where, msg))

def read(p):
    try:
        if os.path.islink(p) or os.path.getsize(p) > MAX_BYTES:
            return None
        with open(p, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return None

def walk(top):
    for base, dirs, files in os.walk(top, followlinks=False):
        dirs[:] = sorted(x for x in dirs if x not in SKIP_DIRS and not x.endswith((".xcassets", ".lproj")))
        for f in sorted(files):
            yield os.path.join(base, f)

def line_of(text, idx):
    return text.count("\n", 0, idx) + 1

def redact(v):
    v = v.strip().strip('"')
    return "%s... (%d chars, redacted)" % (v[:4], len(v)) if len(v) > 8 else "(redacted)"

all_files = list(walk(ROOT))
swift = [p for p in all_files if p.endswith(".swift")]
projects = sorted({p.split(".xcodeproj")[0] + ".xcodeproj" for p in all_files if ".xcodeproj" + os.sep in p})
packages = [p for p in all_files if os.path.basename(p) == "Package.swift"]
xcconfigs = [p for p in all_files if p.endswith(".xcconfig")]
plists = [p for p in all_files if os.path.basename(p) == "Info.plist"]
entitlements = [p for p in all_files if p.endswith(".entitlements")]
manifests = [p for p in all_files if os.path.basename(p) == "PrivacyInfo.xcprivacy"]
resolved = [p for p in all_files if os.path.basename(p) == "Package.resolved"]
schemes = [p for p in all_files if p.endswith(".xcscheme") and "xcshareddata" in p]
testplans = [p for p in all_files if p.endswith(".xctestplan")]

# git root (for CI files of a monorepo), found by walking up, never by running git
git_root = ROOT
probe = ROOT
while True:
    if os.path.exists(os.path.join(probe, ".git")):
        git_root = probe
        break
    parent = os.path.dirname(probe)
    if parent == probe:
        break
    probe = parent

# ---------------------------------------------------------------- build settings
SETTING = re.compile(r'([A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]*\])?)\s*=\s*(\((?:[^()]|\n)*?\)|"(?:[^"\\]|\\.)*"|[^;\n]*);')
targets, settings_rows, script_phases, pkg_reqs = {}, [], [], []
for proj in projects:
    pbx_path = os.path.join(proj, "project.pbxproj")
    pbx = read(pbx_path)
    if pbx is None:
        notes.append("%s: project.pbxproj unreadable or too large" % rel(proj))
        continue
    # configuration lists: config id -> owner
    owner = {}
    for m in re.finditer(r'/\* Build configuration list for (PBX\w+) "([^"]+)" \*/ = \{\s*isa = XCConfigurationList;\s*buildConfigurations = \((.*?)\);', pbx, re.S):
        kind, name, body = m.groups()
        for cid in re.findall(r"([0-9A-F]{24})", body):
            owner[cid] = ("project" if kind == "PBXProject" else name)
    for m in re.finditer(r'([0-9A-F]{24}) /\* Build configuration list for PBXNativeTarget "([^"]+)" \*/', pbx):
        targets.setdefault(m.group(2), {})
    for m in re.finditer(r'productType = "([^"]+)";', pbx):
        pass
    for m in re.finditer(r'([0-9A-F]{24}) /\* ([^*]+) \*/ = \{\s*isa = PBXNativeTarget;(.*?)\n\t\t\};', pbx, re.S):
        pt = re.search(r'productType = "([^"]+)"', m.group(3))
        targets[m.group(2).strip()] = {"type": pt.group(1) if pt else "?"}
    # file references for xcconfig base configurations
    fileref = {}
    for m in re.finditer(r'([0-9A-F]{24}) /\* ([^*]+) \*/ = \{isa = PBXFileReference;[^}]*?path = ("?)([^";]+)\3;', pbx):
        fileref[m.group(1)] = m.group(4)
    for m in re.finditer(r'([0-9A-F]{24}) /\* ([^*]+) \*/ = \{\s*isa = XCBuildConfiguration;(.*?)\n\t\t\};', pbx, re.S):
        cid, cname, body = m.group(1), m.group(2).strip(), m.group(3)
        start = m.start(3)
        bs = re.search(r"buildSettings = \{(.*?)\n\t\t\t\};", body, re.S)
        vals = {}
        if bs:
            for s in SETTING.finditer(bs.group(1)):
                key = s.group(1)
                vals[key] = (s.group(2).strip().strip('"'), "%s:%d" % (rel(pbx_path), line_of(pbx, start + bs.start(1) + s.start())))
        base = re.search(r"baseConfigurationReference = ([0-9A-F]{24})", body)
        xc = {}
        if base and base.group(1) in fileref:
            want = os.path.basename(fileref[base.group(1)])
            for x in xcconfigs:
                if os.path.basename(x) == want:
                    text = read(x) or ""
                    for i, ln in enumerate(text.splitlines(), 1):
                        mm = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]*\])?)\s*=\s*(.*?)\s*(//.*)?$", ln)
                        if mm and not ln.strip().startswith("//"):
                            xc[mm.group(1)] = (mm.group(2), "%s:%d" % (rel(x), i))
        settings_rows.append({"owner": owner.get(cid, "?"), "config": cname, "pbx": vals, "xc": xc})
    for m in re.finditer(r'([0-9A-F]{24}) /\* ([^*]+) \*/ = \{\s*isa = PBXShellScriptBuildPhase;(.*?)\n\t\t\};', pbx, re.S):
        body = m.group(3)
        script = re.search(r'shellScript = "((?:[^"\\]|\\.)*)";', body)
        outs = re.search(r"outputPaths = \(\s*\);", body) and re.search(r"inputPaths = \(\s*\);", body)
        script_phases.append((m.group(2).strip(), "%s:%d" % (rel(pbx_path), line_of(pbx, m.start())),
                              script.group(1) if script else "", bool(outs), "alwaysOutOfDate = 1" in body))
    for m in re.finditer(r'/\* XCRemoteSwiftPackageReference "([^"]+)" \*/ = \{\s*isa = XCRemoteSwiftPackageReference;\s*repositoryURL = "([^"]+)";\s*requirement = \{(.*?)\};', pbx, re.S):
        kind = re.search(r"kind = (\w+);", m.group(3))
        pkg_reqs.append((m.group(1), m.group(2), kind.group(1) if kind else "?", "%s:%d" % (rel(pbx_path), line_of(pbx, m.start()))))

project_level = {r["config"]: r for r in settings_rows if r["owner"] == "project"}
def effective(row, key):
    for src in (row["pbx"], row["xc"]):
        if key in src:
            return src[key]
    p = project_level.get(row["config"])
    if p and row["owner"] != "project":
        for src in (p["pbx"], p["xc"]):
            if key in src:
                return src[key]
    return None

target_rows = [r for r in settings_rows if r["owner"] != "project"]
# A configuration ships if its name says so or if any shared scheme archives it (archives go to
# TestFlight and the App Store, whatever the configuration is called).
archived_by = {}
for p in [x for x in all_files if x.endswith(".xcscheme") and "xcshareddata" in x]:
    m = re.search(r'<ArchiveAction[^>]*?buildConfiguration\s*=\s*"([^"]+)"', read(p) or "", re.S)
    if m:
        archived_by.setdefault(m.group(1), []).append(os.path.basename(p)[:-len(".xcscheme")])
is_release = lambda r: re.search(r"release|prod|appstore", r["config"], re.I) is not None or r["config"] in archived_by
def shipped(r):
    return " (archived by scheme %s)" % ", ".join(archived_by[r["config"]]) if r["config"] in archived_by and not re.search(r"release|prod|appstore", r["config"], re.I) else ""

swift_versions = {}
for r in target_rows:
    v = effective(r, "SWIFT_VERSION")
    if v:
        swift_versions.setdefault(v[0], []).append("%s/%s" % (r["owner"], r["config"]))
for v, where in sorted(swift_versions.items()):
    try:
        major = float(v[0].split(".")[0]) if v and v[0] else 0
    except ValueError:
        major = 0
    if 0 < major < 6:
        strict = {(effective(r, "SWIFT_STRICT_CONCURRENCY") or ("minimal",))[0] for r in target_rows}
        add("BLD-01", "MAJOR", ", ".join(sorted(set(where))[:4]),
            "Swift %s language mode: data-race safety is not enforced by the compiler (strict concurrency: %s). Plan the move to Swift 6 mode, target by target, with SWIFT_STRICT_CONCURRENCY=complete first." % (v, "/".join(sorted(strict))))

dts = {}
for r in target_rows:
    v = effective(r, "IPHONEOS_DEPLOYMENT_TARGET")
    if v:
        dts.setdefault(v[0], []).append(("%s/%s" % (r["owner"], r["config"]), v[1]))
if len(dts) > 1:
    detail = "; ".join("%s in %s" % (k, ", ".join(sorted({w for w, _ in vs}))[:120]) for k, vs in sorted(dts.items()))
    add("BLD-02", "MAJOR", next(iter(dts.values()))[0][1], "Deployment targets differ between targets or configurations (%s). Tests and the app must build for the same minimum OS, set once at project level." % detail)

if target_rows and not any((effective(r, "SWIFT_TREAT_WARNINGS_AS_ERRORS") or ("NO",))[0] == "YES" for r in target_rows):
    add("BLD-03", "MINOR", rel(projects[0]) if projects else ".", "No target treats Swift warnings as errors in any configuration; warnings (including concurrency diagnostics) accumulate silently. Enable SWIFT_TREAT_WARNINGS_AS_ERRORS in CI or for Release.")

for r in target_rows:
    # Test bundles never ship; judge the configurations of what does.
    if not is_release(r) or re.search(r"test", targets.get(r["owner"], {}).get("type", ""), re.I):
        continue
    for key, bad, why in (("ENABLE_TESTABILITY", "YES", "exports internal symbols and blocks optimisation in a shipping build"),
                          ("SWIFT_OPTIMIZATION_LEVEL", "-Onone", "ships an unoptimised binary"),
                          ("GCC_OPTIMIZATION_LEVEL", "0", "ships unoptimised C/Objective-C code")):
        v = effective(r, key)
        if v and v[0] == bad:
            add("BLD-04", "MAJOR", v[1], "%s = %s in %s/%s%s: %s." % (key, bad, r["owner"], r["config"], shipped(r), why))
    v = effective(r, "SWIFT_ACTIVE_COMPILATION_CONDITIONS")
    if v and re.search(r"\bDEBUG\b", v[0]):
        add("BLD-04", "MAJOR", v[1], "DEBUG compilation condition set in %s/%s%s: #if DEBUG code ships." % (r["owner"], r["config"], shipped(r)))
    v = effective(r, "DEBUG_INFORMATION_FORMAT")
    if v and v[0] != "dwarf-with-dsym" and targets.get(r["owner"], {}).get("type", "").endswith("application"):
        add("BLD-05", "MINOR", v[1], "%s/%s%s does not produce dSYMs (%s): crash reports cannot be symbolicated." % (r["owner"], r["config"], shipped(r), v[0]))

for r in settings_rows:
    v = effective(r, "ENABLE_USER_SCRIPT_SANDBOXING")
    if v and v[0] == "NO":
        add("BLD-06", "MINOR", v[1], "User script sandboxing is off for %s/%s: build phase scripts can read and write anything; turn it on and declare inputs and outputs." % (r["owner"], r["config"]))
        break

for name, where, script, no_io, always in script_phases:
    s = script.replace("\\n", "\n").replace('\\"', '"')
    if re.search(r"\b(curl|wget)\b|\|\s*(ba|z)?sh\b", s):
        add("BLD-07", "MAJOR", where, "Run Script phase '%s' downloads or pipes to a shell during the build: unpinned code runs on every developer and CI machine." % name)
    if re.search(r"\|\|\s*(true|:)\b|exit 0\s*$", s):
        add("BLD-07", "MINOR", where, "Run Script phase '%s' swallows failures (|| true / exit 0)." % name)
    if no_io and not always:
        add("BLD-07", "INFO", where, "Run Script phase '%s' declares no inputs or outputs, so it runs on every build and defeats incremental builds." % name)

# ---------------------------------------------------------------- secrets in config
SECRET_PATTERNS = [
    (r"sk\.eyJ[A-Za-z0-9_\-\.]{20,}", "BLOCKER", "a Mapbox secret (sk.) token"),
    (r"\bsb_secret_[A-Za-z0-9_\-]{10,}", "BLOCKER", "a Supabase secret key"),
    (r"service_role", "BLOCKER", "a Supabase service_role reference"),
    (r"-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----", "BLOCKER", "a private key"),
    (r"\bAKIA[0-9A-Z]{16}\b", "BLOCKER", "an AWS access key id"),
    (r"\bAIza[0-9A-Za-z_\-]{35}\b", "MINOR", "a Google API key (often public by design; check its restrictions)"),
    (r"\bsk_(live|test)_[0-9A-Za-z]{10,}", "BLOCKER", "a Stripe secret key"),
    (r"\bghp_[0-9A-Za-z]{36}\b|\bgithub_pat_[0-9A-Za-z_]{20,}", "BLOCKER", "a GitHub token"),
    (r"\bpk\.eyJ[A-Za-z0-9_\-\.]{20,}", "INFO", "a Mapbox public (pk.) token: public by design; restrict it by URL or bundle and rotate if abused"),
    (r"\bsb_publishable_[A-Za-z0-9_\-]{10,}|eyJhbGciOi[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}", "INFO", "a JWT or publishable key (a Supabase anon/publishable key is public by design; security rests on row level security)"),
]
cfg_files = xcconfigs + plists + entitlements + [os.path.join(p, "project.pbxproj") for p in projects] + \
            [p for p in all_files if p.endswith((".plist", ".json", ".strings")) and "xcassets" not in p and p not in plists][:200]
for p in cfg_files + swift:
    text = read(p)
    if not text:
        continue
    seen = set()
    for pat, sev, what in SECRET_PATTERNS:
        for m in re.finditer(pat, text):
            key = (pat, p)
            if key in seen:
                continue
            seen.add(key)
            add("SEC-01", sev, "%s:%d" % (rel(p), line_of(text, m.start())), "Looks like %s: %s." % (what, redact(m.group(0))))
    if p.endswith(".xcconfig"):
        for i, ln in enumerate(text.splitlines(), 1):
            mm = re.match(r"\s*([A-Z0-9_]*(SECRET|PASSWORD|PRIVATE_KEY|API_KEY|TOKEN)[A-Z0-9_]*)\s*=\s*(\S.*)$", ln)
            if mm and "$(" not in mm.group(3) and not ln.strip().startswith("//"):
                add("SEC-02", "MAJOR", "%s:%d" % (rel(p), i), "%s is set in a committed xcconfig (%s). Values in xcconfig reach Info.plist and the shipped bundle; a secret here is public. Move secrets server-side; inject public keys from CI." % (mm.group(1), redact(mm.group(3))))

# ---------------------------------------------------------------- Info.plist and usage strings
def load_plist(p):
    try:
        with open(p, "rb") as fh:
            return plistlib.load(fh)
    except Exception:
        return None

info_keys = {}
for p in plists:
    data = load_plist(p)
    if isinstance(data, dict):
        for k, v in data.items():
            info_keys[k] = (v, rel(p))
for r in target_rows:
    for k, v in list(r["pbx"].items()) + list(r["xc"].items()):
        if k.startswith("INFOPLIST_KEY_"):
            info_keys.setdefault(k[len("INFOPLIST_KEY_"):], (v[0], v[1]))

ats = info_keys.get("NSAppTransportSecurity", (None, None))
if isinstance(ats[0], dict):
    if ats[0].get("NSAllowsArbitraryLoads"):
        add("SEC-03", "MAJOR", ats[1], "NSAllowsArbitraryLoads is true: App Transport Security is off for every domain. Remove it; add a narrow exception only for a named domain that cannot serve TLS.")
    for dom, cfg in (ats[0].get("NSExceptionDomains") or {}).items():
        if isinstance(cfg, dict) and cfg.get("NSExceptionAllowsInsecureHTTPLoads"):
            add("SEC-03", "MINOR", ats[1], "ATS exception allows plain HTTP to %s." % dom)

imports_all = {}
for p in swift:
    text = read(p) or ""
    for m in re.finditer(r"^\s*(?:@\w+\s+)*import\s+(?:class |struct |enum |protocol |func |var |typealias )?([A-Za-z_][A-Za-z0-9_]*)", text, re.M):
        imports_all.setdefault(m.group(1), []).append(rel(p))

code_blob_cache = {}
def code_uses(pattern):
    hits = []
    for p in swift:
        text = code_blob_cache.setdefault(p, read(p) or "")
        for m in re.finditer(pattern, text):
            hits.append("%s:%d" % (rel(p), line_of(text, m.start())))
            break
    return hits

KILL = "the system terminates the app on first access, and App Review rejects the build"
USAGE = [
    (r"CLLocationManager|requestWhenInUseAuthorization|CLLocationUpdate", "NSLocationWhenInUseUsageDescription", "location", "BLOCKER", KILL),
    (r"requestAlwaysAuthorization", "NSLocationAlwaysAndWhenInUseUsageDescription", "always-on location", "BLOCKER", "the Always request is ignored and App Review rejects the build"),
    (r"AVCaptureDevice|AVCaptureSession|sourceType\s*=\s*\.camera", "NSCameraUsageDescription", "the camera", "BLOCKER", KILL),
    (r"PHPhotoLibrary\.(requestAuthorization|authorizationStatus)|PHAsset\.fetch", "NSPhotoLibraryUsageDescription", "the photo library (PHPicker needs no permission; PHPhotoLibrary does)", "BLOCKER", KILL),
    (r"PHPhotoLibrary\.shared\(\)\.performChanges|UIImageWriteToSavedPhotosAlbum|PHAssetCreationRequest", "NSPhotoLibraryAddUsageDescription", "saving to photos", "BLOCKER", KILL),
    (r"CMMotionManager|CMPedometer|CMMotionActivityManager", "NSMotionUsageDescription", "motion data", "BLOCKER", KILL),
    (r"CBCentralManager|CBPeripheralManager", "NSBluetoothAlwaysUsageDescription", "Bluetooth", "BLOCKER", KILL),
    (r"AVAudioRecorder|SFSpeechRecognizer|requestRecordPermission|AVAudioApplication\.requestRecordPermission", "NSMicrophoneUsageDescription", "the microphone", "BLOCKER", KILL),
    (r"CNContactStore", "NSContactsUsageDescription", "contacts", "BLOCKER", KILL),
    (r"HKHealthStore", "NSHealthShareUsageDescription", "HealthKit", "BLOCKER", KILL),
    (r"ATTrackingManager", "NSUserTrackingUsageDescription", "tracking", "BLOCKER", KILL),
    (r"NWBrowser|NetServiceBrowser", "NSLocalNetworkUsageDescription", "the local network", "MAJOR", "local network access is denied without explanation to the user"),
    (r"evaluatePolicy\(|\.biometryCurrentSet|\.biometryAny", "NSFaceIDUsageDescription", "Face ID (LAContext.evaluatePolicy or a biometry-protected keychain item)", "MAJOR", "Face ID requests fail on Face ID devices, so the biometric path silently stops working"),
]
for pattern, key, what, sev, consequence in USAGE:
    hits = code_uses(pattern)
    if not hits:
        continue
    if key not in info_keys:
        add("PRV-03", sev, hits[0], "Code uses %s but %s is not in Info.plist or the INFOPLIST_KEY_ settings: %s." % (what, key, consequence))
    else:
        v = str(info_keys[key][0]).strip()
        if len(v) < 25 or re.search(r"\b(TODO|lorem|test|placeholder|description)\b", v, re.I):
            add("PRV-04", "MINOR", info_keys[key][1], "%s is vague or a placeholder (%r): App Review 5.1.1 asks for a specific purpose." % (key, v[:60]))
modes = info_keys.get("UIBackgroundModes", (None, None))
if isinstance(modes[0], list) and modes[0]:
    add("PRV-05", "INFO", modes[1], "Background modes declared: %s. Each needs a feature that uses it, or App Review rejects the build; background location also needs the Always string and a visible indicator." % ", ".join(map(str, modes[0])))
url_types = info_keys.get("CFBundleURLTypes", (None, None))
if isinstance(url_types[0], list):
    schemes_list = sorted({s for t in url_types[0] if isinstance(t, dict) for s in t.get("CFBundleURLSchemes", []) or []})
    if schemes_list:
        add("SEC-04", "INFO", url_types[1], "Custom URL schemes registered (%s): any app can open them; validate every deep-link parameter, and prefer Universal Links for anything sensitive." % ", ".join(schemes_list)[:160])
for k in ("UIFileSharingEnabled", "LSSupportsOpeningDocumentsInPlace"):
    v = info_keys.get(k)
    if v and v[0] is True:
        add("SEC-05", "MINOR", v[1], "%s is on: the Documents folder is visible in Files and Finder; keep tokens, databases and caches out of it." % k)

# ---------------------------------------------------------------- entitlements
for p in entitlements:
    data = load_plist(p)
    if not isinstance(data, dict):
        continue
    if data.get("get-task-allow") is True:
        add("SEC-06", "MINOR", rel(p), "get-task-allow is set in a committed entitlements file: debuggers can attach; signing should set it only for development builds.")
    if "com.apple.developer.default-data-protection" not in data:
        add("SEC-07", "INFO", rel(p), "No default data protection entitlement: files default to 'complete until first user authentication'. For personal data, use Complete on files never written while the device is locked, and CompleteUnlessOpen for files a background task or location update writes (Complete would make those writes fail).")

# ---------------------------------------------------------------- privacy manifest
REQUIRED_REASON = [
    ("NSPrivacyAccessedAPICategoryUserDefaults", r"\bUserDefaults\b|@AppStorage"),
    ("NSPrivacyAccessedAPICategoryFileTimestamp", r"\.(creationDate|modificationDate|contentModificationDate)Key|attributesOfItem|\bstat\(|getattrlist"),
    ("NSPrivacyAccessedAPICategorySystemBootTime", r"systemUptime|mach_absolute_time|CLOCK_UPTIME"),
    ("NSPrivacyAccessedAPICategoryDiskSpace", r"volumeAvailableCapacity|systemFreeSize|statfs\("),
    ("NSPrivacyAccessedAPICategoryActiveKeyboards", r"activeInputModes"),
]
declared = set()
for p in manifests:
    data = load_plist(p)
    if isinstance(data, dict):
        for item in data.get("NSPrivacyAccessedAPITypes", []) or []:
            if isinstance(item, dict):
                declared.add(item.get("NSPrivacyAccessedAPIType"))
        if data.get("NSPrivacyTracking") and not data.get("NSPrivacyTrackingDomains"):
            add("PRV-06", "MAJOR", rel(p), "NSPrivacyTracking is true but no NSPrivacyTrackingDomains are listed.")
app_targets = [t for t, v in targets.items() if v.get("type", "").endswith("application")]
rr_hits = [(cat, code_uses(pattern)) for cat, pattern in REQUIRED_REASON]
rr_used = [(cat, h) for cat, h in rr_hits if h]
if app_targets and not manifests:
    if rr_used:
        add("PRV-01", "BLOCKER", rr_used[0][1][0], "No PrivacyInfo.xcprivacy, yet the code uses required-reason APIs (%s): App Store Connect rejects the upload." % ", ".join(c.replace("NSPrivacyAccessedAPICategory", "") for c, _ in rr_used))
    else:
        add("PRV-01", "MAJOR", ".", "No PrivacyInfo.xcprivacy: needed as soon as the app or an SDK uses a required-reason API, and for the privacy report.")
for cat, hits in rr_used:
    if manifests and cat not in declared:
        add("PRV-02", "BLOCKER", hits[0], "Code uses a required-reason API (%s) that the privacy manifest does not declare: App Store Connect rejects the upload." % cat.replace("NSPrivacyAccessedAPICategory", ""))

# ---------------------------------------------------------------- dependencies
if pkg_reqs and not resolved:
    add("DEP-01", "MAJOR", pkg_reqs[0][3], "Swift packages are used but no Package.resolved is committed: every machine may resolve different versions.")
for name, url, kind, where in pkg_reqs:
    if kind in ("branch", "revision"):
        add("DEP-02", "MAJOR" if kind == "branch" else "MINOR", where, "Package %s is pinned by %s, not by a released version." % (name, kind))
    if not url.startswith("https://"):
        add("DEP-03", "MAJOR", where, "Package %s is fetched from a non-HTTPS URL (%s)." % (name, url))
resolved_pins = []
for p in resolved:
    try:
        data = json.loads(read(p) or "{}")
    except ValueError:
        add("DEP-01", "MINOR", rel(p), "Package.resolved is not valid JSON.")
        continue
    pins = data.get("pins") or (data.get("object") or {}).get("pins") or []
    for pin in pins:
        st = pin.get("state") or {}
        ident = pin.get("identity") or pin.get("package")
        resolved_pins.append((ident, st.get("version") or ("branch " + st["branch"] if st.get("branch") else "revision " + str(st.get("revision", "?"))[:10])))
        if st.get("branch"):
            add("DEP-02", "MAJOR", rel(p), "Resolved package %s follows branch %s." % (ident, st["branch"]))

# ---------------------------------------------------------------- tests, schemes, CI, lint config
test_targets = [t for t, v in targets.items() if "unit-test" in v.get("type", "") or "ui-testing" in v.get("type", "")]
test_files = [p for p in swift if re.search(r"Tests?/|Tests?\.swift$|Spec\.swift$", rel(p))]
src_files = [p for p in swift if p not in test_files]
if projects and not test_targets:
    add("TST-01", "MAJOR", rel(projects[0]), "No unit or UI test target.")
if src_files and len(test_files) * 10 < len(src_files):
    add("TST-02", "INFO", ".", "%d test files for %d source files: thin test suite (a count, not coverage; run the coverage script for the real figure)." % (len(test_files), len(src_files)))
if projects and not schemes:
    add("CI-01", "MAJOR", rel(projects[0]), "No shared schemes (xcshareddata/xcschemes): CI and other machines cannot build or test by scheme name.")
cov_on = False
for p in schemes + testplans:
    t = read(p) or ""
    if re.search(r'codeCoverageEnabled\s*=\s*"YES"|"codeCoverage"\s*:\s*(true|\{)', t):
        cov_on = True
if (schemes or testplans) and test_targets and not cov_on:
    add("TST-03", "MINOR", rel((schemes + testplans)[0]), "Code coverage is not enabled in any shared scheme or test plan.")

ci_files = []
for base in sorted({ROOT, git_root}):
    for sub in (".github/workflows", "ci_scripts", ".circleci", ".buildkite"):
        top = os.path.join(base, sub)
        if os.path.isdir(top):
            ci_files += [p for p in walk(top) if p.endswith((".yml", ".yaml", ".sh"))]
    for f in ("bitrise.yml", ".gitlab-ci.yml", "codemagic.yaml", "fastlane/Fastfile", "Fastfile", "Jenkinsfile"):
        if os.path.isfile(os.path.join(base, f)):
            ci_files.append(os.path.join(base, f))
ci_files = sorted(set(ci_files))
ios_ci = []
for p in ci_files:
    t = read(p) or ""
    if re.search(r"xcodebuild|fastlane|\bscan\b|tuist (build|test)|swift (build|test)|xcode-cloud|ci_post_clone", t) and re.search(r"macos|xcode|fastlane|ci_scripts|swift", t, re.I):
        ios_ci.append(p)
    for i, ln in enumerate(t.splitlines(), 1):
        m = re.search(r"uses:\s*([\w.\-]+/[\w.\-/]+)@([\w.\-]+)", ln)
        if m and not re.fullmatch(r"[0-9a-f]{40}", m.group(2)):
            add("CI-04", "MINOR", "%s:%d" % (os.path.relpath(p, git_root), i), "Action %s is pinned to a tag (%s), not a commit SHA." % (m.group(1), m.group(2)))
        if re.search(r"\|\|\s*true\b", ln):
            add("CI-04", "MINOR", "%s:%d" % (os.path.relpath(p, git_root), i), "A CI step swallows its failure (|| true).")
if projects or packages:
    if not ios_ci:
        add("CI-02", "MAJOR", ".", "No CI job builds or tests this app (no xcodebuild, fastlane, Xcode Cloud or swift test step found under %s)." % (os.path.relpath(git_root, ROOT) or "."))
lint_cfgs = [p for p in all_files if os.path.basename(p) in (".swiftlint.yml", ".swiftlint.yaml", ".swift-format", ".swiftformat", ".periphery.yml")]
if git_root != ROOT:
    for f in (".swiftlint.yml", ".swift-format", ".swiftformat", ".periphery.yml"):
        if os.path.isfile(os.path.join(git_root, f)):
            lint_cfgs.append(os.path.join(git_root, f))
if swift and not lint_cfgs:
    add("CI-03", "MINOR", ".", "No SwiftLint, swift-format, SwiftFormat or Periphery configuration: style and dead code are not checked mechanically.")

# ---------------------------------------------------------------- size
sizes = sorted(((len((read(p) or "").splitlines()), p) for p in src_files), reverse=True)
for n, p in sizes:
    if n <= 500:
        break
    add("DED-01", "MINOR" if n <= 1000 else "MAJOR", rel(p), "%d lines: a type or file this size usually mixes responsibilities." % n)

# ---------------------------------------------------------------- signals
SIGNALS = [
    ("force-try", r"\btry!", "IDM", "crash on error; fine only in tests or for literals proven valid"),
    ("force-cast", r"\bas!\s", "IDM", "crash on a wrong type"),
    ("force-unwrap-call", r"[\w\)\]]!\.", "IDM", "implicit crash path (SwiftLint force_unwrapping is exact)"),
    ("fatalError", r"\bfatalError\(", "IDM", "crash in production"),
    ("print", r"^\s*(debugP|p)rint\(", "SEC", "unstructured logging; may leak personal data; use os.Logger with privacy"),
    ("unchecked-sendable", r"@unchecked\s+Sendable", "CON", "opts out of data-race checking"),
    ("nonisolated-unsafe", r"nonisolated\(unsafe\)", "CON", "opts out of data-race checking"),
    ("task-detached", r"Task\.detached", "CON", "loses priority, task-locals and actor context; rarely needed"),
    ("unstructured-task", r"\bTask\s*(\(\s*priority:[^)]*\))?\s*\{", "CON", "check cancellation, ownership and self capture"),
    ("dispatch-queue", r"DispatchQueue\.(main|global)", "CON", "GCD mixed with async/await"),
    ("semaphore", r"DispatchSemaphore|\.wait\(\)", "CON", "blocking wait; deadlock risk inside async code"),
    ("main-actor-assume", r"MainActor\.assumeIsolated|assumeIsolated", "CON", "runtime trap if wrong"),
    ("continuation", r"with(Checked|Unsafe)(Throwing)?Continuation", "CON", "must resume exactly once on every path"),
    ("observable-object", r"\bObservableObject\b", "SUI", "legacy observation; whole-object invalidation"),
    ("observed-object", r"@ObservedObject\s+(private\s+)?var\s+\w+\s*=", "SUI", "@ObservedObject created inline is re-created on every parent update"),
    ("any-view", r"\bAnyView\(", "SUI", "erases view identity; slows diffing"),
    ("geometry-reader", r"GeometryReader", "SUI", "layout cost; often replaceable"),
    ("formatter-alloc", r"(Date|Number|ISO8601Date|DateComponents|ByteCount|Measurement)Formatter\(\)", "PRF", "expensive to create; cache or use FormatStyle"),
    ("decoder-alloc", r"JSON(De|En)coder\(\)", "PRF", "allocated per call; fine unless hot"),
    ("user-defaults", r"\bUserDefaults\b|@AppStorage", "SEC", "never for tokens or personal data"),
    ("keychain", r"kSecAttrAccessible\w*|SecItem(Add|CopyMatching|Update)", "SEC", "check accessibility class and ThisDeviceOnly"),
    ("http-literal", r"\"http://(?!localhost|127\.0\.0\.1)", "SEC", "cleartext URL"),
    ("open-url", r"UIApplication\.shared\.open\(|openURL\(", "SEC", "validate URLs built from input"),
    ("webview", r"\bWKWebView\b", "SEC", "untrusted content, JS bridges, file access"),
    ("notification-observer", r"NotificationCenter\.default\.addObserver", "MEM", "observer lifetime and removal"),
    ("timer", r"Timer\.(scheduledTimer|publish)", "MEM", "retains its target; invalidate"),
    ("unowned", r"\[unowned ", "MEM", "crash if the owner is gone first"),
    ("strong-self-in-escaping", r"\{\s*(\[[^\]]*\]\s*)?(\w+\s+in\s+)?self\.", "MEM", "candidate only: check whether the closure escapes and is stored"),
    ("combine-sink", r"\.sink\s*[\(\{]", "MEM", "store and cancel; check self capture"),
    ("main-thread-io", r"Data\(contentsOf:|String\(contentsOf:|FileManager\.default\.contents", "PRF", "synchronous I/O; check it is off the main actor"),
    ("swiftdata-fetch", r"\.fetch\(FetchDescriptor|@Query\b", "PRF", "fetch size, predicates and actor"),
    ("model-in-view", r"@Model\b", "DDD", "persistence model; check it does not leak into views as the domain model"),
    ("todo", r"\b(TODO|FIXME|HACK|XXX)\b", "DED", "unfinished work"),
    ("debug-only", r"#if\s+DEBUG", "SEC", "debug paths; check nothing sensitive ships"),
    ("default-in-switch", r"^\s*default\s*:", "FUN", "non-exhaustive switch; new cases slip through silently"),
]
signal_rows = []
for sid, pat, fam, why in SIGNALS:
    rx = re.compile(pat, re.M)
    locs, count = [], 0
    for p in src_files:
        text = code_blob_cache.setdefault(p, read(p) or "")
        for m in rx.finditer(text):
            count += 1
            if len(locs) < LIMIT:
                locs.append("%s:%d" % (rel(p), line_of(text, m.start())))
    if count:
        signal_rows.append((fam, sid, count, why, locs))

# infrastructure imports by top-level source folder (layering and domain-leak signal)
INFRA = {"Supabase", "PostgREST", "Auth", "Realtime", "Storage", "Functions", "SwiftData", "CoreData",
         "FirebaseFirestore", "FirebaseAuth", "Alamofire", "MapboxMaps", "SDWebImageSwiftUI", "Combine", "UIKit", "SwiftUI"}
by_folder = {}
for mod, files in imports_all.items():
    if mod not in INFRA:
        continue
    for f in files:
        if f in [rel(t) for t in test_files]:
            continue
        parts = f.split(os.sep)
        key = os.sep.join(parts[:3]) if len(parts) > 3 else os.sep.join(parts[:-1]) or "."
        by_folder.setdefault(key, {}).setdefault(mod, 0)
        by_folder[key][mod] += 1

# ---------------------------------------------------------------- report
print("ios-audit: %s (python %s, offline, read-only)" % (ROOT, sys.version.split()[0]))
print("scanned: %d Swift files (%d tests), %d projects, %d packages, %d xcconfig, %d Info.plist, %d entitlements, %d privacy manifests" % (
    len(swift), len(test_files), len(projects), len(packages), len(xcconfigs), len(plists), len(entitlements), len(manifests)))
print()
print("== FINDINGS (%d) ==" % len(findings))
for _, cid, sev, where, msg in sorted(findings, key=lambda f: (f[0], f[1], f[3])):
    print("[%s] %s %s: %s" % (cid, sev, where, msg))
print()
print("== SIGNALS (pattern matches to confirm or dismiss by reading; never report a count as a finding) ==")
for fam, sid, count, why, locs in sorted(signal_rows):
    print("%s %-24s %5d  %s" % (fam, sid, count, why))
    for l in locs:
        print("      %s" % l)
print()
print("== INVENTORY ==")
for t, v in sorted(targets.items()):
    print("target %s (%s)" % (t, v.get("type", "?")))
for v, where in sorted(swift_versions.items()):
    print("SWIFT_VERSION %s: %s" % (v, ", ".join(sorted(set(where)))))
for v, where in sorted(dts.items()):
    print("IPHONEOS_DEPLOYMENT_TARGET %s: %s" % (v, ", ".join(sorted({w for w, _ in where}))))
upcoming = sorted({k for r in settings_rows for src in (r["pbx"], r["xc"]) for k in src if k.startswith("SWIFT_UPCOMING_FEATURE_") or k.startswith("SWIFT_ENABLE_")})
for key in ["SWIFT_STRICT_CONCURRENCY", "SWIFT_DEFAULT_ACTOR_ISOLATION", "SWIFT_APPROACHABLE_CONCURRENCY"] + upcoming + ["OTHER_SWIFT_FLAGS", "ENABLE_USER_SCRIPT_SANDBOXING", "SWIFT_TREAT_WARNINGS_AS_ERRORS", "SWIFT_COMPILATION_MODE"]:
    vals = sorted({"%s/%s=%s" % (r["owner"], r["config"], (effective(r, key) or ("unset",))[0]) for r in target_rows})
    print("%s: %s" % (key, ", ".join(vals) if vals else "unset"))
for name, url, kind, where in pkg_reqs:
    print("package %s %s (%s)" % (name, url, kind))
for ident, ver in resolved_pins:
    print("resolved %s %s" % (ident, ver))
for p in schemes:
    print("shared scheme %s" % rel(p))
for p in testplans:
    print("test plan %s" % rel(p))
for name, where, _, no_io, always in script_phases:
    print("run script '%s' at %s%s" % (name, where, " (no inputs/outputs)" if no_io else ""))
print("privacy manifest declares: %s" % (", ".join(sorted(x.replace("NSPrivacyAccessedAPICategory", "") for x in declared if x)) or "nothing"))
for p in ci_files:
    print("ci file %s%s" % (os.path.relpath(p, git_root), " (builds or tests iOS)" if p in ios_ci else ""))
for p in lint_cfgs:
    print("lint config %s" % os.path.relpath(p, git_root))
print("infrastructure imports by folder (non-test):")
for folder in sorted(by_folder):
    print("  %s: %s" % (folder, ", ".join("%s %d" % kv for kv in sorted(by_folder[folder].items()))))
print("largest source files: %s" % ", ".join("%s (%d)" % (rel(p), n) for n, p in sizes[:10]))
print()
print("== NOT CHECKED ==")
print("- effective build settings as Xcode resolves them (needs xcodebuild -showBuildSettings)")
print("- compiler diagnostics, tests, coverage, dead code (need a build: see the test and dead-code scripts)")
print("- the shipped bundle (needs an archive or IPA)")
for n in notes:
    print("- " + n)
PY
