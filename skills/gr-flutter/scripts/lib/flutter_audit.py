"""Static audit of a Flutter app or Dart workspace. Called by flutter-audit.sh; see it for usage.

Read-only and offline: parses files with the standard library and never runs flutter, dart,
gradle, git or anything else from the project. Check IDs match references/smells.md.
"""
import io
import json
import os
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile

ROOT = sys.argv[1]
LIMIT = int(sys.argv[2])
ARTEFACT = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else None

# Baseline of this skill (references/sources.md §2). Update with the sources, never alone.
BASELINE_DATE = "2026-12-07"
PLAY_TARGET_SDK = 36          # required for new apps and updates since 2026-08-31 (Play target API level policy)
PLAY_TARGET_SDK_NEXT = (37, "about 2027-08-31 (unconfirmed)")  # the next requirement, by Play's yearly pattern
PAGE_16K_DEADLINE = "2027-02-01"  # Play refuses non-compliant updates (apps targeting API 35+) from this date
DART_LANGUAGE_FLOOR = (3, 10)  # below this, null-aware elements (3.8) and dot shorthands (3.10) are missing
DISCONTINUED = {
    # package: what to use instead (pub.dev marks these discontinued or the skill rejects them)
    "flutter_markdown": "flutter_markdown_plus or a maintained renderer",
    "isar": "drift, or isar_community only with an owner decision",
    "isar_flutter_libs": "drift",
    "hive": "hive_ce or drift",
    "hive_flutter": "hive_ce_flutter or drift",
    "charts_flutter": "a maintained chart package",
    "flutter_driver": "integration_test or patrol",
    "golden_toolkit": "alchemist or flutter_test goldens",
    "pedantic": "lints or very_good_analysis",
    "effective_dart": "lints or very_good_analysis",
    "flutter_secure_storage_web": "flutter_secure_storage (federated)",
    "json_dynamic_widget": "a typed SDUI schema of your own, rfw or stac",
    "mirai": "stac",
    "genui": "a2ui_flutter",
    "custom_lint": "analyzer plugins (analysis_server_plugin); riverpod_lint 3.2+ and bloc_lint already moved",
    "native_assets_cli": "hooks and code_assets",
    "dart_code_metrics": "the analyzer and lints, or DCM",
}
COMMERCIAL = {
    # package: licence terms that need an owner decision before a company ships it
    "flutter_blue_plus": "2.x is under the FlutterBluePlus License, paid for commercial use (1.x stays BSD-3); universal_ble is BSD-3",
    "flutter_background_geolocation": "Android release builds need a paid licence",
}

SKIP_DIRS = {".git", ".dart_tool", "build", ".gradle", ".idea", "node_modules", ".fvm",
             "Pods", ".symlinks", "ephemeral", ".pub-cache", ".pub", "coverage", "vendor",
             ".cxx", ".kotlin", "DerivedData"}
MAX_BYTES = 2_000_000
SEV_ORDER = {"BLOCKER": 0, "MAJOR": 1, "MINOR": 2, "INFO": 3}
findings, notes, inventory = [], [], []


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


def is_env_file(name):
    return name == ".env" or name.startswith(".env.") or name.endswith(".env")


def walk(top):
    for base, dirs, files in os.walk(top, followlinks=False):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS and not d.startswith(".") or d in (".github",))
        for f in sorted(files):
            if is_env_file(f):
                continue  # never read .env files, even to scan them
            yield os.path.join(base, f)


ALL = list(walk(ROOT))
DART = [p for p in ALL if p.endswith(".dart")]
GENERATED = re.compile(r"\.(g|freezed|gr|mocks|config|pb|pbenum|pbjson|pbgrpc|drift|mapper)\.dart$")


def is_generated(p):
    if GENERATED.search(p):
        return True
    head = (read(p) or "")[:400]
    return "GENERATED CODE - DO NOT EDIT" in head or "Generated code. Do not modify" in head


def is_test(p):
    parts = rel(p).split(os.sep)
    return any(x in ("test", "integration_test", "test_driver", "testing") for x in parts)


SOURCE = [p for p in DART if not is_generated(p)]
LIB = [p for p in SOURCE if not is_test(p) and (os.sep + "lib" + os.sep) in (os.sep + rel(p))]


def line_of(text, idx):
    return text.count("\n", 0, idx) + 1


# ---------------------------------------------------------------- tiny YAML reader

def yaml_scalar(v):
    v = v.strip()
    if " #" in v:
        v = v.split(" #", 1)[0].rstrip()
    if len(v) >= 2 and v[0] == v[-1] and v[0] in "'\"":
        v = v[1:-1]
    return v


def yaml_tree(text):
    """Indentation-based reader for the subset of YAML pubspecs and analysis options use.

    Returns nested dicts; list items become keys of a dict with value True ("- item") or their
    mapping. Good enough for inventory and checks; never used to decide a BLOCKER alone.
    """
    root = {}
    stack = [(-1, root)]
    for raw in text.splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))
        line = raw.strip()
        while stack and indent <= stack[-1][0]:
            stack.pop()
        parent = stack[-1][1] if stack else root
        if line.startswith("- "):
            item = line[2:].strip()
            if ":" in item and not item.startswith(("'", '"')):
                k, _, v = item.partition(":")
                node = {k.strip(): yaml_scalar(v) if v.strip() else {}}
                parent["- %d" % len(parent)] = node
                stack.append((indent, node))
            else:
                parent[yaml_scalar(item)] = True
            continue
        k, sep, v = line.partition(":")
        if not sep:
            continue
        k = yaml_scalar(k)
        if v.strip() and not v.strip().startswith("#"):
            parent[k] = yaml_scalar(v)
        else:
            node = {}
            parent[k] = node
            stack.append((indent, node))
    return root


# ---------------------------------------------------------------- packages

pubspecs = [p for p in ALL if os.path.basename(p) == "pubspec.yaml"]
packages = []  # dicts: dir, name, tree, is_app, is_workspace_member
for p in pubspecs:
    text = read(p) or ""
    tree = yaml_tree(text)
    d = os.path.dirname(p)
    deps = tree.get("dependencies") if isinstance(tree.get("dependencies"), dict) else {}
    is_flutter = "flutter" in deps
    is_app = is_flutter and os.path.isdir(os.path.join(d, "android")) or os.path.isfile(os.path.join(d, "lib", "main.dart"))
    packages.append({"dir": d, "path": p, "name": tree.get("name", "?"), "tree": tree, "text": text,
                     "flutter": is_flutter, "app": is_app,
                     "member": tree.get("resolution") == "workspace"})

if not packages:
    add("BLD-01", "MAJOR", ".", "no pubspec.yaml under the folder: not a Dart or Flutter project, or the wrong folder")

workspace_roots = [pk for pk in packages if isinstance(pk["tree"].get("workspace"), dict)]


def dep_maps(pk):
    t = pk["tree"]
    for section in ("dependencies", "dev_dependencies", "dependency_overrides"):
        m = t.get(section)
        if isinstance(m, dict):
            yield section, m


for pk in packages:
    r = rel(pk["path"])
    env = pk["tree"].get("environment") if isinstance(pk["tree"].get("environment"), dict) else {}
    sdk = env.get("sdk", "")
    fl = env.get("flutter", "")
    inventory.append("package %s (%s)%s%s: sdk %s%s" % (
        pk["name"], os.path.dirname(r) or ".", ", app" if pk["app"] else "", ", workspace member" if pk["member"] else "",
        sdk or "unset", (", flutter " + fl) if fl else ""))
    m = re.search(r"\^?>?=?\s*(\d+)\.(\d+)", sdk or "")
    if not sdk:
        add("BLD-05", "MINOR", r, "environment.sdk is not set: the language version is undefined")
    elif m and (int(m.group(1)), int(m.group(2))) < DART_LANGUAGE_FLOOR:
        add("BLD-05", "INFO", r, "Dart SDK lower bound %s.%s is below %d.%d: newer language features (null-aware elements, dot shorthands) are unavailable to this package"
            % (m.group(1), m.group(2), DART_LANGUAGE_FLOOR[0], DART_LANGUAGE_FLOOR[1]))
    for section, deps in dep_maps(pk):
        for name, spec in deps.items():
            if name in ("flutter", "flutter_test", "flutter_localizations", "flutter_driver", "integration_test", "flutter_web_plugins", "sky_engine"):
                if name == "flutter_driver":
                    add("DEP-05", "MINOR", r, "flutter_driver is superseded: use integration_test or patrol")
                continue
            if section == "dependency_overrides":
                add("DEP-04", "MINOR", r, "dependency_overrides pins %s: overrides hide incompatibilities from the solver; record why and remove when possible" % name)
            if spec == "any" or spec == "":
                add("DEP-03", "MINOR", r, "%s %s has no version constraint" % (section, name))
            if isinstance(spec, dict) and isinstance(spec.get("git"), (dict, str)):
                g = spec["git"]
                ref = g.get("ref") if isinstance(g, dict) else None
                if not ref or not re.fullmatch(r"[0-9a-f]{40}", ref):
                    add("DEP-02", "MAJOR", r, "git dependency %s is not pinned to a full commit SHA (ref: %s)" % (name, ref or "none"))
            if isinstance(spec, dict) and isinstance(spec.get("path"), str):
                target = os.path.normpath(os.path.join(pk["dir"], spec["path"]))
                if not target.startswith(ROOT):
                    add("DEP-02", "MAJOR", r, "path dependency %s points outside the repository (%s)" % (name, spec["path"]))
            if name in COMMERCIAL and section != "dev_dependencies":
                add("DEP-07", "MAJOR", r, "%s: %s; record the owner's decision or replace it" % (name, COMMERCIAL[name]))
            if name in DISCONTINUED:
                add("DEP-05", "MAJOR", r, "%s is discontinued or rejected by this skill; use %s" % (name, DISCONTINUED[name]))
    lock = os.path.join(pk["dir"], "pubspec.lock")
    ws_lock = any(os.path.isfile(os.path.join(w["dir"], "pubspec.lock")) for w in workspace_roots)
    if pk["app"] and not os.path.isfile(lock) and not (pk["member"] and ws_lock):
        add("DEP-01", "MAJOR", r, "application without a committed pubspec.lock: builds resolve different versions over time")

# Flutter version pin
pins = []
for name in (".fvmrc", ".tool-versions", "mise.toml", ".mise.toml", "mise.local.toml", ".flutter-version"):
    p = os.path.join(ROOT, name)
    t = read(p) if os.path.isfile(p) else None
    if t is None:
        continue
    m = re.search(r'flutter["\s=:@]+["\']?([0-9][^\s"\']*)', t) if name != ".fvmrc" else re.search(r'"flutter"\s*:\s*"([^"]+)"', t)
    if m:
        pins.append("%s: %s" % (name, m.group(1)))
if pins:
    inventory.append("flutter pinned by " + "; ".join(pins))
if any(pk["flutter"] for pk in packages):
    if pins:
        pass
    elif not any(isinstance(pk["tree"].get("environment"), dict) and pk["tree"]["environment"].get("flutter") for pk in packages):
        add("BLD-04", "MINOR", ".", "the Flutter version is not pinned (.fvmrc, mise.toml, .tool-versions or environment.flutter): every machine and CI run may build with a different SDK")

# ---------------------------------------------------------------- analysis options

for pk in packages:
    opts = None
    d = pk["dir"]
    while True:
        cand = os.path.join(d, "analysis_options.yaml")
        if os.path.isfile(cand):
            opts = cand
            break
        if os.path.normpath(d) == os.path.normpath(ROOT) or os.path.dirname(d) == d:
            break
        d = os.path.dirname(d)
    r = rel(pk["path"])
    if not opts:
        add("BLD-01", "MAJOR", r, "no analysis_options.yaml applies to package %s: only the analyzer's defaults run" % pk["name"])
        continue
    t = read(opts) or ""
    if not re.search(r"^\s*include:\s*\S", t, re.M):
        add("BLD-03", "MINOR", rel(opts), "no lint set is included (lints, flutter_lints or very_good_analysis)")
    missing = [m for m in ("strict-casts", "strict-inference", "strict-raw-types") if not re.search(r"%s:\s*true" % m, t)]
    if missing and "very_good_analysis" not in t:
        add("BLD-02", "MINOR", rel(opts), "strict language modes off: %s" % ", ".join(missing))
    for m in re.finditer(r"^\s{4,}([a-z_]+):\s*ignore\b", t, re.M):
        add("BLD-06", "MINOR", "%s:%d" % (rel(opts), line_of(t, m.start())), "analyzer diagnostic %s is silenced for the whole package" % m.group(1))
seen_opts = set()

# ---------------------------------------------------------------- Android

def gradle_value(text, key):
    m = re.search(r"\b%s\s*(?:=|\s)\s*([A-Za-z0-9_.()\"']+)" % key, text)
    return m.group(1).strip("\"'") if m else None


android_dirs = sorted({os.path.dirname(p) for p in ALL if os.path.basename(p) in ("build.gradle", "build.gradle.kts")
                       and os.path.basename(os.path.dirname(p)) == "app" and os.path.basename(os.path.dirname(os.path.dirname(p))) == "android"})
for app_dir in android_dirs:
    for gname in ("build.gradle.kts", "build.gradle"):
        gp = os.path.join(app_dir, gname)
        if os.path.isfile(gp):
            break
    g = read(gp) or ""
    r = rel(gp)
    vals = {k: gradle_value(g, k) for k in ("compileSdk", "minSdk", "targetSdk", "minSdkVersion", "targetSdkVersion", "ndkVersion", "applicationId", "namespace")}
    target = vals["targetSdk"] or vals["targetSdkVersion"]
    minsdk = vals["minSdk"] or vals["minSdkVersion"]
    inventory.append("android %s: applicationId %s, compileSdk %s, minSdk %s, targetSdk %s, ndk %s" % (
        os.path.dirname(r), vals["applicationId"] or vals["namespace"] or "?", vals["compileSdk"] or "?", minsdk or "?", target or "?", vals["ndkVersion"] or "default"))
    if target and target.isdigit():
        if int(target) < PLAY_TARGET_SDK:
            add("AND-01", "BLOCKER", r, "targetSdk %s is below API %d, which Google Play requires for new apps and updates" % (target, PLAY_TARGET_SDK))
        elif int(target) < PLAY_TARGET_SDK_NEXT[0]:
            add("AND-01", "INFO", r, "targetSdk %s: Play requires API %d from %s; plan the behaviour changes" % (target, PLAY_TARGET_SDK_NEXT[0], PLAY_TARGET_SDK_NEXT[1]))
    elif target and "flutter." in target:
        notes.append("%s takes targetSdk from the Flutter SDK default (%s); check it against API %d with the pinned Flutter version" % (r, target, PLAY_TARGET_SDK))
    rel_block = re.search(r"release\s*\{(.*?)\n\s*\}", g, re.S)
    if rel_block:
        body = rel_block.group(1)
        if re.search(r"signingConfig\s*=?\s*signingConfigs\.(getByName\(\s*\"debug\"\s*\)|debug)", body):
            add("AND-02", "BLOCKER", r, "the release build type is signed with the debug key (the template's TODO): Play rejects the upload")
        if re.search(r"(isMinifyEnabled|minifyEnabled)\s*=?\s*false", body) or re.search(r"(isShrinkResources|shrinkResources)\s*=?\s*false", body):
            add("AND-03", "MINOR", r, "release shrinking (R8) is switched off: a larger app and readable code")
    wrapper = os.path.join(os.path.dirname(app_dir), "gradle", "wrapper", "gradle-wrapper.properties")
    wt = read(wrapper) or ""
    m = re.search(r"gradle-([0-9.]+)-(?:all|bin)\.zip", wt)
    settings = next((os.path.join(os.path.dirname(app_dir), s) for s in ("settings.gradle.kts", "settings.gradle") if os.path.isfile(os.path.join(os.path.dirname(app_dir), s))), None)
    st = read(settings) or "" if settings else ""
    agp = re.search(r"com\.android\.application\"?\)?\s*version\s*\"?([0-9][^\"\s]*)", st)
    kot = re.search(r"org\.jetbrains\.kotlin\.android\"?\)?\s*version\s*\"?([0-9][^\"\s]*)", st)
    inventory.append("android toolchain: Gradle %s, AGP %s, Kotlin %s" % (m.group(1) if m else "?", agp.group(1) if agp else "?", kot.group(1) if kot else "?"))
    if "dev.flutter.flutter-gradle-plugin" not in g and "flutter.gradle" in g:
        add("BLD-07", "MINOR", r, "imperative `apply from: flutter.gradle` is removed in current Flutter: migrate to the declarative plugins block")

DANGEROUS_POLICY = {
    "android.permission.ACCESS_BACKGROUND_LOCATION": "background location needs a Play declaration, a video and a feature that the user sees",
    "android.permission.MANAGE_EXTERNAL_STORAGE": "all-files access is allowed only for a narrow set of app types",
    "android.permission.QUERY_ALL_PACKAGES": "package visibility needs a declared core use; prefer <queries>",
    "android.permission.REQUEST_INSTALL_PACKAGES": "allowed only when installing packages is a core function",
    "android.permission.SCHEDULE_EXACT_ALARM": "exact alarms are denied by default from Android 14; use inexact alarms or WorkManager unless the app is an alarm or calendar",
    "android.permission.USE_EXACT_ALARM": "restricted to alarm, timer and calendar apps",
    "android.permission.READ_SMS": "SMS and call log permissions need a Play declaration",
    "android.permission.READ_CALL_LOG": "SMS and call log permissions need a Play declaration",
    "android.permission.BIND_ACCESSIBILITY_SERVICE": "accessibility services need a Play declaration",
    "android.permission.SYSTEM_ALERT_WINDOW": "overlays are restricted and need a strong reason",
}
MEDIA = {"android.permission.READ_EXTERNAL_STORAGE", "android.permission.WRITE_EXTERNAL_STORAGE",
         "android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_VIDEO"}
FGS_TYPE_PERMISSION = {
    "location": "FOREGROUND_SERVICE_LOCATION", "connectedDevice": "FOREGROUND_SERVICE_CONNECTED_DEVICE",
    "camera": "FOREGROUND_SERVICE_CAMERA", "microphone": "FOREGROUND_SERVICE_MICROPHONE",
    "mediaPlayback": "FOREGROUND_SERVICE_MEDIA_PLAYBACK", "dataSync": "FOREGROUND_SERVICE_DATA_SYNC",
    "health": "FOREGROUND_SERVICE_HEALTH", "mediaProjection": "FOREGROUND_SERVICE_MEDIA_PROJECTION",
    "phoneCall": "FOREGROUND_SERVICE_PHONE_CALL", "remoteMessaging": "FOREGROUND_SERVICE_REMOTE_MESSAGING",
    "shortService": None, "specialUse": "FOREGROUND_SERVICE_SPECIAL_USE", "systemExempted": "FOREGROUND_SERVICE_SYSTEM_EXEMPTED",
    "mediaProcessing": "FOREGROUND_SERVICE_MEDIA_PROCESSING",
}
A = "{http://schemas.android.com/apk/res/android}"

manifests = [p for p in ALL if os.path.basename(p) == "AndroidManifest.xml" and (os.sep + "src" + os.sep + "main" + os.sep) in p]
for mp in manifests:
    r = rel(mp)
    t = read(mp)
    if t is None:
        continue
    try:
        root = ET.fromstring(t)
    except ET.ParseError as e:
        notes.append("%s does not parse (%s); manifest checks skipped" % (r, e))
        continue
    perms = [e.get(A + "name") for e in root.findall("uses-permission") + root.findall("uses-permission-sdk-23")]
    inventory.append("manifest %s: %d permissions: %s" % (r, len(perms), ", ".join(sorted(p.replace("android.permission.", "") for p in perms if p)) or "none"))
    app = root.find("application")
    if app is None:
        continue
    if app.get(A + "debuggable") == "true":
        add("AND-07", "BLOCKER", r, "android:debuggable=\"true\" in the main manifest makes release builds debuggable")
    if app.get(A + "usesCleartextTraffic") == "true":
        add("AND-04", "MAJOR", r, "usesCleartextTraffic=\"true\" allows plain HTTP for every host in release")
    nsc = app.get(A + "networkSecurityConfig")
    if nsc:
        xp = os.path.join(os.path.dirname(mp), "res", "xml", nsc.split("/")[-1] + ".xml")
        xt = read(xp) or ""
        if re.search(r"<base-config[^>]*cleartextTrafficPermitted=\"true\"", xt):
            add("AND-04", "MAJOR", rel(xp), "the network security config permits cleartext for all hosts")
        if "<certificates src=\"user\"" in xt and "debug-overrides" not in xt:
            add("SEC-05", "MAJOR", rel(xp), "user-installed CAs are trusted outside debug-overrides: anyone who installs a CA can read the app's traffic")
    if app.get(A + "allowBackup") != "false" and not app.get(A + "dataExtractionRules") and not app.get(A + "fullBackupContent"):
        add("AND-05", "MINOR", r, "backup is on with no dataExtractionRules: app data (preferences, databases) goes to cloud backup and device transfer; exclude credentials and caches")
    if app.get(A + "enableOnBackInvokedCallback") != "true":
        add("AND-11", "INFO", r, "predictive back is not opted in (android:enableOnBackInvokedCallback); Flutter's PopScope and route transitions support it")
    for p in perms:
        if p in DANGEROUS_POLICY:
            add("PRV-01", "MAJOR", r, "%s: %s" % (p.replace("android.permission.", ""), DANGEROUS_POLICY[p]))
    media = sorted(p.replace("android.permission.", "") for p in perms if p in MEDIA)
    if media:
        add("PRV-02", "MAJOR", r, "broad media permissions (%s): Play allows them only for core media use; the photo picker needs no permission" % ", ".join(media))
    for e in root.findall("uses-permission"):
        if e.get(A + "name") == "android.permission.BLUETOOTH_SCAN" and "neverForLocation" not in (e.get(A + "usesPermissionFlags") or ""):
            add("PRV-03", "MINOR", r, "BLUETOOTH_SCAN without usesPermissionFlags=\"neverForLocation\": scans count as location access unless the app derives location from them")
    for tag in ("activity", "service", "receiver", "provider"):
        for comp in app.findall(tag):
            name = comp.get(A + "name") or "?"
            exported = comp.get(A + "exported")
            filters = comp.findall("intent-filter")
            launcher = any(c.get(A + "name") == "android.intent.category.LAUNCHER" for f in filters for c in f.findall("category"))
            if tag == "service":
                types = comp.get(A + "foregroundServiceType")
                if "android.permission.FOREGROUND_SERVICE" in perms and types is None and "FlutterFirebaseMessagingService" not in name:
                    add("AND-08", "MAJOR", r, "service %s has no foregroundServiceType while the app declares FOREGROUND_SERVICE: starting it in the foreground crashes on Android 14+ (if it is a foreground service)" % name)
                for ty in (types or "").split("|"):
                    need = FGS_TYPE_PERMISSION.get(ty)
                    if ty and need and "android.permission." + need not in perms:
                        add("AND-08", "MAJOR", r, "service %s declares foregroundServiceType %s without the %s permission: startForeground throws on Android 14+" % (name, ty, need))
            if exported == "true" and not launcher and not comp.get(A + "permission"):
                if tag == "activity" and all(any(a.get(A + "name") == "android.intent.action.VIEW" for a in f.findall("action")) for f in filters) and filters:
                    pass  # deep-link activities are checked below
                else:
                    add("AND-06", "MINOR", r, "%s %s is exported without a permission: any app can start or bind it; confirm it validates its input" % (tag, name))
            for f in filters:
                acts = {a.get(A + "name") for a in f.findall("action")}
                schemes = {d.get(A + "scheme") for d in f.findall("data")}
                cats = {c.get(A + "name") for c in f.findall("category")}
                if "android.intent.action.VIEW" in acts and "android.intent.category.BROWSABLE" in cats and schemes & {"http", "https"} and f.get(A + "autoVerify") != "true":
                    add("AND-09", "MINOR", r, "http(s) deep link on %s without android:autoVerify=\"true\": other apps can claim the same links" % name)
                custom = sorted(s for s in schemes if s and s not in ("http", "https"))
                if custom and "android.intent.action.VIEW" in acts:
                    add("SEC-06", "INFO", r, "custom scheme %s on %s: any app can register it; never carry tokens or one-time codes in it, prefer verified App Links" % (", ".join(custom), name))


def elf_load_aligns(data):
    """Return (is64, [p_align of PT_LOAD segments]) or None for a non-ELF file."""
    if len(data) < 64 or data[:4] != b"\x7fELF":
        return None
    is64 = data[4] == 2
    end = "<" if data[5] == 1 else ">"
    try:
        if is64:
            phoff = struct.unpack_from(end + "Q", data, 0x20)[0]
            phentsize, phnum = struct.unpack_from(end + "HH", data, 0x36)
            aligns = []
            for i in range(phnum):
                off = phoff + i * phentsize
                p_type = struct.unpack_from(end + "I", data, off)[0]
                if p_type == 1:
                    aligns.append(struct.unpack_from(end + "Q", data, off + 0x30)[0])
        else:
            phoff = struct.unpack_from(end + "I", data, 0x1C)[0]
            phentsize, phnum = struct.unpack_from(end + "HH", data, 0x2A)
            aligns = []
            for i in range(phnum):
                off = phoff + i * phentsize
                p_type = struct.unpack_from(end + "I", data, off)[0]
                if p_type == 1:
                    aligns.append(struct.unpack_from(end + "I", data, off + 0x1C)[0])
    except struct.error:
        return None
    return is64, aligns


so_files = [p for p in ALL if p.endswith(".so")]
for p in so_files:
    try:
        with open(p, "rb") as fh:
            data = fh.read(1 << 20)
    except OSError:
        continue
    res = elf_load_aligns(data)
    if res and res[0] and res[1] and min(res[1]) < 16384:
        add("AND-10", "BLOCKER", rel(p), "64-bit native library with %d-byte LOAD alignment: not 16 KB page aligned; Play refuses such updates from %s" % (min(res[1]), PAGE_16K_DEADLINE))
if so_files:
    inventory.append("prebuilt native libraries: %d" % len(so_files))

if ARTEFACT:
    try:
        z = zipfile.ZipFile(ARTEFACT)
        checked = 0
        for info in z.infolist():
            n = info.filename
            if not n.endswith(".so") or not re.search(r"(^|/)lib/(arm64-v8a|x86_64)/", n):
                continue
            checked += 1
            res = elf_load_aligns(z.read(n)[: 1 << 20])
            if res and res[1] and min(res[1]) < 16384:
                add("AND-10", "BLOCKER", "%s!%s" % (os.path.basename(ARTEFACT), n), "LOAD alignment %d bytes: not 16 KB page aligned (rebuild with NDK r28+ or update the plugin that ships it)" % min(res[1]))
            if ARTEFACT.endswith(".apk") and info.compress_type == zipfile.ZIP_STORED:
                fh = z.fp
                fh.seek(info.header_offset)
                hdr = fh.read(30)
                if len(hdr) == 30:
                    nlen, xlen = struct.unpack_from("<HH", hdr, 26)
                    off = info.header_offset + 30 + nlen + xlen
                    if off % 16384:
                        add("AND-10", "BLOCKER", "%s!%s" % (os.path.basename(ARTEFACT), n), "uncompressed library is not 16 KB zip-aligned (zipalign -P 16)")
        inventory.append("artefact %s: %d 64-bit native libraries checked for 16 KB alignment" % (os.path.basename(ARTEFACT), checked))
    except (OSError, zipfile.BadZipFile) as e:
        notes.append("artefact %s could not be read (%s)" % (ARTEFACT, e))
else:
    notes.append("16 KB alignment of plugin and engine libraries is only checked in a built APK or AAB: pass one as the second argument")

# ---------------------------------------------------------------- secrets

SECRET_PATTERNS = [
    ("BLOCKER", r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----", "private key"),
    ("BLOCKER", r"\bAKIA[0-9A-Z]{16}\b", "AWS access key id"),
    ("BLOCKER", r"\bsk_live_[0-9A-Za-z]{10,}", "Stripe secret key"),
    ("BLOCKER", r"\b(?:ghp|gho|ghs)_[0-9A-Za-z]{30,}|\bgithub_pat_[0-9A-Za-z_]{30,}", "GitHub token"),
    ("BLOCKER", r"\bsb_secret_[0-9A-Za-z_-]{10,}", "Supabase secret key"),
    ("BLOCKER", r"\bsk-ant-[0-9A-Za-z_-]{20,}|\bsk-proj-[0-9A-Za-z_-]{20,}", "AI provider key"),
    ("BLOCKER", r"\"type\"\s*:\s*\"service_account\"", "service-account credentials"),
    ("BLOCKER", r"\bxox[abpr]-[0-9A-Za-z-]{10,}", "Slack token"),
    ("MINOR", r"\bAIza[0-9A-Za-z_-]{35}\b", "Google API key (public only if restricted by app signature and API)"),
]
SECRET_FILES = re.compile(r"\.(dart|json|yaml|yml|xml|properties|gradle|kts|plist|txt|arb)$")
for p in ALL:
    if not SECRET_FILES.search(p) or os.path.basename(p) in ("pubspec.lock", "package-lock.json"):
        continue
    t = read(p)
    if not t:
        continue
    for sev, pat, what in SECRET_PATTERNS:
        for m in re.finditer(pat, t):
            v = m.group(0)
            if os.path.basename(p) == "google-services.json" and what.startswith("Google API key"):
                sev2, msg = "INFO", "Google API key in google-services.json (public by design; restrict it to the app's package and signing certificate)"
            else:
                sev2, msg = sev, "%s %s... (%d chars) committed" % (what, v[:4], len(v))
            add("SEC-01", sev2, "%s:%d" % (rel(p), line_of(t, m.start())), msg)
            break
for p in ALL:
    b = os.path.basename(p)
    if b.endswith(".json") and re.search(r"(dart[-_]?define|config|env)", b, re.I) and "/test" not in p:
        t = read(p) or ""
        try:
            data = json.loads(t)
        except ValueError:
            continue
        if isinstance(data, dict):
            keys = [k for k in data if re.search(r"(SECRET|PASSWORD|PRIVATE|TOKEN)", str(k), re.I)]
            if keys:
                add("SEC-04", "MAJOR", rel(p), "dart-define style file with secret-named keys (%s): values passed with --dart-define ship inside the app and are readable" % ", ".join(keys[:5]))
for p in ALL:
    if os.path.basename(p) in ("key.properties", "keystore.properties") or p.endswith((".jks", ".keystore")):
        add("SEC-01", "BLOCKER", rel(p), "signing keystore or its properties file is in the repository")

# ---------------------------------------------------------------- architecture

IO_PACKAGES = ("package:flutter/", "package:dio/", "package:http/", "package:drift/", "package:shared_preferences/",
               "package:sqflite/", "package:firebase_", "package:supabase", "package:hooks_riverpod/", "package:flutter_riverpod/",
               "dart:io", "dart:ui", "package:flutter_bloc/", "package:get_it/", "package:path_provider/")


def layer_of(path):
    parts = rel(path).replace("\\", "/").split("/")
    for i, x in enumerate(parts):
        if x in ("domain", "data", "presentation", "ui", "application", "infrastructure"):
            return x
    pkg = next((pk for pk in packages if path.startswith(pk["dir"] + os.sep)), None)
    if pkg and re.search(r"(^|_)domain($|_)", str(pkg["name"])):
        return "domain"
    return None


def feature_of(path):
    m = re.search(r"/features?/([^/]+)/", "/" + rel(path).replace("\\", "/"))
    return m.group(1) if m else None


IMPORT = re.compile(r"^\s*(?:import|export)\s+['\"]([^'\"]+)['\"]", re.M)
for p in LIB:
    t = read(p) or ""
    lay = layer_of(p)
    feat = feature_of(p)
    for m in IMPORT.finditer(t):
        target = m.group(1)
        if lay == "domain" and target.startswith(IO_PACKAGES):
            add("ARC-01", "MAJOR", "%s:%d" % (rel(p), line_of(t, m.start())), "domain code imports %s: the domain must be pure Dart, testable without Flutter or I/O" % target)
        if lay in ("presentation", "ui") and re.search(r"/data/|_dto\.dart$|/dto/|repository_impl", target):
            add("ARC-03", "MINOR", "%s:%d" % (rel(p), line_of(t, m.start())), "presentation imports the data layer (%s): depend on the domain or application port instead" % target)
        if feat and not target.startswith(("package:", "dart:")):
            other = feature_of(os.path.normpath(os.path.join(os.path.dirname(p), target)))
            if other and other != feat:
                add("ARC-02", "MINOR", "%s:%d" % (rel(p), line_of(t, m.start())), "feature %s imports the internals of feature %s (%s): go through its public API or a shared package" % (feat, other, target))
    n = t.count("\n")
    if n > 500:
        add("ARC-04", "MINOR", rel(p), "%d lines: split by responsibility (one public widget or one aggregate per file)" % n)

# ---------------------------------------------------------------- design tokens

for p in DART:
    t = read(p) or ""
    m = re.search(r"^// Generator: gr-flutter tokens-dart [^\n]*\n(?:// [^\n]*\n)*?// Body-SHA256: ([0-9a-f]{16})\n", t, re.M)
    if not m:
        continue
    import hashlib
    marker = "// BEGIN TOKENS\n\n"
    body = t.split(marker, 1)[1] if marker in t else ""
    digest = hashlib.sha256(body.rstrip("\n").encode("utf-8")).hexdigest()[:16]
    if digest != m.group(1):
        add("DSY-02", "MAJOR", rel(p), "generated token file was edited by hand (body hash differs): change the token JSON and regenerate")
    inventory.append("generated tokens: %s" % rel(p))

# ---------------------------------------------------------------- declared packages and assets

SDK_PACKAGES = {"flutter", "flutter_test", "flutter_localizations", "flutter_driver", "integration_test",
                "flutter_web_plugins", "sky_engine"}
for pk in packages:
    declared = {name for _, deps in dep_maps(pk) for name in deps} | {pk["name"]}
    missing = {}
    for p in DART:
        if not p.startswith(pk["dir"] + os.sep) or any(p.startswith(o["dir"] + os.sep) for o in packages
                                                       if o is not pk and o["dir"].startswith(pk["dir"] + os.sep)):
            continue
        t = read(p) or ""
        for m in IMPORT.finditer(t):
            mm = re.match(r"package:([a-z0-9_]+)/", m.group(1))
            if mm and mm.group(1) not in declared and mm.group(1) not in SDK_PACKAGES:
                missing.setdefault(mm.group(1), "%s:%d" % (rel(p), line_of(t, m.start())))
    for name, where in sorted(missing.items()):
        add("BLD-09", "MAJOR", where, "package:%s is imported but %s does not declare it in pubspec.yaml: the build breaks when the transitive path changes, or at once in a clean checkout" % (name, pk["name"]))
    opts = os.path.join(pk["dir"], "analysis_options.yaml")
    ot = read(opts) if os.path.isfile(opts) else None
    if ot:
        m = re.search(r"^\s*include:\s*package:([a-z0-9_]+)/", ot, re.M)
        if m and m.group(1) not in declared and not pk["member"]:
            add("BLD-03", "MINOR", rel(opts), "the included lint set package:%s is not a dependency of %s: the analyzer cannot load it and runs without those rules" % (m.group(1), pk["name"]))
    if pk["app"]:
        uses_icons = any(p.startswith(pk["dir"] + os.sep) and "Icons." in (read(p) or "") for p in LIB)
        if uses_icons and not re.search(r"^\s*uses-material-design:\s*true", pk["text"], re.M):
            add("BLD-10", "MAJOR", rel(pk["path"]), "the app uses Material Icons but pubspec.yaml lacks `flutter: uses-material-design: true`: icons render as empty boxes")

NATIVE_PLUGINS = {"flutter_blue_plus", "universal_ble", "geolocator", "livekit_client", "flutter_webrtc", "camera",
                  "workmanager", "flutter_background_service", "mobile_scanner", "local_auth"}

# ---------------------------------------------------------------- tests and CI

for pk in packages:
    has_lib = os.path.isdir(os.path.join(pk["dir"], "lib"))
    tests = [p for p in DART if p.startswith(os.path.join(pk["dir"], "test") + os.sep) and p.endswith("_test.dart")]
    if has_lib and not tests and pk["name"] not in ("?",):
        add("TST-01", "MAJOR" if pk["app"] or "domain" in str(pk["name"]) else "MINOR", rel(pk["path"]), "package %s has no tests under test/" % pk["name"])
    inventory.append("tests %s: %d unit/widget files" % (pk["name"], len(tests)))
itests = [p for p in DART if (os.sep + "integration_test" + os.sep) in p or (os.sep + "patrol_test" + os.sep) in p]
native_used = sorted({name for pk in packages for _, deps in dep_maps(pk) for name in deps if name in NATIVE_PLUGINS})
if any(pk["app"] for pk in packages) and not itests:
    if native_used:
        add("TST-02", "MINOR", ".", "no integration_test or patrol tests while the app depends on native plugins (%s): permissions and platform behaviour are untested on a device" % ", ".join(native_used))
    else:
        add("TST-02", "INFO", ".", "no integration_test or patrol tests: launch, navigation and platform integrations are untested on a device")

ci_files = [p for p in ALL if re.search(r"(\.github/workflows/[^/]+\.ya?ml$|codemagic\.ya?ml$|bitrise\.ya?ml$|\.gitlab-ci\.ya?ml$|azure-pipelines\.ya?ml$)", p.replace("\\", "/"))]
ci_text = "\n".join(read(p) or "" for p in ci_files)
if not ci_files:
    add("CI-01", "MAJOR", ".", "no CI configuration found: nothing analyses, tests or builds every change")
else:
    inventory.append("CI: " + ", ".join(rel(p) for p in ci_files))
    if not re.search(r"(flutter|dart)\s+analyze", ci_text):
        add("CI-01", "MAJOR", rel(ci_files[0]), "CI does not run `flutter analyze` (or `dart analyze`)")
    if not re.search(r"flutter\s+test|dart\s+test|very_good\s+test|melos\s+run\s+test|patrol\s+test", ci_text):
        add("CI-01", "MAJOR", rel(ci_files[0]), "CI does not run the tests")
    if not re.search(r"dart\s+format[^\n]*(--set-exit-if-changed|-o\s*none)", ci_text):
        add("CI-02", "MINOR", rel(ci_files[0]), "CI does not fail on unformatted code (`dart format --output=none --set-exit-if-changed .`)")
    for p in ci_files:
        t = read(p) or ""
        for m in re.finditer(r"uses:\s*([\w.-]+/[\w./-]+)@([^\s#]+)", t):
            if not re.fullmatch(r"[0-9a-f]{40}", m.group(2)):
                add("CI-03", "MINOR", "%s:%d" % (rel(p), line_of(t, m.start())), "action %s@%s is not pinned to a commit SHA" % (m.group(1), m.group(2)))
                break
    if any("generated tokens" in i for i in inventory) and "tokens-dart" not in ci_text and "--check" not in ci_text:
        add("CI-04", "MINOR", rel(ci_files[0]), "generated design tokens are not checked for drift in CI (tokens-dart.sh --check or the project's generator)")

# ---------------------------------------------------------------- signals (candidates for the reading passes)

SIGNALS = [
    ("IDM-02", "dynamic type", r"\bdynamic\b"),
    ("IDM-03", "null assertion `!`", r"[\w\)\]]!(?=[.;,\)\s\]])"),
    ("IDM-04", "unchecked `as` cast", r"\)\s+as\s+[A-Z]\w*|\bas\s+(?:String|int|double|Map|List|bool)\b"),
    ("IDM-06", "empty or silent catch", r"catch\s*\(\s*\w+\s*(?:,\s*\w+\s*)?\)\s*\{\s*\}|on\s+\w+\s*\{\s*\}"),
    ("IDM-07", "`late` field", r"^\s*late\s+(?!final\s+\w+\s*=)", ),
    ("STA-01", "subscription or controller in a State (check dispose/cancel)", r"\b(StreamSubscription|AnimationController|TextEditingController|ScrollController|FocusNode|Timer)\b"),
    ("STA-03", "BuildContext used after await (check `mounted`)", r"await [^;]+;\s*\n\s*(?:if\s*\(!?mounted\)\s*)?(?:Navigator|ScaffoldMessenger|showDialog|context\.)"),
    ("STA-04", "setState call", r"\bsetState\s*\("),
    ("PRF-01", "shrinkWrap list", r"shrinkWrap:\s*true"),
    ("PRF-02", "list built from children (not lazy)", r"\b(ListView|GridView)\s*\(\s*(?:key:[^,]+,\s*)?(?:padding:[^,]+,\s*)?children:"),
    ("PRF-02", "scroll view over a Column built with for (not lazy)", r"SingleChildScrollView\s*\([\s\S]{0,200}?Column\s*\([\s\S]{0,200}?\bfor\s*\("),
    ("PRF-03", "Opacity or ClipPath/ShaderMask (offscreen layers)", r"\b(Opacity|ShaderMask|ClipPath|BackdropFilter)\s*\("),
    ("PRF-04", "MediaQuery.of (rebuilds on every metric change)", r"MediaQuery\.of\s*\("),
    ("PRF-05", "network image without decode size", r"Image\.network\s*\((?![^;]*cacheWidth)"),
    ("PRF-06", "intrinsic layout", r"\bIntrinsic(Height|Width)\s*\("),
    ("PRF-07", "JSON decode (check it is off the UI isolate for large payloads)", r"\b(jsonDecode|json\.decode)\s*\("),
    ("PRF-08", "GlobalKey", r"\bGlobalKey\s*<"),
    ("DSY-01", "raw colour outside the design system", r"\bColor\s*\(\s*0x|\bColors\.(?!transparent\b)\w+"),
    ("DSY-03", "raw text style values", r"TextStyle\s*\([^)]*fontSize:\s*\d"),
    ("DSY-04", "magic spacing", r"EdgeInsets\.(?:all|symmetric|only|fromLTRB)\s*\(\s*(?:\w+:\s*)?\d"),
    ("UI-03", "tap target without semantics (check label)", r"GestureDetector\s*\("),
    ("UI-04", "hard-coded user-facing text", r"\bText\s*\(\s*['\"][A-Za-z][^'\"]{2,}"),
    ("OBS-01", "print or debugPrint", r"\b(print|debugPrint)\s*\("),
    ("SEC-02", "token-like value near SharedPreferences", r"SharedPreferences[\s\S]{0,400}?(token|jwt|password|secret|session)"),
    ("SEC-03", "TLS validation callback", r"badCertificateCallback|HttpOverrides\.global"),
    ("NAT-01", "MethodChannel with string method names", r"\bMethodChannel\s*\("),
]
DESIGN_SYSTEM_PATH = re.compile(r"(design_system|design-system|/theme/|/tokens?/|_theme\.dart$|tokens\.dart$)")
signal_hits = {}
for p in SOURCE:
    if is_test(p):
        continue
    t = read(p) or ""
    for sid, label, pat in SIGNALS:
        if sid.startswith("DSY") and DESIGN_SYSTEM_PATH.search(rel(p).replace("\\", "/")):
            continue
        for m in re.finditer(pat, t, re.M | re.I if sid == "SEC-02" else re.M):
            signal_hits.setdefault((sid, label), []).append("%s:%d" % (rel(p), line_of(t, m.start())))
test_sleep = []
for p in DART:
    if is_test(p):
        t = read(p) or ""
        for m in re.finditer(r"Future\.delayed|sleep\(|pump\(\s*(?:const\s+)?Duration\(\s*seconds", t):
            test_sleep.append("%s:%d" % (rel(p), line_of(t, m.start())))
if test_sleep:
    signal_hits[("TST-04", "real-time waits in tests")] = test_sleep

# ---------------------------------------------------------------- inventory of the stack

KNOWN = ["flutter_riverpod", "hooks_riverpod", "riverpod", "riverpod_annotation", "flutter_bloc", "bloc", "provider", "get_it", "injectable",
         "go_router", "auto_route", "freezed", "freezed_annotation", "json_serializable", "dart_mappable", "fpdart",
         "dio", "http", "cronet_http", "ok_http", "retrofit", "drift", "sqflite", "shared_preferences", "flutter_secure_storage", "hive_ce",
         "mqtt5_client", "mqtt_client", "livekit_client", "flutter_webrtc", "flutter_blue_plus", "universal_ble",
         "geolocator", "flutter_background_service", "workmanager", "firebase_messaging", "sentry_flutter", "firebase_crashlytics",
         "patrol", "alchemist", "mocktail", "mockito", "widgetbook", "rfw", "stac", "very_good_analysis", "flutter_lints", "lints",
         "pigeon", "jnigen", "ffigen", "flutter_svg", "vector_graphics", "cached_network_image", "intl", "slang"]
used = {}
for pk in packages:
    for section, deps in dep_maps(pk):
        for name, spec in deps.items():
            if name in KNOWN:
                used.setdefault(name, set()).add(spec if isinstance(spec, str) else "path/git")
if used:
    inventory.append("stack: " + ", ".join("%s %s" % (k, "/".join(sorted(v))) for k, v in sorted(used.items())))
inventory.append("dart files: %d (%d generated, %d in lib/, %d tests)" % (len(DART), len(DART) - len(SOURCE), len(LIB), len([p for p in DART if is_test(p)])))

# ---------------------------------------------------------------- output

print("flutter-audit: %s (baseline %s)" % (os.path.basename(ROOT) or ROOT, BASELINE_DATE))
print("")
print("FINDINGS (%d)" % len(findings))
for _, cid, sev, where, msg in sorted(findings, key=lambda f: (f[0], f[1], f[3])):
    print("  [%s] %s %s: %s" % (cid, sev, where, msg))
print("")
print("SIGNALS (candidates for the reading passes, not findings)")
if not signal_hits:
    print("  none")
for (sid, label), hits in sorted(signal_hits.items()):
    print("  [%s] %s: %d" % (sid, label, len(hits)))
    for h in hits[:LIMIT]:
        print("      %s" % h)
    if len(hits) > LIMIT:
        print("      ... %d more" % (len(hits) - LIMIT))
print("")
print("INVENTORY")
for i in inventory:
    print("  " + i)
print("")
print("NOT CHECKED")
for n in notes + [
    "anything that needs the Flutter SDK: analyzer diagnostics, tests, coverage, formatting, build (flutter-check.sh, with the owner's opt-in)",
    "known vulnerabilities in pubspec.lock (flutter-deps.sh)",
    "runtime behaviour: jank, memory, startup, battery (profile builds on a device)",
    ".env files: never read, by policy",
]:
    print("  " + n)
