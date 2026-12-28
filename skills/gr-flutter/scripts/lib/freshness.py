"""Compare a Flutter project and this skill's baseline; optionally ask pub.dev. See flutter-freshness.sh."""
import json
import os
import re
import sys
import urllib.error
import urllib.request

ROOT, SOURCES, NET = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
SKIP = {".git", ".dart_tool", "build", ".gradle", "node_modules", ".fvm", "Pods", "ephemeral", ".pub-cache"}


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


# ------------------------------------------------------------------ skill baseline
src = read(SOURCES)
base = {}
m = re.search(r"\| Flutter stable \| (\d+\.\d+\.\d+)[^|]*?Dart (\d+\.\d+)", src)
if m:
    base["flutter"], base["dart"] = ver(m.group(1)), ver(m.group(2))
m = re.search(r"\| Play target API \| (\d+)", src)
if m:
    base["targetSdk"] = int(m.group(1))
m = re.search(r"Android build minimums[^|]*\| AGP (\d+\.\d+\.\d+)[^|]*Gradle (\d+\.\d+\.\d+), KGP (\d+\.\d+\.\d+)", src)
if m:
    base["agp_min"], base["gradle_min"], base["kgp_min"] = (ver(x) for x in m.groups())
row = re.search(r"\| Packages \(pub\.dev API[^\n]*", src)
base_pkgs = {n: ver(v) for n, v in re.findall(r"\b([a-z][a-z0-9_]*) (\d+\.\d+\.\d+)\b", row.group(0))} if row else {}
date = re.search(r"## 2\. Baseline \((\d{4}-\d\d-\d\d)\)", src)

print("flutter-freshness: %s" % os.path.basename(ROOT))
print("")
print("SKILL BASELINE (%s)" % (date.group(1) if date else "date unknown"))
print("  flutter %s, dart %s, Play targetSdk %s, Android minimums AGP %s / Gradle %s / KGP %s, %d packages"
      % (show(base.get("flutter")), show(base.get("dart")), base.get("targetSdk", "?"), show(base.get("agp_min")),
         show(base.get("gradle_min")), show(base.get("kgp_min")), len(base_pkgs)))
if not base or not base_pkgs:
    print("  the baseline table in references/sources.md §2 could not be read: fix the table (learning-loop.md §3)")

# ------------------------------------------------------------------ project
files = []
for b, dirs, fs in os.walk(ROOT, followlinks=False):
    dirs[:] = [d for d in dirs if d not in SKIP and not d.startswith(".")]
    for f in fs:
        if f == ".env" or f.startswith(".env."):
            continue
        files.append(os.path.join(b, f))
proj = {}
for name in ("mise.toml", ".mise.toml", ".tool-versions", ".fvmrc"):
    t = read(os.path.join(ROOT, name))
    m = re.search(r'flutter["\s=:@]+["\']?(\d+\.\d+\.\d+)', t)
    if m:
        proj["flutter"] = ver(m.group(1))
        proj["flutter_pin"] = name
        break
if "flutter" not in proj:
    for p in files:
        if os.path.basename(p) == "pubspec.yaml":
            m = re.search(r"^\s+flutter:\s*['\"]?(\d+\.\d+\.\d+)['\"]?\s*$", read(p), re.M)
            if m:
                proj["flutter"] = ver(m.group(1))
                proj["flutter_pin"] = "%s environment.flutter" % os.path.relpath(p, ROOT)
                break
sdk_floor = []
for p in files:
    if os.path.basename(p) == "pubspec.yaml":
        m = re.search(r"^\s+sdk:\s*['\"]?[\^>=\s]*(\d+\.\d+)", read(p), re.M)
        if m:
            sdk_floor.append(ver(m.group(1)))
if sdk_floor:
    proj["dart_floor"] = min(sdk_floor)
for p in files:
    if p.endswith(("app/build.gradle.kts", "app/build.gradle")):
        m = re.search(r"\btargetSdk(?:Version)?\s*=?\s*(\d+)", read(p))
        if m:
            proj["targetSdk"] = int(m.group(1))
    if p.endswith(("android/settings.gradle.kts", "android/settings.gradle")):
        t = read(p)
        m = re.search(r"com\.android\.application\"?\)?\s*version\s*\"?(\d+\.\d+\.\d+)", t)
        if m:
            proj["agp"] = ver(m.group(1))
        m = re.search(r"org\.jetbrains\.kotlin\.android\"?\)?\s*version\s*\"?(\d+\.\d+\.\d+)", t)
        if m:
            proj["kgp"] = ver(m.group(1))
    if p.endswith("gradle-wrapper.properties"):
        m = re.search(r"gradle-(\d+\.\d+(?:\.\d+)?)-(?:all|bin)\.zip", read(p))
        if m:
            proj["gradle"] = ver(m.group(1))

locked = {}
for p in files:
    if os.path.basename(p) != "pubspec.lock":
        continue
    cur, direct = None, False
    for line in read(p).splitlines():
        m = re.match(r"^  ([a-z0-9_]+):\s*$", line)
        if m:
            cur, direct = m.group(1), False
            continue
        if cur and re.match(r'^    dependency: "?direct', line):
            direct = True
        m = re.match(r'^    version: "?([0-9][^"\s]*)', line)
        if cur and m and direct:
            locked[cur] = ver(m.group(1))

print("")
print("PROJECT")
print("  flutter %s (%s), dart floor %s, targetSdk %s, AGP %s, Gradle %s, KGP %s, %d direct packages locked"
      % (show(proj.get("flutter")), proj.get("flutter_pin", "unpinned"), show(proj.get("dart_floor")), proj.get("targetSdk", "?"),
         show(proj.get("agp")), show(proj.get("gradle")), show(proj.get("kgp")), len(locked)))

print("")
print("DRIFT")
lines = []


def cmp(label, have, want, minimum=False):
    if not have or not want:
        return
    if have < want:
        lines.append("  behind: %s %s < %s %s" % (label, show(have) if isinstance(have, tuple) else have,
                                                  "minimum" if minimum else "baseline", show(want) if isinstance(want, tuple) else want))
    elif have > want and not minimum:
        lines.append("  AHEAD (the skill is stale): %s %s > baseline %s" % (label, show(have) if isinstance(have, tuple) else have,
                                                                          show(want) if isinstance(want, tuple) else want))


cmp("flutter", proj.get("flutter"), base.get("flutter"))
cmp("dart floor", proj.get("dart_floor"), base.get("dart"))
if proj.get("targetSdk") and base.get("targetSdk"):
    if proj["targetSdk"] < base["targetSdk"]:
        lines.append("  behind: targetSdk %d < Play requirement %d (AND-01)" % (proj["targetSdk"], base["targetSdk"]))
    elif proj["targetSdk"] > base["targetSdk"]:
        lines.append("  AHEAD (check the skill's Play baseline): targetSdk %d > %d" % (proj["targetSdk"], base["targetSdk"]))
cmp("AGP", proj.get("agp"), base.get("agp_min"), minimum=True)
cmp("Gradle", proj.get("gradle"), base.get("gradle_min"), minimum=True)
cmp("KGP", proj.get("kgp"), base.get("kgp_min"), minimum=True)
for name, have in sorted(locked.items()):
    want = base_pkgs.get(name)
    if not want or not have:
        continue
    if have[0] < want[0]:
        lines.append("  major behind: %s %s < baseline %s" % (name, show(have), show(want)))
    elif have > want:
        lines.append("  AHEAD (the skill is stale): %s %s > baseline %s" % (name, show(have), show(want)))
print("\n".join(lines) if lines else "  none against the baseline")

if not NET:
    print("")
    print("NOT CHECKED")
    print("  pub.dev latest versions and discontinued flags: run with GR_FLUTTER_ALLOW_NETWORK=1 (sends package names only)")
    sys.exit(0)


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "gr-flutter-freshness", "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.load(r)


print("")
print("PUB.DEV")
names = sorted(set(locked) | set(base_pkgs))[:80]
for name in names:
    try:
        info = get("https://pub.dev/api/packages/%s" % name)
        opts = get("https://pub.dev/api/packages/%s/options" % name)
    except (urllib.error.URLError, OSError, ValueError) as e:
        print("  %s: not checked (%s)" % (name, getattr(e, "reason", e)))
        continue
    latest = ver(info.get("latest", {}).get("version"))
    published = (info.get("latest", {}).get("published") or "")[:10]
    tags = []
    if opts.get("isDiscontinued"):
        tags.append("DISCONTINUED" + (" -> " + opts["replacedBy"] if opts.get("replacedBy") else ""))
    have, want = locked.get(name), base_pkgs.get(name)
    if want and latest and latest[0] > want[0]:
        tags.append("new major since the skill's baseline %s: re-check the skill's advice" % show(want))
    if have and latest and latest[0] > have[0]:
        tags.append("project %s is a major behind" % show(have))
    print("  %s: latest %s (%s)%s" % (name, show(latest), published, ("; " + "; ".join(tags)) if tags else ""))
