#!/usr/bin/env bash
# Checks for the gr-flutter skill:
#   bash tests/gr-flutter.test.sh
# 1. Every citation key in the skill resolves in references/sources.md; smell IDs are unique,
#    counted, complete in shape, and every ID the references, scripts and assets name exists;
#    every reference opens with "Read this when"; the description fits.
# 2. The scripts refuse bad arguments and settings (exit 2); flutter-check refuses without the
#    owner's opt-in (exit 3). No network needed.
# 3. The audit finds the planted problems in a generated project and stays quiet on a clean one
#    (offline, python3 only); it never opens .env files.
# 4. The token generator: types, aliases, modes, errors, determinism, --check drift, and the
#    audit's DSY-02 hash check.
# 5. The freshness check reads the baseline and reports drift offline.
# With GR_FLUTTER_TEST_LIVE=1 (needs mise and network) flutter-deps scans a small pubspec.lock.
# The token cases write DTCG JSON whose "$value" keys are literal, not shell expansions.
# shellcheck disable=SC2016
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
skill="$here/skills/gr-flutter"
s="$skill/scripts"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT

# 1. Citations, catalogue, references, description.
out=$(python3 -I - "$skill" "$here/agents/flutter-architect.md" 2>&1 <<'PY'
import os, re, sys, pathlib
s = pathlib.Path(sys.argv[1]); agent = pathlib.Path(sys.argv[2])
src = (s/"references/sources.md").read_text()
defined = re.findall(r"^- \[([A-Z]-[A-Z0-9-]+)\]", src, re.M)
problems = ["duplicate key " + k for k in sorted({k for k in defined if defined.count(k) > 1})]
for f in [p for p in s.rglob("*.md") if p.name != "sources.md"] + [agent]:
    for k in sorted(set(re.findall(r"\[([FAMDSTR]-[A-Z0-9][A-Z0-9-]+)\]", f.read_text())) - set(defined)):
        problems.append("%s cites unknown key %s" % (f.name, k))
cat = (s/"references/smells.md").read_text()
ids = re.findall(r"^\*\*([A-Z]{2,3}-\d\d) ", cat, re.M)
problems += ["duplicate smell " + i for i in sorted({i for i in ids if ids.count(i) > 1})]
total = re.search(r"\| \*\*Total\*\* \| \*\*(\d+)\*\* \|", cat)
if not total or int(total.group(1)) != len(ids):
    problems.append("catalogue total %s does not match %d entries" % (total and total.group(1), len(ids)))
fam = r"\b((?:ARC|DDD|FUN|IDM|STA|UI|DSY|PRF|NAT|AND|PRV|SEC|SDU|TST|BLD|CI|DEP|OBS)-\d\d)\b"
for f in [p for p in s.rglob("*") if p.is_file() and p.suffix in (".md", ".sh", ".py", ".yaml") and p.name != "smells.md"] + [agent]:
    for i in sorted(set(re.findall(fam, f.read_text())) - set(ids)):
        problems.append("%s names unknown smell %s" % (f.name, i))
for entry in re.split(r"(?m)^(?=\*\*[A-Z]{2,3}-\d\d )", cat)[1:]:
    head = entry.splitlines()[0]
    for field in ("- Detect:", "- Why:", "- Severity:", "- Fix:", "- Applies:", "- Evidence:", "- Sources:"):
        if field not in entry:
            problems.append("%s lacks %s" % (head[:40], field))
    if not re.search(r"- Severity: \*\*(BLOCKER|MAJOR|MINOR|INFO)\*\*", entry):
        problems.append("%s has no valid default severity" % head[:40])
text = (s/"SKILL.md").read_text()
desc = re.search(r'^description: "(.*)"$', text, re.M).group(1)
if len(desc) > 1024: problems.append("description is %d characters" % len(desc))
if len(text.splitlines()) > 500: problems.append("SKILL.md is over 500 lines")
for ref in re.findall(r"\]\((references/[a-z-]+\.md|assets/[a-z-]+\.md)\)", text):
    if not (s/ref).is_file(): problems.append("SKILL.md links missing " + ref)
for p in (s/"references").glob("*.md"):
    if p.name not in ("sources.md", "smells.md") and "Read this when" not in p.read_text()[:600]:
        problems.append("%s does not open with 'Read this when'" % p.name)
# Private names (clients, hosts) come from the environment, so this public file names none;
# alz lint's leak check covers the rest.
names = [n for n in os.environ.get("GR_PRIVATE_NAMES", "").split(",") if n.strip()]
leaks = re.compile(r"\b(%s)\b" % "|".join(re.escape(n.strip()) for n in names), re.I) if names else None
for p in list(s.rglob("*")) + [agent]:
    if leaks and p.is_file() and leaks.search(p.read_text(errors="replace")):
        problems.append("%s names a private name" % p.name)
print("\n".join(problems))
PY
)
if [ -z "$out" ]; then ok; else bad "citations, catalogue or references:"; echo "$out"; fi

# 2. Argument handling.
expect_rc() { # want, description, command...
  local want="$1" what="$2"; shift 2
  "$@" >/dev/null 2>&1; local rc=$?
  if [ "$rc" = "$want" ]; then ok; else bad "$what: exit $rc, want $want"; fi
}
expect_rc 2 "audit without args" bash "$s/flutter-audit.sh"
expect_rc 2 "audit with an option" bash "$s/flutter-audit.sh" --help
expect_rc 2 "audit with a URL" bash "$s/flutter-audit.sh" https://example.com/repo
expect_rc 2 "audit with a missing folder" bash "$s/flutter-audit.sh" "$tmp/nope"
expect_rc 2 "audit with a non-artefact" bash "$s/flutter-audit.sh" "$tmp" "$tmp/x.txt"
expect_rc 2 "audit with a bad limit" env GR_FLUTTER_SIGNAL_LIMIT=99 bash "$s/flutter-audit.sh" "$tmp"
expect_rc 2 "deps without args" bash "$s/flutter-deps.sh"
expect_rc 2 "deps with a URL" bash "$s/flutter-deps.sh" http://x
expect_rc 2 "freshness with bad network flag" env GR_FLUTTER_ALLOW_NETWORK=yes bash "$s/flutter-freshness.sh" "$tmp"
expect_rc 2 "check with bad steps" env GR_FLUTTER_CHECK_STEPS=build bash "$s/flutter-check.sh" "$tmp"
mkdir -p "$tmp/plain"; printf 'name: plain\n' > "$tmp/plain/pubspec.yaml"
expect_rc 3 "check without the opt-in" env -u GR_FLUTTER_ALLOW_BUILD bash "$s/flutter-check.sh" "$tmp/plain"
expect_rc 2 "tokens without args" bash "$s/tokens-dart.sh"
expect_rc 2 "tokens with a URL" bash "$s/tokens-dart.sh" --out x.dart https://example.com/t.json

# 3. The audit on a planted project.
p="$tmp/bad"
mkdir -p "$p/app/lib/features/orders/domain" "$p/app/lib/features/orders/presentation" "$p/app/lib/features/orders/data" \
         "$p/app/lib/features/billing/presentation" "$p/app/android/app/src/main" "$p/app/android/app/src/main/jniLibs/arm64-v8a"
cat > "$p/app/pubspec.yaml" <<'EOF'
name: demo_app
environment:
  sdk: ^3.5.0
dependencies:
  flutter:
    sdk: flutter
  flutter_blue_plus: ^2.3.0
  hive: ^2.2.3
  dio: any
  internal:
    git:
      url: https://example.com/internal.git
      ref: main
dependency_overrides:
  path: 1.9.0
EOF
printf "import 'package:flutter/material.dart';\nvoid main() => runApp(const MaterialApp(home: Text('Hello there')));\n" > "$p/app/lib/main.dart"
# Fake keys are assembled at run time so the layer's own leak guard does not see a literal.
aws="AKIA""ABCDEFGHIJKLMNOP"; stripe="sk_""live_""abcdefghijklmnop"
printf "import 'package:dio/dio.dart';\nconst k = '%s';\n" "$aws" > "$p/app/lib/features/orders/domain/rules.dart"
printf "class OrderDto {}\n" > "$p/app/lib/features/orders/data/order_dto.dart"
printf "class InvoiceCard {}\n" > "$p/app/lib/features/billing/presentation/invoice_card.dart"
cat > "$p/app/lib/features/orders/presentation/orders_page.dart" <<'EOF'
import 'package:intl/intl.dart';
import '../data/order_dto.dart';
import '../../billing/presentation/invoice_card.dart';
final w = ListView(children: [Container(color: Color(0xFF00FF00)), Image.network('x'), Opacity(opacity: 0.5)]);
final v = SingleChildScrollView(child: Column(children: [for (final o in orders) Icon(Icons.check)]));
EOF
cat > "$p/app/android/app/build.gradle.kts" <<'EOF'
android {
    compileSdk = 35
    defaultConfig { applicationId = "com.example.demo"; minSdk = 24; targetSdk = 34 }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
        }
    }
}
EOF
cat > "$p/app/android/app/src/main/AndroidManifest.xml" <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
  <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION"/>
  <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>
  <uses-permission android:name="android.permission.BLUETOOTH_SCAN"/>
  <application android:usesCleartextTraffic="true" android:debuggable="true">
    <activity android:name=".MainActivity" android:exported="true">
      <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
      <intent-filter><action android:name="android.intent.action.VIEW"/><category android:name="android.intent.category.BROWSABLE"/><data android:scheme="https" android:host="example.com"/></intent-filter>
    </activity>
    <service android:name=".TrackingService" android:foregroundServiceType="location" android:exported="false"/>
    <receiver android:name=".Boot" android:exported="true"/>
  </application>
</manifest>
EOF
# A 64-bit ELF with one PT_LOAD aligned to 4 KB.
python3 -I - "$p/app/android/app/src/main/jniLibs/arm64-v8a/libold.so" <<'PY'
import struct, sys
eh = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)
eh += struct.pack("<HHIQQQIHHHHHH", 3, 183, 1, 0, 64, 0, 0, 64, 56, 1, 0, 0, 0)
ph = struct.pack("<IIQQQQQQ", 1, 5, 0, 0, 0, 0x100, 0x100, 0x1000)
open(sys.argv[1], "wb").write(eh + ph)
PY
printf 'SECRET_TOKEN=%s\n' "$stripe" > "$p/.env"
a=$(bash "$s/flutter-audit.sh" "$p" 2>&1)
for want in "[AND-01] BLOCKER" "[AND-07] BLOCKER" "[AND-10] BLOCKER" "[SEC-01] BLOCKER" "[AND-02] BLOCKER" "[BLD-09] MAJOR" "[BLD-10] MAJOR" "[TST-02] MINOR" "[AND-04] MAJOR" \
            "[AND-08] MAJOR" "[ARC-01] MAJOR" "[BLD-01] MAJOR" "[CI-01] MAJOR" "[DEP-01] MAJOR" "[DEP-02] MAJOR" "[DEP-05] MAJOR" \
            "[DEP-07] MAJOR" "[PRV-01] MAJOR" "[PRV-02] MAJOR" "[TST-01] MAJOR" "[AND-03] MINOR" "[AND-05] MINOR" "[AND-06] MINOR" \
            "[AND-09] MINOR" "[ARC-02] MINOR" "[ARC-03] MINOR" "[BLD-04] MINOR" "[DEP-03] MINOR" "[DEP-04] MINOR" "[PRV-03] MINOR" \
            "[BLD-05] INFO" "[PRF-02] scroll view over a Column" "[DSY-01] raw colour" "[PRF-02] list built" "[PRF-03] Opacity" "[PRF-05] network image" "[UI-04] hard-coded"; do
  if printf '%s' "$a" | grep -qF "$want"; then ok; else bad "audit misses $want"; fi
done
if printf '%s' "$a" | grep -q "sk_l"; then bad "audit read or printed the .env file"; else ok; fi
if printf '%s' "$a" | grep -q "${aws:0:10}"; then bad "audit printed a secret unredacted"; else ok; fi

# A clean project: no BLOCKER or MAJOR.
c="$tmp/clean"
mkdir -p "$c/packages/shop_domain/lib" "$c/packages/shop_domain/test" "$c/.github/workflows"
cat > "$c/pubspec.yaml" <<'EOF'
name: workspace
environment:
  sdk: ^3.14.0
  flutter: 3.50.2
workspace:
  - packages/shop_domain
EOF
printf 'packages: {}\n' > "$c/pubspec.lock"
cat > "$c/packages/shop_domain/pubspec.yaml" <<'EOF'
name: shop_domain
resolution: workspace
environment:
  sdk: ^3.14.0
dev_dependencies:
  test: ^1.26.0
EOF
printf "extension type const Sku(String value) {}\n" > "$c/packages/shop_domain/lib/sku.dart"
printf "import 'package:test/test.dart';\nvoid main() { test('x', () {}); }\n" > "$c/packages/shop_domain/test/sku_test.dart"
printf 'include: package:lints/recommended.yaml\nanalyzer:\n  language:\n    strict-casts: true\n    strict-inference: true\n    strict-raw-types: true\n' > "$c/analysis_options.yaml"
printf '[tools]\nflutter = "3.50.2"\n' > "$c/mise.toml"
cat > "$c/.github/workflows/ci.yml" <<'EOF'
jobs:
  check:
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
      - run: dart format --output=none --set-exit-if-changed .
      - run: flutter analyze
      - run: flutter test
EOF
a=$(bash "$s/flutter-audit.sh" "$c" 2>&1)
if printf '%s' "$a" | grep -Eq '\] (BLOCKER|MAJOR) '; then bad "clean project has BLOCKER or MAJOR findings:"; printf '%s\n' "$a" | grep -E '\] (BLOCKER|MAJOR) '; else ok; fi
if printf '%s' "$a" | grep -q "flutter pinned by mise.toml: 3.50.2"; then ok; else bad "clean project: pin not in the inventory"; fi

# 4. The token generator. (JSON literals hold DTCG "$value" keys, not shell expansions.)
t="$tmp/tok"; mkdir -p "$t"
cat > "$t/core.json" <<'EOF'
{
  "color": {"$type": "color",
    "palette": {"ink": {"50": {"$value": "#F5F7F8"}, "900": {"$value": "#101418"}},
                "green": {"$value": {"colorSpace": "srgb", "components": [0.1, 0.6, 0.3], "alpha": 1}}},
    "surface": {"$value": "{color.palette.ink.50}", "$description": "Page background."},
    "wide": {"$value": {"colorSpace": "display-p3", "components": [0.2, 0.8, 0.4]}}},
  "spacing": {"$type": "dimension", "4": {"$value": {"value": 16, "unit": "px"}}, "md": {"$value": {"value": 1.5, "unit": "rem"}}},
  "motion": {"fast": {"$type": "duration", "$value": {"value": 0.15, "unit": "s"}}, "ease": {"$type": "cubicBezier", "$value": [0.2, 0, 0, 1]}},
  "type": {"body": {"$type": "typography", "$value": {"fontFamily": ["Inter", "Roboto"], "fontSize": {"value": 16, "unit": "px"}, "fontWeight": "semi-bold", "lineHeight": {"value": 24, "unit": "px"}}}},
  "grad": {"hero": {"$type": "gradient", "$value": []}}
}
EOF
printf '{}' > "$t/light.json"
printf '{"color": {"surface": {"$value": "{color.palette.ink.900}"}}}' > "$t/dark.json"
gen() { bash "$s/tokens-dart.sh" --out "$t/tokens.g.dart" --mode light="$t/light.json" --mode dark="$t/dark.json" "$t/core.json"; }
if gen >/dev/null 2>"$t/err"; then ok; else bad "generator failed: $(cat "$t/err")"; fi
g=$(cat "$t/tokens.g.dart" 2>/dev/null)
for want in "static const Color paletteGreen500" "static const Color paletteGreen = Color(0xFF1A994D);" \
            "colorSpace: ui.ColorSpace.displayP3" "static const double \$4 = 16.0;" "static const double md = 24.0;" \
            "Duration(milliseconds: 150)" "Cubic(0.2, 0.0, 0.0, 1.0)" "fontFamilyFallback: <String>[\"Roboto\"]" \
            "fontWeight: FontWeight.w600" "height: 1.5" "final class AppColorTheme extends ThemeExtension<AppColorTheme>" \
            "static const AppColorTheme dark = AppColorTheme(" "surface: Color(0xFF101418)," "/// Page background." \
            "AppColorTheme get colorTheme" "import 'package:material_ui/material_ui.dart';" "// dart format off" "import 'dart:ui' as ui;" "abstract final class AppTypeTokens"; do
  case "$want" in "static const Color paletteGreen500") continue ;; esac
  if printf '%s' "$g" | grep -qF "$want"; then ok; else bad "generated code lacks: $want"; fi
done
if grep -q "skipped (type not generated): grad.hero" "$t/err"; then ok; else bad "gradient not reported as skipped"; fi
cp "$t/tokens.g.dart" "$t/first.dart"; gen >/dev/null 2>&1
if cmp -s "$t/tokens.g.dart" "$t/first.dart"; then ok; else bad "generator is not deterministic"; fi
expect_rc 0 "--check on fresh output" bash "$s/tokens-dart.sh" --check --out "$t/tokens.g.dart" --mode light="$t/light.json" --mode dark="$t/dark.json" "$t/core.json"
printf '{"color": {"surface": {"$value": "#000000"}}}' > "$t/dark2.json"
expect_rc 1 "--check after a token change" bash "$s/tokens-dart.sh" --check --out "$t/tokens.g.dart" --mode light="$t/light.json" --mode dark="$t/dark2.json" "$t/core.json"
printf '{"a": {"x": {"$type": "color", "$value": "{a.y}"}, "y": {"$type": "color", "$value": "{a.x}"}}}' > "$t/cycle.json"
expect_rc 1 "alias cycle" bash "$s/tokens-dart.sh" --out "$t/c.dart" "$t/cycle.json"
printf '{"a": {"x": {"$type": "color", "$value": "{a.missing}"}}}' > "$t/missing.json"
expect_rc 1 "unknown alias" bash "$s/tokens-dart.sh" --out "$t/m.dart" "$t/missing.json"
printf '{"color": {"extra": {"$type": "color", "$value": "#000"}}}' > "$t/extra.json"
expect_rc 1 "modes that disagree" bash "$s/tokens-dart.sh" --out "$t/e.dart" --mode light="$t/light.json" --mode dark="$t/extra.json" "$t/core.json"
printf '{"x": {"$type": "shadow", "$value": {"color": "#000", "inset": true}}}' > "$t/inset.json"
expect_rc 1 "inset shadow" bash "$s/tokens-dart.sh" --out "$t/i.dart" "$t/inset.json"
if [ ! -e "$t/c.dart" ] && [ ! -e "$t/m.dart" ]; then ok; else bad "generator wrote output despite an error"; fi
printf '{"space": {"s": {"$type": "dimension", "$value": {"value": 4, "unit": "px"}}}}' > "$t/plain.json"
if bash "$s/tokens-dart.sh" --out "$t/plain.dart" "$t/plain.json" >/dev/null 2>&1; then ok; else bad "generator fails without --mode"; fi
if [ -f "$t/plain.dart" ] && ! grep -q "dart:ui" "$t/plain.dart"; then ok; else bad "generator imports dart:ui without using it (or wrote nothing)"; fi
expect_rc 2 "bad prefix" bash "$s/tokens-dart.sh" --prefix app --out "$t/p.dart" "$t/core.json"
mkdir -p "$c/packages/design_system/lib"
cp "$t/first.dart" "$c/packages/design_system/lib/tokens.g.dart"
a=$(bash "$s/flutter-audit.sh" "$c" 2>&1)
if printf '%s' "$a" | grep -q "DSY-02"; then bad "audit flags an intact token file"; else ok; fi
if printf '%s' "$a" | grep -q "\[CI-04\]"; then ok; else bad "audit misses token drift not checked in CI (CI-04)"; fi
sed -i.bak 's/0xFF101418/0xFF000000/' "$c/packages/design_system/lib/tokens.g.dart"
a=$(bash "$s/flutter-audit.sh" "$c" 2>&1)
if printf '%s' "$a" | grep -q "\[DSY-02\] MAJOR"; then ok; else bad "audit misses a hand-edited token file"; fi

# 5. Freshness, offline.
cat > "$c/pubspec.lock" <<'EOF'
packages:
  go_router:
    dependency: "direct main"
    source: hosted
    version: "14.2.0"
  flutter_riverpod:
    dependency: "direct main"
    source: hosted
    version: "9.0.0"
EOF
f=$(bash "$s/flutter-freshness.sh" "$c" 2>&1)
rm "$c/mise.toml"
f2=$(bash "$s/flutter-freshness.sh" "$c" 2>&1)
if printf '%s' "$f2" | grep -q "flutter 3.50.2 (pubspec.yaml environment.flutter)"; then ok; else bad "freshness misses the environment.flutter pin"; fi
for want in "flutter 3.50.2, dart 3.14.0, Play targetSdk 36" "major behind: go_router 14.2.0" "AHEAD (the skill is stale): flutter_riverpod 9.0.0" "GR_FLUTTER_ALLOW_NETWORK=1"; do
  if printf '%s' "$f" | grep -qF "$want"; then ok; else bad "freshness lacks: $want"; fi
done

if [ "${GR_FLUTTER_TEST_LIVE:-}" = "1" ]; then
  mkdir -p "$tmp/live"
  printf 'packages:\n  http:\n    dependency: "direct main"\n    description:\n      name: http\n      url: "https://pub.dev"\n    source: hosted\n    version: "0.13.0"\nsdks:\n  dart: ">=3.0.0 <4.0.0"\n' > "$tmp/live/pubspec.lock"
  d=$(bash "$s/flutter-deps.sh" "$tmp/live" 2>&1)
  if printf '%s' "$d" | grep -Eq "packages scanned"; then ok; else bad "flutter-deps live run: $d"; fi
fi

echo "gr-flutter: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
