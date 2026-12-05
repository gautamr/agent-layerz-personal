#!/usr/bin/env bash
# Lint Swift sources with SwiftLint, and check formatting with the formatter the project
# configures (swift-format or SwiftFormat), at pinned versions run through mise, so nothing is
# installed globally. No build is needed and no project code runs.
#
#   ios-lint.sh DIR
#
# Settings (environment):
#   GR_SWIFTLINT_VERSION     SwiftLint release (default 0.65.1)
#   GR_SWIFTFORMAT_VERSION   SwiftFormat release, used only when the project has .swiftformat
#                            (default 0.64.7)
#   GR_IOS_LINT_CONFIG       skill (default: the skill's strict review config) or repo (the
#                            project's .swiftlint.yml, refused if it names a URL)
#   GR_IOS_LINT_LIMIT        violations listed in full (default 300; counts are always complete)
#
# The Swift files under DIR (not Pods, .build, DerivedData, Carthage or vendored folders) are
# copied to an empty temporary folder and linted there, so configuration in the repository
# (nested .swiftlint.yml files, mise.toml, remote parent configs) is never loaded unless
# GR_IOS_LINT_CONFIG=repo asks for the project's own file. Paths in the output are relative to DIR.
# swift-format comes with the Swift toolchain (`swift format`, Swift 6 and later).
#
# Without Xcode (Command Line Tools only) SourceKit is missing, so SwiftLint runs with
# --disable-sourcekit and skips the few rules that need it (statement_position and six opt-in
# layout rules, all formatter territory); the output says so.
#
# What it cannot do: SwiftLint's analyzer rules (unused_import, unused_declaration) need a
# compiler log from a clean build (see the build script); neither tool judges design, naming
# against the domain, concurrency or lifetimes beyond simple patterns.
set -euo pipefail
here="$(cd -P "$(dirname "$0")" && pwd -P)"
[ $# -eq 1 ] || { echo "usage: ios-lint.sh DIR" >&2; exit 2; }
d="$1"
case "$d" in -*) echo "ios-lint: options are not accepted; give one folder." >&2; exit 2 ;; esac
case "$d" in *:*) echo "ios-lint: give a local folder, not a URL." >&2; exit 2 ;; esac
[ -d "$d" ] && [ -r "$d" ] || { echo "ios-lint: cannot read the folder given." >&2; exit 2; }
src="$(cd -P "$d" && pwd -P)"

lint_version="${GR_SWIFTLINT_VERSION:-0.65.1}"
fmt_version="${GR_SWIFTFORMAT_VERSION:-0.64.7}"
for v in "$lint_version" "$fmt_version"; do
  printf '%s' "$v" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$' || { echo "ios-lint: tool versions must be release numbers like 1.2.3." >&2; exit 2; }
done
mode="${GR_IOS_LINT_CONFIG:-skill}"
case "$mode" in skill|repo) ;; *) echo "ios-lint: GR_IOS_LINT_CONFIG must be skill or repo." >&2; exit 2 ;; esac
limit="${GR_IOS_LINT_LIMIT:-300}"
printf '%s' "$limit" | grep -Eq '^[0-9]{1,4}$' || { echo "ios-lint: GR_IOS_LINT_LIMIT must be a number up to 9999." >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ios-lint: needs python3." >&2; exit 2; }
command -v mise >/dev/null 2>&1 || { echo "ios-lint: needs mise to run SwiftLint $lint_version." >&2; exit 2; }

# The repository's config files, found in DIR or up to its git root.
find_up() { # name
  local p="$src"
  while :; do
    [ -f "$p/$1" ] && [ ! -L "$p/$1" ] && { printf '%s\n' "$p/$1"; return 0; }
    [ -e "$p/.git" ] && return 1
    [ "$p" = "/" ] && return 1
    p="$(dirname "$p")"
  done
}
repo_lint="$(find_up .swiftlint.yml || find_up .swiftlint.yaml || true)"
repo_swift_format="$(find_up .swift-format || true)"
repo_swiftformat="$(find_up .swiftformat || true)"

work=$(mktemp -d); work=$(cd -P "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/src" "$work/out"
python3 -I - "$src" "$work/src" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
skip = {".git", "DerivedData", "Pods", ".build", "Carthage", "build", "node_modules", "SourcePackages", ".swiftpm", "vendor", "xcuserdata"}
n = 0
for base, dirs, files in os.walk(src, followlinks=False):
    dirs[:] = [x for x in dirs if x not in skip]
    for f in files:
        p = os.path.join(base, f)
        if f.endswith(".swift") and not os.path.islink(p) and os.path.getsize(p) < 2_000_000:
            out = os.path.join(dst, os.path.relpath(p, src))
            os.makedirs(os.path.dirname(out), exist_ok=True)
            shutil.copyfile(p, out)
            n += 1
print("ios-lint: %d Swift files copied for linting" % n)
PY

if [ "$mode" = repo ]; then
  [ -n "$repo_lint" ] || { echo "ios-lint: GR_IOS_LINT_CONFIG=repo but the project has no .swiftlint.yml." >&2; exit 2; }
  if grep -Eiq 'https?://' "$repo_lint"; then
    echo "ios-lint: the project's SwiftLint config names a URL (a remote parent or child config); refusing to fetch it. Use GR_IOS_LINT_CONFIG=skill." >&2; exit 2
  fi
  cp "$repo_lint" "$work/.swiftlint.yml"
  config_label="project ($(basename "$repo_lint"))"
else
  cp "$here/../assets/swiftlint.yml" "$work/.swiftlint.yml"
  config_label="skill review config"
fi

cd "$work"
sk=()
if ! xcodebuild -version >/dev/null 2>&1; then sk=(--disable-sourcekit); fi
echo "ios-lint: SwiftLint $lint_version, config: $config_label${repo_lint:+ (project has its own config)}${sk[*]:+, without SourceKit (no Xcode): rules that need it are skipped}"
run_lint() {
  MISE_CEILING_PATHS="$work" mise exec "aqua:realm/SwiftLint@$lint_version" -- \
    swiftlint lint --quiet --no-cache --reporter json --config "$work/.swiftlint.yml" "$@" "$work/src" > "$work/out/swiftlint.json" 2> "$work/out/swiftlint.err"
}
set +e
run_lint ${sk[@]+"${sk[@]}"}
lint_rc=$?
if [ "$lint_rc" -eq 133 ] || grep -q "sourcekitd" "$work/out/swiftlint.err" 2>/dev/null; then
  echo "ios-lint: SourceKit could not be loaded; running again with --disable-sourcekit."
  run_lint --disable-sourcekit
  lint_rc=$?
fi
set -e
grep -h "Skipping enabled rule" "$work/out/swiftlint.err" 2>/dev/null | sed 's/^/ios-lint: /' | sort -u || true
python3 -I - "$work/out/swiftlint.json" "$work/out/swiftlint.err" "$work/src/" "$limit" "$lint_rc" <<'PY'
import json, sys, collections
path, err, prefix, limit, rc = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
try:
    rows = json.load(open(path, encoding="utf-8"))
except ValueError:
    print("ios-lint: SwiftLint produced no JSON (exit %d). Its error output:" % rc)
    print(open(err, encoding="utf-8", errors="replace").read()[-3000:])
    sys.exit(0)
by_rule = collections.Counter((r.get("rule_id"), r.get("severity")) for r in rows)
files = len({r.get("file") for r in rows})
print("SwiftLint: %d violations in %d files (%d errors, %d warnings)" % (
    len(rows), files, sum(1 for r in rows if r.get("severity") == "Error"), sum(1 for r in rows if r.get("severity") == "Warning")))
print("by rule:")
for (rule, sev), n in sorted(by_rule.items(), key=lambda kv: (-kv[1], kv[0])):
    print("  %-40s %-8s %5d" % (rule, sev, n))
print("violations%s:" % ("" if len(rows) <= limit else " (first %d by severity)" % limit))
rows.sort(key=lambda r: (r.get("severity") != "Error", r.get("rule_id") or "", r.get("file") or "", r.get("line") or 0))
for r in rows[:limit]:
    f = (r.get("file") or "").replace(prefix, "")
    print("  %s:%s %s %s: %s" % (f, r.get("line"), (r.get("severity") or "").lower(), r.get("rule_id"), (r.get("reason") or "").strip()))
PY

if [ -n "$repo_swift_format" ]; then
  echo "ios-lint: swift-format from the toolchain ($(swift format --version 2>/dev/null || echo unknown)), project config $(basename "$repo_swift_format")"
  cp "$repo_swift_format" "$work/.swift-format"
  set +e
  swift format lint --recursive --configuration "$work/.swift-format" "$work/src" > "$work/out/fmt.txt" 2>&1
  set -e
  sed "s#$work/src/##" "$work/out/fmt.txt" | head -n "$limit"
  echo "swift-format: $(grep -c 'warning:\|error:' "$work/out/fmt.txt" || true) formatting differences"
elif [ -n "$repo_swiftformat" ]; then
  if grep -Eiq 'https?://' "$repo_swiftformat"; then
    echo "ios-lint: the project's .swiftformat names a URL; formatting not checked."
  else
    echo "ios-lint: SwiftFormat $fmt_version, project config $(basename "$repo_swiftformat")"
    cp "$repo_swiftformat" "$work/.swiftformat"
    set +e
    MISE_CEILING_PATHS="$work" mise exec "github:nicklockwood/SwiftFormat@$fmt_version" -- \
      swiftformat --lint --config "$work/.swiftformat" "$work/src" > "$work/out/fmt.txt" 2>&1
    set -e
    sed "s#$work/src/##" "$work/out/fmt.txt" | grep -v '^Running SwiftFormat\|^Reading config' | head -n "$limit"
  fi
else
  echo "ios-lint: the project configures no formatter (.swift-format or .swiftformat): formatting not checked."
fi
