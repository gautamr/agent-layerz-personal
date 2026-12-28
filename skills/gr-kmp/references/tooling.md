# Tooling: the scripts and the project's own tools

Read this when running one of the skill's scripts, reading its output, mapping a tool result to a
smell ID, or wiring the checks into a project's CI. The scripts gather evidence; they never decide
on their own, and none of them can judge domain modelling, state ownership, effect boundaries,
security logic, design fidelity or test meaning.

## Contents
1. Common behaviour
2. kmp-audit.sh
3. tokens-compose.sh
4. kmp-deps.sh
5. kmp-freshness.sh
6. kmp-check.sh
7. The project's own tools and their smell mapping
8. Wiring into CI

## 1. Common behaviour

- **Exit codes.** 0 with a report (findings are not failures); 2 for bad input; 3 when the
  script cannot run here (no JDK, no opt-in, no mise). A 3 goes under "not checked" with its
  reason. `tokens-compose.sh` also uses 1 for a token error, or drift with `--check`.
- **Safety.** No script installs anything globally, reads `.env` files or `local.properties`,
  follows symbolic links out of the folder, or takes options it does not document. Paths that
  look like URLs are refused.
- **Running code.** Only `kmp-check.sh` runs project code (Gradle build scripts, plugins and
  tests), and only with `GR_KMP_ALLOW_BUILD=1`.
- **Network.**
  - `kmp-deps.sh` sends Maven coordinates and versions to OSV.
  - `kmp-freshness.sh` sends coordinates to Maven Central and Google Maven, and only with
    `GR_KMP_ALLOW_NETWORK=1`.
  - Everything else is offline.
- **Paths.** Agents find the scripts at `.claude/skills/gr-kmp/scripts/`. CI should not depend on
  agent configuration: commit a pinned copy of `scripts/` (with `lib/`) at `tool/gr-kmp/`, and
  record its skill version in the profile. The CI examples here and in delivery.md use that path.

## 2. kmp-audit.sh

`kmp-audit.sh DIR [APK_OR_AAB]`. `DIR` is the Gradle build root. The audit parses files with
python3 (`tomllib` for the version catalog, ElementTree for manifests) and never runs Gradle,
Kotlin or Xcode. It prints four sections.

**FINDINGS**: checks with a stable ID and a default severity.

| Area | IDs | What is checked |
| --- | --- | --- |
| Build | BLD-01 to BLD-07 | settings and version catalog; warnings as errors; static analysis present; wrapper checksum; configuration cache; build-logic; plugin setup |
| Plugin setup (BLD-07) | BLD-07 | the Kotlin Android plugin with AGP 9; `com.android.library` or `com.android.application` in a KMP module under AGP 9; `androidTarget()` with Kotlin 2.5+; Kotlin below the baseline |
| Toolchain | AND-12 | Gradle and AGP below the baseline; AGP 9 with Gradle below 9.1; compileSdk below 37 with Compose Multiplatform 1.13+ |
| Dependencies | DEP-01 to DEP-05, DEP-07 | locking or verification metadata; dynamic and snapshot versions; `mavenLocal()` and JitPack; forced versions; deprecated and unmaintained libraries; paid licences |
| Boundaries | ARC-01 to ARC-04, KMP-07, KMP-09 | domain importing platform or I/O libraries; feature-to-feature module dependencies; UI importing the data layer; files over 500 lines; `java.*` or `android.*` imports, `String.format` and `Math.` in `commonMain`; iOS targets with the Ktor client but no Darwin engine |
| Android app | AND-01 to AND-03, SEC-04, BLD-08 | targetSdk against Play (resolving `libs.versions.*`, and AGP 9's default of targetSdk = compileSdk); debug signing; R8; secret-named `buildConfigField`s; a development URL without flavours |
| Manifest | AND-04 to AND-11, PRV-01 to PRV-03, SEC-05, SEC-06 | `src/main` and `src/androidMain` manifests |
| Native libraries | AND-10 | 16 KB alignment of prebuilt `.so` files, and of an APK or AAB passed as the second argument |
| iOS | IOS-01, IOS-02 | usage strings for the APIs that `iosMain` and Swift code use; the privacy manifest |
| Other | SEC-01, DSY-02, TST-01, TST-02, TST-10, CI-01 to CI-04, CI-07 | secrets; edited generated tokens; tests per module and per target; device tests; CI for both platforms |

**SIGNALS**: pattern counts with locations. These are candidates for the reading passes, never
findings by themselves: IDM-01/03/04/06/07, STA-01/03/04, FUN-01/06, UI-02/03/04, PRF-02,
DSY-01/03/04, ARC-05, OBS-01, SEC-02/03/08, IOS-04, TST-04. Generated files are skipped, and the
DSY signals skip design-system and theme files.

**INVENTORY**: modules; the toolchain (Gradle, Kotlin, AGP, Compose Multiplatform); module kinds;
the Android app's SDK levels; manifest permissions; iOS projects; tests per module; the stack;
generated tokens; CI files.

**NOT CHECKED**: what needs Gradle, Xcode, a device, or a built artefact.

What it gets wrong, and how to read it:

- **Layers are detected by path.** It looks for `domain`, `data`, `ui`, `presentation` and
  `screens` folders or module names. Another naming needs reading, and the profile should say how
  layers are named.
- **Comments are ignored** in build files and in the commonMain checks.
- **Plugins are detected by id, catalog alias, or `kotlin("...")`.** Plugins applied by a
  convention plugin are invisible: the audit reads module build files, not `build-logic`. Confirm
  BLD-07 by reading the convention plugin.
- **SDK levels computed in Kotlin code show as `?`.** Values in the version catalog are resolved.
- **Usage-string detection is lexical.** An API used through a wrapper library is not seen. Read
  the iOS dependencies.

## 3. tokens-compose.sh

```
tokens-compose.sh --out designsystem/src/commonMain/kotlin/com/example/ds/tokens/Tokens.kt \
  --package com.example.ds.tokens \
  --mode light=tokens/light.json --mode dark=tokens/dark.json \
  [--prefix App] [--rem 16] [--check] tokens/core.json [tokens/more.json ...]
```

**Inputs.** DTCG 2025.10 files [D-DTCG-FORMAT]. Base files merge in order and mode files merge
over them. Every mode must define the same tokens. Aliases resolve per mode, with cycle and
unknown-reference detection.

**Outputs.** One Kotlin file in the given package:

- `object <Prefix><Group>Tokens`, with a `val` (or `const val` for strings) per token equal in
  every mode;
- `@Immutable data class <Prefix><Group>Theme`, for tokens that differ between modes, with one
  companion instance per mode;
- `enum class <Prefix>TokenMode`;
- `Local<Class>` as a `staticCompositionLocalOf`, whose default fails loudly;
- `@Composable fun <Prefix>TokenTheme(mode) { ... }`, which provides every themed class;
- `object <Prefix>Tokens`, with `@ReadOnlyComposable` accessors (`AppTokens.colorTheme.surface`).

A name that starts with a digit, or is a Kotlin keyword, is prefixed with its group
(`space.4` -> `AppSpaceTokens.space4`).

**Types.** These types are generated:

| Type | Becomes |
| --- | --- |
| color | `Color(0xAARRGGBB)`; display-p3 with `ColorSpaces.DisplayP3`; other spaces through their `hex` fallback, with a warning |
| dimension | `Dp` (`px` and `rem`) |
| number | `Float` |
| duration | `kotlin.time.Duration` |
| fontWeight | `FontWeight` (any weight 1 to 1000; named constants for hundreds) |
| fontFamily | `String` |
| cubicBezier | `CubicBezierEasing` |
| typography | `TextStyle`, with sizes in `sp` and a numeric line height in `em`, plus `<name>FontFamily`, a `const val` the design system resolves to a resource `FontFamily` |
| shadow | `List<<Prefix>Shadow>` (a generated data class; inset kept; map it to the platform shadow API) |
| border | `BorderStroke` |

gradient, strokeStyle and transition are reported as skipped. `$description` becomes KDoc;
`$deprecated` becomes `@Deprecated`.

**Determinism and drift.** Imports are generated only for what is used. The file suppresses
detekt `MagicNumber` and `MaxLineLength`, and ktlint. The output is byte-identical for the same
input, and the header carries a hash of the body:

- `--check` exits 1 when the file on disk differs. Run it in CI.
- The audit recomputes the hash and reports DSY-02 for a hand-edited file.

**Alternative.** Style Dictionary 5's `compose/object` format is the alternative when the team
already runs Node tooling [D-SD-COMPOSE].

**Limits.** The generator does not yet cover:

- the DTCG resolver document;
- `$extends`;
- `$ref` sub-value references.

A token using them is an error, never a guess.

## 4. kmp-deps.sh

`kmp-deps.sh DIR` runs osv-scanner 2.7.1, through mise, over the best input available:

1. Gradle lock files: every resolved version, transitives included;
2. `gradle/verification-metadata.xml`;
3. otherwise, a synthetic lock file of the direct versions in the catalog and the build files.

With the third input it says plainly that transitive and BOM-managed versions are not covered.
Inputs are copied into an empty folder, so a repository's `osv-scanner.toml` cannot suppress
results. It prints one `[DEP-06]` line per advisory, with the fixed versions. The iOS app's Swift
packages are not covered; use gr-swift-ios's `ios-deps.sh` for those.

## 5. kmp-freshness.sh

`kmp-freshness.sh DIR` prints four sections:

- **SKILL BASELINE**: read from sources.md §2.
- **PROJECT**: Kotlin, Compose Multiplatform, Gradle, AGP, targetSdk, and the catalog libraries.
- **DRIFT**:
  - behind: the project is older than the baseline;
  - AHEAD: the skill is stale;
  - major behind: a library is a major version behind the baseline.
- **MAVEN**, with `GR_KMP_ALLOW_NETWORK=1`: the latest stable release of each library from its
  `maven-metadata.xml`. Google Maven is used for `androidx`, `com.android`, `com.google.android`
  and Firebase; Maven Central for the rest.

What to do with each line is in learning-loop.md §3.

## 6. kmp-check.sh

`GR_KMP_ALLOW_BUILD=1 kmp-check.sh DIR` runs the project's `./gradlew` with
`--continue --console=plain --no-daemon`.

- **Tasks.** By default it chooses tasks from what the build applies: `detekt`, `ktlintCheck` or
  `spotlessCheck`, `allTests` (or `test`), `lint` and `koverXmlReport`.
  `GR_KMP_CHECK_TASKS="detekt allTests"` overrides the choice; task names only, never options.
- **Output.** It prints failing tasks, compiler errors and warnings, the last lines, and the
  report files it produced.
- **iOS.** iOS tests need macOS with Xcode. Elsewhere, `allTests` runs only the targets the
  machine can run, and the script says so.

## 7. The project's own tools and their smell mapping

| Tool or rule | Maps to |
| --- | --- |
| Kotlin compiler warnings with `allWarningsAsErrors` | BLD-02 (and the specific smell) |
| Unused return value checker (on by default in Kotlin 2.5) | IDM-09 |
| detekt `GlobalCoroutineUsage`, `InjectDispatcher`, `SuspendFunWithFlowReturnType` | STA-01, STA-03, STA-09 |
| detekt `TooGenericExceptionCaught`, `SwallowedException`, `EmptyCatchBlock` | IDM-06 |
| detekt `UnsafeCallOnNullableType` | IDM-03 |
| detekt `MagicNumber` (outside the design system) | DSY-04 |
| detekt `LongMethod`, `LargeClass`, `ComplexMethod` | ARC-04 |
| compose-rules `ModifierMissing`, `ModifierNotUsedAtRoot`, `ParameterOrder`, `ViewModelForwarding`, `MutableParams`, `UnstableCollections` | UI-10, PRF-01 |
| compose-rules `LambdaParameterInRestartableEffect`, `RememberMissing` | UI-01, STA-06 |
| Android Lint `HardcodedText`, `ContentDescription`, `MissingTranslation` | UI-04, UI-03 |
| Android Lint `UnusedResources`, `ObsoleteSdkInt`, `ExportedService` | PRF-11, BLD-07, AND-06 |
| Konsist architecture tests | ARC-01, ARC-03, ARC-06 |
| dependency-analysis-gradle-plugin | BLD-09 |
| Compose compiler reports (`*-classes.txt` unstable classes) | PRF-01 |
| Macrobenchmark and baseline profile generation | PRF-08, PRF-09 |
| `zipalign -c -P 16 -v 4`, `bundletool dump config` | AND-10 |

## 8. Wiring into CI

The minimum gate for every pull request (delivery.md has the full workflow):

```yaml
- run: ./gradlew check allTests --continue          # detekt or ktlint, lint, JVM and Android tests
- run: bash tool/gr-kmp/tokens-compose.sh --check --package com.example.ds.tokens --out designsystem/src/commonMain/kotlin/com/example/ds/tokens/Tokens.kt --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
- run: bash tool/gr-kmp/kmp-audit.sh . | tee audit.txt && ! grep -q '] BLOCKER ' audit.txt
# and on macOS:
- run: ./gradlew iosSimulatorArm64Test
```

The audit line fails the build on any BLOCKER and keeps the full report as an artefact. Raise the
bar to MAJOR once the backlog is cleared.
