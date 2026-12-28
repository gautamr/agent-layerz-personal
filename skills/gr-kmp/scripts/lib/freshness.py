"""Compare a KMP project and this skill's baseline; optionally ask Maven repositories. See kmp-freshness.sh."""
import os
import re
import sys
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET

try:
    import tomllib
except ImportError:
    tomllib = None

ROOT, SOURCES, NET = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
SKIP = {".git", "build", ".gradle", "node_modules", ".kotlin", ".idea"}
VER = r"(\d+\.\d+(?:\.\d+)?(?:[-.\w]*)?)"


def read(p):
    try:
        if os.path.islink(p) or os.path.getsize(p) > 2_000_000:
            return ""
        with open(p, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def ver(s):
    m = re.match(r"(\d+)\.(\d+)(?:\.(\d+))?", s or "")
    return tuple(int(x or 0) for x in m.groups()) if m else None


def show(v):
    return ".".join(str(x) for x in v) if v else "?"


def stable(s):
    return bool(s) and not re.search(r"(alpha|beta|rc|dev|eap|snapshot|m\d)", s, re.I)


src = read(SOURCES)
base = {}
for label, key in (("Kotlin", "kotlin"), ("Compose Multiplatform", "cmp"), ("Gradle", "gradle"), ("AGP", "agp")):
    m = re.search(r"\| %s stable \| %s" % (re.escape(label), VER), src)
    if m:
        base[key] = ver(m.group(1))
m = re.search(r"\| Play target API \| (\d+)", src)
if m:
    base["targetSdk"] = int(m.group(1))
row = re.search(r"\| Libraries \(Maven metadata[^\n]*", src)
base_libs = {c: v for c, v in re.findall(r"\b([\w.-]+:[\w.-]+) " + VER, row.group(0))} if row else {}
date = re.search(r"## 2\. Baseline \((\d{4}-\d\d-\d\d)\)", src)

print("kmp-freshness: %s" % os.path.basename(ROOT))
print("")
print("SKILL BASELINE (%s)" % (date.group(1) if date else "date unknown"))
print("  Kotlin %s, Compose Multiplatform %s, Gradle %s, AGP %s, Play targetSdk %s, %d libraries"
      % (show(base.get("kotlin")), show(base.get("cmp")), show(base.get("gradle")), show(base.get("agp")), base.get("targetSdk", "?"), len(base_libs)))
if not base or not base_libs:
    print("  the baseline table in references/sources.md §2 could not be read: fix the table (learning-loop.md §3)")

catalog = {}
cp = os.path.join(ROOT, "gradle", "libs.versions.toml")
if os.path.isfile(cp) and tomllib:
    try:
        catalog = tomllib.loads(read(cp))
    except Exception:  # noqa: BLE001
        catalog = {}
vs = {k: v for k, v in (catalog.get("versions") or {}).items() if isinstance(v, str)}
libs = {}
for v in (catalog.get("libraries") or {}).values():
    if isinstance(v, str) and v.count(":") == 2:
        g, a, x = v.split(":")
        libs["%s:%s" % (g, a)] = x
        continue
    if not isinstance(v, dict):
        continue
    mod = v.get("module") or ("%s:%s" % (v["group"], v["name"]) if v.get("group") and v.get("name") else None)
    x = v.get("version")
    if isinstance(x, dict):
        x = vs.get(x.get("ref")) or x.get("strictly") or x.get("require")
    elif x is None and v.get("version.ref"):
        x = vs.get(v["version.ref"])
    if mod and isinstance(x, str):
        libs[mod] = x
plugins = {}
for v in (catalog.get("plugins") or {}).values():
    if isinstance(v, dict):
        x = v.get("version")
        if isinstance(x, dict):
            x = vs.get(x.get("ref"))
        elif x is None and v.get("version.ref"):
            x = vs.get(v["version.ref"])
        plugins[v.get("id")] = x
proj = {
    "kotlin": ver(plugins.get("org.jetbrains.kotlin.multiplatform") or plugins.get("org.jetbrains.kotlin.android") or vs.get("kotlin")),
    "cmp": ver(plugins.get("org.jetbrains.compose") or vs.get("compose-multiplatform") or vs.get("composeMultiplatform")),
    "agp": ver(plugins.get("com.android.application") or plugins.get("com.android.kotlin.multiplatform.library") or vs.get("agp")),
}
m = re.search(r"gradle-([0-9.]+)-(?:all|bin)\.zip", read(os.path.join(ROOT, "gradle", "wrapper", "gradle-wrapper.properties")))
proj["gradle"] = ver(m.group(1)) if m else None
for b, dirs, fs in os.walk(ROOT, followlinks=False):
    dirs[:] = [x for x in dirs if x not in SKIP and not x.startswith(".")]
    for f in fs:
        if f in ("build.gradle.kts", "build.gradle"):
            t = read(os.path.join(b, f))
            mm = re.search(r"\btargetSdk\s*=\s*(\d+)", t)
            if mm:
                proj["targetSdk"] = int(mm.group(1))
            elif re.search(r"targetSdk\s*=\s*libs\.versions\.(\w+)", t):
                k = re.search(r"targetSdk\s*=\s*libs\.versions\.(\w+)", t).group(1)
                if (vs.get(k) or "").isdigit():
                    proj["targetSdk"] = int(vs[k])

print("")
print("PROJECT")
print("  Kotlin %s, Compose Multiplatform %s, Gradle %s, AGP %s, targetSdk %s, %d catalog libraries"
      % (show(proj["kotlin"]), show(proj["cmp"]), show(proj["gradle"]), show(proj["agp"]), proj.get("targetSdk", "?"), len(libs)))
print("")
print("DRIFT")
lines = []
for label, key in (("Kotlin", "kotlin"), ("Compose Multiplatform", "cmp"), ("Gradle", "gradle"), ("AGP", "agp")):
    have, want = proj.get(key), base.get(key)
    if have and want:
        if have < want:
            lines.append("  behind: %s %s < baseline %s" % (label, show(have), show(want)))
        elif have > want:
            lines.append("  AHEAD (the skill is stale): %s %s > baseline %s" % (label, show(have), show(want)))
if proj.get("targetSdk") and base.get("targetSdk"):
    if proj["targetSdk"] < base["targetSdk"]:
        lines.append("  behind: targetSdk %d < Play requirement %d (AND-01)" % (proj["targetSdk"], base["targetSdk"]))
    elif proj["targetSdk"] > base["targetSdk"]:
        lines.append("  AHEAD (check the skill's Play baseline): targetSdk %d > %d" % (proj["targetSdk"], base["targetSdk"]))
for coord, have in sorted(libs.items()):
    want = base_libs.get(coord)
    hv, wv = ver(have), ver(want)
    if not hv or not wv:
        continue
    if hv[0] < wv[0]:
        lines.append("  major behind: %s %s < baseline %s" % (coord, have, want))
    elif hv > wv and stable(have):
        lines.append("  AHEAD (the skill is stale): %s %s > baseline %s" % (coord, have, want))
print("\n".join(lines) if lines else "  none against the baseline")

if not NET:
    print("")
    print("NOT CHECKED")
    print("  latest releases on Maven Central and Google Maven: run with GR_KMP_ALLOW_NETWORK=1 (sends coordinates only)")
    sys.exit(0)

GOOGLE = ("androidx.", "com.android.", "com.google.android.", "com.google.firebase.")


def latest(coord):
    g, a = coord.split(":")
    hosts = ["https://dl.google.com/android/maven2"] if g.startswith(GOOGLE) else ["https://repo1.maven.org/maven2"]
    url = "%s/%s/%s/maven-metadata.xml" % (hosts[0], g.replace(".", "/"), a)
    req = urllib.request.Request(url, headers={"User-Agent": "gr-kmp-freshness"})
    with urllib.request.urlopen(req, timeout=15) as r:
        root = ET.fromstring(r.read())
    vers = [v.text for v in root.iter("version") if v.text]
    rel = (root.findtext("versioning/release") or "").strip()
    stables = [v for v in vers if stable(v)]
    best = max(stables, key=lambda v: (ver(v) or (0,), v)) if stables else rel
    return best, (root.findtext("versioning/lastUpdated") or "")[:8]


print("")
print("MAVEN")
for coord in sorted(set(libs) | set(base_libs))[:80]:
    try:
        best, updated = latest(coord)
    except (urllib.error.URLError, OSError, ET.ParseError, ValueError) as e:
        print("  %s: not checked (%s)" % (coord, getattr(e, "reason", e)))
        continue
    tags = []
    have, want = libs.get(coord), base_libs.get(coord)
    if want and ver(best) and ver(want) and ver(best)[:2] > ver(want)[:2]:
        tags.append("newer than the skill's baseline %s: re-check the skill's advice" % want)
    if have and ver(best) and ver(have) and ver(best)[0] > ver(have)[0]:
        tags.append("project %s is a major behind" % have)
    print("  %s: latest stable %s (metadata updated %s)%s" % (coord, best, updated, ("; " + "; ".join(tags)) if tags else ""))
