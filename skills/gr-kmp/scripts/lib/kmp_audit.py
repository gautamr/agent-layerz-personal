"""Static audit of a Kotlin Multiplatform / Compose Multiplatform repository. Called by
kmp-audit.sh; see it for usage.

Read-only and offline: parses files with the standard library and never runs Gradle, Kotlin,
Xcode, git or anything else from the project. Check IDs match references/smells.md.
"""
import hashlib
import json
import os
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile

try:
    import tomllib
except ImportError:  # Python < 3.11
    tomllib = None

ROOT = sys.argv[1]
LIMIT = int(sys.argv[2])
ARTEFACT = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else None

# Baseline of this skill (references/sources.md §2). Update with the sources, never alone.
BASELINE_DATE = "2026-12-11"
PLAY_TARGET_SDK = 36
PLAY_TARGET_SDK_NEXT = (37, "about 2027-08-31 (unconfirmed)")
PAGE_16K_DEADLINE = "2027-02-01"
MIN_TOOLCHAIN = {"gradle": (9, 1, 0), "agp": (9, 0, 0), "kotlin": (2, 4, 0), "cmp": (1, 8, 0)}  # AGP 9 needs Gradle 9.1; CMP 1.13 needs Kotlin 2.4.0 for Kotlin/Native
DEPRECATED_LIBS = {
    # group:artifact (or prefix ending in ":"): what to use instead. Dated in references/sources.md.
    "androidx.security:security-crypto": "deprecated by Google (all APIs, 1.1.0); use Keystore-backed storage you control",
    "com.google.accompanist:accompanist-systemuicontroller": "deprecated; use enableEdgeToEdge()",
    "com.google.accompanist:accompanist-pager": "deprecated; use Compose foundation HorizontalPager",
    "com.google.accompanist:accompanist-swiperefresh": "deprecated; use material3 PullToRefreshBox",
    "com.google.accompanist:accompanist-navigation-animation": "deprecated; navigation-compose has transitions",
    "com.google.accompanist:accompanist-flowlayout": "deprecated; use Compose foundation FlowRow and FlowColumn",
    "org.jetbrains.kotlin:kotlin-android-extensions": "removed (synthetics); use view binding or Compose",
    "com.pinterest.ktlint:": "ktlint moved to io.github.ktlint (2.0); the com.pinterest line ended at 1.8.0",
    "com.pinterest:ktlint": "ktlint moved to io.github.ktlint (2.0)",
    "cafe.adriel.voyager:": "low maintenance (last stable 1.0.1, 2024); use Navigation 3 or navigation-compose",
    "io.github.aakira:napier": "unmaintained since 2024; use Kermit",
    "io.mockk:mockk-common": "MockK has no multiplatform support; use fakes or Mokkery in common tests",
    "app.cash.redwood:": "Redwood is discontinued (0.19.0 was the final release); use a typed JSON schema rendered by native composables, or DivKit",
    "com.liftric:kvault": "unmaintained since 2023; use KSafe or Keystore and Keychain behind an interface",
    "io.github.davidepianca98:kmqtt": "stale since 2024 (record the decision, or wrap the platform MQTT clients)",
    "com.figma:code-connect": "Code Connect framework parsers are unmaintained since 2026-08-17; use template files",
}
COMMERCIAL = {
    "com.transistorsoft": "the background geolocation SDK needs a paid licence for Android release builds",
}

SKIP_DIRS = {".git", "build", ".gradle", ".idea", "node_modules", ".kotlin", ".cxx", "DerivedData",
             "Pods", ".swiftpm", "xcuserdata", "out", ".fleet", "kotlin-js-store"}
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
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS and (not d.startswith(".") or d == ".github"))
        for f in sorted(files):
            if is_env_file(f) or f in ("local.properties",):
                continue  # never read .env files or local.properties (machine secrets live there)
            yield os.path.join(base, f)


def line_of(text, idx):
    return text.count("\n", 0, idx) + 1


def ver(s):
    m = re.match(r"(\d+)\.(\d+)(?:\.(\d+))?", s or "")
    return tuple(int(x or 0) for x in m.groups()) if m else None


def show(v):
    return ".".join(str(x) for x in v) if v else "?"


ALL = list(walk(ROOT))
KT = [p for p in ALL if p.endswith((".kt", ".kts")) and not p.endswith(".gradle.kts")]
GRADLE = [p for p in ALL if p.endswith((".gradle.kts", ".gradle"))]


def is_generated(p):
    head = (read(p) or "")[:400]
    return "GENERATED CODE - DO NOT EDIT" in head or "/generated/" in p.replace("\\", "/")


def source_set(p):
    m = re.search(r"/src/([A-Za-z0-9]+)/", "/" + rel(p).replace("\\", "/"))
    return m.group(1) if m else None


def is_test(p):
    ss = source_set(p) or ""
    return ss.lower().endswith("test") or "/test/" in p.replace("\\", "/") or ss in ("androidInstrumentedTest", "androidUnitTest")


SOURCE = [p for p in KT if not is_generated(p)]
MAIN = [p for p in SOURCE if not is_test(p)]

# ---------------------------------------------------------------- Gradle: settings, modules, catalog

settings = next((p for p in (os.path.join(ROOT, "settings.gradle.kts"), os.path.join(ROOT, "settings.gradle")) if os.path.isfile(p)), None)
st = read(settings) or "" if settings else ""
modules = sorted(set(re.findall(r"""include\s*\(?\s*["']([:\w.-]+)["']""", st)) |
                 {m for grp in re.findall(r"include\s*\(([^)]*)\)", st) for m in re.findall(r"""["'](:[\w:.-]+)["']""", grp)})
if not settings:
    add("BLD-01", "MAJOR", ".", "no settings.gradle(.kts) at the folder given: not a Gradle build root, or the wrong folder")
inventory.append("modules (%d): %s" % (len(modules), ", ".join(modules[:40]) or "root only"))


def module_dir(name):
    return os.path.join(ROOT, *name.strip(":").split(":"))


catalog_path = os.path.join(ROOT, "gradle", "libs.versions.toml")
catalog = {}
if os.path.isfile(catalog_path):
    t = read(catalog_path) or ""
    if tomllib:
        try:
            catalog = tomllib.loads(t)
        except Exception as e:  # noqa: BLE001 - report and continue
            notes.append("gradle/libs.versions.toml does not parse (%s)" % e)
    else:
        notes.append("python3 < 3.11: the version catalog is read with patterns only")
else:
    if GRADLE:
        add("BLD-01", "MINOR", ".", "no version catalog (gradle/libs.versions.toml): versions are scattered across build files")
cat_versions = {k: (v if isinstance(v, str) else (v.get("strictly") or v.get("require") or v.get("prefer") or "?") if isinstance(v, dict) else "?")
                for k, v in (catalog.get("versions") or {}).items()}


def catalog_lib_versions():
    """(group:artifact, version, key) for every library in the catalog."""
    out = []
    for key, v in (catalog.get("libraries") or {}).items():
        if isinstance(v, str):
            parts = v.split(":")
            if len(parts) == 3:
                out.append((parts[0] + ":" + parts[1], parts[2], key))
            continue
        if not isinstance(v, dict):
            continue
        coord = v.get("module") or ("%s:%s" % (v.get("group"), v.get("name")) if v.get("group") else None)
        vv = v.get("version")
        if isinstance(vv, dict):
            vv = cat_versions.get(vv.get("ref")) if vv.get("ref") else (vv.get("strictly") or vv.get("require"))
        elif vv is None and v.get("version.ref"):
            vv = cat_versions.get(v["version.ref"])
        if coord:
            out.append((coord, vv, key))
    return out


def catalog_plugins():
    out = {}
    for key, v in (catalog.get("plugins") or {}).items():
        if isinstance(v, str):
            pid, _, pv = v.partition(":")
            out[pid] = pv
        elif isinstance(v, dict):
            pv = v.get("version")
            if isinstance(pv, dict):
                pv = cat_versions.get(pv.get("ref"))
            elif pv is None and v.get("version.ref"):
                pv = cat_versions.get(v["version.ref"])
            out[v.get("id")] = pv
    return out


LIBS = catalog_lib_versions()
PLUGINS = catalog_plugins()
# Inline coordinates in build files too.
for p in GRADLE:
    t = read(p) or ""
    for m in re.finditer(r"""["']([\w.-]+):([\w.-]+):([^"'$\s]+)["']""", t):
        LIBS.append(("%s:%s" % (m.group(1), m.group(2)), m.group(3), rel(p)))
    for m in re.finditer(r"""id\s*\(?\s*["']([\w.-]+)["']\s*\)?\s*version\s*["']([^"']+)["']""", t):
        PLUGINS.setdefault(m.group(1), m.group(2))

kotlin_v = ver(PLUGINS.get("org.jetbrains.kotlin.multiplatform") or PLUGINS.get("org.jetbrains.kotlin.android")
               or PLUGINS.get("org.jetbrains.kotlin.jvm") or cat_versions.get("kotlin") or "")
agp_v = ver(PLUGINS.get("com.android.application") or PLUGINS.get("com.android.library")
            or PLUGINS.get("com.android.kotlin.multiplatform.library") or cat_versions.get("agp") or cat_versions.get("androidGradlePlugin") or "")
cmp_v = ver(PLUGINS.get("org.jetbrains.compose") or cat_versions.get("compose-multiplatform") or cat_versions.get("composeMultiplatform") or "")
wrapper = os.path.join(ROOT, "gradle", "wrapper", "gradle-wrapper.properties")
wt = read(wrapper) or ""
gm = re.search(r"gradle-([0-9.]+)-(?:all|bin)\.zip", wt)
gradle_v = ver(gm.group(1)) if gm else None
inventory.append("toolchain: Gradle %s, Kotlin %s, AGP %s, Compose Multiplatform %s" % (show(gradle_v), show(kotlin_v), show(agp_v), show(cmp_v)))
if GRADLE and not os.path.isfile(wrapper):
    add("BLD-04", "MINOR", ".", "no Gradle wrapper: every machine builds with its own Gradle")
elif wt and "distributionSha256Sum" not in wt:
    add("BLD-04", "MINOR", rel(wrapper), "the wrapper has no distributionSha256Sum: a tampered Gradle distribution would not be detected")
for label, have, key in (("Gradle", gradle_v, "gradle"), ("Kotlin", kotlin_v, "kotlin"), ("AGP", agp_v, "agp"), ("Compose Multiplatform", cmp_v, "cmp")):
    want = MIN_TOOLCHAIN.get(key)
    if have and want and have < want:
        add("AND-12" if key in ("gradle", "agp") else "BLD-07", "MINOR", ".", "%s %s is below the skill's baseline %s: plan the upgrade (AGP 10 removes the AGP 8 paths; Compose Multiplatform 1.13 needs Kotlin 2.4)" % (label, show(have), show(want)))
if agp_v and gradle_v and agp_v >= (9, 0, 0) and gradle_v < (9, 1, 0):
    add("AND-12", "MAJOR", ".", "AGP %s needs Gradle 9.1 or later; the wrapper pins %s: the build fails" % (show(agp_v), show(gradle_v)))

# ---------------------------------------------------------------- per-module build files

def accessor(key):
    return re.sub(r"[-_]", ".", key).lower()


ALIAS_TO_ID = {}
for key, v in (catalog.get("plugins") or {}).items():
    pid = v.split(":")[0] if isinstance(v, str) else (v.get("id") if isinstance(v, dict) else None)
    if pid:
        ALIAS_TO_ID[accessor(key)] = pid


def strip_comments(text):
    """Remove // and /* */ comments so that commented-out configuration is not reported."""
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"(?m)(^|[^:\"])//.*$", r"\1", text)


def plugins_of(text):
    """Plugin ids a build file applies: by id(...), by catalog alias, or by kotlin("...")."""
    ids = set(re.findall(r"""id\s*\(?\s*["']([\w.-]+)["']""", text))
    for a in re.findall(r"alias\s*\(\s*libs\.plugins\.([\w.]+)\s*\)", text):
        ids.add(ALIAS_TO_ID.get(accessor(a), "alias:" + a))
    ids |= {"org.jetbrains.kotlin." + k for k in re.findall(r"""\bkotlin\(\s*"([\w.-]+)"\s*\)""", text)}
    return ids


gprops = read(os.path.join(ROOT, "gradle.properties")) or ""
builtin_kotlin_off = re.search(r"android\.builtInKotlin\s*=\s*false", gprops) is not None
if GRADLE and not re.search(r"org\.gradle\.configuration-cache\s*=\s*true", gprops):
    add("BLD-05", "INFO", "gradle.properties", "the configuration cache is off: slower builds, and isolation problems stay hidden")
build_logic = any(os.path.isdir(os.path.join(ROOT, d)) for d in ("build-logic", "buildSrc", "convention-plugins", "gradle/build-logic"))
module_files = {}
for p in GRADLE:
    b = os.path.basename(p)
    if b in ("build.gradle.kts", "build.gradle") and os.path.dirname(p) != ROOT:
        module_files[os.path.dirname(p)] = p
kmp_modules, android_apps, compose_modules = [], [], []
for d, p in sorted(module_files.items()):
    if "/build-logic/" in p.replace("\\", "/") or "/buildSrc/" in p.replace("\\", "/"):
        continue
    t = strip_comments(read(p) or "")
    r = rel(p)
    pl = plugins_of(t)
    is_kmp = "org.jetbrains.kotlin.multiplatform" in pl or any("multiplatform" in x.lower() and "library" not in x for x in pl) or ("kotlin {" in t and "commonMain" in t)
    if is_kmp:
        kmp_modules.append(d)
    if "com.android.application" in pl:
        android_apps.append(d)
    if any("compose" in x for x in pl) or "compose.runtime" in t:
        compose_modules.append(d)
    if "org.jetbrains.kotlin.android" in pl and agp_v and agp_v >= (9, 0, 0) and not builtin_kotlin_off:
        add("BLD-07", "MAJOR", r, "applies the Kotlin Android plugin with AGP %s, which has built-in Kotlin: the build fails (remove the plugin, or set android.builtInKotlin=false while migrating)" % show(agp_v))
    if is_kmp and "com.android.library" in pl and agp_v and agp_v >= (9, 0, 0):
        add("BLD-07", "MINOR", r, "KMP module with com.android.library under AGP 9: the legacy path needs an opt-in and AGP 10 removes it; use com.android.kotlin.multiplatform.library with kotlin { android { } }")
    if is_kmp and "com.android.application" in pl and agp_v and agp_v >= (9, 0, 0):
        add("BLD-07", "MAJOR", r, "a Kotlin Multiplatform module that is also the Android application: AGP 9 has no KMP application plugin; move the app into its own Android module that depends on the shared modules")
    if is_kmp and re.search(r"\bandroidTarget\s*\(", t) and kotlin_v and kotlin_v >= (2, 5, 0):
        add("BLD-07", "MINOR", r, "androidTarget() is deprecated in Kotlin 2.5: use the Android KMP library plugin's android { } block")
    if re.search(r"""\bkapt\b|org\.jetbrains\.kotlin\.kapt|kotlin\("kapt"\)""", t):
        add("IDM-10", "INFO", r, "kapt is in use: KSP is faster and works in multiplatform modules")
    for m in re.finditer(r"""(["'][\w.-]+:[\w.-]+:)([^"']*\+[^"']*|latest\.[a-z]+)(["'])""", t):
        add("DEP-02", "MAJOR", "%s:%d" % (r, line_of(t, m.start())), "dynamic version %s%s: builds change without a commit" % (m.group(1)[1:], m.group(2)))
    if re.search(r"-SNAPSHOT", t):
        add("DEP-02", "MAJOR", r, "a -SNAPSHOT dependency: its content changes under the same version")
    if re.search(r"force\s*\(|resolutionStrategy\s*\{[^}]*force|eachDependency", t):
        add("DEP-04", "MINOR", r, "forced versions or a resolution strategy: record why, and remove when possible")
    for m in re.finditer(r"""project\s*\(\s*["'](:[\w:.-]+)["']\s*\)""", t):
        here_mod = ":" + rel(d).replace(os.sep, ":")
        a = re.search(r"(?:^|:)features?:([\w.-]+)", here_mod)
        b = re.search(r"(?:^|:)features?:([\w.-]+)", m.group(1))
        if a and b and a.group(1) != b.group(1) and not m.group(1).endswith((":api", ":public", ":contract")):
            add("ARC-02", "MINOR", "%s:%d" % (r, line_of(t, m.start())), "feature module %s depends on feature module %s: share through a domain or api module instead" % (here_mod, m.group(1)))
    if is_kmp and "allWarningsAsErrors" not in t and "allWarningsAsErrors" not in gprops and not build_logic:
        add("BLD-02", "MINOR", r, "compiler warnings are not treated as errors (allWarningsAsErrors)")
if len(module_files) >= 4 and not build_logic:
    add("BLD-06", "MINOR", ".", "%d module build files and no build-logic or buildSrc: shared configuration is copied, and drifts" % len(module_files))
inventory.append("kmp modules: %d; android apps: %d; compose modules: %d" % (len(kmp_modules), len(android_apps), len(compose_modules)))

all_gradle_text = "\n".join(read(p) or "" for p in GRADLE)
if GRADLE and not re.search(r"detekt|ktlint|spotless|io\.nlopez\.compose\.rules|compose-rules", all_gradle_text + json.dumps(catalog)):
    add("BLD-03", "MINOR", ".", "no static analysis configured (detekt, ktlint or spotless, Compose rules)")
if re.search(r"mavenLocal\s*\(\)", all_gradle_text + st):
    add("DEP-03", "MINOR", ".", "mavenLocal() is a repository: builds depend on what a machine has installed")
if re.search(r"jitpack\.io", all_gradle_text + st):
    add("DEP-03", "MINOR", ".", "jitpack.io is a repository: artefacts are built on demand from tags that can move; restrict it with content filters")
lockfiles = [p for p in ALL if os.path.basename(p) in ("gradle.lockfile", "buildscript-gradle.lockfile")]
verification = os.path.isfile(os.path.join(ROOT, "gradle", "verification-metadata.xml"))
if GRADLE and not lockfiles and not verification:
    add("DEP-01", "MINOR", ".", "no dependency locking (gradle.lockfile) or verification metadata: transitive versions and artefacts are not pinned")
for coord, v, where in LIBS:
    g_a = coord
    name = g_a.split(":")[-1]
    for key, why in DEPRECATED_LIBS.items():
        if g_a == key or g_a.startswith(key + ":") or (key.endswith(":") and g_a.startswith(key)):
            add("DEP-05", "MAJOR", where if where.endswith((".kts", ".gradle")) else "gradle/libs.versions.toml", "%s: %s" % (g_a, why))
    for key, why in COMMERCIAL.items():
        if g_a.startswith(key):
            add("DEP-07", "MAJOR", where if where.endswith((".kts", ".gradle")) else "gradle/libs.versions.toml", "%s: %s; record the owner's decision or replace it" % (g_a, why))

ios_targets = re.search(r"\bios(Arm64|SimulatorArm64|X64)\s*\(", strip_comments(all_gradle_text)) is not None
coords_used = {c for c, _, _ in LIBS}
if ios_targets and any(c.startswith("io.ktor:ktor-client-core") for c in coords_used) and not any(c.startswith("io.ktor:ktor-client-darwin") for c in coords_used) \
        and "ktor.client.darwin" not in all_gradle_text and "ktor-client-darwin" not in all_gradle_text:
    add("KMP-09", "MAJOR", "gradle/libs.versions.toml" if catalog else ".", "iOS targets are declared and the Ktor client is used, but there is no Darwin engine: HTTP fails on iOS at run time")

# ---------------------------------------------------------------- Android application config

def gradle_value(text, key):
    m = re.search(r"\b%s\s*(?:=|\s)\s*([A-Za-z0-9_.()\"']+)" % key, text)
    return m.group(1).strip("\"'") if m else None


def resolve_sdk(val):
    if val is None:
        return None
    if val.isdigit():
        return val
    m = re.search(r"libs\.versions\.([\w.]+)\.get", val)
    if m:
        k = m.group(1).replace(".", "-")
        for cand in (k, m.group(1), k.replace("-", "."), k.replace("-", "_")):
            if cand in cat_versions:
                return cat_versions[cand]
    return val


for d in android_apps:
    gp = module_files[d]
    g = read(gp) or ""
    r = rel(gp)
    vals = {k: gradle_value(g, k) for k in ("compileSdk", "minSdk", "targetSdk", "applicationId", "namespace")}
    target = resolve_sdk(vals["targetSdk"])
    if target is None and agp_v and agp_v >= (9, 0, 0):
        target = resolve_sdk(vals["compileSdk"])  # AGP 9: targetSdk defaults to compileSdk
    csdk = resolve_sdk(vals["compileSdk"])
    if cmp_v and cmp_v >= (1, 13, 0) and csdk and str(csdk).isdigit() and int(csdk) < 37:
        add("AND-12", "MAJOR", r, "compileSdk %s with Compose Multiplatform %s, which requires compileSdk 37: the build fails" % (csdk, show(cmp_v)))
    inventory.append("android app %s: applicationId %s, compileSdk %s, minSdk %s, targetSdk %s" % (
        rel(d), vals["applicationId"] or vals["namespace"] or "?", resolve_sdk(vals["compileSdk"]) or "?", resolve_sdk(vals["minSdk"]) or "?", target or "?"))
    if target and str(target).isdigit():
        if int(target) < PLAY_TARGET_SDK:
            add("AND-01", "BLOCKER", r, "targetSdk %s is below API %d, which Google Play requires for new apps and updates" % (target, PLAY_TARGET_SDK))
        elif int(target) < PLAY_TARGET_SDK_NEXT[0]:
            add("AND-01", "INFO", r, "targetSdk %s: Play requires API %d from %s; plan the behaviour changes" % (target, PLAY_TARGET_SDK_NEXT[0], PLAY_TARGET_SDK_NEXT[1]))
    rel_block = re.search(r"(?:getByName\(\s*\"release\"\s*\)|release)\s*\{(.*?)\n\s*\}", g, re.S)
    if rel_block:
        body = rel_block.group(1)
        if re.search(r"signingConfig\s*=?\s*signingConfigs\.(getByName\(\s*\"debug\"\s*\)|debug)", body):
            add("AND-02", "BLOCKER", r, "the release build type is signed with the debug key: Play rejects the upload")
        if re.search(r"(isMinifyEnabled|minifyEnabled)\s*=?\s*false", body) or not re.search(r"(isMinifyEnabled|minifyEnabled)\s*=?\s*true", body):
            add("AND-03", "MINOR", r, "release shrinking (R8) is not enabled: a larger app, slower start, and readable code")
    else:
        add("AND-03", "MINOR", r, "no release build type configured: R8 is off by default")
    for m in re.finditer(r"""buildConfigField\s*\(?\s*["']String["']\s*,\s*["'](\w*(?:SECRET|PASSWORD|PRIVATE|TOKEN|API_KEY)\w*)["']""", g, re.I):
        add("SEC-04", "MAJOR", "%s:%d" % (r, line_of(g, m.start())), "buildConfigField %s ships its value inside the app, readable by anyone; keep secrets on the server" % m.group(1))
    if re.search(r"buildConfigField[^\n]*https?://[^\n]*dev|buildConfigField[^\n]*https?://[^\n]*staging", g) and not re.search(r"productFlavors|flavorDimensions", g):
        add("BLD-08", "MAJOR", r, "a development backend URL is a build config field with no flavours: release builds point at it")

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

manifests = [p for p in ALL if os.path.basename(p) == "AndroidManifest.xml" and re.search(r"/src/(main|androidMain)/", p.replace("\\", "/"))]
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
        add("AND-11", "INFO", r, "predictive back is not opted in (android:enableOnBackInvokedCallback); Compose's BackHandler and navigation support it")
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
                if "android.permission.FOREGROUND_SERVICE" in perms and types is None and "FirebaseMessagingService" not in name:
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
    ("BLOCKER", r"\bsk\.eyJ[0-9A-Za-z_-]{20,}", "Mapbox secret token"),
    ("MINOR", r"\bAIza[0-9A-Za-z_-]{35}\b", "Google API key (public only if restricted by app signature and API)"),
]
SECRET_FILES = re.compile(r"\.(kt|kts|gradle|json|yaml|yml|xml|properties|toml|plist|xcconfig|swift|txt)$")
for p in ALL:
    if not SECRET_FILES.search(p):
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
    if p.endswith((".jks", ".keystore", ".p12")) or os.path.basename(p) in ("keystore.properties", "signing.properties"):
        add("SEC-01", "BLOCKER", rel(p), "signing keystore or its properties file is in the repository")

# ---------------------------------------------------------------- architecture (imports)

IO_IMPORTS = ("android.", "androidx.", "io.ktor.", "app.cash.sqldelight.", "androidx.room.", "platform.",
              "com.squareup.okhttp3.", "okhttp3.", "retrofit2.", "org.koin.", "kotlinx.coroutines.android",
              "dev.gitlive.firebase.", "io.github.jan.supabase.", "java.io.File", "java.net.")
IMPORT = re.compile(r"^\s*import\s+([\w.]+)", re.M)


def layer_of(path):
    parts = rel(path).replace("\\", "/").split("/")
    joined = "/".join(parts)
    if re.search(r"(^|/)(domain|[\w-]*-domain|[\w-]*_domain)(/|$)", joined):
        return "domain"
    for x in parts:
        if x in ("data", "infrastructure"):
            return "data"
        if x in ("presentation", "ui", "screens"):
            return "ui"
    return None


for p in MAIN:
    t = read(p) or ""
    lay = layer_of(p)
    for m in IMPORT.finditer(t):
        target = m.group(1)
        if lay == "domain" and target.startswith(IO_IMPORTS):
            add("ARC-01", "MAJOR", "%s:%d" % (rel(p), line_of(t, m.start())), "domain code imports %s: keep the domain pure Kotlin, testable on every target without a platform or I/O" % target)
        if lay == "ui" and re.search(r"\.data\.|\.dto\.|Dto$|\.remote\.|\.entity\.", target):
            add("ARC-03", "MINOR", "%s:%d" % (rel(p), line_of(t, m.start())), "UI imports the data layer (%s): depend on the domain or a use case instead" % target)
    ss = source_set(p)
    if ss == "commonMain":
        for m in re.finditer(r"^\s*import\s+(java\.(?!lang\b)[\w.]+|android\.[\w.]+)", t, re.M):
            add("KMP-07", "MAJOR", "%s:%d" % (rel(p), line_of(t, m.start())), "commonMain imports %s, which does not exist on iOS" % m.group(1))
        code = strip_comments(t)
        for m in re.finditer(r"\bString\.format\s*\(|\"[^\"\n]*\"\s*\.format\s*\(|\bMath\.\w+\s*\(", code):
            add("KMP-07", "MAJOR", "%s:%d" % (rel(p), line_of(code, m.start())), "%s in commonMain is JVM-only: the iOS (Kotlin/Native) build fails; use a common formatter or kotlin.math" % m.group(0).strip()[:30])
    n = t.count("\n")
    if n > 500:
        add("ARC-04", "MINOR" if n <= 1000 else "MAJOR", rel(p), "%d lines: split by responsibility (one screen, one state holder or one aggregate per file)" % n)

# ---------------------------------------------------------------- iOS app

plists = [p for p in ALL if p.endswith("Info.plist") and "/Pods/" not in p and "Tests" not in p]
privacy = [p for p in ALL if p.endswith("PrivacyInfo.xcprivacy")]
ios_dirs = [p for p in ALL if p.endswith(".xcodeproj/project.pbxproj")]
ios_code = [p for p in SOURCE if (source_set(p) or "").startswith("ios")] + [p for p in ALL if p.endswith(".swift")]
if ios_dirs:
    inventory.append("iOS projects: %s" % ", ".join(rel(os.path.dirname(os.path.dirname(p))) for p in ios_dirs))
    if not privacy:
        add("IOS-02", "MAJOR", rel(os.path.dirname(os.path.dirname(ios_dirs[0]))), "no PrivacyInfo.xcprivacy: App Store uploads with required-reason APIs (UserDefaults, file timestamps, system boot time) are rejected")
    plist_text = "\n".join(read(p) or "" for p in plists)
    code_text = "\n".join(read(p) or "" for p in ios_code)
    needs = [
        (r"CLLocationManager|requestWhenInUseAuthorization|requestAlwaysAuthorization", "NSLocationWhenInUseUsageDescription", "location"),
        (r"requestAlwaysAuthorization", "NSLocationAlwaysAndWhenInUseUsageDescription", "background location"),
        (r"AVCaptureDevice|AVCaptureSession|UIImagePickerControllerSourceTypeCamera", "NSCameraUsageDescription", "camera"),
        (r"CBCentralManager|CBPeripheral", "NSBluetoothAlwaysUsageDescription", "Bluetooth"),
        (r"PHPhotoLibrary|PHAsset", "NSPhotoLibraryUsageDescription", "photo library"),
        (r"AVAudioSession|AVAudioRecorder", "NSMicrophoneUsageDescription", "microphone"),
        (r"LAContext|evaluatePolicy", "NSFaceIDUsageDescription", "Face ID"),
    ]
    for pat, key, what in needs:
        if re.search(pat, code_text) and key not in plist_text:
            add("IOS-01", "BLOCKER", rel(plists[0]) if plists else ".", "the iOS code uses %s but no Info.plist has %s: the app crashes on first use and App Review rejects it" % (what, key))

# ---------------------------------------------------------------- design tokens

for p in KT:
    t = read(p) or ""
    m = re.search(r"^// Generator: gr-kmp tokens-compose [^\n]*\n(?:// [^\n]*\n)*?// Body-SHA256: ([0-9a-f]{16})\n", t, re.M)
    if not m:
        continue
    marker = "// BEGIN TOKENS\n\n"
    body = t.split(marker, 1)[1] if marker in t else ""
    if hashlib.sha256(body.rstrip("\n").encode("utf-8")).hexdigest()[:16] != m.group(1):
        add("DSY-02", "MAJOR", rel(p), "generated token file was edited by hand (body hash differs): change the token JSON and regenerate")
    inventory.append("generated tokens: %s" % rel(p))

# ---------------------------------------------------------------- tests and CI

for d in sorted(set(kmp_modules) | set(android_apps) | {dd for dd in module_files if os.path.isdir(os.path.join(dd, "src", "main"))}):
    tests = [p for p in SOURCE if p.startswith(d + os.sep) and is_test(p)]
    name = ":" + rel(d).replace(os.sep, ":")
    important = d in android_apps or "domain" in name
    if not tests:
        add("TST-01", "MAJOR" if important else "MINOR", rel(module_files.get(d, d)), "module %s has no tests" % name)
    elif d in kmp_modules and ios_dirs and not [p for p in tests if (source_set(p) or "") in ("commonTest", "iosTest")]:
        add("TST-10", "MINOR", rel(module_files[d]), "module %s ships to iOS but its tests are platform-only: commonTest runs them on every target" % name)
    inventory.append("tests %s: %d files" % (name, len(tests)))
device_tests = [p for p in SOURCE if (source_set(p) or "") in ("androidInstrumentedTest", "androidTest")] + [p for p in ALL if p.endswith(".yaml") and "/.maestro/" in p.replace("\\", "/")]
PLATFORM_LIBS = ("play-services-location", "camera", "kable", "livekit", "work-runtime", "biometric", "maps")
if android_apps and not device_tests:
    uses = sorted({c for c, _, _ in LIBS if any(k in c for k in PLATFORM_LIBS)})
    add("TST-02", "MINOR" if uses else "INFO", ".", "no instrumented or end-to-end device tests%s" % (" while the app uses platform services (%s)" % ", ".join(uses[:5]) if uses else ""))

ci_files = [p for p in ALL if re.search(r"(\.github/workflows/[^/]+\.ya?ml$|codemagic\.ya?ml$|bitrise\.ya?ml$|\.gitlab-ci\.ya?ml$|azure-pipelines\.ya?ml$)", p.replace("\\", "/"))]
ci_text = "\n".join(read(p) or "" for p in ci_files)
if not ci_files:
    add("CI-01", "MAJOR", ".", "no CI configuration found: nothing builds, analyses and tests every change")
else:
    inventory.append("CI: " + ", ".join(rel(p) for p in ci_files))
    if not re.search(r"gradlew[^\n]*(check|test|allTests|testDebugUnitTest)", ci_text):
        add("CI-01", "MAJOR", rel(ci_files[0]), "CI does not run the tests (./gradlew check, allTests or test)")
    if not re.search(r"detekt|ktlint|spotless|lint", ci_text) and "check" not in ci_text:
        add("CI-02", "MINOR", rel(ci_files[0]), "CI does not enforce static analysis or formatting")
    for p in ci_files:
        t = read(p) or ""
        for m in re.finditer(r"uses:\s*([\w.-]+/[\w./-]+)@([^\s#]+)", t):
            if not re.fullmatch(r"[0-9a-f]{40}", m.group(2)):
                add("CI-03", "MINOR", "%s:%d" % (rel(p), line_of(t, m.start())), "action %s@%s is not pinned to a commit SHA" % (m.group(1), m.group(2)))
                break
    if any("generated tokens" in i for i in inventory) and "tokens-compose" not in ci_text and "--check" not in ci_text:
        add("CI-04", "MINOR", rel(ci_files[0]), "generated design tokens are not checked for drift in CI")
    if ios_dirs and not re.search(r"macos|iosSimulatorArm64|iosX64|xcodebuild|linkDebugFrameworkIos|iosTest", ci_text, re.I):
        add("CI-07", "MAJOR", rel(ci_files[0]), "CI never builds or tests the iOS targets: shared code can break iOS unnoticed")

# ---------------------------------------------------------------- signals

SIGNALS = [
    ("IDM-01", "else branch in a when (check: over an owned sealed type?)", r"^\s*else\s*->"),
    ("IDM-03", "not-null assertion !!", r"[\w)\]]!!"),
    ("IDM-04", "unchecked cast", r"\bas\s+[A-Z][\w<>?, ]*(?!\?)"),
    ("IDM-06", "empty catch or caught CancellationException", r"catch\s*\([^)]*\)\s*\{\s*\}|catch\s*\(\s*\w+\s*:\s*(?:Throwable|Exception)\s*\)"),
    ("IDM-07", "lateinit", r"\blateinit\s+var\b"),
    ("STA-01", "GlobalScope or unowned scope", r"\bGlobalScope\b|CoroutineScope\s*\(\s*(?:Dispatchers\.\w+|Job\(\)|SupervisorJob\(\))\s*\)"),
    ("STA-03", "runBlocking or Thread.sleep in main code", r"\brunBlocking\b|Thread\.sleep\s*\("),
    ("STA-04", "collectAsState (on Android prefer collectAsStateWithLifecycle)", r"\.collectAsState\s*\("),
    ("FUN-01", "var in a data class", r"data\s+class\s+\w+\s*\([^)]*\bvar\b"),
    ("FUN-06", "public mutable state", r"^\s*(?:public\s+)?(?:val|var)\s+\w+\s*(?::\s*Mutable\w+|=\s*Mutable(?:StateFlow|SharedFlow|List|Map|Set)\b|=\s*mutable(?:ListOf|MapOf|SetOf)\b)"),
    ("UI-02", "lazy items without a key", r"\bitems\s*\(\s*\w+\s*\)\s*\{"),
    ("UI-03", "clickable without semantics (check label and role)", r"\.clickable\s*\{"),
    ("UI-04", "hard-coded user-facing text", r"\bText\s*\(\s*(?:text\s*=\s*)?\"[A-Za-z][^\"]{2,}"),
    ("PRF-02", "non-lazy list (Column with forEach or verticalScroll)", r"Column\s*\([^)]*verticalScroll|\.forEach\s*\{\s*\w+\s*->\s*\w+(?:Row|Item|Card|Tile)\s*\("),
    ("DSY-01", "raw colour outside the design system", r"\bColor\s*\(\s*0x|\bColor\.(?:Red|Blue|Green|Black|White|Gray|Yellow|Cyan|Magenta)\b"),
    ("DSY-03", "raw text size outside the design system", r"fontSize\s*=\s*\d+(?:\.\d+)?\.sp"),
    ("DSY-04", "magic spacing", r"\.(?:padding|size|height|width)\s*\(\s*(?:\w+\s*=\s*)?\d+(?:\.\d+)?\.dp"),
    ("ARC-05", "service locator lookup or stateful object", r"\bKoinComponent\b|\bby\s+inject\s*\(|\bget<\w+>\s*\(|GlobalContext\.get"),
    ("OBS-01", "println or Log", r"\bprintln\s*\(|\bLog\.[dviwe]\s*\(|\bNSLog\s*\("),
    ("SEC-02", "token-like value in plain preferences", r"(SharedPreferences|NSUserDefaults|Settings\(\)|DataStore)[\s\S]{0,300}?(token|jwt|password|secret|session)"),
    ("SEC-03", "trust-all TLS", r"X509TrustManager|hostnameVerifier\s*\{[^}]*true|HostnameVerifier\s*\{\s*_\s*,\s*_\s*->\s*true|checkServerTrusted\s*\([^)]*\)\s*\{\s*\}"),
    ("SEC-08", "WebView JavaScript bridge", r"addJavascriptInterface|javaScriptEnabled\s*=\s*true"),
    ("IOS-04", "old Kotlin/Native memory model API", r"\.freeze\s*\(\)|@SharedImmutable|@ThreadLocal|ensureNeverFrozen"),
]
DESIGN_SYSTEM_PATH = re.compile(r"(design-?system|designsystem|/theme/|/tokens?/|Theme\.kt$|Tokens\.kt$|Color\.kt$|Type\.kt$)", re.I)
signal_hits = {}
for p in MAIN:
    t = read(p) or ""
    for sid, label, pat in SIGNALS:
        if sid.startswith("DSY") and DESIGN_SYSTEM_PATH.search(rel(p).replace("\\", "/")):
            continue
        for m in re.finditer(pat, t, re.M | (re.I if sid == "SEC-02" else 0)):
            signal_hits.setdefault((sid, label), []).append("%s:%d" % (rel(p), line_of(t, m.start())))
test_sleep = []
for p in SOURCE:
    if is_test(p):
        t = read(p) or ""
        for m in re.finditer(r"Thread\.sleep\s*\(|runBlocking\s*\{[^}]*delay\(", t):
            test_sleep.append("%s:%d" % (rel(p), line_of(t, m.start())))
if test_sleep:
    signal_hits[("TST-04", "real-time waits in tests")] = test_sleep

# ---------------------------------------------------------------- inventory of the stack

KNOWN = ["org.jetbrains.kotlinx:kotlinx-coroutines-core", "org.jetbrains.kotlinx:kotlinx-serialization-json",
         "org.jetbrains.kotlinx:kotlinx-datetime", "org.jetbrains.kotlinx:kotlinx-collections-immutable",
         "io.ktor:ktor-client-core", "app.cash.sqldelight:runtime", "androidx.room:room-runtime",
         "androidx.datastore:datastore-preferences", "io.insert-koin:koin-core", "me.tatarka.inject:kotlin-inject-runtime",
         "dev.zacsweers.metro", "io.arrow-kt:arrow-core", "app.cash.molecule:molecule-runtime", "com.slack.circuit:circuit-foundation",
         "com.arkivanov.decompose:decompose", "org.jetbrains.androidx.navigation:navigation-compose",
         "org.jetbrains.androidx.lifecycle:lifecycle-viewmodel-compose", "io.coil-kt.coil3:coil-compose",
         "com.juul.kable:kable-core", "co.touchlab:kermit", "io.kotest:kotest-assertions-core", "app.cash.turbine:turbine",
         "io.github.takahirom.roborazzi", "com.lemonappdev:konsist", "androidx.compose:compose-bom",
         "com.google.android.gms:play-services-location", "androidx.work:work-runtime", "io.github.jan-tennert.supabase", "androidx.room3:room3-runtime", "org.jetbrains.androidx.navigation3", "co.touchlab.skie"]
used = {}
for coord, v, where in LIBS:
    for k in KNOWN:
        if coord.startswith(k):
            used.setdefault(coord, set()).add(str(v))
if used:
    inventory.append("stack: " + ", ".join("%s %s" % (k.split(":")[-1], "/".join(sorted(v))) for k, v in sorted(used.items())))
inventory.append("kotlin files: %d (%d generated, %d main, %d tests)" % (len(KT), len(KT) - len(SOURCE), len(MAIN), len(SOURCE) - len(MAIN)))

# ---------------------------------------------------------------- output

print("kmp-audit: %s (baseline %s)" % (os.path.basename(ROOT) or ROOT, BASELINE_DATE))
print("")
print("FINDINGS (%d)" % len(findings))
for _, cid, sev, where, msg in sorted(set(findings), key=lambda f: (f[0], f[1], f[3])):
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
    "anything that needs Gradle or Xcode: compilation, detekt and ktlint, Android Lint, tests, coverage, Compose compiler reports (kmp-check.sh, with the owner's opt-in)",
    "known vulnerabilities in resolved dependencies (kmp-deps.sh, which needs lock files)",
    "the merged Android manifest (library permissions and components) and resolved transitive versions",
    "runtime behaviour: jank, memory, startup, battery, iOS framework size (release builds on devices)",
    ".env and local.properties files: never read, by policy",
]:
    print("  " + n)
