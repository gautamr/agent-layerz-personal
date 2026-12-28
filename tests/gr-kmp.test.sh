#!/usr/bin/env bash
# Checks for the gr-kmp skill:
#   bash tests/gr-kmp.test.sh
# 1. Every citation key resolves in references/sources.md; smell IDs are unique, counted, complete
#    in shape, and every ID the references, scripts, assets and the agent name exists; every
#    reference opens with "Read this when"; the description fits; no client names.
# 2. The scripts refuse bad arguments and settings (exit 2); kmp-check refuses without the owner's
#    opt-in (exit 3). No network needed.
# 3. The audit finds the planted problems in a generated KMP project and stays quiet on a clean
#    one (offline, python3 only); it never opens .env files or local.properties.
# 4. The Compose token generator: types, aliases, modes, keyword and digit names, errors,
#    determinism, --check drift, and the audit's DSY-02 hash check.
# 5. The freshness check reads the baseline and reports drift offline.
# With GR_KMP_TEST_LIVE=1 (needs mise and network) kmp-deps scans a small catalog.
# The token cases write DTCG JSON whose "$value" keys are literal, not shell expansions.
# shellcheck disable=SC2016
set -u
here=$(cd -P "$(dirname "$0")/.." && pwd -P)
skill="$here/skills/gr-kmp"
s="$skill/scripts"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT

# 1. Citations, catalogue, references, description.
out=$(python3 -I - "$skill" "$here/agents/kmp-architect.md" 2>&1 <<'PY'
import os, re, sys, pathlib
s = pathlib.Path(sys.argv[1]); agent = pathlib.Path(sys.argv[2])
src = (s/"references/sources.md").read_text()
defined = re.findall(r"^- \[([A-Z]-[A-Z0-9-]+)\]", src, re.M)
problems = ["duplicate key " + k for k in sorted({k for k in defined if defined.count(k) > 1})]
for f in [p for p in s.rglob("*.md") if p.name != "sources.md"] + [agent]:
    for k in sorted(set(re.findall(r"\[([KCAIMDSTR]-[A-Z0-9][A-Z0-9-]+)\]", f.read_text())) - set(defined)):
        problems.append("%s cites unknown key %s" % (f.name, k))
cat = (s/"references/smells.md").read_text()
ids = re.findall(r"^\*\*([A-Z]{2,3}-\d\d) ", cat, re.M)
problems += ["duplicate smell " + i for i in sorted({i for i in ids if ids.count(i) > 1})]
total = re.search(r"\| \*\*Total\*\* \| \*\*(\d+)\*\* \|", cat)
if not total or int(total.group(1)) != len(ids):
    problems.append("catalogue total %s does not match %d entries" % (total and total.group(1), len(ids)))
fam = r"\b((?:ARC|DDD|FUN|IDM|STA|UI|DSY|PRF|KMP|IOS|AND|PRV|SEC|SDU|TST|BLD|CI|DEP|OBS)-\d\d)\b"
for f in [p for p in s.rglob("*") if p.is_file() and p.suffix in (".md", ".sh", ".py", ".kt", ".conf") and p.name != "smells.md"] + [agent]:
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
expect_rc 2 "audit without args" bash "$s/kmp-audit.sh"
expect_rc 2 "audit with an option" bash "$s/kmp-audit.sh" --help
expect_rc 2 "audit with a URL" bash "$s/kmp-audit.sh" https://example.com/repo
expect_rc 2 "audit with a missing folder" bash "$s/kmp-audit.sh" "$tmp/nope"
expect_rc 2 "audit with a non-artefact" bash "$s/kmp-audit.sh" "$tmp" "$tmp/x.txt"
expect_rc 2 "audit with a bad limit" env GR_KMP_SIGNAL_LIMIT=99 bash "$s/kmp-audit.sh" "$tmp"
expect_rc 2 "deps without args" bash "$s/kmp-deps.sh"
expect_rc 2 "deps with a URL" bash "$s/kmp-deps.sh" http://x
expect_rc 2 "freshness with a bad network flag" env GR_KMP_ALLOW_NETWORK=yes bash "$s/kmp-freshness.sh" "$tmp"
mkdir -p "$tmp/plain"; printf 'rootProject.name = "p"\n' > "$tmp/plain/settings.gradle.kts"
expect_rc 2 "check with options in tasks" env GR_KMP_CHECK_TASKS="build --init-script x" bash "$s/kmp-check.sh" "$tmp/plain"
expect_rc 2 "check without settings" bash "$s/kmp-check.sh" "$tmp"
expect_rc 3 "check without the opt-in" env -u GR_KMP_ALLOW_BUILD bash "$s/kmp-check.sh" "$tmp/plain"
expect_rc 2 "tokens without args" bash "$s/tokens-compose.sh"
expect_rc 2 "tokens with a URL" bash "$s/tokens-compose.sh" --out x.kt --package a.b https://example.com/t.json

# 3. The audit on a planted project.
p="$tmp/bad"
mkdir -p "$p/gradle/wrapper" "$p/composeApp/src/commonMain/kotlin/com/ex/ui" "$p/composeApp/src/androidMain/kotlin" \
         "$p/composeApp/src/iosMain/kotlin" "$p/shared/domain/src/commonMain/kotlin/com/ex/domain" \
         "$p/feature/orders" "$p/feature/billing" "$p/iosApp/iosApp.xcodeproj" "$p/iosApp/iosApp" \
         "$p/composeApp/src/androidMain/jniLibs/arm64-v8a"
printf 'rootProject.name = "demo"\ninclude(":composeApp", ":shared:domain", ":feature:orders", ":feature:billing")\n' > "$p/settings.gradle.kts"
cat > "$p/gradle/libs.versions.toml" <<'EOF'
[versions]
kotlin = "2.0.21"
agp = "9.1.0"
targetSdk = "34"
[libraries]
crypto = { module = "androidx.security:security-crypto", version = "1.1.0" }
redwood = { module = "app.cash.redwood:redwood-compose", version = "0.19.0" }
geo = { module = "com.transistorsoft:tsbackgroundfetch", version = "1.0.0" }
[plugins]
kotlinMultiplatform = { id = "org.jetbrains.kotlin.multiplatform", version.ref = "kotlin" }
androidApplication = { id = "com.android.application", version.ref = "agp" }
EOF
echo 'distributionUrl=https\://services.gradle.org/distributions/gradle-8.13-bin.zip' > "$p/gradle/wrapper/gradle-wrapper.properties"
cat > "$p/composeApp/build.gradle.kts" <<'EOF'
plugins {
    alias(libs.plugins.kotlinMultiplatform)
    alias(libs.plugins.androidApplication)
    id("org.jetbrains.kotlin.android")
}
// androidTarget() in a comment must not be reported
kotlin { iosArm64(); sourceSets { commonMain.dependencies { implementation("io.coil-kt:coil:2.+"); implementation("io.ktor:ktor-client-core:3.6.2") } } }
android {
    compileSdk = 36
    defaultConfig { applicationId = "com.ex.app"; minSdk = 24; targetSdk = libs.versions.targetSdk.get().toInt()
        buildConfigField("String", "API_URL", "\"https://dev.example.com\"")
        buildConfigField("String", "MAPS_SECRET_TOKEN", "\"x\"") }
    buildTypes { getByName("release") { signingConfig = signingConfigs.getByName("debug") } }
}
EOF
printf 'dependencies { implementation(project(":feature:billing")) }\n' > "$p/feature/orders/build.gradle.kts"
printf 'dependencies {}\n' > "$p/feature/billing/build.gradle.kts"
printf 'plugins { kotlin("multiplatform") }\n' > "$p/shared/domain/build.gradle.kts"
aws="AKIA""ABCDEFGHIJKLMNOP"; stripe="sk_""live_""abcdefghijklmnop"
cat > "$p/shared/domain/src/commonMain/kotlin/com/ex/domain/Order.kt" <<EOF
package com.ex.domain
import io.ktor.client.HttpClient
import java.util.UUID
data class Order(var id: String, val total: Double)
const val KEY = "$aws"
EOF
cat > "$p/composeApp/src/commonMain/kotlin/com/ex/ui/Orders.kt" <<'EOF'
package com.ex.ui
import com.ex.data.OrderDto
@Composable
fun Orders(list: List<Order>) {
    GlobalScope.launch { }
    val s = flow.collectAsState()
    Column(Modifier.verticalScroll(rememberScrollState())) {
        Text("Your orders", fontSize = 15.sp, color = Color(0xFF222222))
        Text("%.2f".format(1.0))
        Box(Modifier.padding(12.dp).clickable { println(list.first().id!!) })
    }
}
EOF
cat > "$p/composeApp/src/androidMain/AndroidManifest.xml" <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
  <uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION"/>
  <application android:usesCleartextTraffic="true" android:debuggable="true">
    <service android:name=".TrackingService" android:foregroundServiceType="location" android:exported="false"/>
  </application>
</manifest>
EOF
printf 'class Loc { val m = CLLocationManager() }\n' > "$p/composeApp/src/iosMain/kotlin/Loc.kt"
printf '<plist><dict><key>CFBundleName</key><string>x</string></dict></plist>\n' > "$p/iosApp/iosApp/Info.plist"
printf '// pbx\n' > "$p/iosApp/iosApp.xcodeproj/project.pbxproj"
python3 -I - "$p/composeApp/src/androidMain/jniLibs/arm64-v8a/libold.so" <<'PY'
import struct, sys
eh = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)
eh += struct.pack("<HHIQQQIHHHHHH", 3, 183, 1, 0, 64, 0, 0, 64, 56, 1, 0, 0, 0)
ph = struct.pack("<IIQQQQQQ", 1, 5, 0, 0, 0, 0x100, 0x100, 0x1000)
open(sys.argv[1], "wb").write(eh + ph)
PY
printf 'SECRET=%s\n' "$stripe" > "$p/.env"
printf 'sdk.dir=/private/%s\n' "$stripe" > "$p/local.properties"
a=$(bash "$s/kmp-audit.sh" "$p" 2>&1)
if printf '%s' "$a" | grep -q 'KMP-07.*format'; then ok; else bad "audit misses String.format in commonMain"; fi
for want in "[AND-01] BLOCKER" "[AND-02] BLOCKER" "[AND-07] BLOCKER" "[AND-10] BLOCKER" "[IOS-01] BLOCKER" "[SEC-01] BLOCKER" \
            "[AND-04] MAJOR" "[AND-08] MAJOR" "[AND-12] MAJOR" "[ARC-01] MAJOR" "[BLD-07] MAJOR" "[BLD-08] MAJOR" "[CI-01] MAJOR" \
            "[DEP-02] MAJOR" "[DEP-05] MAJOR" "[DEP-07] MAJOR" "[IOS-02] MAJOR" "[KMP-07] MAJOR" "[PRV-01] MAJOR" "[SEC-04] MAJOR" \
            "[TST-01] MAJOR" "[KMP-09] MAJOR" "[AND-03] MINOR" "[AND-05] MINOR" "[ARC-02] MINOR" "[ARC-03] MINOR" "[BLD-02] MINOR" "[BLD-03] MINOR" \
            "[BLD-04] MINOR" "[BLD-06] MINOR" "[BLD-07] MINOR" "[DEP-01] MINOR" "[BLD-05] INFO" \
            "[DSY-01] raw colour" "[DSY-03] raw text size" "[DSY-04] magic spacing" "[FUN-01] var in a data class" \
            "[IDM-03] not-null" "[OBS-01] println" "[PRF-02] non-lazy" "[STA-01] GlobalScope" "[STA-04] collectAsState" \
            "[UI-03] clickable" "[UI-04] hard-coded"; do
  if printf '%s' "$a" | grep -qF "$want"; then ok; else bad "audit misses $want"; fi
done
if printf '%s' "$a" | grep -q "sk_l"; then bad "audit read or printed .env or local.properties"; else ok; fi
if printf '%s' "$a" | grep -q "${aws:0:10}"; then bad "audit printed a secret unredacted"; else ok; fi

# A clean project: no BLOCKER or MAJOR.
c="$tmp/clean"
mkdir -p "$c/gradle/wrapper" "$c/build-logic" "$c/shop/domain/src/commonMain/kotlin/com/ex/shop/domain" "$c/shop/domain/src/commonTest/kotlin" "$c/.github/workflows"
printf 'rootProject.name = "clean"\ninclude(":shop:domain")\n' > "$c/settings.gradle.kts"
cat > "$c/gradle/libs.versions.toml" <<'EOF'
[versions]
kotlin = "2.5.0"
[libraries]
coroutines = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-core", version = "1.11.0" }
[plugins]
kotlinMultiplatform = { id = "org.jetbrains.kotlin.multiplatform", version.ref = "kotlin" }
detekt = { id = "io.gitlab.arturbosch.detekt", version = "1.23.8" }
EOF
printf 'distributionUrl=https\\://services.gradle.org/distributions/gradle-9.9.4-bin.zip\ndistributionSha256Sum=00\n' > "$c/gradle/wrapper/gradle-wrapper.properties"
printf 'org.gradle.configuration-cache=true\n' > "$c/gradle.properties"
printf 'plugins { alias(libs.plugins.kotlinMultiplatform) }\nkotlin { compilerOptions { allWarningsAsErrors.set(true) } }\n' > "$c/shop/domain/build.gradle.kts"
printf 'package com.ex.shop.domain\n@JvmInline value class Sku(val value: String)\n' > "$c/shop/domain/src/commonMain/kotlin/com/ex/shop/domain/Sku.kt"
printf 'import kotlin.test.Test\nclass SkuTest { @Test fun x() {} }\n' > "$c/shop/domain/src/commonTest/kotlin/SkuTest.kt"
printf 'com.example:x:1.0=compileClasspath\n' > "$c/shop/domain/gradle.lockfile"
cat > "$c/.github/workflows/ci.yml" <<'EOF'
jobs:
  check:
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
      - run: ./gradlew check allTests detekt
EOF
a=$(bash "$s/kmp-audit.sh" "$c" 2>&1)
if printf '%s' "$a" | grep -Eq '\] (BLOCKER|MAJOR) '; then bad "clean project has BLOCKER or MAJOR findings:"; printf '%s\n' "$a" | grep -E '\] (BLOCKER|MAJOR) '; else ok; fi
if printf '%s' "$a" | grep -q "toolchain: Gradle 9.9.4, Kotlin 2.5.0"; then ok; else bad "clean project: toolchain not in the inventory"; fi

# 4. The Compose token generator.
t="$tmp/tok"; mkdir -p "$t"
cat > "$t/core.json" <<'EOF'
{
  "color": {"$type": "color",
    "palette": {"ink": {"50": {"$value": "#F5F7F8"}, "900": {"$value": "#101418"}},
                "green": {"$value": {"colorSpace": "srgb", "components": [0.1, 0.6, 0.3], "alpha": 1}}},
    "surface": {"$value": "{color.palette.ink.50}", "$description": "Page background."},
    "wide": {"$value": {"colorSpace": "display-p3", "components": [0.2, 0.8, 0.4]}}},
  "space": {"$type": "dimension", "4": {"$value": {"value": 16, "unit": "px"}}, "md": {"$value": {"value": 1.5, "unit": "rem"}}, "in": {"$value": {"value": 2, "unit": "px"}}},
  "motion": {"fast": {"$type": "duration", "$value": {"value": 0.15, "unit": "s"}}, "ease": {"$type": "cubicBezier", "$value": [0.2, 0, 0, 1]}},
  "type": {"body": {"$type": "typography", "$value": {"fontFamily": ["Inter", "Roboto"], "fontSize": {"value": 16, "unit": "px"}, "fontWeight": 550, "lineHeight": 1.5}}},
  "elevation": {"card": {"$type": "shadow", "$value": {"color": "#00000033", "offsetY": {"value": 2, "unit": "px"}, "blur": {"value": 8, "unit": "px"}, "inset": true}}},
  "line": {"divider": {"$type": "border", "$value": {"color": "#DDDDDD", "width": {"value": 1, "unit": "px"}, "style": "solid"}}},
  "grad": {"hero": {"$type": "gradient", "$value": []}}
}
EOF
printf '{}' > "$t/light.json"
printf '{"color": {"surface": {"$value": "{color.palette.ink.900}"}}}' > "$t/dark.json"
gen() { bash "$s/tokens-compose.sh" --out "$t/Tokens.kt" --package com.example.ds.tokens --mode light="$t/light.json" --mode dark="$t/dark.json" "$t/core.json"; }
if gen >/dev/null 2>"$t/err"; then ok; else bad "generator failed: $(cat "$t/err")"; fi
g=$(cat "$t/Tokens.kt" 2>/dev/null)
for want in "package com.example.ds.tokens" "val paletteGreen: Color = Color(0xFF1A994D)" "colorSpace = ColorSpaces.DisplayP3" \
            "val space4: Dp = 16.0.dp" "val md: Dp = 24.0.dp" "val spaceIn: Dp = 2.0.dp" "val fast: Duration = 150.milliseconds" \
            "CubicBezierEasing(0.2f, 0.0f, 0.0f, 1.0f)" "const val bodyFontFamily: String = \"Inter\"" "fontWeight = FontWeight(550)" \
            "lineHeight = 1.5.em" "inset = true" "BorderStroke(1.0.dp, Color(0xFFDDDDDD))" "data class AppColorTheme(" \
            "val dark: AppColorTheme = AppColorTheme(" "surface = Color(0xFF101418)," "/** Page background. */" \
            "enum class AppTokenMode { Light, Dark }" "val LocalAppColorTheme = staticCompositionLocalOf<AppColorTheme>" \
            "fun AppTokenTheme(mode: AppTokenMode, content: @Composable () -> Unit)" "@Composable @ReadOnlyComposable get() = LocalAppColorTheme.current" \
            "import androidx.compose.ui.unit.em" "@file:Suppress"; do
  if printf '%s' "$g" | grep -qF "$want"; then ok; else bad "generated code lacks: $want"; fi
done
if grep -q "skipped (type not generated): grad.hero" "$t/err"; then ok; else bad "gradient not reported as skipped"; fi
cp "$t/Tokens.kt" "$t/first.kt"; gen >/dev/null 2>&1
if cmp -s "$t/Tokens.kt" "$t/first.kt"; then ok; else bad "generator is not deterministic"; fi
expect_rc 0 "--check on fresh output" bash "$s/tokens-compose.sh" --check --out "$t/Tokens.kt" --package com.example.ds.tokens --mode light="$t/light.json" --mode dark="$t/dark.json" "$t/core.json"
printf '{"color": {"surface": {"$value": "#000000"}}}' > "$t/dark2.json"
expect_rc 1 "--check after a token change" bash "$s/tokens-compose.sh" --check --out "$t/Tokens.kt" --package com.example.ds.tokens --mode light="$t/light.json" --mode dark="$t/dark2.json" "$t/core.json"
printf '{"a": {"x": {"$type": "color", "$value": "{a.y}"}, "y": {"$type": "color", "$value": "{a.x}"}}}' > "$t/cycle.json"
expect_rc 1 "alias cycle" bash "$s/tokens-compose.sh" --out "$t/c.kt" --package a.b "$t/cycle.json"
printf '{"a": {"x": {"$type": "color", "$value": "{a.missing}"}}}' > "$t/missing.json"
expect_rc 1 "unknown alias" bash "$s/tokens-compose.sh" --out "$t/m.kt" --package a.b "$t/missing.json"
printf '{"color": {"extra": {"$type": "color", "$value": "#000"}}}' > "$t/extra.json"
expect_rc 1 "modes that disagree" bash "$s/tokens-compose.sh" --out "$t/e.kt" --package a.b --mode light="$t/light.json" --mode dark="$t/extra.json" "$t/core.json"
if [ ! -e "$t/c.kt" ] && [ ! -e "$t/m.kt" ]; then ok; else bad "generator wrote output despite an error"; fi
expect_rc 2 "bad package" bash "$s/tokens-compose.sh" --out "$t/p.kt" --package Com.Bad "$t/core.json"
expect_rc 2 "bad prefix" bash "$s/tokens-compose.sh" --out "$t/p.kt" --package a.b --prefix app "$t/core.json"
printf '{"space": {"s": {"$type": "dimension", "$value": {"value": 4, "unit": "px"}}}}' > "$t/plain.json"
if bash "$s/tokens-compose.sh" --out "$t/new/dir/plain.kt" --package a.b "$t/plain.json" >/dev/null 2>&1; then ok; else bad "generator fails without --mode or with a new output folder"; fi
cp "$t/new/dir/plain.kt" "$t/plain.kt" 2>/dev/null
if [ -f "$t/plain.kt" ] && ! grep -q "staticCompositionLocalOf\|ColorSpaces" "$t/plain.kt"; then ok; else bad "single-mode output imports unused symbols (or wrote nothing)"; fi
mkdir -p "$c/designsystem/src/commonMain/kotlin"
cp "$t/first.kt" "$c/designsystem/src/commonMain/kotlin/Tokens.kt"
a=$(bash "$s/kmp-audit.sh" "$c" 2>&1)
if printf '%s' "$a" | grep -q "DSY-02"; then bad "audit flags an intact token file"; else ok; fi
if printf '%s' "$a" | grep -q "\[CI-04\]"; then ok; else bad "audit misses token drift not checked in CI (CI-04)"; fi
sed -i.bak 's/0xFF101418/0xFF000000/' "$c/designsystem/src/commonMain/kotlin/Tokens.kt"
a=$(bash "$s/kmp-audit.sh" "$c" 2>&1)
if printf '%s' "$a" | grep -q "\[DSY-02\] MAJOR"; then ok; else bad "audit misses a hand-edited token file"; fi

# 5. Freshness, offline.
cat >> "$c/gradle/libs.versions.toml" <<'EOF'
EOF
python3 -I - "$c/gradle/libs.versions.toml" <<'PY'
import sys
p = sys.argv[1]
t = open(p).read().replace('[libraries]\n', '[libraries]\nktor = { module = "io.ktor:ktor-client-core", version = "2.3.0" }\nserial = { module = "org.jetbrains.kotlinx:kotlinx-serialization-json", version = "9.0.0" }\n')
open(p, "w").write(t)
PY
f=$(bash "$s/kmp-freshness.sh" "$c" 2>&1)
for want in "Kotlin 2.5.0, Compose Multiplatform 1.13.0, Gradle 9.9.4, AGP 9.5.3, Play targetSdk 36" \
            "major behind: io.ktor:ktor-client-core 2.3.0" "AHEAD (the skill is stale): org.jetbrains.kotlinx:kotlinx-serialization-json 9.0.0" \
            "GR_KMP_ALLOW_NETWORK=1"; do
  if printf '%s' "$f" | grep -qF "$want"; then ok; else bad "freshness lacks: $want"; fi
done

if [ "${GR_KMP_TEST_LIVE:-}" = "1" ]; then
  d=$(bash "$s/kmp-deps.sh" "$c" 2>&1)
  if printf '%s' "$d" | grep -Eq "packages scanned"; then ok; else bad "kmp-deps live run: $d"; fi
fi

echo "gr-kmp: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
