"""Collect the inputs for kmp-deps.sh: lock files, verification metadata, or a synthetic lock file
from the version catalog. Prints locked, none or synthetic:<count>."""
import os, re, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
skip = {".git", "build", ".gradle", "node_modules", ".kotlin", ".idea", "DerivedData", "Pods"}
n = 0
for base, dirs, files in os.walk(src, followlinks=False):
    dirs[:] = [x for x in dirs if x not in skip]
    for f in files:
        p = os.path.join(base, f)
        if f in ("gradle.lockfile", "buildscript-gradle.lockfile") and not os.path.islink(p):
            out = os.path.join(dst, "%02d" % n); os.makedirs(out)
            shutil.copyfile(p, os.path.join(out, f))
            print("kmp-deps: %02d = %s" % (n, os.path.relpath(p, src)), file=sys.stderr); n += 1
vm = os.path.join(src, "gradle", "verification-metadata.xml")
if os.path.isfile(vm) and not os.path.islink(vm):
    out = os.path.join(dst, "vm", "gradle"); os.makedirs(out)
    shutil.copyfile(vm, os.path.join(out, "verification-metadata.xml"))
    print("kmp-deps: verification metadata = gradle/verification-metadata.xml", file=sys.stderr); n += 1
if n:
    print("locked"); sys.exit(0)
coords = set()
cat = os.path.join(src, "gradle", "libs.versions.toml")
text = open(cat, encoding="utf-8", errors="replace").read() if os.path.isfile(cat) else ""
versions = {}
try:
    import tomllib
    data = tomllib.loads(text) if text else {}
    versions = {k: v for k, v in (data.get("versions") or {}).items() if isinstance(v, str)}
    for v in (data.get("libraries") or {}).values():
        if isinstance(v, str) and v.count(":") == 2:
            coords.add(v); continue
        if not isinstance(v, dict):
            continue
        mod = v.get("module") or ("%s:%s" % (v["group"], v["name"]) if v.get("group") and v.get("name") else None)
        vv = v.get("version")
        if isinstance(vv, dict):
            vv = versions.get(vv.get("ref")) or vv.get("strictly") or vv.get("require")
        elif vv is None and v.get("version.ref"):
            vv = versions.get(v["version.ref"])
        if mod and isinstance(vv, str):
            coords.add("%s:%s" % (mod, vv))
except Exception as e:  # noqa: BLE001
    print("kmp-deps: the version catalog did not parse (%s)" % e, file=sys.stderr)
for base, dirs, files in os.walk(src, followlinks=False):
    dirs[:] = [x for x in dirs if x not in skip]
    for f in files:
        if f.endswith((".gradle.kts", ".gradle")):
            t = open(os.path.join(base, f), encoding="utf-8", errors="replace").read()
            coords |= {"%s:%s:%s" % m for m in re.findall(r"""["']([\w.-]+):([\w.-]+):([0-9][^"'$\s+]*)["']""", t)}
coords = sorted(c for c in coords if re.fullmatch(r"[\w.-]+:[\w.-]+:[0-9][\w.-]*", c))
if not coords:
    print("none"); sys.exit(0)
out = os.path.join(dst, "catalog"); os.makedirs(out)
with open(os.path.join(out, "gradle.lockfile"), "w") as fh:
    fh.write("# synthetic lock file from the version catalog and build files (direct dependencies only)\n")
    for c in coords:
        fh.write("%s=releaseRuntimeClasspath\n" % c)
print("synthetic:%d" % len(coords))
